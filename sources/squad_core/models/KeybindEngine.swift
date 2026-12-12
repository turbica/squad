import Foundation

/// Ghostty-compatible modifier flags.
public struct KeyModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let `super` = KeyModifiers(rawValue: 1 << 0) // Command on macOS
    public static let ctrl = KeyModifiers(rawValue: 1 << 1)
    public static let alt = KeyModifiers(rawValue: 1 << 2)     // Option on macOS
    public static let shift = KeyModifiers(rawValue: 1 << 3)

    public var ghosttyTokens: [String] {
        var tokens: [String] = []
        if contains(.ctrl) { tokens.append("ctrl") }
        if contains(.alt) { tokens.append("alt") }
        if contains(.shift) { tokens.append("shift") }
        if contains(.super) { tokens.append("super") }
        return tokens
    }

    public var displaySymbols: String {
        var s = ""
        if contains(.ctrl) { s += "⌃" }
        if contains(.alt) { s += "⌥" }
        if contains(.shift) { s += "⇧" }
        if contains(.super) { s += "⌘" }
        return s
    }
}

/// Trigger part of a Ghostty keybind (`super+shift+d`).
public struct KeyTrigger: Codable, Hashable, Sendable {
    public var modifiers: KeyModifiers
    public var key: String

    public init(modifiers: KeyModifiers, key: String) {
        self.modifiers = modifiers
        self.key = Self.normalizeKey(key)
    }

    public static func parse(_ raw: String) -> KeyTrigger? {
        let parts = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "+", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }
        guard !parts.isEmpty else { return nil }

        var mods: KeyModifiers = []
        var keyPart: String?

        for (index, token) in parts.enumerated() {
            let isLast = index == parts.count - 1
            if !isLast {
                switch token {
                case "super", "cmd", "command":
                    mods.insert(.super)
                case "ctrl", "control":
                    mods.insert(.ctrl)
                case "alt", "opt", "option":
                    mods.insert(.alt)
                case "shift":
                    mods.insert(.shift)
                default:
                    return nil
                }
            } else {
                keyPart = normalizeKey(token)
            }
        }

        guard let keyPart, !keyPart.isEmpty else { return nil }
        return KeyTrigger(modifiers: mods, key: keyPart)
    }

    public var ghosttyString: String {
        let all = modifiers.ghosttyTokens + [key]
        return all.joined(separator: "+")
    }

    public var displayShortcut: String {
        modifiers.displaySymbols + displayKey
    }

    private var displayKey: String {
        switch key {
        case "left": return "←"
        case "right": return "→"
        case "up": return "↑"
        case "down": return "↓"
        case "comma": return ","
        case "plus", "equal": return "+"
        case "minus": return "-"
        case "enter", "return": return "↩"
        case "escape": return "⎋"
        case "tab": return "⇥"
        case "space": return "Space"
        default: return key.uppercased()
        }
    }

    public static func normalizeKey(_ raw: String) -> String {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch lower {
        case ",": return "comma"
        case ".": return "period"
        case "+": return "plus"
        case "=": return "equal"
        case "-": return "minus"
        case "/": return "slash"
        case "arrow_left", "leftarrow": return "left"
        case "arrow_right", "rightarrow": return "right"
        case "arrow_up", "uparrow": return "up"
        case "arrow_down", "downarrow": return "down"
        case "return": return "enter"
        default: return lower
        }
    }
}

/// Actions supported by Ghostty-style keybinds in Squad.
public enum KeybindAction: Codable, Hashable, Identifiable, Sendable {
    case newTab
    case closeSurface
    case closeTab
    case nextTab
    case previousTab
    case gotoTab(Int)
    case newSplitRight
    case newSplitDown
    case gotoSplitNext
    case gotoSplitPrevious
    case equalizeSplits
    case toggleSidebar
    case toggleInspector
    case toggleFullscreenTerminal
    case togglePaneZoom
    case toggleCommandPalette
    case openSettings
    case reloadConfig
    case find
    case clearScreen
    case increaseFontSize
    case decreaseFontSize
    case resetFontSize
    case jumpWaitingAgent
    case launchSubscription(Int)
    case runProject
    case toggleRunnerDrawer
    case stopProjectRunner
    case toggleServicesView

    public var id: String { ghosttyString }

