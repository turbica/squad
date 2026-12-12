import Foundation

public struct AppTheme: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var isDark: Bool
    public var background: String
    public var foreground: String
    public var cursorColor: String
    public var cursorText: String
    public var selectionBackground: String
    public var selectionForeground: String
    public var palette: [String] // 16 ANSI hex colors
    public var sidebarBackground: String
    public var panelBackground: String
    public var accent: String
    public var border: String

    public init(
        id: String? = nil,
        name: String,
        isDark: Bool,
        background: String,
        foreground: String,
        cursorColor: String,
        cursorText: String,
        selectionBackground: String,
        selectionForeground: String,
        palette: [String],
        sidebarBackground: String,
        panelBackground: String,
        accent: String,
        border: String
    ) {
        self.id = id ?? name.lowercased().replacingOccurrences(of: " ", with: "-")
        self.name = name
        self.isDark = isDark
        self.background = background
        self.foreground = foreground
        self.cursorColor = cursorColor
        self.cursorText = cursorText
        self.selectionBackground = selectionBackground
        self.selectionForeground = selectionForeground
        self.palette = palette.count == 16 ? palette : Self.fallbackPalette(isDark: isDark)
        self.sidebarBackground = sidebarBackground
        self.panelBackground = panelBackground
        self.accent = accent
        self.border = border
    }

    public static func fallbackPalette(isDark: Bool) -> [String] {
        if isDark {
            return [
                "#45475A", "#F38BA8", "#A6E3A1", "#F9E2AF", "#89B4FA", "#F5C2E7", "#94E2D5", "#BAC2DE",
                "#585B70", "#F38BA8", "#A6E3A1", "#F9E2AF", "#89B4FA", "#F5C2E7", "#94E2D5", "#A6ADC8"
            ]
        }
        return [
            "#5C5F77", "#D20F39", "#40A02B", "#DF8E1D", "#1E66F5", "#EA76CB", "#179299", "#ACB0BE",
            "#6C6F85", "#D20F39", "#40A02B", "#DF8E1D", "#1E66F5", "#EA76CB", "#179299", "#BCC0CC"
        ]
    }
}

public enum ThemeAppearanceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto
    case dark
    case light
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "Auto (Follow macOS)"
        case .dark: return "Always Dark Theme"
        case .light: return "Always Light Theme"
        case .custom: return "Single Theme"
        }
    }
}

