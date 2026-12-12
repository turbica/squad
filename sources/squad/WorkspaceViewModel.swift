import Foundation
import SwiftUI
import AppKit
import Combine
import UserNotifications
import SquadCore

@MainActor
final class WorkspaceViewModel: ObservableObject {
    @Published var tabs: [TerminalTab] = []
    @Published var selectedTabID: UUID?
    @Published var settings: SquadSettings
    @Published var availableThemes: [AppTheme]
    @Published var systemIsDark: Bool

    @Published var sidebarFilter: SidebarFilterMode = .all
    @Published var sidebarSearchQuery: String = ""

    @Published var fileTreeNodes: [FileTreeNode] = []
    @Published var selectedPreviewURL: URL?
    @Published var previewContent: FilePreviewContent?
    @Published var activeGitStatus: GitRepositoryStatus = GitRepositoryStatus()
    @Published var usageSnapshot: UsageMetricsSnapshot = .empty

    @Published var isCommandPaletteOpen: Bool = false
    @Published var isTerminalFocusMode: Bool = false
    @Published var zoomedPaneID: UUID? = nil
    @Published var isTerminalSearchOpen: Bool = false
    @Published var terminalSearchQuery: String = ""
    @Published var terminalSearchCaseSensitive: Bool = false
    @Published var searchMatches: [TerminalSearchMatch] = []
    @Published var currentSearchMatchIndex: Int = 0

    @Published var statusMessage: String?
    @Published var claudeHooksInstalled: Bool = false
    @Published var geminiHooksInstalled: Bool = false

    @Published var customRunCommands: [ProjectRunCommand] = []
    @Published var detectedRunCommandsByProject: [String: [ProjectRunCommand]] = [:]
    @Published var runnerStates: [UUID: RunnerRuntimeState] = [:]
    @Published var isRunnerDrawerOpen: Bool = false
    @Published var isServicesViewOpen: Bool = false
    @Published var runnerDrawerHeight: CGFloat = 240
    @Published var selectedRunnerID: UUID? = nil

    let registry = TerminalSessionRegistry()
    private let runnerManager = ProjectRunnerManager()
    private let processInspector = ProcessInspector()
    private let gitService = GitStatusService()
    private let usageService = UsageMetricsService()
    private var hookEventManager: HookEventManager?
    private var directoryWatcher: DirectoryWatcher?

    private var agentPollTimer: Timer?
    private var metricsPollTimer: Timer?
    private var gitPollTimer: Timer?
    private var appearanceObserver: NSObjectProtocol?
    private var saveSessionWork: DispatchWorkItem?
    private var paneBellTimestamps: [UUID: Date] = [:]
    private var hookLastEventAt: [UUID: Date] = [:]
    private var preFocusShowSidebar: Bool = true
    private var preFocusShowInspector: Bool = true
    private var lastLoadedExplorerDirectory: String?
    private var lastDockBadgeCount: Int = -1
    private let isHeadlessMode: Bool

    init(headlessSelfTest: Bool = false) {
        self.isHeadlessMode = headlessSelfTest
        let loadedSettings = SettingsStore.load()
        self.settings = loadedSettings
        self.availableThemes = ThemeRegistry.allThemes()
        self.systemIsDark = Self.detectSystemDarkMode()
        self.claudeHooksInstalled = HookInstaller.isClaudeHookInstalled()
        self.geminiHooksInstalled = HookInstaller.isGeminiHookInstalled()
        self.customRunCommands = RunnerStore.load()

        runnerManager.onStatesChanged = { [weak self] updatedStates in
            self?.runnerStates = updatedStates
        }
        wireTerminalRegistryCallbacks()
        loadInitialSession()

        if !headlessSelfTest {
            startBackgroundMonitors()
            refreshAllData()
        }
    }

    deinit {
        agentPollTimer?.invalidate()
        metricsPollTimer?.invalidate()
        gitPollTimer?.invalidate()
        if let appearanceObserver {
            DistributedNotificationCenter.default().removeObserver(appearanceObserver)
        }
    }

    var activeTheme: AppTheme {
        ThemeRegistry.resolveTheme(
            name: settings.selectedThemeName,
            appearanceMode: settings.appearanceMode,
            darkThemeName: settings.darkThemeName,
            lightThemeName: settings.lightThemeName,
            systemIsDark: systemIsDark,
            themes: availableThemes
        )
    }

    var selectedTab: TerminalTab? {
        guard let selectedTabID else { return tabs.first }
        return tabs.first(where: { $0.id == selectedTabID }) ?? tabs.first
    }

    var sidebarTree: SidebarTreeResult {
        SidebarGrouper.buildTree(
            tabs: tabs,
            config: settings.groupingConfig,
            filterMode: sidebarFilter,
            searchQuery: sidebarSearchQuery
        )
    }

    var totalWaitingAgents: Int {
        tabs.filter { $0.effectiveAgentState == .waitingForInput }.count
    }

    var totalRunningAgents: Int {
        tabs.filter { $0.effectiveAgentState == .running }.count
    }

    // MARK: - Tab & Split Management

    @discardableResult
    func createTab(
        directory: String? = nil,
        title: String? = nil,
        initialCommand: String? = nil,
        environment: [String: String] = [:],
        profile: SubscriptionProfile? = nil
    ) -> TerminalTab {
        let rawDir = directory ?? profile?.defaultDirectory ?? settings.defaultWorkingDirectory
        let expanded = Self.resolveValidDirectory(rawDir)
        let tab = TerminalTab(
            title: title ?? profile?.name,
            rootDirectory: expanded,
            initialCommand: initialCommand ?? profile?.fullCommandLine,
            environment: profile != nil ? profile!.resolvedEnvironment().merging(environment) { _, b in b } : environment,
            subscriptionProfileID: profile?.id,
            agentKind: profile?.provider.agentKind ?? .none,
            agentState: profile != nil ? .running : .none
        )
        tabs.append(tab)
        selectTab(tab.id)
        scheduleSessionSave()
        refreshGitStatus(for: expanded)
        reloadFileExplorer()

        if let profile {
            usageService.recordSessionLaunch(
                provider: profile.provider,
                profileName: profile.name,
                sessionID: tab.focusedPaneID.uuidString
            )
            refreshUsageMetrics()
        }
        return tab
    }

