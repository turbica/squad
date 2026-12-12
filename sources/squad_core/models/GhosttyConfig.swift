import Foundation

public enum CursorStyleOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case block
    case bar
    case underline

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .block: return "Block"
        case .bar: return "Bar"
        case .underline: return "Underline"
        }
    }
}

/// Ghostty-compatible configuration representation (`~/.config/squad/config`).
public struct GhosttyConfig: Codable, Equatable, Sendable {
    public var themeExpression: String
    public var fontFamily: String
    public var fontSize: Double
    public var fontThicken: Bool
    public var backgroundOpacity: Double
    public var backgroundBlurRadius: Int
    public var cursorStyle: CursorStyleOption
    public var cursorStyleBlink: Bool
    public var scrollbackLimit: Int
    public var workingDirectory: String
    public var windowPaddingX: Int
    public var windowPaddingY: Int
    public var keybinds: [KeybindingRule]
    public var unknownDirectives: [String]

    public init(
        themeExpression: String = "dark:Catppuccin Mocha,light:Catppuccin Latte",
        fontFamily: String = "SF Mono",
        fontSize: Double = 13,
        fontThicken: Bool = false,
        backgroundOpacity: Double = 0.96,
        backgroundBlurRadius: Int = 20,
        cursorStyle: CursorStyleOption = .block,
        cursorStyleBlink: Bool = true,
        scrollbackLimit: Int = 10_000,
        workingDirectory: String = "~/Develop",
        windowPaddingX: Int = 8,
        windowPaddingY: Int = 6,
        keybinds: [KeybindingRule] = KeybindEngine.defaultRules,
        unknownDirectives: [String] = []
    ) {
        self.themeExpression = themeExpression
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.fontThicken = fontThicken
        self.backgroundOpacity = backgroundOpacity
        self.backgroundBlurRadius = backgroundBlurRadius
        self.cursorStyle = cursorStyle
        self.cursorStyleBlink = cursorStyleBlink
        self.scrollbackLimit = scrollbackLimit
        self.workingDirectory = workingDirectory
        self.windowPaddingX = windowPaddingX
        self.windowPaddingY = windowPaddingY
        self.keybinds = keybinds
        self.unknownDirectives = unknownDirectives
    }

    public func parsedDarkAndLightThemes() -> (dark: String?, light: String?, single: String?) {
        let trimmed = themeExpression.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("dark:") || trimmed.contains("light:") {
            var dark: String?
            var light: String?
            for part in trimmed.split(separator: ",") {
                let p = part.trimmingCharacters(in: .whitespaces)
                if p.hasPrefix("dark:") {
                    dark = String(p.dropFirst("dark:".count)).trimmingCharacters(in: .whitespaces)
                } else if p.hasPrefix("light:") {
                    light = String(p.dropFirst("light:".count)).trimmingCharacters(in: .whitespaces)
                }
            }
            return (dark, light, nil)
        }
        return (nil, nil, trimmed.isEmpty ? nil : trimmed)
    }
}