/// Registry of built-in Ghostty-inspired themes plus custom Ghostty theme files.
public enum ThemeRegistry {
    public static let builtInThemes: [AppTheme] = [
        AppTheme(
            name: "Catppuccin Mocha",
            isDark: true,
            background: "#1E1E2E",
            foreground: "#CDD6F4",
            cursorColor: "#F5E0DC",
            cursorText: "#1E1E2E",
            selectionBackground: "#45475A",
            selectionForeground: "#CDD6F4",
            palette: [
                "#45475A", "#F38BA8", "#A6E3A1", "#F9E2AF", "#89B4FA", "#F5C2E7", "#94E2D5", "#BAC2DE",
                "#585B70", "#F38BA8", "#A6E3A1", "#F9E2AF", "#89B4FA", "#F5C2E7", "#94E2D5", "#A6ADC8"
            ],
            sidebarBackground: "#181825",
            panelBackground: "#181825",
            accent: "#89B4FA",
            border: "#313244"
        ),
        AppTheme(
            name: "Catppuccin Latte",
            isDark: false,
            background: "#EFF1F5",
            foreground: "#4C4F69",
            cursorColor: "#DC8A78",
            cursorText: "#EFF1F5",
            selectionBackground: "#ACB0BE",
            selectionForeground: "#4C4F69",
            palette: [
                "#5C5F77", "#D20F39", "#40A02B", "#DF8E1D", "#1E66F5", "#EA76CB", "#179299", "#ACB0BE",
                "#6C6F85", "#D20F39", "#40A02B", "#DF8E1D", "#1E66F5", "#EA76CB", "#179299", "#BCC0CC"
            ],
            sidebarBackground: "#E6E9EF",
            panelBackground: "#E6E9EF",
            accent: "#1E66F5",
            border: "#CCD0DA"
        ),
        AppTheme(
            name: "Tokyo Night",
            isDark: true,
            background: "#1A1B26",
            foreground: "#C0CAF5",
            cursorColor: "#C0CAF5",
            cursorText: "#1A1B26",
            selectionBackground: "#33467C",
            selectionForeground: "#C0CAF5",
            palette: [
                "#15161E", "#F7768E", "#9ECE6A", "#E0AF68", "#7AA2F7", "#BB9AF7", "#7DCFFF", "#A9B1D6",
                "#414868", "#F7768E", "#9ECE6A", "#E0AF68", "#7AA2F7", "#BB9AF7", "#7DCFFF", "#C0CAF5"
            ],
            sidebarBackground: "#16161E",
            panelBackground: "#16161E",
            accent: "#7AA2F7",
            border: "#292E42"
        ),
        AppTheme(
            name: "Dracula",
            isDark: true,
            background: "#282A36",
            foreground: "#F8F8F2",
            cursorColor: "#F8F8F2",
            cursorText: "#282A36",
            selectionBackground: "#44475A",
            selectionForeground: "#F8F8F2",
            palette: [
                "#21222C", "#FF5555", "#50FA7B", "#F1FA8C", "#BD93F9", "#FF79C6", "#8BE9FD", "#F8F8F2",
                "#6272A4", "#FF6E6E", "#69FF94", "#FFFFA5", "#D6ACFF", "#FF92DF", "#A4FFFF", "#FFFFFF"
            ],
            sidebarBackground: "#21222C",
            panelBackground: "#21222C",
            accent: "#BD93F9",
            border: "#44475A"
        ),
        AppTheme(
            name: "Nord",
            isDark: true,
            background: "#2E3440",
            foreground: "#D8DEE9",
            cursorColor: "#D8DEE9",
            cursorText: "#2E3440",
            selectionBackground: "#434C5E",
            selectionForeground: "#ECEFF4",
            palette: [
                "#3B4252", "#BF616A", "#A3BE8C", "#EBCB8B", "#81A1C1", "#B48EAD", "#88C0D0", "#E5E9F0",
                "#4C566A", "#BF616A", "#A3BE8C", "#EBCB8B", "#81A1C1", "#B48EAD", "#8FBCBB", "#ECEFF4"
            ],
            sidebarBackground: "#272C36",
            panelBackground: "#272C36",
            accent: "#88C0D0",
            border: "#3B4252"
        ),
        AppTheme(
            name: "Gruvbox Dark",
            isDark: true,
            background: "#282828",
            foreground: "#EBDBB2",
            cursorColor: "#EBDBB2",
            cursorText: "#282828",
            selectionBackground: "#504945",
            selectionForeground: "#EBDBB2",
            palette: [
                "#282828", "#CC241D", "#98971A", "#D79921", "#458588", "#B16286", "#689D6A", "#A89984",
                "#928374", "#FB4934", "#B8BB26", "#FABD2F", "#83A598", "#D3869B", "#8EC07C", "#EBDBB2"
            ],
            sidebarBackground: "#1D2021",
            panelBackground: "#1D2021",
            accent: "#FABD2F",
            border: "#3C3836"
        ),
        AppTheme(
            name: "One Dark",
            isDark: true,
            background: "#282C34",
            foreground: "#ABB2BF",
            cursorColor: "#528BFF",
            cursorText: "#282C34",
            selectionBackground: "#3E4451",
            selectionForeground: "#ABB2BF",
            palette: [
                "#282C34", "#E06C75", "#98C379", "#E5C07B", "#61AFEF", "#C678DD", "#56B6C2", "#ABB2BF",
                "#5C6370", "#E06C75", "#98C379", "#E5C07B", "#61AFEF", "#C678DD", "#56B6C2", "#FFFFFF"
            ],
            sidebarBackground: "#21252B",
            panelBackground: "#21252B",
            accent: "#61AFEF",
            border: "#383E4A"
        ),
        AppTheme(
            name: "Rose Pine",
            isDark: true,
            background: "#191724",
            foreground: "#E0DEF4",
            cursorColor: "#524F67",
            cursorText: "#E0DEF4",
            selectionBackground: "#2A283E",
            selectionForeground: "#E0DEF4",
            palette: [
                "#26233A", "#EB6F92", "#31748F", "#F6C177", "#9CCFD8", "#C4A7E7", "#EBBCBA", "#E0DEF4",
                "#6E6A86", "#EB6F92", "#31748F", "#F6C177", "#9CCFD8", "#C4A7E7", "#EBBCBA", "#E0DEF4"
            ],
            sidebarBackground: "#14121D",
            panelBackground: "#14121D",
            accent: "#C4A7E7",
            border: "#26233A"
        ),
        AppTheme(
            name: "Solarized Dark",
            isDark: true,
            background: "#002B36",
            foreground: "#839496",
            cursorColor: "#93A1A1",
            cursorText: "#002B36",
            selectionBackground: "#073642",
            selectionForeground: "#93A1A1",
            palette: [
                "#073642", "#DC322F", "#859900", "#B58900", "#268BD2", "#D33682", "#2AA198", "#EEE8D5",
                "#002B36", "#CB4B16", "#586E75", "#657B83", "#839496", "#6C71C4", "#93A1A1", "#FDF6E3"
            ],
            sidebarBackground: "#00212B",
            panelBackground: "#00212B",
            accent: "#268BD2",
            border: "#073642"
        ),
        AppTheme(
            name: "Solarized Light",
            isDark: false,
            background: "#FDF6E3",
            foreground: "#657B83",
            cursorColor: "#586E75",
            cursorText: "#FDF6E3",
            selectionBackground: "#EEE8D5",
            selectionForeground: "#586E75",
            palette: [
                "#073642", "#DC322F", "#859900", "#B58900", "#268BD2", "#D33682", "#2AA198", "#EEE8D5",
                "#002B36", "#CB4B16", "#586E75", "#657B83", "#839496", "#6C71C4", "#93A1A1", "#FDF6E3"
            ],
            sidebarBackground: "#F5EEDB",
            panelBackground: "#F5EEDB",
            accent: "#268BD2",
            border: "#E4DEC8"
        ),
        AppTheme(
            name: "Ghostty Default Dark",
            isDark: true,
            background: "#1C1F26",
            foreground: "#EAECEF",
            cursorColor: "#EAECEF",
            cursorText: "#1C1F26",
            selectionBackground: "#333946",
            selectionForeground: "#EAECEF",
            palette: [
                "#232730", "#F07178", "#C3E88D", "#FFCB6B", "#82AAFF", "#C792EA", "#89DDFF", "#D0D5DF",
                "#545C6E", "#FF869A", "#D4F2A7", "#FFD98E", "#9CC0FF", "#D7AEF2", "#A3E6FF", "#FFFFFF"
            ],
            sidebarBackground: "#161920",
            panelBackground: "#161920",
            accent: "#82AAFF",
            border: "#2A2F3A"
        )
    ]