    func launchSubscriptionProfile(_ profile: SubscriptionProfile, inDirectory directory: String? = nil) {
        let dir = directory ?? selectedTab?.rootDirectory ?? profile.defaultDirectory ?? settings.defaultWorkingDirectory
        let cmd = profile.fullCommandLine
        createTab(
            directory: dir,
            title: "\(profile.name) — \(TerminalTab.deriveProjectName(from: dir))",
            initialCommand: cmd.isEmpty ? nil : cmd,
            profile: profile
        )
        showBanner("Started \(profile.name)")
    }

    func launchSubscriptionByIndex(_ oneBasedIndex: Int) {
        let enabled = settings.subscriptionProfiles.filter(\.isEnabled)
        let idx = oneBasedIndex - 1
        guard idx >= 0, idx < enabled.count else { return }
        launchSubscriptionProfile(enabled[idx])
    }

    func selectTab(_ tabID: UUID) {
        let prevRoot = selectedTab?.rootDirectory
        selectedTabID = tabID
        zoomedPaneID = nil
        isServicesViewOpen = false
        if let idx = tabs.firstIndex(where: { $0.id == tabID }) {
            if tabs[idx].unreadAttention {
                tabs[idx].unreadAttention = false
            }
            let paneID = tabs[idx].focusedPaneID
            registry.focusPane(paneID)
            DispatchQueue.main.async { [weak self] in
                self?.registry.focusPane(paneID)
            }
        }
        updateDockBadge()
        if settings.showRightInspector, let newRoot = selectedTab?.rootDirectory, newRoot != prevRoot || fileTreeNodes.isEmpty {
            reloadFileExplorer()
            refreshGitStatus(for: newRoot)
        }
        if let activeDir = selectedTab?.rootDirectory, detectedRunCommandsByProject[activeDir] == nil {
            refreshDetectedRunners(for: activeDir)
        }
        scheduleSessionSave()
    }

    func selectNextTab(delta: Int) {
        guard tabs.count > 1, let current = selectedTab, let idx = tabs.firstIndex(where: { $0.id == current.id }) else {
            return
        }
        let next = (idx + delta % tabs.count + tabs.count) % tabs.count
        selectTab(tabs[next].id)
    }

    func selectTabByNumber(_ oneBasedIndex: Int) {
        let idx = oneBasedIndex - 1
        guard idx >= 0, idx < tabs.count else { return }
        selectTab(tabs[idx].id)
    }

    func closeTab(_ tabID: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        let removed = tabs.remove(at: idx)
        for paneID in removed.panes.keys {
            if zoomedPaneID == paneID { zoomedPaneID = nil }
            registry.removePane(paneID)
        }
        if tabs.isEmpty {
            createTab()
        } else if selectedTabID == tabID {
            let nextIdx = min(idx, tabs.count - 1)
            selectTab(tabs[nextIdx].id)
        }
        updateDockBadge()
        scheduleSessionSave()
    }

    func closeFocusedPaneOrTab() {
        guard let tab = selectedTab else { return }
        closePane(tab.focusedPaneID, in: tab.id)
    }

    func closePane(_ paneID: UUID, in tabID: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        let tab = tabs[idx]
        if tab.panes.count <= 1 {
            closeTab(tab.id)
            return
        }
        guard let nextTree = tab.rootSplit.removing(paneID: paneID) else {
            closeTab(tab.id)
            return
        }
        if zoomedPaneID == paneID {
            zoomedPaneID = nil
        }
        tabs[idx].rootSplit = nextTree
        tabs[idx].panes.removeValue(forKey: paneID)
        if tabs[idx].focusedPaneID == paneID, let firstRemaining = nextTree.allPaneIDs().first {
            tabs[idx].focusedPaneID = firstRemaining
            registry.focusPane(firstRemaining)
        }
        registry.removePane(paneID)
        updateDockBadge()
        scheduleSessionSave()
    }

