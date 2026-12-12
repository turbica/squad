import SwiftUI
import AppKit
import SquadCore

struct SettingsWindowView: View {
    @ObservedObject var viewModel: WorkspaceViewModel
    @State private var selectedSection: SettingsSection? = .general
    @State private var newKeybindTrigger: String = "super+shift+1"
    @State private var newKeybindAction: KeybindAction = .launchSubscription(1)
    @State private var ignorePatternDraft: String = ""

    var body: some View {
        HStack(spacing: 0) {
            List(SettingsSection.allCases, selection: $selectedSection) { section in
                Label(section.title, systemImage: section.symbolName)
                    .tag(section)
            }
            .listStyle(.sidebar)
            .frame(width: 215)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch selectedSection ?? .general {
                    case .general:
                        generalSection
                    case .terminal:
                        terminalSection
                    case .appearance:
                        appearanceSection
                    case .sidebarAndAgents:
                        sidebarAndAgentsSection
                    case .subscriptionsAndMetrics:
                        subscriptionsAndMetricsSection
                    case .fileExplorer:
                        fileExplorerSection
                    case .keybindings:
                        keybindingsSection
                    }
                }
                .padding(24)
                .frame(maxWidth: 720, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - 1. General

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader("General", subtitle: "Startup directories, default shell, and session restoration.")

            settingsGroup {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Default Working Directory")
                            .fontWeight(.medium)
                        Text("Starting directory for new terminal tabs")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    TextField("~/Develop", text: $viewModel.settings.defaultWorkingDirectory)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                        .onSubmit { viewModel.applySettingsChange() }
                    Button("Browse...") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        if panel.runModal() == .OK, let url = panel.url {
                            viewModel.settings.defaultWorkingDirectory = url.path
                            viewModel.applySettingsChange()
                        }
                    }
                }

                Divider()

                Picker("Default Shell", selection: $viewModel.settings.defaultShell) {
                    Text("Zsh (/bin/zsh)").tag("/bin/zsh")
                    Text("Bash (/bin/bash)").tag("/bin/bash")
                    Text("Fish (/opt/homebrew/bin/fish)").tag("/opt/homebrew/bin/fish")
                }
                .onChange(of: viewModel.settings.defaultShell) { viewModel.applySettingsChange() }

                Divider()

                Toggle("Restore open tabs and splits on launch", isOn: $viewModel.settings.restoreSessionOnLaunch)
                    .onChange(of: viewModel.settings.restoreSessionOnLaunch) { viewModel.saveSettings() }

                Toggle("Confirm before closing a tab with active processes", isOn: $viewModel.settings.confirmBeforeClosingRunningTab)
                    .onChange(of: viewModel.settings.confirmBeforeClosingRunningTab) { viewModel.saveSettings() }

                Toggle("Show welcome tips in empty panels", isOn: $viewModel.settings.showWelcomeTips)
                    .onChange(of: viewModel.settings.showWelcomeTips) { viewModel.saveSettings() }
            }
        }
    }

    // MARK: - 2. Terminal

    private var terminalSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader("Terminal", subtitle: "Font, cursor, scrollback, and Ghostty-compatible PTY options.")

            settingsGroup {
                Picker("Font Family", selection: $viewModel.settings.fontFamily) {
                    Text("SF Mono").tag("SF Mono")
                    Text("Menlo").tag("Menlo")
                    Text("Monaco").tag("Monaco")
                    Text("JetBrainsMono Nerd Font").tag("JetBrainsMono Nerd Font")
                    Text("MesloLGS NF").tag("MesloLGS NF")
                    Text("Fira Code").tag("Fira Code")
                }
                .onChange(of: viewModel.settings.fontFamily) { viewModel.applySettingsChange() }

                Picker("Font Size", selection: $viewModel.settings.fontSize) {
                    ForEach([11.0, 12.0, 13.0, 14.0, 15.0, 16.0, 18.0, 20.0], id: \.self) { size in
                        Text("\(Int(size)) pt").tag(size)
                    }
                }
                .onChange(of: viewModel.settings.fontSize) { viewModel.applySettingsChange() }

                Toggle("Font Thicken (Medium weight)", isOn: $viewModel.settings.fontThicken)
                    .onChange(of: viewModel.settings.fontThicken) { viewModel.applySettingsChange() }

                Divider()

                Picker("Cursor Style", selection: $viewModel.settings.cursorStyle) {
                    ForEach(CursorStyleOption.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .onChange(of: viewModel.settings.cursorStyle) { viewModel.applySettingsChange() }

                Toggle("Cursor Blink", isOn: $viewModel.settings.cursorBlink)
                    .onChange(of: viewModel.settings.cursorBlink) { viewModel.applySettingsChange() }

                Picker("Scrollback Buffer", selection: $viewModel.settings.scrollbackLimit) {
                    Text("2,000 lines").tag(2_000)
                    Text("10,000 lines").tag(10_000)
                    Text("25,000 lines").tag(25_000)
                    Text("50,000 lines").tag(50_000)
                    Text("100,000 lines").tag(100_000)
                }
                .onChange(of: viewModel.settings.scrollbackLimit) { viewModel.applySettingsChange() }

                Divider()

                Toggle("Option key acts as Meta (Esc+)", isOn: $viewModel.settings.optionAsMetaKey)
                    .onChange(of: viewModel.settings.optionAsMetaKey) { viewModel.applySettingsChange() }

                Toggle("Copy to clipboard on text selection", isOn: $viewModel.settings.copyOnSelect)
                    .onChange(of: viewModel.settings.copyOnSelect) { viewModel.applySettingsChange() }

                Toggle("Audible Terminal Bell", isOn: $viewModel.settings.audibleBell)
                    .onChange(of: viewModel.settings.audibleBell) { viewModel.applySettingsChange() }

                Toggle("Claude Code Fullscreen Mode (CLAUDE_CODE_NO_FLICKER=1)", isOn: $viewModel.settings.isClaudeCodeFullscreenEnabled)
                    .onChange(of: viewModel.settings.isClaudeCodeFullscreenEnabled) { viewModel.saveSettings() }
            }
        }
    }

    // MARK: - 3. Appearance & Themes

    private var appearanceSection: some View {
        let previewTheme = viewModel.activeTheme

        return VStack(alignment: .leading, spacing: 16) {
            sectionHeader("Appearance & Themes", subtitle: "Configure Ghostty-compatible themes, light/dark switching, and translucency.")

            // Live Theme Preview Card
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Live Preview: \(previewTheme.name)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(previewTheme.fgColor)
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach(0..<8, id: \.self) { idx in
                            Circle()
                                .fill(Color(hex: previewTheme.palette[idx]))
                                .frame(width: 10, height: 10)
                        }
                    }
                }
                Text("$ claude \"refactor sidebar grouping\"")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(Color(hex: previewTheme.palette[2]))
                Text("✓ 14 tests passing • Ready for input")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(previewTheme.fgColor)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 10).fill(previewTheme.bgColor))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(previewTheme.borderColor, lineWidth: 1))

            settingsGroup {
                Picker("Appearance Mode", selection: $viewModel.settings.appearanceMode) {
                    ForEach(ThemeAppearanceMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .onChange(of: viewModel.settings.appearanceMode) { viewModel.applySettingsChange() }

                if viewModel.settings.appearanceMode == .custom {
                    Picker("Active Theme", selection: $viewModel.settings.selectedThemeName) {
                        ForEach(viewModel.availableThemes) { theme in
                            Text(theme.name).tag(theme.name)
                        }
                    }
                    .onChange(of: viewModel.settings.selectedThemeName) { viewModel.applySettingsChange() }
                }

                if viewModel.settings.appearanceMode == .auto || viewModel.settings.appearanceMode == .dark {
                    Picker("Dark Mode Theme", selection: $viewModel.settings.darkThemeName) {
                        ForEach(viewModel.availableThemes.filter(\.isDark)) { theme in
                            Text(theme.name).tag(theme.name)
                        }
                    }
                    .onChange(of: viewModel.settings.darkThemeName) { viewModel.applySettingsChange() }
                }

                if viewModel.settings.appearanceMode == .auto || viewModel.settings.appearanceMode == .light {
                    Picker("Light Mode Theme", selection: $viewModel.settings.lightThemeName) {
                        ForEach(viewModel.availableThemes.filter { !$0.isDark }) { theme in
                            Text(theme.name).tag(theme.name)
                        }
                    }
                    .onChange(of: viewModel.settings.lightThemeName) { viewModel.applySettingsChange() }
                }

                Divider()

                Toggle("Enable Window Vibrancy / Blur", isOn: $viewModel.settings.useWindowVibrancy)
                    .onChange(of: viewModel.settings.useWindowVibrancy) { viewModel.applySettingsChange() }

                HStack {
                    Text("Background Opacity")
                    Spacer()
                    Slider(value: $viewModel.settings.backgroundOpacity, in: 0.65...1.0, step: 0.02)
                        .frame(width: 200)
                        .onChange(of: viewModel.settings.backgroundOpacity) { viewModel.applySettingsChange() }
                    Text("\(Int(viewModel.settings.backgroundOpacity * 100))%")
                        .font(.system(.body, design: .monospaced))
                        .frame(width: 44, alignment: .trailing)
                }
            }
        }
    }

    // MARK: - 4. Sidebar & Agents

    private var sidebarAndAgentsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader("Sidebar & Agents", subtitle: "Configure nestable tab grouping, agent detection, hooks, and alerts.")

            settingsGroup {
                Toggle("Show Left Sidebar", isOn: $viewModel.settings.showLeftSidebar)
                    .onChange(of: viewModel.settings.showLeftSidebar) { viewModel.applySettingsChange() }

                Picker("Primary Grouping", selection: $viewModel.settings.groupingConfig.primary) {
                    ForEach(GroupingAxis.allCases) { axis in
                        Text(axis.displayName).tag(axis)
                    }
                }
                .onChange(of: viewModel.settings.groupingConfig.primary) { viewModel.applySettingsChange() }

                Picker("Nested (Secondary) Grouping", selection: $viewModel.settings.groupingConfig.secondary) {
                    ForEach(GroupingAxis.allCases) { axis in
                        if axis == .none || axis != viewModel.settings.groupingConfig.primary {
                            Text(axis.displayName).tag(axis)
                        }
                    }
                }
                .disabled(viewModel.settings.groupingConfig.primary == .none)
                .onChange(of: viewModel.settings.groupingConfig.secondary) { viewModel.applySettingsChange() }

                Toggle("Hide Empty Groups", isOn: $viewModel.settings.groupingConfig.hideEmptyGroups)
                    .onChange(of: viewModel.settings.groupingConfig.hideEmptyGroups) { viewModel.applySettingsChange() }

                Toggle("Show Tab Counts per Group", isOn: $viewModel.settings.groupingConfig.showAgentCounts)
                    .onChange(of: viewModel.settings.groupingConfig.showAgentCounts) { viewModel.applySettingsChange() }

                Toggle("Sort Projects Alphabetically", isOn: $viewModel.settings.groupingConfig.sortProjectsAlphabetically)
                    .onChange(of: viewModel.settings.groupingConfig.sortProjectsAlphabetically) { viewModel.applySettingsChange() }
            }

            settingsGroup {
                Toggle("Automatic Heuristic Detection (Process + PTY Output)", isOn: $viewModel.settings.enableHeuristicAgentDetection)
                    .onChange(of: viewModel.settings.enableHeuristicAgentDetection) { viewModel.saveSettings() }

                Picker("Idle Timeout Threshold", selection: $viewModel.settings.idleTimeoutSeconds) {
                    Text("10 seconds").tag(10)
                    Text("20 seconds").tag(20)
                    Text("45 seconds").tag(45)
                    Text("90 seconds").tag(90)
                }
                .onChange(of: viewModel.settings.idleTimeoutSeconds) { viewModel.saveSettings() }

                Divider()

                Toggle("Claude Code Hooks (~/.claude/settings.json)", isOn: Binding(
                    get: { viewModel.settings.enableClaudeHooks },
                    set: { viewModel.setClaudeHooks(enabled: $0) }
                ))
                Text(viewModel.claudeHooksInstalled ? "Status: Installed & active" : "Status: Not installed")
                    .font(.caption)
                    .foregroundColor(viewModel.claudeHooksInstalled ? .green : .secondary)

                Toggle("Gemini CLI Hooks (~/.gemini/settings.json)", isOn: Binding(
                    get: { viewModel.settings.enableGeminiHooks },
                    set: { viewModel.setGeminiHooks(enabled: $0) }
                ))
                Text(viewModel.geminiHooksInstalled ? "Status: Installed & active" : "Status: Not installed")
                    .font(.caption)
                    .foregroundColor(viewModel.geminiHooksInstalled ? .green : .secondary)

                Divider()

                Toggle("macOS Notification when Agent Waits for Input", isOn: $viewModel.settings.notifyOnWaitingForInput)
                    .onChange(of: viewModel.settings.notifyOnWaitingForInput) { viewModel.saveSettings() }

                Toggle("Play Alert Sound on Waiting for Input", isOn: $viewModel.settings.playSoundOnWaitingForInput)
                    .onChange(of: viewModel.settings.playSoundOnWaitingForInput) { viewModel.saveSettings() }

                Toggle("Show Waiting Count Badge on Dock Icon", isOn: $viewModel.settings.showDockBadgeCount)
                    .onChange(of: viewModel.settings.showDockBadgeCount) { viewModel.applySettingsChange() }
            }
        }
    }

    // MARK: - 5. Subscriptions & Metrics

    private var subscriptionsAndMetricsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader("Subscriptions & Metrics", subtitle: "Manage one-click AI launch profiles, plan limits, and usage charts.")

            settingsGroup {
                Toggle("Show Subscription Usage Rings", isOn: $viewModel.settings.showMetricsPanel)
                    .onChange(of: viewModel.settings.showMetricsPanel) { viewModel.applySettingsChange() }

                Picker("Default Chart Range", selection: $viewModel.settings.metricsTimeRange) {
                    ForEach(MetricsTimeRange.allCases) { r in
                        Text(r.displayName).tag(r)
                    }
                }
                .onChange(of: viewModel.settings.metricsTimeRange) { viewModel.applySettingsChange() }

                Picker("Default Metric Display", selection: $viewModel.settings.metricsDisplayMode) {
                    ForEach(MetricsDisplayMode.allCases) { m in
                        Text(m.displayName).tag(m)
                    }
                }
                .onChange(of: viewModel.settings.metricsDisplayMode) { viewModel.applySettingsChange() }

                Picker("Metrics Refresh Interval", selection: $viewModel.settings.metricsRefreshIntervalSeconds) {
                    Text("Every 10 seconds").tag(10)
                    Text("Every 15 seconds").tag(15)
                    Text("Every 30 seconds").tag(30)
                    Text("Every 60 seconds").tag(60)
                }
                .onChange(of: viewModel.settings.metricsRefreshIntervalSeconds) { viewModel.saveSettings() }

                Toggle("Show Estimated USD Costs", isOn: $viewModel.settings.showCostEstimates)
                    .onChange(of: viewModel.settings.showCostEstimates) { viewModel.saveSettings() }
            }

            HStack {
                Text("Configured Launch Profiles")
                    .font(.headline)
                Spacer()
                Button {
                    viewModel.settings.subscriptionProfiles.append(
                        SubscriptionProfile(
                            name: "Custom Agent",
                            provider: .custom,
                            authMode: .subscriptionCLI,
                            command: "claude",
                            isEnabled: true
                        )
                    )
                    viewModel.applySettingsChange()
                } label: {
                    Label("Add Profile", systemImage: "plus")
                }
            }

            ForEach($viewModel.settings.subscriptionProfiles) { $profile in
                settingsGroup {
                    HStack {
                        Toggle(profile.name, isOn: $profile.isEnabled)
                            .fontWeight(.semibold)
                            .onChange(of: profile.isEnabled) { viewModel.saveSettings() }
                        Spacer()
                        Button("Launch Now") {
                            viewModel.launchSubscriptionProfile(profile)
                        }
                        .controlSize(.small)
                    }

                    HStack(spacing: 12) {
                        TextField("Name", text: $profile.name)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { viewModel.saveSettings() }

                        Picker("Provider", selection: $profile.provider) {
                            ForEach(ProviderKind.allCases) { p in
                                Text(p.displayName).tag(p)
                            }
                        }
                        .frame(width: 150)
                        .onChange(of: profile.provider) { viewModel.saveSettings() }

                        Picker("Auth", selection: $profile.authMode) {
                            ForEach(AuthMode.allCases) { a in
                                Text(a.displayName).tag(a)
                            }
                        }
                        .frame(width: 170)
                        .onChange(of: profile.authMode) { viewModel.saveSettings() }
                    }

                    HStack(spacing: 12) {
                        TextField("CLI Command (e.g. claude, gemini, agy)", text: $profile.command)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { viewModel.saveSettings() }

                        if profile.authMode == .apiKey {
                            TextField("Env Var (e.g. ANTHROPIC_API_KEY)", text: Binding(
                                get: { profile.apiKeyEnvVar ?? "" },
                                set: { profile.apiKeyEnvVar = $0 }
                            ))
                            .textFieldStyle(.roundedBorder)
                        }
                    }

                    if profile.authMode == .apiKey {
                        SecureField("Optional API Key Override (leave blank to inherit shell env)", text: Binding(
                            get: { profile.apiKeyValue ?? "" },
                            set: { profile.apiKeyValue = $0.isEmpty ? nil : $0 }
                        ))
                        .textFieldStyle(.roundedBorder)
                    }
                }
            }
        }
    }

    // MARK: - 6. File Explorer

    private var fileExplorerSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader("File Explorer", subtitle: "Right-panel file tree, Git indicators, quick preview, and editor integration.")

            settingsGroup {
                Toggle("Show Right Inspector Panel", isOn: $viewModel.settings.showRightInspector)
                    .onChange(of: viewModel.settings.showRightInspector) { viewModel.applySettingsChange() }

                Toggle("Show Hidden Files (dotfiles)", isOn: $viewModel.settings.showHiddenFiles)
                    .onChange(of: viewModel.settings.showHiddenFiles) { viewModel.applySettingsChange() }

                Toggle("Show Git Status Badges", isOn: $viewModel.settings.showGitBadgesInExplorer)
                    .onChange(of: viewModel.settings.showGitBadgesInExplorer) { viewModel.applySettingsChange() }

                Toggle("Auto-Refresh File Tree on Changes", isOn: $viewModel.settings.autoRefreshFileExplorer)
                    .onChange(of: viewModel.settings.autoRefreshFileExplorer) { viewModel.applySettingsChange() }

                Toggle("Enable Integrated Quick File Preview", isOn: $viewModel.settings.enableQuickFilePreview)
                    .onChange(of: viewModel.settings.enableQuickFilePreview) { viewModel.saveSettings() }

                Divider()

                Picker("Single-Click File Action", selection: $viewModel.settings.fileClickAction) {
                    ForEach(FileClickAction.allCases) { action in
                        Text(action.displayName).tag(action)
                    }
                }
                .onChange(of: viewModel.settings.fileClickAction) { viewModel.saveSettings() }

                Picker("External Editor", selection: $viewModel.settings.externalEditor) {
                    ForEach(ExternalEditorOption.allCases) { editor in
                        Text(editor.rawValue).tag(editor)
                    }
                }
                .onChange(of: viewModel.settings.externalEditor) { viewModel.saveSettings() }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Ignored Directory/File Names")
                        .font(.subheadline.weight(.medium))
                    HStack {
                        TextField("Add pattern (e.g. dist)", text: $ignorePatternDraft)
                            .textFieldStyle(.roundedBorder)
                        Button("Add") {
                            let clean = ignorePatternDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !clean.isEmpty && !viewModel.settings.ignoredExplorerPatterns.contains(clean) {
                                viewModel.settings.ignoredExplorerPatterns.append(clean)
                                ignorePatternDraft = ""
                                viewModel.applySettingsChange()
                            }
                        }
                    }
                    HStack(spacing: 6) {
                        ForEach(viewModel.settings.ignoredExplorerPatterns, id: \.self) { pattern in
                            HStack(spacing: 4) {
                                Text(pattern)
                                    .font(.system(size: 11, design: .monospaced))
                                Button {
                                    viewModel.settings.ignoredExplorerPatterns.removeAll { $0 == pattern }
                                    viewModel.applySettingsChange()
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.secondary.opacity(0.15)))
                        }
                    }
                }
            }
        }
    }

    // MARK: - 7. Keybindings (Ghostty Compatible)

    private var keybindingsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                "Keybindings (Ghostty Syntax)",
                subtitle: "Synced directly with ~/.config/squad/config (`keybind = trigger=action`)."
            )

            HStack(spacing: 10) {
                Button("Reload ~/.config/squad/config") {
                    viewModel.reloadGhosttyConfig()
                }
                Button("Import ~/.config/ghostty/config") {
                    viewModel.importUserGhosttyConfig()
                }
                Button("Open Config in Editor") {
                    viewModel.openInExternalEditor(url: GhosttyConfigParser.defaultSquadConfigURL)
                }
                Spacer()
                Button("Reset Defaults") {
                    viewModel.settings.keybindings = KeybindEngine.defaultRules
                    viewModel.applySettingsChange()
                }
            }

            settingsGroup {
                HStack(spacing: 10) {
                    TextField("Trigger (e.g. super+shift+1)", text: $newKeybindTrigger)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 190)

                    Picker("Action", selection: $newKeybindAction) {
                        ForEach(KeybindAction.allEditableActions) { action in
                            Text("\(action.displayName) (\(action.ghosttyString))").tag(action)
                        }
                    }
                    .labelsHidden()

                    Button("Add Keybind") {
                        if let trigger = KeyTrigger.parse(newKeybindTrigger) {
                            viewModel.settings.keybindings.removeAll { $0.trigger == trigger }
                            viewModel.settings.keybindings.append(KeybindingRule(trigger: trigger, action: newKeybindAction))
                            viewModel.applySettingsChange()
                        }
                    }
                }

                Divider()

                ForEach($viewModel.settings.keybindings) { $rule in
                    HStack(spacing: 10) {
                        Toggle("", isOn: $rule.isEnabled)
                            .labelsHidden()
                            .onChange(of: rule.isEnabled) { viewModel.applySettingsChange() }

                        Text(rule.trigger.displayShortcut)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .frame(width: 72, alignment: .leading)

                        Text(rule.trigger.ghosttyString)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundColor(.secondary)
                            .frame(width: 150, alignment: .leading)

                        Picker("", selection: $rule.action) {
                            ForEach(KeybindAction.allEditableActions) { action in
                                Text(action.displayName).tag(action)
                            }
                        }
                        .labelsHidden()
                        .onChange(of: rule.action) { viewModel.applySettingsChange() }

                        Spacer()

                        Button {
                            viewModel.settings.keybindings.removeAll { $0.id == rule.id }
                            viewModel.applySettingsChange()
                        } label: {
                            Image(systemName: "trash")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.title2.bold())
            Text(subtitle)
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
    }

    private func settingsGroup<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            content()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}