    public static func allThemes(customThemeDirectories: [URL]? = nil) -> [AppTheme] {
        var result = builtInThemes
        let home = FileManager.default.homeDirectoryForCurrentUser
        let dirs = customThemeDirectories ?? [
            home.appendingPathComponent(".config/squad/themes"),
            home.appendingPathComponent(".config/ghostty/themes")
        ]
        for dir in dirs {
            guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
                continue
            }
            for file in files where !file.hasDirectoryPath {
                if let content = try? String(contentsOf: file, encoding: .utf8),
                   let parsed = parseGhosttyThemeFile(name: file.lastPathComponent, content: content) {
                    if let idx = result.firstIndex(where: { $0.name.caseInsensitiveCompare(parsed.name) == .orderedSame }) {
                        result[idx] = parsed
                    } else {
                        result.append(parsed)
                    }
                }
            }
        }
        return result
    }

    public static func resolveTheme(
        name: String,
        appearanceMode: ThemeAppearanceMode,
        darkThemeName: String,
        lightThemeName: String,
        systemIsDark: Bool,
        themes: [AppTheme]? = nil
    ) -> AppTheme {
        let pool = themes ?? allThemes()
        let chosenName: String
        switch appearanceMode {
        case .auto:
            chosenName = systemIsDark ? darkThemeName : lightThemeName
        case .dark:
            chosenName = darkThemeName
        case .light:
            chosenName = lightThemeName
        case .custom:
            chosenName = name
        }
        if let exact = pool.first(where: { $0.name.caseInsensitiveCompare(chosenName) == .orderedSame }) {
            return exact
        }
        if let byID = pool.first(where: { $0.id.caseInsensitiveCompare(chosenName) == .orderedSame }) {
            return byID
        }
        return pool.first(where: { $0.name == "Catppuccin Mocha" }) ?? builtInThemes[0]
    }

    /// Parses Ghostty-style theme files (`palette = 0=#...`, `background = ...`, `foreground = ...`).
    public static func parseGhosttyThemeFile(name: String, content: String) -> AppTheme? {
        var bg = "#1E1E2E"
        var fg = "#CDD6F4"
        var cursor = "#F5E0DC"
        var cursorText = "#1E1E2E"
        var selBg = "#45475A"
        var selFg = "#CDD6F4"
        var palette = AppTheme.fallbackPalette(isDark: true)
        var foundAny = false

        for rawLine in content.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eqIndex = line.firstIndex(of: "=") else { continue }
            let key = line[..<eqIndex].trimmingCharacters(in: .whitespaces)
            let val = line[line.index(after: eqIndex)...].trimmingCharacters(in: .whitespaces)
            switch key {
            case "background":
                bg = normalizeHex(val) ?? bg
                foundAny = true
            case "foreground":
                fg = normalizeHex(val) ?? fg
                foundAny = true
            case "cursor-color":
                cursor = normalizeHex(val) ?? cursor
            case "cursor-text":
                cursorText = normalizeHex(val) ?? cursorText
            case "selection-background":
                selBg = normalizeHex(val) ?? selBg
            case "selection-foreground":
                selFg = normalizeHex(val) ?? selFg
            case "palette":
                if let pEq = val.firstIndex(of: "="),
                   let idx = Int(val[..<pEq].trimmingCharacters(in: .whitespaces)),
                   (0..<16).contains(idx),
                   let hex = normalizeHex(String(val[val.index(after: pEq)...])) {
                    palette[idx] = hex
                    foundAny = true
                }
            default:
                break
            }
        }

        guard foundAny else { return nil }
        let isDark = isHexColorDark(bg)
        return AppTheme(
            name: name,
            isDark: isDark,
            background: bg,
            foreground: fg,
            cursorColor: cursor,
            cursorText: cursorText,
            selectionBackground: selBg,
            selectionForeground: selFg,
            palette: palette,
            sidebarBackground: adjustHex(bg, delta: isDark ? -0.04 : -0.04),
            panelBackground: adjustHex(bg, delta: isDark ? -0.04 : -0.04),
            accent: palette[4],
            border: adjustHex(bg, delta: isDark ? 0.12 : -0.14)
        )
    }

    public static func normalizeHex(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        guard stripped.count == 6, UInt32(stripped, radix: 16) != nil else { return nil }
        return "#" + stripped.uppercased()
    }

    public static func hexComponents(_ hex: String) -> (r: Double, g: Double, b: Double)? {
        guard let normalized = normalizeHex(hex) else { return nil }
        let clean = String(normalized.dropFirst())
        guard let value = UInt32(clean, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return (r, g, b)
    }

    public static func isHexColorDark(_ hex: String) -> Bool {
        guard let (r, g, b) = hexComponents(hex) else { return true }
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return luminance < 0.5
    }

    private static func adjustHex(_ hex: String, delta: Double) -> String {
        guard let (r, g, b) = hexComponents(hex) else { return hex }
        let clamp: (Double) -> Int = { Int((min(max($0, 0), 1) * 255.0).rounded()) }
        return String(format: "#%02X%02X%02X", clamp(r + delta), clamp(g + delta), clamp(b + delta))
    }
}