/// Parses and serializes Ghostty-syntax `key = value` configuration files.
public enum GhosttyConfigParser {
    public static var defaultSquadConfigURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/squad/config")
    }

    public static var defaultGhosttyConfigURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/ghostty/config")
    }

    public static func parse(_ text: String, base: GhosttyConfig = GhosttyConfig()) -> GhosttyConfig {
        var config = base
        var parsedKeybinds: [KeybindingRule] = []
        var sawKeybind = false

        for rawLine in text.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            guard let eqIdx = trimmed.firstIndex(of: "=") else { continue }

            let key = trimmed[..<eqIdx].trimmingCharacters(in: .whitespaces).lowercased()
            var value = String(trimmed[trimmed.index(after: eqIdx)...]).trimmingCharacters(in: .whitespaces)
            value = stripMatchingQuotes(value)

            switch key {
            case "theme":
                if !value.isEmpty { config.themeExpression = value }
            case "font-family":
                if !value.isEmpty { config.fontFamily = value }
            case "font-size":
                if let size = Double(value), size >= 8, size <= 48 {
                    config.fontSize = size
                }
            case "font-thicken":
                if let b = parseBool(value) { config.fontThicken = b }
            case "background-opacity":
                if let op = Double(value) {
                    config.backgroundOpacity = min(max(op, 0.35), 1.0)
                }
            case "background-blur-radius":
                if let r = Int(value) {
                    config.backgroundBlurRadius = min(max(r, 0), 60)
                }
            case "cursor-style":
                if let style = CursorStyleOption(rawValue: value.lowercased()) {
                    config.cursorStyle = style
                }
            case "cursor-style-blink":
                if let b = parseBool(value) { config.cursorStyleBlink = b }
            case "scrollback-limit":
                if let limit = Int(value), limit >= 500 {
                    config.scrollbackLimit = min(limit, 500_000)
                }
            case "working-directory":
                if !value.isEmpty { config.workingDirectory = value }
            case "window-padding-x":
                if let px = Int(value) { config.windowPaddingX = max(0, px) }
            case "window-padding-y":
                if let py = Int(value) { config.windowPaddingY = max(0, py) }
            case "keybind":
                if value.lowercased() == "clear" {
                    parsedKeybinds = []
                    sawKeybind = true
                } else if let rule = parseKeybindValue(value) {
                    if !sawKeybind {
                        parsedKeybinds = base.keybinds
                        sawKeybind = true
                    }
                    parsedKeybinds.removeAll { $0.trigger == rule.trigger }
                    parsedKeybinds.append(rule)
                }
            default:
                config.unknownDirectives.append("\(key) = \(value)")
            }
        }

        if sawKeybind {
            config.keybinds = parsedKeybinds
        }
        return config
    }

    public static func serialize(_ config: GhosttyConfig) -> String {
        var lines: [String] = [
            "# Squad terminal configuration (Ghostty-compatible syntax)",
            "# Reload in app with Cmd+Shift+,",
            "",
            "theme = \(config.themeExpression)",
            "font-family = \(quoteIfNeeded(config.fontFamily))",
            "font-size = \(formatDouble(config.fontSize))",
            "font-thicken = \(config.fontThicken ? "true" : "false")",
            "background-opacity = \(formatDouble(config.backgroundOpacity))",
            "background-blur-radius = \(config.backgroundBlurRadius)",
            "cursor-style = \(config.cursorStyle.rawValue)",
            "cursor-style-blink = \(config.cursorStyleBlink ? "true" : "false")",
            "scrollback-limit = \(config.scrollbackLimit)",
            "working-directory = \(quoteIfNeeded(config.workingDirectory))",
            "window-padding-x = \(config.windowPaddingX)",
            "window-padding-y = \(config.windowPaddingY)",
            "",
            "# Keybindings (trigger=action)",
            "keybind = clear"
        ]

        for rule in config.keybinds where rule.isEnabled {
            lines.append(rule.ghosttyLine)
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    public static func parseKeybindValue(_ value: String) -> KeybindingRule? {
        guard let eqIdx = value.firstIndex(of: "=") else { return nil }
        let triggerStr = String(value[..<eqIdx])
        let actionStr = String(value[value.index(after: eqIdx)...])
        guard let trigger = KeyTrigger.parse(triggerStr),
              let action = KeybindAction.parse(actionStr) else {
            return nil
        }
        return KeybindingRule(trigger: trigger, action: action)
    }

    private static func stripMatchingQuotes(_ value: String) -> String {
        guard value.count >= 2 else { return value }
        if (value.hasPrefix("\"") && value.hasSuffix("\"")) || (value.hasPrefix("'") && value.hasSuffix("'")) {
            return String(value.dropFirst().dropLast())
        }
        return value
    }

    private static func quoteIfNeeded(_ value: String) -> String {
        if value.contains(" ") {
            return "\"\(value)\""
        }
        return value
    }

    private static func parseBool(_ value: String) -> Bool? {
        switch value.lowercased() {
        case "true", "1", "yes", "on": return true
        case "false", "0", "no", "off": return false
        default: return nil
        }
    }

    private static func formatDouble(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(format: "%.2f", value)
    }
}
