import Foundation
import SwiftUI
import AppKit
import SwiftTerm
import SquadCore

private final class PaneOutputTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var outputBuffers: [UUID: String] = [:]
    private var lastActivityTimestamps: [UUID: Date] = [:]
    private var lastClassificationDispatch: [UUID: Date] = [:]

    func setInitialActivity(_ date: Date, for paneID: UUID) {
        lock.lock()
        lastActivityTimestamps[paneID] = date
        lock.unlock()
    }

    func recordOutput(paneID: UUID, chunk: String) -> String? {
        let now = Date()
        var snapshotToEmit: String?

        lock.lock()
        var buffer = (outputBuffers[paneID] ?? "") + chunk
        if buffer.count > 4096 {
            buffer = String(buffer.suffix(4096))
        }
        outputBuffers[paneID] = buffer
        lastActivityTimestamps[paneID] = now

        let lastDispatch = lastClassificationDispatch[paneID] ?? .distantPast
        if now.timeIntervalSince(lastDispatch) >= 1.0 {
            lastClassificationDispatch[paneID] = now
            snapshotToEmit = buffer
        }
        lock.unlock()

        return snapshotToEmit
    }

    func recentOutput(for paneID: UUID) -> String {
        lock.lock()
        defer { lock.unlock() }
        return outputBuffers[paneID] ?? ""
    }

    func lastActivityDate(for paneID: UUID) -> Date {
        lock.lock()
        defer { lock.unlock() }
        return lastActivityTimestamps[paneID] ?? Date.distantPast
    }

    func remove(paneID: UUID) {
        lock.lock()
        outputBuffers.removeValue(forKey: paneID)
        lastActivityTimestamps.removeValue(forKey: paneID)
        lastClassificationDispatch.removeValue(forKey: paneID)
        lock.unlock()
    }
}

/// Caches live `SquadTerminalView` instances keyed by `paneID` so switching tabs or
/// mutating split trees never tears down or restarts running PTY sessions.
@MainActor
final class TerminalSessionRegistry: NSObject, LocalProcessTerminalViewDelegate {
    private var views: [UUID: SquadTerminalView] = [:]
    private let outputTracker = PaneOutputTracker()
    private var mouseMonitor: Any?
    private var scrollAccumulators: [UUID: TerminalScrollAccumulator] = [:]

    var onTitleChanged: ((UUID, String) -> Void)?
    var onDirectoryChanged: ((UUID, String) -> Void)?
    var onProcessTerminated: ((UUID, Int32?) -> Void)?
    var onThrottledOutputActivity: ((UUID, String) -> Void)?
    var onBellTriggered: ((UUID) -> Void)?
    var onPaneFocused: ((UUID) -> Void)?

    override init() {
        super.init()
        installMouseMonitor()
    }

    deinit {
        if let mouseMonitor {
            NSEvent.removeMonitor(mouseMonitor)
        }
    }

