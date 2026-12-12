import Foundation
import AppKit
import SwiftTerm
import SquadCore

struct TerminalSearchMatch: Equatable {
    let lineIndex: Int
    let totalLines: Int
    let linePreview: String
}

/// Custom `LocalProcessTerminalView` subclass tailored for Squad:
/// - Tracks exact PID via `~/.config/squad/pids/<paneID>`
/// - Streams output chunks off the MainActor to `TerminalSessionRegistry`
/// - Caches appearance signature to avoid redundant `installColors` / `needsDisplay` calls
/// - Supports drag-and-drop file path insertion and buffer search
final class SquadTerminalView: LocalProcessTerminalView {
    private struct AppearanceSignature: Equatable {
        let themeID: String
        let background: String
        let foreground: String
        let cursorColor: String
        let selectionBackground: String
        let palette: [String]
        let fontFamily: String
        let fontSize: Double
        let fontThicken: Bool
        let cursorStyle: CursorStyleOption
        let cursorBlink: Bool
        let backgroundOpacity: Double
        let useWindowVibrancy: Bool
        let optionAsMetaKey: Bool
        let audibleBell: Bool
        let copyOnSelect: Bool
    }

    let paneID: UUID
    let tabID: UUID
    var onRawOutput: ((UUID, String) -> Void)?
    var onBellEvent: ((UUID) -> Void)?
    var onSelectionCopied: ((String) -> Void)?

    private var hasStartedProcess = false
    private var audibleBellEnabled = false
    private var copyOnSelectEnabled = false
    private var lastAppearanceSignature: AppearanceSignature?
    private let mouseModeLock = NSLock()
    private var mouseModeTracker = TerminalMouseModeTracker()

    var trackedMouseState: TerminalMouseModeState {
        mouseModeLock.lock()
        defer { mouseModeLock.unlock() }
        return mouseModeTracker.state
    }

    func resetTrackedMouseState() {
        mouseModeLock.lock()
        mouseModeTracker.reset()
        mouseModeLock.unlock()
    }

    func configureScrollbackIfNeeded(_ scrollbackLimit: Int) {
        let terminal = getTerminal()
        let clamped = max(500, scrollbackLimit)
        guard terminal.options.scrollback != clamped else { return }
        terminal.options.scrollback = clamped
        terminal.setup(isReset: true)
        lastAppearanceSignature = nil
        syncDefaultMarginsIfNeeded()
    }

    func syncDefaultMarginsIfNeeded() {
        let terminal = getTerminal()
        guard !trackedMouseState.marginMode else { return }
        let expectedRight = max(terminal.cols - 1, 0)
        if terminal.buffer.marginLeft != 0 {
            terminal.buffer.marginLeft = 0
        }
        if terminal.buffer.marginRight != expectedRight {
            terminal.buffer.marginRight = expectedRight
        }
    }

    override func bufferActivated(source: Terminal) {
        super.bufferActivated(source: source)
        syncDefaultMarginsIfNeeded()
    }