    public var ghosttyString: String {
        switch self {
        case .newTab: return "new_tab"
        case .closeSurface: return "close_surface"
        case .closeTab: return "close_tab"
        case .nextTab: return "next_tab"
        case .previousTab: return "previous_tab"
        case .gotoTab(let idx): return "goto_tab:\(idx)"
        case .newSplitRight: return "new_split:right"
        case .newSplitDown: return "new_split:down"
        case .gotoSplitNext: return "goto_split:next"
        case .gotoSplitPrevious: return "goto_split:previous"
        case .equalizeSplits: return "equalize_splits"
        case .toggleSidebar: return "toggle_sidebar"
        case .toggleInspector: return "toggle_inspector"
        case .toggleFullscreenTerminal: return "toggle_fullscreen_terminal"
        case .togglePaneZoom: return "toggle_pane_zoom"
        case .toggleCommandPalette: return "toggle_command_palette"
        case .openSettings: return "open_settings"
        case .reloadConfig: return "reload_config"
        case .find: return "find"
        case .clearScreen: return "clear_screen"
        case .increaseFontSize: return "increase_font_size:1"
        case .decreaseFontSize: return "decrease_font_size:1"
        case .resetFontSize: return "reset_font_size"
        case .jumpWaitingAgent: return "jump_waiting_agent"
        case .launchSubscription(let idx): return "launch_subscription:\(idx)"
        case .runProject: return "run_project"
        case .toggleRunnerDrawer: return "toggle_runner_drawer"
        case .stopProjectRunner: return "stop_project_runner"
        case .toggleServicesView: return "toggle_services_view"
        }
    }

    public var displayName: String {
        switch self {
        case .newTab: return "New Terminal Tab"
        case .closeSurface: return "Close Focused Pane / Tab"
        case .closeTab: return "Close Entire Tab"
        case .nextTab: return "Next Tab"
        case .previousTab: return "Previous Tab"
        case .gotoTab(let idx): return "Go to Tab \(idx)"
        case .newSplitRight: return "Split Right"
        case .newSplitDown: return "Split Down"
        case .gotoSplitNext: return "Focus Next Split"
        case .gotoSplitPrevious: return "Focus Previous Split"
        case .equalizeSplits: return "Equalize Splits"
        case .toggleSidebar: return "Toggle Left Sidebar"
        case .toggleInspector: return "Toggle Right Inspector"
        case .toggleFullscreenTerminal: return "Toggle Full-Terminal Focus Mode"
        case .togglePaneZoom: return "Toggle Split Pane Zoom"
        case .toggleCommandPalette: return "Command Palette"
        case .openSettings: return "Open Settings"
        case .reloadConfig: return "Reload Ghostty Config"
        case .find: return "Find in Terminal"
        case .clearScreen: return "Clear Screen"
        case .increaseFontSize: return "Increase Font Size"
        case .decreaseFontSize: return "Decrease Font Size"
        case .resetFontSize: return "Reset Font Size"
        case .jumpWaitingAgent: return "Jump to Waiting Agent"
        case .launchSubscription(let idx): return "Launch Subscription #\(idx)"
        case .runProject: return "Run Project Server"
        case .toggleRunnerDrawer: return "Toggle Server Logs Drawer"
        case .stopProjectRunner: return "Stop Project Server"
        case .toggleServicesView: return "Toggle Services Manager"
        }
    }

