import Foundation

public enum SettingsSection: String, CaseIterable, Identifiable, Sendable {
    case general
    case terminal
    case appearance
    case sidebarAndAgents
    case subscriptionsAndMetrics
    case fileExplorer
    case keybindings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .general: return "General"
        case .terminal: return "Terminal"
        case .appearance: return "Appearance & Themes"
        case .sidebarAndAgents: return "Sidebar & Agents"
        case .subscriptionsAndMetrics: return "Subscriptions & Metrics"
        case .fileExplorer: return "File Explorer"
        case .keybindings: return "Keybindings"
        }
    }

    public var symbolName: String {
        switch self {
        case .general: return "gearshape"
        case .terminal: return "terminal"
        case .appearance: return "paintpalette"
        case .sidebarAndAgents: return "sidebar.left"
        case .subscriptionsAndMetrics: return "chart.bar.xaxis"
        case .fileExplorer: return "folder"
        case .keybindings: return "keyboard"
        }
    }
}

public enum FileClickAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case previewInPanel
    case openInExternalEditor
    case insertPathInTerminal
    case revealInFinder

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .previewInPanel: return "Preview in Right Panel"
        case .openInExternalEditor: return "Open in External Editor"
        case .insertPathInTerminal: return "Insert Path in Terminal"
        case .revealInFinder: return "Reveal in Finder"
        }
    }
}

public enum ExternalEditorOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case systemDefault = "System Default"
    case cursor = "Cursor"
    case vscode = "Visual Studio Code"
    case zed = "Zed"
    case xcode = "Xcode"

    public var id: String { rawValue }

    public var appName: String? {
        switch self {
        case .systemDefault: return nil
        case .cursor: return "Cursor"
        case .vscode: return "Visual Studio Code"
        case .zed: return "Zed"
        case .xcode: return "Xcode"
        }
    }
}

public enum MetricsTimeRange: String, Codable, CaseIterable, Identifiable, Sendable {
    case last5Hours
    case today
    case last7Days
    case last30Days

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .last5Hours: return "5h Window"
        case .today: return "Today"
        case .last7Days: return "7 Days"
        case .last30Days: return "30 Days"
        }
    }

    public var daysCount: Int {
        switch self {
        case .last5Hours, .today: return 1
        case .last7Days: return 7
        case .last30Days: return 30
        }
    }
}

public enum MetricsDisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case tokens
    case estimatedCostUSD
    case sessions

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .tokens: return "Tokens"
        case .estimatedCostUSD: return "Est. Cost ($)"
        case .sessions: return "Sessions"
        }
    }
}

/// Complete, strongly-typed application settings persisted as JSON and synced with Ghostty config.
public struct SquadSettings: Codable, Equatable, Sendable {
    // 1. General
    public var defaultWorkingDirectory: String
    public var defaultShell: String
    public var restoreSessionOnLaunch: Bool
    public var confirmBeforeClosingRunningTab: Bool
    public var showWelcomeTips: Bool

    // 2. Terminal
    public var fontFamily: String
    public var fontSize: Double
    public var fontThicken: Bool
    public var cursorStyle: CursorStyleOption
    public var cursorBlink: Bool
    public var scrollbackLimit: Int
    public var optionAsMetaKey: Bool
    public var copyOnSelect: Bool
    public var audibleBell: Bool
    public var windowPaddingX: Int
    public var windowPaddingY: Int
    public var claudeCodeFullscreenMode: Bool?

    public var isClaudeCodeFullscreenEnabled: Bool {
        get { claudeCodeFullscreenMode ?? true }
        set { claudeCodeFullscreenMode = newValue }
    }

    // 3. Appearance & Themes
    public var appearanceMode: ThemeAppearanceMode
    public var selectedThemeName: String
    public var darkThemeName: String
    public var lightThemeName: String
    public var backgroundOpacity: Double
    public var backgroundBlurRadius: Int
    public var useWindowVibrancy: Bool

    // 4. Sidebar & Agents
    public var showLeftSidebar: Bool
    public var sidebarWidth: Double
    public var groupingConfig: SidebarGroupingConfig
    public var enableHeuristicAgentDetection: Bool
    public var enableClaudeHooks: Bool
    public var enableGeminiHooks: Bool
    public var notifyOnWaitingForInput: Bool
    public var playSoundOnWaitingForInput: Bool
    public var showDockBadgeCount: Bool
    public var idleTimeoutSeconds: Int