    private func installMouseMonitor() {
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .scrollWheel]) { [weak self] event in
            guard let self,
                  let window = event.window,
                  let contentView = window.contentView else {
                return event
            }
            let hitPoint = contentView.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
            guard let hit = contentView.hitTest(hitPoint) else {
                return event
            }
            var cursor: NSView? = hit
            while let current = cursor {
                if let tv = current as? SquadTerminalView {
                    switch event.type {
                    case .leftMouseDown:
                        self.onPaneFocused?(tv.paneID)
                    case .leftMouseUp:
                        if tv.isCopyOnSelectEnabled,
                           let selected = tv.getSelection(),
                           !selected.isEmpty {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(selected, forType: .string)
                            tv.onSelectionCopied?(selected)
                        }
                    case .scrollWheel:
                        if abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) && abs(event.scrollingDeltaY) < 0.5 {
                            return nil
                        }
                        let terminal = tv.getTerminal()
                        let tracked = tv.trackedMouseState
                        let shiftPressed = event.modifierFlags.contains(.shift)
                        let effectiveMouseActive = (terminal.mouseMode != .off) || tracked.isAnyMouseModeActive
                        let effectiveAltScreen = terminal.isCurrentBufferAlternate || tracked.altScreen
                        let useTUIThreshold = (effectiveMouseActive && tv.allowMouseReporting && !shiftPressed) || effectiveAltScreen
                        let stepPoints = useTUIThreshold ? 18.0 : Double(max(tv.estimatedLineHeight, 14.0))
                        let resetGesture = (event.phase == .began || event.phase == .mayBegin)

                        var acc = self.scrollAccumulators[tv.paneID] ?? TerminalScrollAccumulator()
                        let lines = acc.consume(
                            scrollingDeltaY: Double(event.scrollingDeltaY),
                            legacyDeltaY: Double(event.deltaY),
                            hasPreciseDeltas: event.hasPreciseScrollingDeltas,
                            stepPoints: stepPoints,
                            resetGesture: resetGesture
                        )
                        self.scrollAccumulators[tv.paneID] = acc

                        let action = TerminalScrollAccumulator.resolveAction(
                            lines: lines,
                            mouseModeActive: effectiveMouseActive,
                            allowMouseReporting: tv.allowMouseReporting,
                            shiftPressed: shiftPressed,
                            isAlternateBuffer: effectiveAltScreen,
                            applicationCursor: terminal.applicationCursor
                        )

                        switch action {
                        case .mouseWheel(let buttonFlag, let count):
                            let local = tv.convert(event.locationInWindow, from: nil)
                            let cols = max(terminal.cols, 1)
                            let rows = max(terminal.rows, 1)
                            let cellW = max(tv.bounds.width / CGFloat(cols), 1)
                            let cellH = max(tv.bounds.height / CGFloat(rows), 1)
                            let col = min(max(Int(local.x / cellW), 0), cols - 1)
                            let row = min(max(Int((tv.bounds.height - local.y) / cellH), 0), rows - 1)
                            let px = Int(min(max(local.x, 0), tv.bounds.width))
                            let py = Int(tv.bounds.height - min(max(local.y, 0), tv.bounds.height))
                            if let seq = tracked.encodeWheelEvent(up: buttonFlag == 64, col: col, row: row, pixelX: px, pixelY: py) {
                                for _ in 0..<count {
                                    tv.send(txt: seq)
                                }
                            } else {
                                for _ in 0..<count {
                                    terminal.sendEvent(buttonFlags: buttonFlag, x: col, y: row, pixelX: px, pixelY: py)
                                }
                            }
                        case .alternateArrowKeys(let sequence, let count):
                            for _ in 0..<count {
                                tv.send(txt: sequence)
                            }
                        case .scrollback(let deltaLines):
                            if deltaLines > 0 {
                                tv.scrollUp(lines: deltaLines)
                            } else {
                                tv.scrollDown(lines: -deltaLines)
                            }
                            tv.setNeedsDisplay(tv.bounds)
                        case .none:
                            break
                        }
                        return nil
                    default:
                        break
                    }
                    break
                }
                cursor = current.superview
            }
            return event
        }
    }

    func view(
        for pane: TerminalPane,
        tabID: UUID,
        settings: SquadSettings,
        theme: AppTheme
    ) -> SquadTerminalView {
        if let existing = views[pane.id] {
            existing.applyAppearance(theme: theme, settings: settings)
            return existing
        }

        let terminalView = SquadTerminalView(paneID: pane.id, tabID: tabID)
        terminalView.processDelegate = self
        terminalView.onRawOutput = { [weak self] id, chunk in
            self?.recordOutputOffMain(paneID: id, chunk: chunk)
        }
        terminalView.onBellEvent = { [weak self] id in
            DispatchQueue.main.async {
                self?.onBellTriggered?(id)
            }
        }

        outputTracker.setInitialActivity(pane.lastActivityAt, for: pane.id)

        terminalView.configureScrollbackIfNeeded(settings.scrollbackLimit)
        terminalView.applyAppearance(theme: theme, settings: settings)
        terminalView.launchShellIfNeeded(
            shellPath: settings.defaultShell,
            workingDirectory: pane.workingDirectory,
            initialCommand: pane.initialCommand,
            extraEnvironment: pane.environment,
            scrollbackLimit: settings.scrollbackLimit,
            claudeFullscreenMode: settings.isClaudeCodeFullscreenEnabled
        )
        views[pane.id] = terminalView
        return terminalView
    }

    func existingView(for paneID: UUID) -> SquadTerminalView? {
        views[paneID]
    }

    func restartPane(_ pane: TerminalPane, tabID: UUID, settings: SquadSettings) {
        guard let tv = views[pane.id] else { return }
        tv.terminateChildProcess()
        tv.launchShellIfNeeded(
            shellPath: settings.defaultShell,
            workingDirectory: pane.workingDirectory,
            initialCommand: pane.initialCommand,
            extraEnvironment: pane.environment,
            scrollbackLimit: settings.scrollbackLimit,
            claudeFullscreenMode: settings.isClaudeCodeFullscreenEnabled,
            forceRestart: true
        )
        focusPane(pane.id)
    }

    func applyThemeAndSettingsToAll(theme: AppTheme, settings: SquadSettings) {
        for view in views.values {
            view.applyAppearance(theme: theme, settings: settings)
        }
    }

    func focusPane(_ paneID: UUID) {
        guard let tv = views[paneID], let window = tv.window else { return }
        if window.firstResponder !== tv {
            window.makeFirstResponder(tv)
        }
    }

    func sendText(_ text: String, to paneID: UUID) {
        views[paneID]?.send(txt: text)
        focusPane(paneID)
    }

    nonisolated func recentOutput(for paneID: UUID) -> String {
        outputTracker.recentOutput(for: paneID)
    }

    nonisolated func lastActivityDate(for paneID: UUID) -> Date {
        outputTracker.lastActivityDate(for: paneID)
    }

    func removePane(_ paneID: UUID) {
        if let tv = views.removeValue(forKey: paneID) {
            tv.terminateChildProcess()
            tv.removeFromSuperview()
        }
        scrollAccumulators.removeValue(forKey: paneID)
        outputTracker.remove(paneID: paneID)
    }

    func cleanupUnusedPanes(validPaneIDs: Set<UUID>) {
        let stale = views.keys.filter { !validPaneIDs.contains($0) }
        for id in stale {
            removePane(id)
        }
    }

    private nonisolated func recordOutputOffMain(paneID: UUID, chunk: String) {
        if let snapshot = outputTracker.recordOutput(paneID: paneID, chunk: chunk) {
            DispatchQueue.main.async { [weak self] in
                self?.onThrottledOutputActivity?(paneID, snapshot)
            }
        }
    }

    // MARK: - LocalProcessTerminalViewDelegate

    nonisolated func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {
        guard let squadView = source as? SquadTerminalView else { return }
        DispatchQueue.main.async {
            squadView.syncDefaultMarginsIfNeeded()
        }
    }

    nonisolated func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        guard let squadView = source as? SquadTerminalView else { return }
        let id = squadView.paneID
        DispatchQueue.main.async { [weak self] in
            self?.onTitleChanged?(id, title)
        }
    }

    nonisolated func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        guard let squadView = source as? SquadTerminalView,
              let raw = directory, !raw.isEmpty else { return }
        let id = squadView.paneID
        let normalized = Self.normalizeOSC7Directory(raw)
        DispatchQueue.main.async { [weak self] in
            self?.onDirectoryChanged?(id, normalized)
        }
    }

    nonisolated func processTerminated(source: TerminalView, exitCode: Int32?) {
        guard let squadView = source as? SquadTerminalView else { return }
        let id = squadView.paneID
        DispatchQueue.main.async { [weak self] in
            self?.onProcessTerminated?(id, exitCode)
        }
    }

    private nonisolated static func normalizeOSC7Directory(_ raw: String) -> String {
        if raw.hasPrefix("file://"), let url = URL(string: raw) {
            return url.path
        }
        return raw
    }
}