    func restartPane(_ paneID: UUID, in tabID: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }),
              var pane = tabs[idx].panes[paneID] else { return }
        pane.isRunning = true
        pane.exitCode = nil
        pane.agentState = .none
        pane.agentStatusDetail = nil
        tabs[idx].panes[paneID] = pane
        registry.restartPane(pane, tabID: tabID, settings: settings)
    }

    func toggleSidebar() {
        if isTerminalFocusMode {
            isTerminalFocusMode = false
        }
        settings.showLeftSidebar.toggle()
        saveSettings()
    }

    func toggleInspector() {
        if isTerminalFocusMode {
            isTerminalFocusMode = false
        }
        settings.showRightInspector.toggle()
        saveSettings()
        if settings.showRightInspector {
            if let dir = selectedTab?.rootDirectory, dir != lastLoadedExplorerDirectory || fileTreeNodes.isEmpty {
                reloadFileExplorer()
                refreshGitStatus(for: dir)
            }
        }
    }

    func toggleTerminalFocusMode() {
        if isTerminalFocusMode {
            isTerminalFocusMode = false
            settings.showLeftSidebar = preFocusShowSidebar
            settings.showRightInspector = preFocusShowInspector
            if settings.showRightInspector,
               let dir = selectedTab?.rootDirectory,
               dir != lastLoadedExplorerDirectory || fileTreeNodes.isEmpty {
                reloadFileExplorer()
            }
        } else {
            preFocusShowSidebar = settings.showLeftSidebar
            preFocusShowInspector = settings.showRightInspector
            isTerminalFocusMode = true
            settings.showLeftSidebar = false
            settings.showRightInspector = false
        }
        saveSettings()
        if let paneID = selectedTab?.focusedPaneID {
            DispatchQueue.main.async { [weak self] in
                self?.registry.existingView(for: paneID)?.syncGridToCurrentBounds()
                self?.registry.focusPane(paneID)
            }
        }
    }

    func togglePaneZoom(_ paneID: UUID? = nil) {
        guard let tab = selectedTab else { return }
        let target = paneID ?? tab.focusedPaneID
        guard tab.paneCount > 1 else {
            zoomedPaneID = nil
            return
        }
        if zoomedPaneID == target {
            zoomedPaneID = nil
        } else {
            zoomedPaneID = target
        }
        DispatchQueue.main.async { [weak self] in
            self?.registry.existingView(for: target)?.syncGridToCurrentBounds()
            self?.registry.focusPane(target)
        }
    }

    func splitFocusedPane(orientation: SplitOrientation) {
        guard let tab = selectedTab, let idx = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        let targetPaneID = tab.focusedPaneID
        let workingDir = tab.panes[targetPaneID]?.liveDirectory ?? tab.rootDirectory
        let newPane = TerminalPane(workingDirectory: workingDir)
        tabs[idx].panes[newPane.id] = newPane
        tabs[idx].rootSplit = tab.rootSplit.splitting(
            paneID: targetPaneID,
            orientation: orientation,
            newPaneID: newPane.id
        )
        tabs[idx].focusedPaneID = newPane.id
        registry.focusPane(newPane.id)
        scheduleSessionSave()
    }

    func focusAdjacentSplit(delta: Int) {
        guard let tab = selectedTab, let idx = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        if let nextPaneID = tab.rootSplit.adjacentPane(from: tab.focusedPaneID, delta: delta) {
            tabs[idx].focusedPaneID = nextPaneID
            registry.focusPane(nextPaneID)
        }
    }

    func focusPane(_ paneID: UUID, in tabID: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        if selectedTabID != tabID {
            selectedTabID = tabID
        }
        tabs[idx].focusedPaneID = paneID
        tabs[idx].unreadAttention = false
        registry.focusPane(paneID)
        updateDockBadge()
    }

    func updateSplitRatio(tabID: UUID, splitID: UUID, ratio: Double) {
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        tabs[idx].rootSplit = tabs[idx].rootSplit.updatingRatio(splitID: splitID, ratio: ratio)
        scheduleSessionSave()
    }

    func equalizeSplits() {
        guard let tab = selectedTab, let idx = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        tabs[idx].rootSplit = tabs[idx].rootSplit.equalized()
        scheduleSessionSave()
    }

    func renameTab(_ tabID: UUID, customTitle: String) {
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        let trimmed = customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        tabs[idx].customTitle = trimmed.isEmpty ? nil : trimmed
        scheduleSessionSave()
    }

    func duplicateTab(_ tabID: UUID) {
        guard let source = tabs.first(where: { $0.id == tabID }) else { return }
        createTab(directory: source.rootDirectory, title: source.customTitle)
    }

    func jumpToNextWaitingAgent() {
        guard let waitingTab = tabs.first(where: { $0.effectiveAgentState == .waitingForInput && $0.id != selectedTabID })
            ?? tabs.first(where: { $0.effectiveAgentState == .waitingForInput }) else {
            showBanner("No agents currently waiting for input")
            return
        }
        selectTab(waitingTab.id)
    }

    func openNewTabWithFolderPicker() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Open Terminal Here"
        panel.directoryURL = URL(fileURLWithPath: Self.resolveValidDirectory(settings.defaultWorkingDirectory))
        if panel.runModal() == .OK, let url = panel.url {
            createTab(directory: url.path)
        }
    }

    // MARK: - Keybindings & Commands

    @discardableResult
    func perform(action: KeybindAction) -> Bool {
        switch action {
        case .newTab:
            createTab()
        case .closeSurface:
            closeFocusedPaneOrTab()
        case .closeTab:
            if let id = selectedTab?.id { closeTab(id) }
        case .nextTab:
            selectNextTab(delta: 1)
        case .previousTab:
            selectNextTab(delta: -1)
        case .gotoTab(let num):
            selectTabByNumber(num)
        case .newSplitRight:
            splitFocusedPane(orientation: .horizontal)
        case .newSplitDown:
            splitFocusedPane(orientation: .vertical)
        case .gotoSplitNext:
            focusAdjacentSplit(delta: 1)
        case .gotoSplitPrevious:
            focusAdjacentSplit(delta: -1)
        case .equalizeSplits:
            equalizeSplits()
        case .toggleSidebar:
            toggleSidebar()
        case .toggleInspector:
            toggleInspector()
        case .toggleFullscreenTerminal:
            toggleTerminalFocusMode()
        case .togglePaneZoom:
            togglePaneZoom()
        case .toggleCommandPalette:
            isCommandPaletteOpen.toggle()
        case .openSettings:
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        case .reloadConfig:
            reloadGhosttyConfig()
        case .find:
            isTerminalSearchOpen.toggle()
            if isTerminalSearchOpen {
                runTerminalSearch()
            } else {
                searchMatches = []
            }
        case .clearScreen:
            if let paneID = selectedTab?.focusedPaneID {
                registry.existingView(for: paneID)?.clearBuffer()
            }
        case .increaseFontSize:
            settings.fontSize = min(36, settings.fontSize + 1)
            applySettingsChange()
        case .decreaseFontSize:
            settings.fontSize = max(9, settings.fontSize - 1)
            applySettingsChange()
        case .resetFontSize:
            settings.fontSize = 13
            applySettingsChange()
        case .jumpWaitingAgent:
            jumpToNextWaitingAgent()
        case .launchSubscription(let idx):
            launchSubscriptionByIndex(idx)
        case .runProject:
            startPrimaryProjectRunner()
        case .toggleRunnerDrawer:
            isServicesViewOpen = false
            isRunnerDrawerOpen.toggle()
        case .stopProjectRunner:
            stopActiveProjectRunners()
        case .toggleServicesView:
            toggleServicesView()
        }
        return true
    }

    // MARK: - Terminal Search

    func runTerminalSearch() {
        guard let paneID = selectedTab?.focusedPaneID,
              let tv = registry.existingView(for: paneID) else {
            searchMatches = []
            return
        }
        let matches = tv.findMatches(query: terminalSearchQuery, caseSensitive: terminalSearchCaseSensitive)
        searchMatches = matches
        if !matches.isEmpty {
            currentSearchMatchIndex = matches.count - 1
            tv.scrollToMatch(matches[currentSearchMatchIndex])
        } else {
            currentSearchMatchIndex = 0
        }
    }

    func stepTerminalSearch(delta: Int) {
        guard !searchMatches.isEmpty,
              let paneID = selectedTab?.focusedPaneID,
              let tv = registry.existingView(for: paneID) else { return }
        let count = searchMatches.count
        currentSearchMatchIndex = (currentSearchMatchIndex + delta % count + count) % count
        tv.scrollToMatch(searchMatches[currentSearchMatchIndex])
    }

    // MARK: - Settings, Ghostty Config & Hooks

    func applySettingsChange() {
        settings.groupingConfig.sanitize()
        availableThemes = ThemeRegistry.allThemes()
        registry.applyThemeAndSettingsToAll(theme: activeTheme, settings: settings)
        saveSettings()
        reloadFileExplorer()
        refreshUsageMetrics()
    }

    func saveSettings() {
        do {
            try SettingsStore.save(settings)
        } catch {
            showBanner("Failed saving settings: \(error.localizedDescription)")
        }
    }

    func reloadGhosttyConfig() {
        settings = SettingsStore.reloadFromGhosttyConfig(into: settings)
        availableThemes = ThemeRegistry.allThemes()
        registry.applyThemeAndSettingsToAll(theme: activeTheme, settings: settings)
        try? SettingsStore.save(settings)
        showBanner("Reloaded ~/.config/squad/config")
    }

    func importUserGhosttyConfig() {
        do {
            settings = try SettingsStore.importGhosttyUserConfig(into: settings)
            applySettingsChange()
            showBanner("Imported ~/.config/ghostty/config")
        } catch {
            showBanner("No ~/.config/ghostty/config found")
        }
    }

    func setClaudeHooks(enabled: Bool) {
        do {
            try HookInstaller.setClaudeHooksEnabled(enabled)
            settings.enableClaudeHooks = enabled
            claudeHooksInstalled = HookInstaller.isClaudeHookInstalled()
            saveSettings()
            showBanner(enabled ? "Claude Code hooks installed" : "Claude Code hooks removed")
        } catch {
            showBanner("Claude hook error: \(error.localizedDescription)")
        }
    }

    func setGeminiHooks(enabled: Bool) {
        do {
            try HookInstaller.setGeminiHooksEnabled(enabled)
            settings.enableGeminiHooks = enabled
            geminiHooksInstalled = HookInstaller.isGeminiHookInstalled()
            saveSettings()
            showBanner(enabled ? "Gemini CLI hooks installed" : "Gemini CLI hooks removed")
        } catch {
            showBanner("Gemini hook error: \(error.localizedDescription)")
        }
    }

    func setTheme(named themeName: String) {
        if let theme = availableThemes.first(where: { $0.name == themeName }) {
            switch settings.appearanceMode {
            case .auto:
                if theme.isDark { settings.darkThemeName = theme.name } else { settings.lightThemeName = theme.name }
            case .dark:
                settings.darkThemeName = theme.name
            case .light:
                settings.lightThemeName = theme.name
            case .custom:
                settings.selectedThemeName = theme.name
            }
            applySettingsChange()
        }
    }

    // MARK: - File Explorer & Preview

    func reloadFileExplorer() {
        guard settings.showRightInspector else {
            directoryWatcher?.stop()
            return
        }
        guard let tab = selectedTab else {
            fileTreeNodes = []
            lastLoadedExplorerDirectory = nil
            return
        }
        let targetDir = tab.rootDirectory
        lastLoadedExplorerDirectory = targetDir
        let rootURL = URL(fileURLWithPath: targetDir)
        let statuses = activeGitStatus.fileStatuses
        let showHidden = settings.showHiddenFiles
        let ignored = settings.ignoredExplorerPatterns

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let nodes = FileExplorerService.loadDirectory(
                rootURL: rootURL,
                showHiddenFiles: showHidden,
                ignoredPatterns: ignored,
                gitStatuses: statuses,
                maxDepth: 2
            )
            DispatchQueue.main.async {
                self?.fileTreeNodes = nodes
            }
        }

        if settings.autoRefreshFileExplorer {
            if directoryWatcher == nil {
                directoryWatcher = DirectoryWatcher { [weak self] in
                    self?.reloadFileExplorer()
                    if let dir = self?.selectedTab?.rootDirectory {
                        self?.refreshGitStatus(for: dir)
                    }
                }
            }
            directoryWatcher?.watch(directoryPath: targetDir)
        } else {
            directoryWatcher?.stop()
        }
    }

    func handleFileSelection(_ node: FileTreeNode) {
        guard !node.isDirectory else { return }
        switch settings.fileClickAction {
        case .previewInPanel:
            previewFile(at: node.url)
        case .openInExternalEditor:
            openInExternalEditor(url: node.url)
        case .insertPathInTerminal:
            insertPathInFocusedTerminal(node.url)
        case .revealInFinder:
            NSWorkspace.shared.activateFileViewerSelecting([node.url])
        }
    }

    func previewFile(at url: URL) {
        selectedPreviewURL = url
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let loaded = FileExplorerService.loadPreview(for: url)
            DispatchQueue.main.async {
                self?.previewContent = loaded
            }
        }
    }

    func closeFilePreview() {
        selectedPreviewURL = nil
        previewContent = nil
    }

    func insertPathInFocusedTerminal(_ url: URL) {
        guard let paneID = selectedTab?.focusedPaneID else { return }
        registry.sendText(SquadTerminalView.shellSingleQuote(url.path) + " ", to: paneID)
    }

    func openInExternalEditor(url: URL) {
        if let appName = settings.externalEditor.appName,
           let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIDForEditor(appName))
            ?? findApplicationURL(named: appName) {
            NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Metrics & Git

    func refreshAllData() {
        refreshUsageMetrics()
        for tab in tabs {
            refreshGitStatus(for: tab.rootDirectory)
            refreshDetectedRunners(for: tab.rootDirectory)
        }
        reloadFileExplorer()
    }

    // MARK: - Decoupled Project Runners

    struct ServiceProjectGroup: Identifiable {
        let id: String
        let projectName: String
        let directory: String
        let commands: [ProjectRunCommand]
        let runningCount: Int
        let failedCount: Int
    }

    var allKnownProjectDirectories: [String] {
        var dirs = Set<String>()
        for tab in tabs {
            dirs.insert((tab.rootDirectory as NSString).expandingTildeInPath)
        }
        for cmd in customRunCommands {
            dirs.insert((cmd.projectDirectory as NSString).expandingTildeInPath)
        }
        for state in runnerStates.values {
            dirs.insert((state.command.projectDirectory as NSString).expandingTildeInPath)
        }
        for dir in detectedRunCommandsByProject.keys {
            dirs.insert((dir as NSString).expandingTildeInPath)
        }
        return Array(dirs).sorted()
    }

    var allServiceProjectGroups: [ServiceProjectGroup] {
        let activeDir = selectedTab.map { ($0.rootDirectory as NSString).expandingTildeInPath }
        return allKnownProjectDirectories.compactMap { dir in
            let cmds = commandsForProject(dir)
            let running = cmds.filter { runnerStates[$0.id]?.status == .running }.count
            let failed = cmds.filter { runnerStates[$0.id]?.status == .failed }.count
            let isActive = (dir == activeDir)
            if cmds.isEmpty && !isActive {
                return nil
            }
            let name = URL(fileURLWithPath: dir).lastPathComponent
            return ServiceProjectGroup(
                id: dir,
                projectName: name.isEmpty ? dir : name,
                directory: dir,
                commands: cmds,
                runningCount: running,
                failedCount: failed
            )
        }
        .sorted { lhs, rhs in
            let lhsActive = (lhs.directory == activeDir)
            let rhsActive = (rhs.directory == activeDir)
            if lhsActive != rhsActive { return lhsActive }
            if lhs.runningCount != rhs.runningCount { return lhs.runningCount > rhs.runningCount }
            if lhs.failedCount != rhs.failedCount { return lhs.failedCount > rhs.failedCount }
            return lhs.projectName.localizedCaseInsensitiveCompare(rhs.projectName) == .orderedAscending
        }
    }

    var allKnownRunCommands: [ProjectRunCommand] {
        var result: [ProjectRunCommand] = []
        var seen = Set<UUID>()
        for group in allServiceProjectGroups {
            for cmd in group.commands where !seen.contains(cmd.id) {
                seen.insert(cmd.id)
                result.append(cmd)
            }
        }
        for state in runnerStates.values where !seen.contains(state.id) {
            seen.insert(state.id)
            result.append(state.command)
        }
        return result
    }

    var totalRunningRunnersCount: Int {
        runnerStates.values.filter { $0.status == .running }.count
    }

    var totalFailedRunnersCount: Int {
        runnerStates.values.filter { $0.status == .failed }.count
    }

    func commandsForProject(_ directory: String) -> [ProjectRunCommand] {
        let normalized = (directory as NSString).expandingTildeInPath
        let custom = customRunCommands.filter { $0.projectDirectory == normalized }
        let detected = detectedRunCommandsByProject[normalized] ?? []
        var result: [ProjectRunCommand] = custom
        let customCmdStrings = Set(custom.map(\.command))
        var seenIDs = Set(custom.map(\.id))
        for item in detected where !customCmdStrings.contains(item.command) && !seenIDs.contains(item.id) {
            seenIDs.insert(item.id)
            result.append(item)
        }
        for state in runnerStates.values where state.command.projectDirectory == normalized && !seenIDs.contains(state.id) {
            seenIDs.insert(state.id)
            result.append(state.command)
        }
        return result
    }

    var activeProjectRunCommands: [ProjectRunCommand] {
        guard let dir = selectedTab?.rootDirectory else { return [] }
        return commandsForProject(dir)
    }

    var activeProjectRunningStates: [RunnerRuntimeState] {
        guard let dir = selectedTab?.rootDirectory else { return [] }
        let normalized = (dir as NSString).expandingTildeInPath
        return runnerStates.values
            .filter { $0.command.projectDirectory == normalized && $0.status == .running }
            .sorted { ($0.startedAt ?? .distantPast) < ($1.startedAt ?? .distantPast) }
    }

    var allRunningRunners: [RunnerRuntimeState] {
        runnerStates.values
            .filter { $0.status == .running }
            .sorted { ($0.startedAt ?? .distantPast) < ($1.startedAt ?? .distantPast) }
    }

    func runningCount(forProject directory: String) -> Int {
        let normalized = (directory as NSString).expandingTildeInPath
        return runnerStates.values.filter { $0.command.projectDirectory == normalized && $0.status == .running }.count
    }

    func toggleServicesView(selecting commandID: UUID? = nil) {
        if let commandID {
            selectedRunnerID = commandID
            isServicesViewOpen = true
        } else {
            isServicesViewOpen.toggle()
        }
        if isServicesViewOpen {
            rescanAllProjectRunners()
            if selectedRunnerID == nil {
                selectedRunnerID = allRunningRunners.first?.id ?? allKnownRunCommands.first?.id
            }
        } else if let paneID = selectedTab?.focusedPaneID {
            registry.focusPane(paneID)
        }
    }

    func refreshDetectedRunners(for directory: String) {
        let normalized = (directory as NSString).expandingTildeInPath
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let detected = ProjectRunnerDetector.detectCommands(in: normalized)
            DispatchQueue.main.async {
                self?.detectedRunCommandsByProject[normalized] = detected
            }
        }
    }

    func rescanAllProjectRunners() {
        for dir in allKnownProjectDirectories {
            refreshDetectedRunners(for: dir)
        }
    }

    func startRunner(_ command: ProjectRunCommand, openDrawer: Bool = true) {
        selectedRunnerID = command.id
        if openDrawer && !isServicesViewOpen {
            isRunnerDrawerOpen = true
        }
        runnerManager.start(command, shellPath: settings.defaultShell)
        showBanner("Starting \(command.name)")
    }

    func startPrimaryProjectRunner() {
        let commands = activeProjectRunCommands
        if let primary = commands.first(where: \.isPinnedPrimary) ?? commands.first {
            startRunner(primary, openDrawer: true)
        } else {
            isRunnerDrawerOpen = true
            showBanner("No run command detected — add one below")
        }
    }

    func stopRunner(_ commandID: UUID) {
        runnerManager.stop(commandID: commandID)
    }

    func forceKillRunner(_ commandID: UUID) {
        runnerManager.forceKill(commandID: commandID)
        showBanner("Sent SIGKILL to service")
    }

    func removeRunnerHistory(_ commandID: UUID) {
        runnerManager.removeState(commandID: commandID)
    }

    func stopActiveProjectRunners() {
        for state in activeProjectRunningStates {
            runnerManager.stop(commandID: state.id)
        }
    }

    func restartRunner(_ command: ProjectRunCommand) {
        selectedRunnerID = command.id
        runnerManager.restart(command, shellPath: settings.defaultShell)
    }

    func restartAllRunningRunners() {
        let active = allRunningRunners
        guard !active.isEmpty else { return }
        for state in active {
            runnerManager.restart(state.command, shellPath: settings.defaultShell)
        }
        showBanner("Restarting \(active.count) running service(s)")
    }

    func clearRunnerLogs(_ commandID: UUID) {
        runnerManager.clearLogs(commandID: commandID)
    }

    func saveRunCommand(_ command: ProjectRunCommand, startImmediately: Bool = false) {
        let trimmedCmd = command.command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCmd.isEmpty else { return }
        let trimmedName = command.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedDir = Self.resolveValidDirectory(command.projectDirectory)

        var updated = ProjectRunCommand(
            id: command.id,
            projectDirectory: normalizedDir,
            name: trimmedName.isEmpty ? trimmedCmd : trimmedName,
            command: trimmedCmd,
            environment: command.environment,
            isAutoDetected: false,
            isPinnedPrimary: command.isPinnedPrimary
        )

        if updated.isPinnedPrimary {
            for idx in customRunCommands.indices where customRunCommands[idx].projectDirectory == normalizedDir {
                customRunCommands[idx].isPinnedPrimary = false
            }
        }

        if let existingIdx = customRunCommands.firstIndex(where: { $0.id == updated.id }) {
            customRunCommands[existingIdx] = updated
        } else {
            updated.isAutoDetected = false
            customRunCommands.append(updated)
        }

        try? RunnerStore.save(customRunCommands)
        selectedRunnerID = updated.id

        if startImmediately {
            if runnerStates[updated.id]?.status == .running {
                restartRunner(updated)
            } else {
                startRunner(updated, openDrawer: !isServicesViewOpen)
            }
        } else {
            showBanner("Saved \(updated.name)")
        }
    }

    func pinPrimaryRunCommand(_ command: ProjectRunCommand) {
        var pinned = command
        pinned.isPinnedPrimary = true
        saveRunCommand(pinned, startImmediately: false)
        showBanner("Pinned \(pinned.name) as primary (⌘R)")
    }

    func duplicateRunCommand(_ command: ProjectRunCommand) {
        let copy = ProjectRunCommand(
            id: UUID(),
            projectDirectory: command.projectDirectory,
            name: "\(command.name) Copy",
            command: command.command,
            environment: command.environment,
            isAutoDetected: false,
            isPinnedPrimary: false
        )
        saveRunCommand(copy, startImmediately: false)
    }

    func addCustomRunCommand(name: String, command: String, projectDirectory: String, startImmediately: Bool = true) {
        let cmd = ProjectRunCommand(
            projectDirectory: projectDirectory,
            name: name,
            command: command,
            isAutoDetected: false,
            isPinnedPrimary: true
        )
        saveRunCommand(cmd, startImmediately: startImmediately)
    }

    func deleteCustomRunCommand(_ id: UUID) {
        runnerManager.removeState(commandID: id)
        customRunCommands.removeAll { $0.id == id }
        try? RunnerStore.save(customRunCommands)
        if selectedRunnerID == id {
            selectedRunnerID = allKnownRunCommands.first?.id
        }
    }

    func stopAllRunners() {
        runnerManager.stopAll()
    }

    func openTerminalInProject(_ directory: String) {
        let normalized = (directory as NSString).expandingTildeInPath
        isServicesViewOpen = false
        if let existingTab = tabs.first(where: { ($0.rootDirectory as NSString).expandingTildeInPath == normalized }) {
            selectTab(existingTab.id)
        } else {
            createTab(directory: normalized)
        }
    }

    func revealDirectoryInFinder(_ directory: String) {
        let url = URL(fileURLWithPath: (directory as NSString).expandingTildeInPath)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func refreshUsageMetrics(forceLive: Bool = false) {
        let profiles = settings.subscriptionProfiles
        let range = settings.metricsTimeRange
        let service = usageService
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let snapshot = service.collectSnapshot(profiles: profiles, timeRange: range, forceLive: forceLive)
            DispatchQueue.main.async {
                self?.usageSnapshot = snapshot
            }
        }
    }

    func refreshGitStatus(for directory: String) {
        Task {
            let status = await gitService.status(for: directory)
            await MainActor.run {
                for i in self.tabs.indices where self.tabs[i].rootDirectory == directory {
                    self.tabs[i].gitBranch = status.branch
                    self.tabs[i].gitDirtyCount = status.dirtyCount
                }
                if self.selectedTab?.rootDirectory == directory {
                    self.activeGitStatus = status
                }
            }
        }
    }

    // MARK: - Self-Test Diagnostic

    func runSelfTestDiagnostic() -> String {
        let testTab = TerminalTab(title: "self-test", rootDirectory: "/tmp")
        let splitTree = testTab.rootSplit.splitting(paneID: testTab.focusedPaneID, orientation: SplitOrientation.horizontal, newPaneID: UUID())
        let parsedGhostty = GhosttyConfigParser.parse(GhosttyConfigParser.serialize(settings.toGhosttyConfig()))

        let testTerm = SquadTerminalView(paneID: UUID(), tabID: UUID(), frame: NSRect(x: 0, y: 0, width: 800, height: 400))
        testTerm.syncDefaultMarginsIfNeeded()
        testTerm.feed(text: "\u{1B}[?1049h\u{1B}[1;1HLINE_ZERO_FULL_WIDTH\r\nLINE_ONE_FULL_WIDTH\u{1B}[1;10r\u{1B}[2T")
        let activeData = testTerm.getTerminal().getBufferAsData(kind: .active, encoding: .utf8)
        let activeLines = (String(data: activeData, encoding: .utf8) ?? "").components(separatedBy: "\n")
        let altScreenScrollDownOK = activeLines.count >= 3
            && activeLines[2].contains("LINE_ZERO_FULL_WIDTH")
            && !activeLines[0].contains("LINE_ZERO_FULL_WIDTH")

        let report: [String: Any] = [
            "status": altScreenScrollDownOK ? "ok" : "error",
            "altScreenScrollDownOK": altScreenScrollDownOK,
            "app": "Squad",
            "theme": activeTheme.name,
            "themesCount": availableThemes.count,
            "profilesCount": settings.subscriptionProfiles.count,
            "keybindsCount": parsedGhostty.keybinds.count,
            "splitPaneCount": splitTree.allPaneIDs().count,
            "tabsInitialized": tabs.count
        ]
        let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        return data.flatMap { String(data: $0, encoding: .utf8) } ?? "{\"status\":\"ok\"}"
    }

    func runMetricsDiagnostic() -> String {
        let snapshot = usageService.collectSnapshot(
            profiles: settings.subscriptionProfiles,
            timeRange: settings.metricsTimeRange,
            forceLive: true
        )
        var providersOut: [String: Any] = [:]
        for provider in [ProviderKind.claude, .gemini] {
            if let summary = snapshot.summaries[provider] {
                providersOut[provider.rawValue] = [
                    "isLiveQuota": summary.isLiveQuota,
                    "primaryUsedFraction": summary.primaryUsedFraction,
                    "primaryDisplayLabel": summary.primaryDisplayLabel,
                    "statusBanner": summary.statusBanner as Any,
                    "sourceDescription": summary.sourceDescription,
                    "bars": summary.metricBars.map { bar in
                        [
                            "label": bar.label,
                            "valueText": bar.valueText,
                            "subtitle": bar.subtitle ?? "",
                            "progress": bar.progress
                        ]
                    }
                ]
            }
        }
        let report: [String: Any] = [
            "sourceNote": snapshot.sourceNote,
            "providers": providersOut
        ]
        let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        return data.flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    // MARK: - Private Monitors & Wiring

    private func loadInitialSession() {
        if settings.restoreSessionOnLaunch,
           let restored = SessionStore.load(),
           !restored.tabs.isEmpty {
            tabs = restored.tabs
            selectedTabID = restored.selectedTabID ?? restored.tabs.first?.id
        } else {
            let first = TerminalTab(rootDirectory: Self.resolveValidDirectory(settings.defaultWorkingDirectory))
            tabs = [first]
            selectedTabID = first.id
        }
    }

    private func startBackgroundMonitors() {
        let manager = HookEventManager { [weak self] payload in
            self?.handleHookEvent(payload)
        }
        manager.start()
        hookEventManager = manager

        agentPollTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.pollAgentProcesses()
            }
        }

        let interval = Double(max(30, settings.metricsRefreshIntervalSeconds))
        metricsPollTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshUsageMetrics(forceLive: true)
            }
        }

        gitPollTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let uniqueDirs = Set(self.tabs.map(\.rootDirectory))
                for dir in uniqueDirs {
                    self.refreshGitStatus(for: dir)
                }
            }
        }

        appearanceObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.systemIsDark = Self.detectSystemDarkMode()
                self.registry.applyThemeAndSettingsToAll(theme: self.activeTheme, settings: self.settings)
            }
        }
    }

    private func wireTerminalRegistryCallbacks() {
        registry.onTitleChanged = { [weak self] paneID, title in
            guard let self else { return }
            self.updatePane(paneID: paneID) { pane in
                if pane.terminalTitle != title {
                    pane.terminalTitle = title
                }
            }
        }
        registry.onDirectoryChanged = { [weak self] paneID, dir in
            guard let self else { return }
            self.updatePane(paneID: paneID) { pane in
                if pane.liveDirectory != dir {
                    pane.liveDirectory = dir
                }
            }
        }
        registry.onProcessTerminated = { [weak self] paneID, code in
            guard let self else { return }
            guard let tab = self.tabs.first(where: { $0.panes[paneID] != nil }) else { return }
            if tab.panes.count > 1 {
                self.closePane(paneID, in: tab.id)
                return
            }
            if self.tabs.count > 1 {
                self.closeTab(tab.id)
                return
            }
            self.updatePane(paneID: paneID) { pane in
                pane.isRunning = false
                pane.exitCode = code
                pane.agentState = .none
                pane.agentStatusDetail = code.map { "Exited (\($0))" } ?? "Exited"
            }
        }
        registry.onThrottledOutputActivity = { [weak self] paneID, recentBuffer in
            guard let self, self.settings.enableHeuristicAgentDetection else { return }
            self.classifyPaneOutputInBackground(paneID: paneID, recentBuffer: recentBuffer)
        }
        registry.onBellTriggered = { [weak self] paneID in
            guard let self else { return }
            self.paneBellTimestamps[paneID] = Date()
            if self.settings.enableHeuristicAgentDetection {
                let buffer = self.registry.recentOutput(for: paneID)
                self.classifyPaneOutputInBackground(paneID: paneID, recentBuffer: buffer)
            }
        }
        registry.onPaneFocused = { [weak self] paneID in
            guard let self else { return }
            if let tab = self.tabs.first(where: { $0.panes[paneID] != nil }) {
                if tab.focusedPaneID != paneID || self.selectedTabID != tab.id || tab.unreadAttention {
                    self.focusPane(paneID, in: tab.id)
                }
            }
        }
    }

    private func handleHookEvent(_ payload: HookEventPayload) {
        guard let paneID = payload.parsedPaneUUID else { return }
        hookLastEventAt[paneID] = Date()
        let newState = payload.parsedAgentState
        let newKind = payload.parsedAgentKind

        updatePaneState(
            paneID: paneID,
            agentKind: newKind,
            agentState: newState,
            detail: payload.detail ?? newState.displayName
        )
    }

    private func pollAgentProcesses() async {
        guard settings.enableHeuristicAgentDetection else { return }
        let snapshot = await processInspector.readProcessTable()
        let pidDir = HookEventManager.defaultPIDsDirectory
        let idleTimeout = settings.idleTimeoutSeconds

        for tab in tabs {
            for (paneID, pane) in tab.panes {
                if let hookTime = hookLastEventAt[paneID], Date().timeIntervalSince(hookTime) < 10.0 {
                    continue
                }

                let pidURL = pidDir.appendingPathComponent(paneID.uuidString)
                guard let pidStr = try? String(contentsOf: pidURL, encoding: .utf8),
                      let rootPID = Int32(pidStr.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                    continue
                }

                let agentProc = AgentHeuristicClassifier.findAgentProcess(rootPID: rootPID, in: snapshot)
                let detectedKind: AgentKind
                if let agentProc {
                    detectedKind = AgentHeuristicClassifier.detectAgentKind(
                        command: agentProc.command,
                        arguments: agentProc.arguments,
                        terminalTitle: pane.terminalTitle
                    )
                } else {
                    detectedKind = AgentHeuristicClassifier.detectAgentKind(
                        command: "",
                        arguments: "",
                        terminalTitle: pane.terminalTitle
                    )
                }

                if detectedKind == .none {
                    if pane.agentKind != .none || pane.agentState != .none {
                        updatePaneState(paneID: paneID, agentKind: .none, agentState: .none, detail: nil)
                    }
                    continue
                }

                let lastActivity = registry.lastActivityDate(for: paneID)
                let elapsed = Date().timeIntervalSince(max(lastActivity, pane.lastActivityAt))
                let recentBell = paneBellTimestamps[paneID].map { Date().timeIntervalSince($0) < 8.0 } ?? false
                let recentOutput = registry.recentOutput(for: paneID)
                let titleHint = pane.terminalTitle

                DispatchQueue.global(qos: .utility).async { [weak self] in
                    let result = AgentHeuristicClassifier.classify(
                        detectedKind: detectedKind,
                        recentOutput: recentOutput,
                        secondsSinceLastOutput: elapsed,
                        idleTimeoutSeconds: idleTimeout,
                        bellTriggered: recentBell,
                        titleHint: titleHint
                    )
                    DispatchQueue.main.async {
                        self?.updatePaneState(
                            paneID: paneID,
                            agentKind: result.agentKind,
                            agentState: result.agentState,
                            detail: result.detail
                        )
                    }
                }
            }
        }
    }

    private func classifyPaneOutputInBackground(paneID: UUID, recentBuffer: String) {
        if let hookTime = hookLastEventAt[paneID], Date().timeIntervalSince(hookTime) < 4.0 {
            return
        }
        guard let tab = tabs.first(where: { $0.panes[paneID] != nil }),
              let pane = tab.panes[paneID] else { return }

        let kind = pane.agentKind != .none
            ? pane.agentKind
            : AgentHeuristicClassifier.detectAgentKind(command: "", arguments: "", terminalTitle: pane.terminalTitle)
        guard kind != .none else { return }

        let elapsed = Date().timeIntervalSince(registry.lastActivityDate(for: paneID))
        let recentBell = paneBellTimestamps[paneID].map { Date().timeIntervalSince($0) < 8.0 } ?? false
        let idleTimeout = settings.idleTimeoutSeconds
        let titleHint = pane.terminalTitle

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = AgentHeuristicClassifier.classify(
                detectedKind: kind,
                recentOutput: recentBuffer,
                secondsSinceLastOutput: elapsed,
                idleTimeoutSeconds: idleTimeout,
                bellTriggered: recentBell,
                titleHint: titleHint
            )
            DispatchQueue.main.async {
                self?.updatePaneState(
                    paneID: paneID,
                    agentKind: result.agentKind,
                    agentState: result.agentState,
                    detail: result.detail
                )
            }
        }
    }

    private func updatePane(paneID: UUID, mutate: (inout TerminalPane) -> Void) {
        for i in tabs.indices {
            if var pane = tabs[i].panes[paneID] {
                let before = pane
                mutate(&pane)
                if pane != before {
                    tabs[i].panes[paneID] = pane
                }
                return
            }
        }
    }

    private func updatePaneState(
        paneID: UUID,
        agentKind: AgentKind,
        agentState: AgentState,
        detail: String?
    ) {
        for i in tabs.indices {
            guard var pane = tabs[i].panes[paneID] else { continue }
            if pane.agentKind == agentKind && pane.agentState == agentState && pane.agentStatusDetail == detail {
                return
            }
            let previousState = pane.agentState
            pane.agentKind = agentKind
            pane.agentState = agentState
            pane.agentStatusDetail = detail
            tabs[i].panes[paneID] = pane

            if agentState == .waitingForInput && previousState != .waitingForInput {
                if tabs[i].id != selectedTabID {
                    tabs[i].unreadAttention = true
                }
                notifyWaitingForInput(tab: tabs[i], pane: pane)
            }
            updateDockBadge()
            return
        }
    }

    private func notifyWaitingForInput(tab: TerminalTab, pane: TerminalPane) {
        if settings.playSoundOnWaitingForInput {
            if NSSound(named: "Glass")?.play() != true {
                NSSound.beep()
            }
        }
        guard settings.notifyOnWaitingForInput,
              Self.canUseUserNotifications else { return }

        let content = UNMutableNotificationContent()
        content.title = "\(pane.agentKind.displayName) waiting for input"
        content.body = "\(tab.displayTitle) — \(pane.agentStatusDetail ?? "Action required")"
        content.userInfo = ["tabID": tab.id.uuidString, "paneID": pane.id.uuidString]

        let request = UNNotificationRequest(
            identifier: "squad-wait-\(pane.id.uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func updateDockBadge() {
        guard !isHeadlessMode else { return }
        let count = settings.showDockBadgeCount ? totalWaitingAgents : 0
        guard count != lastDockBadgeCount else { return }
        lastDockBadgeCount = count
        NSApp.dockTile.badgeLabel = count > 0 ? "\(count)" : nil
    }

    private func scheduleSessionSave() {
        saveSessionWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let session = PersistedSession(tabs: self.tabs, selectedTabID: self.selectedTabID)
            try? SessionStore.save(session)
        }
        saveSessionWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    func showBanner(_ message: String) {
        statusMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            if self?.statusMessage == message {
                self?.statusMessage = nil
            }
        }
    }

    static var canUseUserNotifications: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    private static func detectSystemDarkMode() -> Bool {
        UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
    }

    private static func resolveValidDirectory(_ raw: String) -> String {
        let expanded = (raw as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir), isDir.boolValue {
            return expanded
        }
        return FileManager.default.homeDirectoryForCurrentUser.path
    }

    private func bundleIDForEditor(_ name: String) -> String {
        switch name {
        case "Cursor": return "com.todesktop.230313mzl4w4u92"
        case "Visual Studio Code": return "com.microsoft.VSCode"
        case "Zed": return "dev.zed.Zed"
        case "Xcode": return "com.apple.dt.Xcode"
        default: return ""
        }
    }

    private func findApplicationURL(named appName: String) -> URL? {
        let candidate = URL(fileURLWithPath: "/Applications/\(appName).app")
        return FileManager.default.fileExists(atPath: candidate.path) ? candidate : nil
    }
}