    init(paneID: UUID, tabID: UUID, frame: NSRect = NSRect(x: 0, y: 0, width: 800, height: 600)) {
        self.paneID = paneID
        self.tabID = tabID
        super.init(frame: frame)
        wantsLayer = true
        layer?.isOpaque = false
        registerForDraggedTypes([.fileURL, .string])
        hideLegacyScroller()
        syncDefaultMarginsIfNeeded()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func launchShellIfNeeded(
        shellPath: String,
        workingDirectory: String,
        initialCommand: String?,
        extraEnvironment: [String: String],
        scrollbackLimit: Int,
        claudeFullscreenMode: Bool,
        forceRestart: Bool = false
    ) {
        if forceRestart {
            hasStartedProcess = false
            resetTrackedMouseState()
        }
        guard !hasStartedProcess else { return }
        hasStartedProcess = true

        configureScrollbackIfNeeded(scrollbackLimit)

        let eventsDir = HookEventManager.defaultEventsDirectory.path
        let pidsDir = HookEventManager.defaultPIDsDirectory.path
        try? FileManager.default.createDirectory(atPath: eventsDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(atPath: pidsDir, withIntermediateDirectories: true)

        var envDict = ProcessInfo.processInfo.environment
        envDict["TERM"] = "xterm-256color"
        envDict["COLORTERM"] = "truecolor"
        envDict["TERM_PROGRAM"] = "Squad"
        envDict["SQUAD_PANE_ID"] = paneID.uuidString
        envDict["SQUAD_TAB_ID"] = tabID.uuidString
        envDict["SQUAD_EVENTS_DIR"] = eventsDir
        envDict["SQUAD_PIDS_DIR"] = pidsDir
        if claudeFullscreenMode && envDict["CLAUDE_CODE_NO_FLICKER"] == nil {
            envDict["CLAUDE_CODE_NO_FLICKER"] = "1"
        }
        for (k, v) in extraEnvironment {
            envDict[k] = v
        }

        let resolvedDir = (workingDirectory as NSString).expandingTildeInPath
        let dirExists = FileManager.default.fileExists(atPath: resolvedDir)
        let targetDir = dirExists ? resolvedDir : FileManager.default.homeDirectoryForCurrentUser.path
        let escapedDir = Self.shellSingleQuote(targetDir)
        let resolvedShell = FileManager.default.isExecutableFile(atPath: shellPath) ? shellPath : "/bin/zsh"
        let escapedShell = Self.shellSingleQuote(resolvedShell)

        let bootstrap = "mkdir -p \"$SQUAD_PIDS_DIR\" && echo $$ > \"$SQUAD_PIDS_DIR/$SQUAD_PANE_ID\" && cd \(escapedDir) && exec \(escapedShell) -l"
        let envArray = envDict.map { "\($0.key)=\($0.value)" }

        startProcess(
            executable: "/bin/sh",
            args: ["-c", bootstrap],
            environment: envArray,
            execName: URL(fileURLWithPath: resolvedShell).lastPathComponent
        )

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            self?.syncGridToCurrentBounds()
        }

        if let cmd = initialCommand?.trimmingCharacters(in: .whitespacesAndNewlines), !cmd.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                self?.send(txt: cmd + "\n")
            }
        }
    }

    func applyAppearance(theme: AppTheme, settings: SquadSettings) {
        let signature = AppearanceSignature(
            themeID: theme.id,
            background: theme.background,
            foreground: theme.foreground,
            cursorColor: theme.cursorColor,
            selectionBackground: theme.selectionBackground,
            palette: theme.palette,
            fontFamily: settings.fontFamily,
            fontSize: settings.fontSize,
            fontThicken: settings.fontThicken,
            cursorStyle: settings.cursorStyle,
            cursorBlink: settings.cursorBlink,
            backgroundOpacity: settings.backgroundOpacity,
            useWindowVibrancy: settings.useWindowVibrancy,
            optionAsMetaKey: settings.optionAsMetaKey,
            audibleBell: settings.audibleBell,
            copyOnSelect: settings.copyOnSelect
        )
        guard signature != lastAppearanceSignature else { return }
        lastAppearanceSignature = signature

        audibleBellEnabled = settings.audibleBell
        copyOnSelectEnabled = settings.copyOnSelect
        optionAsMetaKey = settings.optionAsMetaKey

        let fontSize = CGFloat(max(8, min(48, settings.fontSize)))
        let weight: NSFont.Weight = settings.fontThicken ? .medium : .regular
        let resolvedFont = Self.resolveFont(named: settings.fontFamily, size: fontSize, weight: weight)
        if font != resolvedFont {
            font = resolvedFont
        }
        syncDefaultMarginsIfNeeded()

        let bgAlpha = CGFloat(settings.useWindowVibrancy ? settings.backgroundOpacity : 1.0)
        let bgColor = NSColor.fromHex(theme.background, alpha: bgAlpha)
        let fgColor = NSColor.fromHex(theme.foreground)
        let caret = NSColor.fromHex(theme.cursorColor)
        let sel = NSColor.fromHex(theme.selectionBackground, alpha: 0.72)

        nativeBackgroundColor = bgColor
        nativeForegroundColor = fgColor
        caretColor = caret
        selectedTextBackgroundColor = sel
        layer?.isOpaque = false
        layer?.backgroundColor = bgColor.cgColor

        let swiftTermPalette: [SwiftTerm.Color] = theme.palette.compactMap { hex -> SwiftTerm.Color? in
            guard let (r, g, b) = ThemeRegistry.hexComponents(hex) else { return nil }
            return SwiftTerm.Color(
                red: UInt16((r * 65535.0).rounded()),
                green: UInt16((g * 65535.0).rounded()),
                blue: UInt16((b * 65535.0).rounded())
            )
        }
        if swiftTermPalette.count == 16 {
            installColors(swiftTermPalette)
        }

        let cursorStyle: CursorStyle
        switch (settings.cursorStyle, settings.cursorBlink) {
        case (.block, true): cursorStyle = .blinkBlock
        case (.block, false): cursorStyle = .steadyBlock
        case (.bar, true): cursorStyle = .blinkBar
        case (.bar, false): cursorStyle = .steadyBar
        case (.underline, true): cursorStyle = .blinkUnderline
        case (.underline, false): cursorStyle = .steadyUnderline
        }
        getTerminal().setCursorStyle(cursorStyle)
        hideLegacyScroller()
        needsDisplay = true
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        hideLegacyScroller()
        syncDefaultMarginsIfNeeded()
    }

    private func hideLegacyScroller() {
        for subview in subviews {
            if let scroller = subview as? NSScroller {
                scroller.isHidden = true
                scroller.frame = NSRect(x: bounds.maxX, y: 0, width: 0, height: bounds.height)
            }
        }
    }

    func syncGridToCurrentBounds() {
        let current = frame
        guard current.width > 10, current.height > 10 else { return }
        frame = current
        let terminal = getTerminal()
        sizeChanged(source: self, newCols: terminal.cols, newRows: terminal.rows)
        syncDefaultMarginsIfNeeded()
    }

    override func dataReceived(slice: ArraySlice<UInt8>) {
        mouseModeLock.lock()
        mouseModeTracker.feed(slice)
        mouseModeLock.unlock()
        syncDefaultMarginsIfNeeded()

        if let onRawOutput, let chunk = String(bytes: slice, encoding: .utf8), !chunk.isEmpty {
            onRawOutput(paneID, chunk)
        }
        super.dataReceived(slice: slice)
        syncDefaultMarginsIfNeeded()
    }

    var isCopyOnSelectEnabled: Bool {
        copyOnSelectEnabled
    }

    var estimatedLineHeight: CGFloat {
        let rows = max(getTerminal().rows, 1)
        let h = bounds.height / CGFloat(rows)
        return h > 4 ? h : max(font.pointSize * 1.25, 14)
    }

    override func bell(source: Terminal) {
        onBellEvent?(paneID)
        if audibleBellEnabled {
            NSSound.beep()
        }
    }

    // MARK: - Drag and Drop

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let pb = sender.draggingPasteboard
        if pb.canReadObject(forClasses: [NSURL.self, NSString.self], options: nil) {
            return .copy
        }
        return super.draggingEntered(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pb = sender.draggingPasteboard
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            let escaped = urls.map { Self.shellSingleQuote($0.path) }.joined(separator: " ")
            send(txt: escaped + " ")
            window?.makeFirstResponder(self)
            return true
        }
        if let strings = pb.readObjects(forClasses: [NSString.self], options: nil) as? [String],
           let first = strings.first, !first.isEmpty {
            send(txt: first)
            return true
        }
        return super.performDragOperation(sender)
    }

    // MARK: - Buffer Search & Helpers

    func findMatches(query: String, caseSensitive: Bool) -> [TerminalSearchMatch] {
        let needle = query.trimmingCharacters(in: .newlines)
        guard !needle.isEmpty else { return [] }
        let data = getTerminal().getBufferAsData(kind: .active, encoding: .utf8)
        guard let fullText = String(data: data, encoding: .utf8) else { return [] }

        let lines = fullText.components(separatedBy: "\n")
        let options: String.CompareOptions = caseSensitive ? [] : [.caseInsensitive]
        var matches: [TerminalSearchMatch] = []
        for (idx, line) in lines.enumerated() where line.range(of: needle, options: options) != nil {
            matches.append(TerminalSearchMatch(
                lineIndex: idx,
                totalLines: max(lines.count, 1),
                linePreview: line.trimmingCharacters(in: .whitespaces)
            ))
        }
        return matches
    }

    func scrollToMatch(_ match: TerminalSearchMatch) {
        let denom = max(match.totalLines - 1, 1)
        let ratio = min(max(Double(match.lineIndex) / Double(denom), 0.0), 1.0)
        scroll(toPosition: ratio)
    }

    func clearBuffer() {
        send(txt: "\u{0C}") // Ctrl+L
    }

    func terminateChildProcess() {
        let pidFile = HookEventManager.defaultPIDsDirectory.appendingPathComponent(paneID.uuidString)
        if let content = try? String(contentsOf: pidFile, encoding: .utf8),
           let pid = Int32(content.trimmingCharacters(in: .whitespacesAndNewlines)),
           pid > 1 {
            kill(-pid, SIGHUP)
            kill(pid, SIGHUP)
        }
        try? FileManager.default.removeItem(at: pidFile)
    }

    static func resolveFont(named family: String, size: CGFloat, weight: NSFont.Weight) -> NSFont {
        let trimmed = family.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, trimmed.caseInsensitiveCompare("SF Mono") != .orderedSame {
            if let direct = NSFont(name: trimmed, size: size) {
                return direct
            }
            if let descriptor = NSFontDescriptor(fontAttributes: [.family: trimmed]).matchingFontDescriptors(withMandatoryKeys: nil).first,
               let matched = NSFont(descriptor: descriptor, size: size) {
                return matched
            }
        }
        return NSFont.monospacedSystemFont(ofSize: size, weight: weight)
    }

    static func shellSingleQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