/// Frame-driven container NSView that mounts a cached `SquadTerminalView`.
/// Assigning `mountedTerminal.frame` directly in `layout()` ensures SwiftTerm's
/// `TerminalView.frame` setter runs `processSizeChange` and emits `SIGWINCH` on every resize.
final class TerminalContainerNSView: NSView {
    private weak var mountedTerminal: SquadTerminalView?
    private var paddingX: CGFloat = 0
    private var paddingY: CGFloat = 0
    private var pendingFocusOnAttach = false

    func mount(_ terminalView: SquadTerminalView, paddingX: CGFloat, paddingY: CGFloat, isFocused: Bool) {
        let paddingChanged = (self.paddingX != paddingX || self.paddingY != paddingY)
        self.paddingX = paddingX
        self.paddingY = paddingY

        let didMountNew = mountedTerminal !== terminalView
        if didMountNew {
            subviews.forEach { $0.removeFromSuperview() }
            terminalView.removeFromSuperview()
            terminalView.translatesAutoresizingMaskIntoConstraints = true
            terminalView.autoresizingMask = [.width, .height]
            addSubview(terminalView)
            mountedTerminal = terminalView
            needsLayout = true
        } else if paddingChanged {
            needsLayout = true
        }

        if isFocused && didMountNew {
            if let window {
                pendingFocusOnAttach = false
                if window.firstResponder !== terminalView {
                    DispatchQueue.main.async {
                        if window.firstResponder !== terminalView {
                            window.makeFirstResponder(terminalView)
                        }
                    }
                }
            } else {
                pendingFocusOnAttach = true
            }
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if pendingFocusOnAttach, let window, let terminalView = mountedTerminal {
            pendingFocusOnAttach = false
            DispatchQueue.main.async {
                if window.firstResponder !== terminalView {
                    window.makeFirstResponder(terminalView)
                }
            }
        }
    }

    override func layout() {
        super.layout()
        guard let terminalView = mountedTerminal else { return }
        let target = bounds.insetBy(dx: paddingX, dy: paddingY)
        guard target.width > 8, target.height > 8 else { return }
        if terminalView.frame != target {
            terminalView.frame = target
            terminalView.syncDefaultMarginsIfNeeded()
        }
    }
}

struct TerminalHostNSView: NSViewRepresentable {
    let pane: TerminalPane
    let tabID: UUID
    let isFocused: Bool
    let settings: SquadSettings
    let theme: AppTheme
    let registry: TerminalSessionRegistry

    func makeNSView(context: Context) -> TerminalContainerNSView {
        let container = TerminalContainerNSView()
        let tv = registry.view(for: pane, tabID: tabID, settings: settings, theme: theme)
        container.mount(
            tv,
            paddingX: CGFloat(settings.windowPaddingX),
            paddingY: CGFloat(settings.windowPaddingY),
            isFocused: isFocused
        )
        return container
    }

    func updateNSView(_ nsView: TerminalContainerNSView, context: Context) {
        let tv = registry.view(for: pane, tabID: tabID, settings: settings, theme: theme)
        nsView.mount(
            tv,
            paddingX: CGFloat(settings.windowPaddingX),
            paddingY: CGFloat(settings.windowPaddingY),
            isFocused: isFocused
        )
    }
}