    // 5. Subscriptions & Metrics
    public var subscriptionProfiles: [SubscriptionProfile]
    public var showMetricsPanel: Bool
    public var metricsTimeRange: MetricsTimeRange
    public var metricsDisplayMode: MetricsDisplayMode
    public var metricsRefreshIntervalSeconds: Int
    public var showCostEstimates: Bool

    // 6. File Explorer
    public var showRightInspector: Bool
    public var inspectorWidth: Double
    public var showHiddenFiles: Bool
    public var showGitBadgesInExplorer: Bool
    public var autoRefreshFileExplorer: Bool
    public var enableQuickFilePreview: Bool
    public var fileClickAction: FileClickAction
    public var externalEditor: ExternalEditorOption
    public var ignoredExplorerPatterns: [String]

    // 7. Keybindings (Ghostty compatible)
    public var keybindings: [KeybindingRule]

    public init(
        defaultWorkingDirectory: String = "~/Develop",
        defaultShell: String = "/bin/zsh",
        restoreSessionOnLaunch: Bool = true,
        confirmBeforeClosingRunningTab: Bool = true,
        showWelcomeTips: Bool = true,
        fontFamily: String = "SF Mono",
        fontSize: Double = 13,
        fontThicken: Bool = false,
        cursorStyle: CursorStyleOption = .block,
        cursorBlink: Bool = true,
        scrollbackLimit: Int = 10_000,
        optionAsMetaKey: Bool = true,
        copyOnSelect: Bool = false,
        audibleBell: Bool = false,
        windowPaddingX: Int = 8,
        windowPaddingY: Int = 6,
        appearanceMode: ThemeAppearanceMode = .auto,
        selectedThemeName: String = "Catppuccin Mocha",
        darkThemeName: String = "Catppuccin Mocha",
        lightThemeName: String = "Catppuccin Latte",
        backgroundOpacity: Double = 1.0,
        backgroundBlurRadius: Int = 20,
        useWindowVibrancy: Bool = false,
        showLeftSidebar: Bool = true,
        sidebarWidth: Double = 270,
        groupingConfig: SidebarGroupingConfig = SidebarGroupingConfig(),
        enableHeuristicAgentDetection: Bool = true,
        enableClaudeHooks: Bool = false,
        enableGeminiHooks: Bool = false,
        notifyOnWaitingForInput: Bool = true,
        playSoundOnWaitingForInput: Bool = false,
        showDockBadgeCount: Bool = true,
        idleTimeoutSeconds: Int = 20,
        subscriptionProfiles: [SubscriptionProfile] = SubscriptionProfile.defaults,
        showMetricsPanel: Bool = true,
        metricsTimeRange: MetricsTimeRange = .last7Days,
        metricsDisplayMode: MetricsDisplayMode = .tokens,
        metricsRefreshIntervalSeconds: Int = 60,
        showCostEstimates: Bool = true,
        showRightInspector: Bool = true,
        inspectorWidth: Double = 330,
        showHiddenFiles: Bool = false,
        showGitBadgesInExplorer: Bool = true,
        autoRefreshFileExplorer: Bool = true,
        enableQuickFilePreview: Bool = true,
        fileClickAction: FileClickAction = .previewInPanel,
        externalEditor: ExternalEditorOption = .systemDefault,
        ignoredExplorerPatterns: [String] = [".git", ".build", "node_modules", ".DS_Store", "target"],
        keybindings: [KeybindingRule] = KeybindEngine.defaultRules,
        claudeCodeFullscreenMode: Bool? = true
    ) {
        self.defaultWorkingDirectory = defaultWorkingDirectory
        self.defaultShell = defaultShell
        self.restoreSessionOnLaunch = restoreSessionOnLaunch
        self.confirmBeforeClosingRunningTab = confirmBeforeClosingRunningTab
        self.showWelcomeTips = showWelcomeTips
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.fontThicken = fontThicken
        self.cursorStyle = cursorStyle
        self.cursorBlink = cursorBlink
        self.scrollbackLimit = scrollbackLimit
        self.optionAsMetaKey = optionAsMetaKey
        self.copyOnSelect = copyOnSelect
        self.audibleBell = audibleBell
        self.windowPaddingX = windowPaddingX
        self.windowPaddingY = windowPaddingY
        self.appearanceMode = appearanceMode
        self.selectedThemeName = selectedThemeName
        self.darkThemeName = darkThemeName
        self.lightThemeName = lightThemeName
        self.backgroundOpacity = backgroundOpacity
        self.backgroundBlurRadius = backgroundBlurRadius
        self.useWindowVibrancy = useWindowVibrancy
        self.showLeftSidebar = showLeftSidebar
        self.sidebarWidth = sidebarWidth
        self.groupingConfig = groupingConfig
        self.enableHeuristicAgentDetection = enableHeuristicAgentDetection
        self.enableClaudeHooks = enableClaudeHooks
        self.enableGeminiHooks = enableGeminiHooks
        self.notifyOnWaitingForInput = notifyOnWaitingForInput
        self.playSoundOnWaitingForInput = playSoundOnWaitingForInput
        self.showDockBadgeCount = showDockBadgeCount
        self.idleTimeoutSeconds = idleTimeoutSeconds
        self.subscriptionProfiles = subscriptionProfiles
        self.showMetricsPanel = showMetricsPanel
        self.metricsTimeRange = metricsTimeRange
        self.metricsDisplayMode = metricsDisplayMode
        self.metricsRefreshIntervalSeconds = metricsRefreshIntervalSeconds
        self.showCostEstimates = showCostEstimates
        self.showRightInspector = showRightInspector
        self.inspectorWidth = inspectorWidth
        self.showHiddenFiles = showHiddenFiles
        self.showGitBadgesInExplorer = showGitBadgesInExplorer
        self.autoRefreshFileExplorer = autoRefreshFileExplorer
        self.enableQuickFilePreview = enableQuickFilePreview
        self.fileClickAction = fileClickAction
        self.externalEditor = externalEditor
        self.ignoredExplorerPatterns = ignoredExplorerPatterns
        self.keybindings = keybindings
        self.claudeCodeFullscreenMode = claudeCodeFullscreenMode
    }