    public static func parse(_ raw: String) -> KeybindAction? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch trimmed {
        case "new_tab": return .newTab
        case "close_surface": return .closeSurface
        case "close_tab": return .closeTab
        case "next_tab": return .nextTab
        case "previous_tab": return .previousTab
        case "new_split:right": return .newSplitRight
        case "new_split:down": return .newSplitDown
        case "goto_split:next": return .gotoSplitNext
        case "goto_split:previous": return .gotoSplitPrevious
        case "equalize_splits": return .equalizeSplits
        case "toggle_sidebar": return .toggleSidebar
        case "toggle_inspector": return .toggleInspector
        case "toggle_fullscreen_terminal": return .toggleFullscreenTerminal
        case "toggle_pane_zoom": return .togglePaneZoom
        case "toggle_command_palette", "open_command_palette": return .toggleCommandPalette
        case "open_settings", "open_config": return .openSettings
        case "reload_config": return .reloadConfig
        case "find", "start_search": return .find
        case "clear_screen": return .clearScreen
        case "reset_font_size": return .resetFontSize
        case "jump_waiting_agent": return .jumpWaitingAgent
        case "run_project": return .runProject
        case "toggle_runner_drawer": return .toggleRunnerDrawer
        case "stop_project_runner": return .stopProjectRunner
        case "toggle_services_view", "open_services": return .toggleServicesView
        default:
            if trimmed.hasPrefix("goto_tab:"), let n = Int(trimmed.dropFirst("goto_tab:".count)) {
                return .gotoTab(n)
            }
            if trimmed.hasPrefix("launch_subscription:"), let n = Int(trimmed.dropFirst("launch_subscription:".count)) {
                return .launchSubscription(n)
            }
            if trimmed.hasPrefix("increase_font_size") {
                return .increaseFontSize
            }
            if trimmed.hasPrefix("decrease_font_size") {
                return .decreaseFontSize
            }
            return nil
        }
    }

    public static var allEditableActions: [KeybindAction] {
        [
            .newTab, .closeSurface, .closeTab, .nextTab, .previousTab,
            .newSplitRight, .newSplitDown, .gotoSplitNext, .gotoSplitPrevious, .equalizeSplits,
            .toggleSidebar, .toggleInspector, .toggleFullscreenTerminal, .togglePaneZoom,
            .toggleCommandPalette, .openSettings, .reloadConfig,
            .find, .clearScreen, .increaseFontSize, .decreaseFontSize, .resetFontSize,
            .jumpWaitingAgent, .runProject, .toggleRunnerDrawer, .stopProjectRunner, .toggleServicesView,
            .launchSubscription(1), .launchSubscription(2), .launchSubscription(3),
            .gotoTab(1), .gotoTab(2), .gotoTab(3), .gotoTab(4), .gotoTab(5)
        ]
    }
}

public struct KeybindingRule: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var trigger: KeyTrigger
    public var action: KeybindAction
    public var isEnabled: Bool

    public init(id: UUID = UUID(), trigger: KeyTrigger, action: KeybindAction, isEnabled: Bool = true) {
        self.id = id
        self.trigger = trigger
        self.action = action
        self.isEnabled = isEnabled
    }

    public var ghosttyLine: String {
        "keybind = \(trigger.ghosttyString)=\(action.ghosttyString)"
    }
}

public enum KeybindEngine {
    public static var defaultRules: [KeybindingRule] {
        let pairs: [(String, KeybindAction)] = [
            ("super+t", .newTab),
            ("super+w", .closeSurface),
            ("super+shift+w", .closeTab),
            ("super+shift+]", .nextTab),
            ("super+shift+[", .previousTab),
            ("super+d", .newSplitRight),
            ("super+shift+d", .newSplitDown),
            ("super+alt+right", .gotoSplitNext),
            ("super+alt+left", .gotoSplitPrevious),
            ("super+shift+=", .equalizeSplits),
            ("super+b", .toggleSidebar),
            ("super+shift+e", .toggleInspector),
            ("super+shift+f", .toggleFullscreenTerminal),
            ("super+shift+enter", .togglePaneZoom),
            ("super+shift+p", .toggleCommandPalette),
            ("super+comma", .openSettings),
            ("super+shift+comma", .reloadConfig),
            ("super+f", .find),
            ("super+k", .clearScreen),
            ("super+plus", .increaseFontSize),
            ("super+minus", .decreaseFontSize),
            ("super+0", .resetFontSize),
            ("super+shift+a", .jumpWaitingAgent),
            ("super+r", .runProject),
            ("super+shift+r", .toggleRunnerDrawer),
            ("super+shift+x", .stopProjectRunner),
            ("super+shift+s", .toggleServicesView),
            ("super+1", .gotoTab(1)),
            ("super+2", .gotoTab(2)),
            ("super+3", .gotoTab(3)),
            ("super+4", .gotoTab(4)),
            ("super+5", .gotoTab(5)),
            ("super+6", .gotoTab(6)),
            ("super+7", .gotoTab(7)),
            ("super+8", .gotoTab(8)),
            ("super+9", .gotoTab(9))
        ]
        return pairs.compactMap { rawTrigger, action in
            guard let trigger = KeyTrigger.parse(rawTrigger) else { return nil }
            return KeybindingRule(trigger: trigger, action: action)
        }
    }

    public static func match(
        modifiers: KeyModifiers,
        key: String,
        rules: [KeybindingRule]
    ) -> KeybindAction? {
        let normalizedKey = KeyTrigger.normalizeKey(key)
        return rules.last(where: { $0.isEnabled && $0.trigger.modifiers == modifiers && $0.trigger.key == normalizedKey })?.action
    }
}