    public func toGhosttyConfig() -> GhosttyConfig {
        let themeExpr: String
        switch appearanceMode {
        case .auto:
            themeExpr = "dark:\(darkThemeName),light:\(lightThemeName)"
        case .dark:
            themeExpr = darkThemeName
        case .light:
            themeExpr = lightThemeName
        case .custom:
            themeExpr = selectedThemeName
        }

        return GhosttyConfig(
            themeExpression: themeExpr,
            fontFamily: fontFamily,
            fontSize: fontSize,
            fontThicken: fontThicken,
            backgroundOpacity: backgroundOpacity,
            backgroundBlurRadius: backgroundBlurRadius,
            cursorStyle: cursorStyle,
            cursorStyleBlink: cursorBlink,
            scrollbackLimit: scrollbackLimit,
            workingDirectory: defaultWorkingDirectory,
            windowPaddingX: windowPaddingX,
            windowPaddingY: windowPaddingY,
            keybinds: keybindings
        )
    }

    public mutating func apply(ghosttyConfig: GhosttyConfig) {
        let parsedThemes = ghosttyConfig.parsedDarkAndLightThemes()
        if let dark = parsedThemes.dark, let light = parsedThemes.light {
            appearanceMode = .auto
            darkThemeName = dark
            lightThemeName = light
        } else if let single = parsedThemes.single {
            appearanceMode = .custom
            selectedThemeName = single
        }
        fontFamily = ghosttyConfig.fontFamily
        fontSize = ghosttyConfig.fontSize
        fontThicken = ghosttyConfig.fontThicken
        backgroundOpacity = ghosttyConfig.backgroundOpacity
        backgroundBlurRadius = ghosttyConfig.backgroundBlurRadius
        cursorStyle = ghosttyConfig.cursorStyle
        cursorBlink = ghosttyConfig.cursorStyleBlink
        scrollbackLimit = ghosttyConfig.scrollbackLimit
        defaultWorkingDirectory = ghosttyConfig.workingDirectory
        windowPaddingX = ghosttyConfig.windowPaddingX
        windowPaddingY = ghosttyConfig.windowPaddingY
        keybindings = ghosttyConfig.keybinds
    }
}
