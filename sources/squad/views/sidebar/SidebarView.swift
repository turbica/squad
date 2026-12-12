import SwiftUI
import SquadCore

struct SidebarView: View {
    @ObservedObject var viewModel: WorkspaceViewModel
    @State private var collapsedGroupIDs: Set<String> = []
    @State private var renamingTabID: UUID?
    @State private var renameDraft: String = ""

    var body: some View {
        let theme = viewModel.activeTheme

        VStack(spacing: 0) {
            // Unified 38pt Titlebar Row (flush with center & right headers, clears traffic lights)
            HStack(spacing: 6) {
                appLogoView(theme: theme)
                Text("Squad")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(theme.fgColor)
                    .allowsHitTesting(false)

                Spacer()

                Button {
                    viewModel.createTab()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(theme.accentColor)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(theme.accentColor.opacity(0.14))
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("New terminal tab (⌘T)")

                Button {
                    viewModel.openNewTabWithFolderPicker()
                } label: {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 11.5))
                        .foregroundColor(theme.mutedFgColor)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(theme.elevatedSurfaceColor)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("New terminal in chosen folder (⌘⌥T)")

                Button {
                    viewModel.toggleSidebar()
                } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 11.5))
                        .foregroundColor(theme.mutedFgColor)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(theme.elevatedSurfaceColor)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Collapse Left Sidebar (⌘B)")
            }
            .padding(.leading, 72)
            .padding(.trailing, 10)
            .frame(height: 38)
            .background(WindowTitlebarDragView())

            Divider()
                .overlay(theme.borderColor)

            // Icon-First Launch Strip + Search + Filter Controls
            VStack(spacing: 9) {
                // Icon-first Subscription Launch Strip (no crowded text!)
                subscriptionLaunchStrip(theme: theme)

                // Search input
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundColor(theme.subtleFgColor)
                    TextField("Filter tabs or projects...", text: $viewModel.sidebarSearchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5))
                        .foregroundColor(theme.fgColor)
                    if !viewModel.sidebarSearchQuery.isEmpty {
                        Button {
                            viewModel.sidebarSearchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundColor(theme.subtleFgColor)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(theme.elevatedSurfaceColor)
                )

                // Icon-based Filter Bar + Nesting Selector
                HStack(spacing: 6) {
                    filterIconButton(mode: .all, icon: "tray.full", badge: 0, theme: theme)
                    filterIconButton(mode: .waitingForInput, icon: "exclamationmark.bubble.fill", badge: viewModel.totalWaitingAgents, theme: theme)
                    filterIconButton(mode: .running, icon: "bolt.circle.fill", badge: viewModel.totalRunningAgents, theme: theme)

                    Spacer()

                    nestingMenu(theme: theme)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 9)
            .padding(.bottom, 10)

            Divider()
                .overlay(theme.borderColor)

            // Tab Tree
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    switch viewModel.sidebarTree {
                    case .flat(let flatTabs):
                        if flatTabs.isEmpty {
                            emptySidebarState(theme: theme)
                        } else {
                            ForEach(flatTabs) { tab in
                                tabRow(tab, theme: theme, indent: 0)
                            }
                        }
                    case .grouped(let groups):
                        if groups.isEmpty {
                            emptySidebarState(theme: theme)
                        } else {
                            ForEach(groups) { group in
                                SidebarGroupSectionView(
                                    group: group,
                                    depth: 0,
                                    collapsedGroupIDs: $collapsedGroupIDs,
                                    viewModel: viewModel,
                                    renamingTabID: $renamingTabID,
                                    renameDraft: $renameDraft
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }

            Divider()
                .overlay(theme.borderColor)

            // Sidebar Footer: Compact Subscription Rings + Waiting Badge + Command Palette & Settings
            HStack(spacing: 8) {
                if viewModel.settings.showMetricsPanel {
                    SidebarSubscriptionRingsView(viewModel: viewModel)
                }

                if viewModel.totalWaitingAgents > 0 {
                    Button {
                        viewModel.jumpToNextWaitingAgent()
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color(hex: AgentState.waitingForInput.hexColor))
                                .frame(width: 7, height: 7)
                            Text("\(viewModel.totalWaitingAgents)")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(Color(hex: AgentState.waitingForInput.hexColor))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(Color(hex: AgentState.waitingForInput.hexColor).opacity(0.15))
                        )
                    }
                    .buttonStyle(.plain)
                    .help("Jump to waiting agent (⌘⇧A)")
                }

                Spacer(minLength: 4)

                Button {
                    viewModel.toggleServicesView()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "server.rack")
                            .font(.system(size: 11.5))
                        if viewModel.totalRunningRunnersCount > 0 {
                            Text("\(viewModel.totalRunningRunnersCount)")
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        }
                    }
                    .foregroundColor(
                        viewModel.isServicesViewOpen
                            ? theme.accentColor
                            : (viewModel.totalRunningRunnersCount > 0 ? Color(hex: "#22C55E") : theme.mutedFgColor)
                    )
                    .padding(.horizontal, viewModel.totalRunningRunnersCount > 0 ? 6 : 4)
                    .frame(height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(viewModel.isServicesViewOpen ? theme.accentColor.opacity(0.15) : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Services Manager (⌘⇧S)")

                Button {
                    viewModel.perform(action: .toggleCommandPalette)
                } label: {
                    Image(systemName: "command")
                        .font(.system(size: 12))
                        .foregroundColor(theme.mutedFgColor)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Command Palette (⌘⇧P)")

                SettingsLink {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12.5))
                        .foregroundColor(theme.mutedFgColor)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Settings (⌘,)")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private func appLogoView(theme: AppTheme) -> some View {
        if Bundle.main.bundleURL.pathExtension == "app",
           let iconImage = NSApp.applicationIconImage {
            Image(nsImage: iconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 18, height: 18)
        } else {
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(theme.accentColor)
        }
    }

    @ViewBuilder
    private func subscriptionLaunchStrip(theme: AppTheme) -> some View {
        let enabledProfiles = viewModel.settings.subscriptionProfiles.filter(\.isEnabled)
        if !enabledProfiles.isEmpty {
            HStack(spacing: 6) {
                ForEach(enabledProfiles.prefix(4)) { profile in
                    let tint = Color(hex: profile.colorHex)
                    Button {
                        viewModel.launchSubscriptionProfile(profile)
                    } label: {
                        HStack(spacing: 5) {
                            ProviderLogoView(
                                provider: profile.provider,
                                authMode: profile.authMode,
                                size: 13,
                                tint: tint
                            )
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(tint.opacity(0.14))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(tint.opacity(0.32), lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Launch \(profile.name)")
                }

                Menu {
                    ForEach(enabledProfiles) { profile in
                        Button {
                            viewModel.launchSubscriptionProfile(profile)
                        } label: {
                            Label(profile.name, systemImage: profile.iconName)
                        }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(theme.mutedFgColor)
                        .frame(width: 24, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(theme.elevatedSurfaceColor)
                        )
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("All subscription profiles")
            }
        }
    }

    @ViewBuilder
    private func filterIconButton(mode: SidebarFilterMode, icon: String, badge: Int, theme: AppTheme) -> some View {
        let isSelected = viewModel.sidebarFilter == mode
        let accent: Color = {
            switch mode {
            case .waitingForInput: return Color(hex: AgentState.waitingForInput.hexColor)
            case .running: return Color(hex: AgentState.running.hexColor)
            default: return theme.accentColor
            }
        }()

        Button {
            viewModel.sidebarFilter = mode
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                if badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 24)
            .foregroundColor(isSelected ? accent : theme.mutedFgColor)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? accent.opacity(0.16) : theme.elevatedSurfaceColor.opacity(0.7))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(isSelected ? accent.opacity(0.35) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Filter: \(mode.displayName)")
    }

    private func nestingMenu(theme: AppTheme) -> some View {
        Menu {
            Text("Sidebar Grouping")
            Button("Project ▸ Agent State") {
                viewModel.settings.groupingConfig.primary = .project
                viewModel.settings.groupingConfig.secondary = .agentState
                viewModel.applySettingsChange()
            }
            Button("Agent State ▸ Project") {
                viewModel.settings.groupingConfig.primary = .agentState
                viewModel.settings.groupingConfig.secondary = .project
                viewModel.applySettingsChange()
            }
            Button("Project Only") {
                viewModel.settings.groupingConfig.primary = .project
                viewModel.settings.groupingConfig.secondary = .none
                viewModel.applySettingsChange()
            }
            Button("Agent State Only") {
                viewModel.settings.groupingConfig.primary = .agentState
                viewModel.settings.groupingConfig.secondary = .none
                viewModel.applySettingsChange()
            }
            Button("Flat List") {
                viewModel.settings.groupingConfig.primary = .none
                viewModel.settings.groupingConfig.secondary = .none
                viewModel.applySettingsChange()
            }
        } label: {
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: 11.5))
                .foregroundColor(theme.mutedFgColor)
                .frame(width: 26, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(theme.elevatedSurfaceColor.opacity(0.7))
                )
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Grouping: \(viewModel.settings.groupingConfig.presetLabel)")
    }

    private func emptySidebarState(theme: AppTheme) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "tray")
                .font(.system(size: 20))
                .foregroundColor(theme.subtleFgColor)
            Text("No matching tabs")
                .font(.system(size: 11.5))
                .foregroundColor(theme.mutedFgColor)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }

    @ViewBuilder
    fileprivate func tabRow(_ tab: TerminalTab, theme: AppTheme, indent: CGFloat) -> some View {
        SidebarTabRowView(
            tab: tab,
            indent: indent,
            viewModel: viewModel,
            renamingTabID: $renamingTabID,
            renameDraft: $renameDraft
        )
    }
}

private struct SidebarGroupSectionView: View {
    let group: SidebarGroupNode
    let depth: Int
    @Binding var collapsedGroupIDs: Set<String>
    @ObservedObject var viewModel: WorkspaceViewModel
    @Binding var renamingTabID: UUID?
    @Binding var renameDraft: String

    private var isCollapsed: Bool {
        collapsedGroupIDs.contains(group.id)
    }

    var body: some View {
        let theme = viewModel.activeTheme
        let indent = CGFloat(depth * 10)

        VStack(alignment: .leading, spacing: 2) {
            Button {
                if isCollapsed {
                    collapsedGroupIDs.remove(group.id)
                } else {
                    collapsedGroupIDs.insert(group.id)
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(theme.subtleFgColor)
                        .frame(width: 10)

                    groupIcon(theme: theme)

                    Text(group.title)
                        .font(.system(size: depth == 0 ? 11.5 : 11, weight: .semibold))
                        .foregroundColor(depth == 0 ? theme.fgColor : theme.mutedFgColor)
                        .lineLimit(1)

                    if let branch = group.gitBranch, !branch.isEmpty {
                        HStack(spacing: 2) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.system(size: 8.5))
                            Text(branch)
                                .font(.system(size: 9.5, weight: .medium))
                                .lineLimit(1)
                            if group.gitDirtyCount > 0 {
                                Text("*\(group.gitDirtyCount)")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(Color(hex: "#F59E0B"))
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .foregroundColor(theme.mutedFgColor)
                        .background(Capsule().fill(theme.elevatedSurfaceColor))
                    }

                    if case .project(let path) = group.kind,
                       viewModel.runningCount(forProject: path) > 0 {
                        Button {
                            if let running = viewModel.runnerStates.values.first(where: {
                                $0.command.projectDirectory == path && $0.status == .running
                            }) {
                                viewModel.selectedRunnerID = running.id
                            }
                            viewModel.isRunnerDrawerOpen = true
                        } label: {
                            Image(systemName: "play.fill")
                                .font(.system(size: 8))
                                .foregroundColor(Color(hex: "#22C55E"))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color(hex: "#22C55E").opacity(0.16)))
                        }
                        .buttonStyle(.plain)
                        .help("Server running — click to view logs")
                    }

                    Spacer(minLength: 4)

                    if viewModel.settings.groupingConfig.showAgentCounts {
                        Text("\(group.totalTabCount)")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(theme.subtleFgColor)
                    }
                }
                .padding(.leading, 4 + indent)
                .padding(.trailing, 6)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !isCollapsed {
                ForEach(group.children) { child in
                    SidebarGroupSectionView(
                        group: child,
                        depth: depth + 1,
                        collapsedGroupIDs: $collapsedGroupIDs,
                        viewModel: viewModel,
                        renamingTabID: $renamingTabID,
                        renameDraft: $renameDraft
                    )
                }
                ForEach(group.tabs) { tab in
                    SidebarTabRowView(
                        tab: tab,
                        indent: CGFloat((depth + 1) * 10),
                        viewModel: viewModel,
                        renamingTabID: $renamingTabID,
                        renameDraft: $renameDraft
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func groupIcon(theme: AppTheme) -> some View {
        switch group.kind {
        case .project:
            Image(systemName: "folder.fill")
                .font(.system(size: 11))
                .foregroundColor(theme.accentColor)
        case .agentState(let state):
            Circle()
                .fill(Color(hex: state.hexColor))
                .frame(width: 7, height: 7)
        }
    }
}

private struct SidebarTabRowView: View {
    let tab: TerminalTab
    let indent: CGFloat
    @ObservedObject var viewModel: WorkspaceViewModel
    @Binding var renamingTabID: UUID?
    @Binding var renameDraft: String

    private var isSelected: Bool {
        viewModel.selectedTab?.id == tab.id
    }

    var body: some View {
        let theme = viewModel.activeTheme
        let state = tab.effectiveAgentState
        let kind = tab.effectiveAgentKind

        HStack(spacing: 7) {
            ZStack {
                Circle()
                    .fill(Color(hex: state.hexColor))
                    .frame(width: 8, height: 8)
                if state == .waitingForInput || tab.unreadAttention {
                    Circle()
                        .stroke(Color(hex: AgentState.waitingForInput.hexColor), lineWidth: 1.5)
                        .frame(width: 13, height: 13)
                }
            }
            .frame(width: 14)

            if renamingTabID == tab.id {
                TextField("Tab title", text: $renameDraft, onCommit: {
                    viewModel.renameTab(tab.id, customTitle: renameDraft)
                    renamingTabID = nil
                })
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11.5))
            } else {
                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 5) {
                        Text(tab.displayTitle)
                            .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                            .foregroundColor(isSelected ? theme.fgColor : theme.mutedFgColor)
                            .lineLimit(1)

                        if kind != .none {
                            Text(kind.badgeText)
                                .font(.system(size: 8.5, weight: .bold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .foregroundColor(Color(hex: state.hexColor))
                                .background(
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(Color(hex: state.hexColor).opacity(0.15))
                                )
                        }
                    }

                    HStack(spacing: 6) {
                        Text(tab.focusedPane?.agentStatusDetail ?? state.shortLabel)
                            .font(.system(size: 10))
                            .foregroundColor(theme.subtleFgColor)
                            .lineLimit(1)

                        if tab.paneCount > 1 {
                            Label("\(tab.paneCount)", systemImage: "rectangle.split.2x1")
                                .font(.system(size: 9.5))
                                .foregroundColor(theme.subtleFgColor)
                        }
                    }
                }
            }

            Spacer(minLength: 2)

            Button {
                viewModel.closeTab(tab.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(theme.subtleFgColor)
                    .padding(3)
            }
            .buttonStyle(.plain)
            .opacity(isSelected ? 0.8 : 0.35)
        }
        .padding(.leading, 8 + indent)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isSelected ? theme.accentColor.opacity(0.18) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(isSelected ? theme.accentColor.opacity(0.35) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            viewModel.selectTab(tab.id)
        }
        .contextMenu {
            Button("Rename Tab") {
                renameDraft = tab.displayTitle
                renamingTabID = tab.id
            }
            Button("Duplicate Tab") {
                viewModel.duplicateTab(tab.id)
            }
            Divider()
            Button("Split Right") {
                viewModel.selectTab(tab.id)
                viewModel.splitFocusedPane(orientation: .horizontal)
            }
            Button("Split Down") {
                viewModel.selectTab(tab.id)
                viewModel.splitFocusedPane(orientation: .vertical)
            }
            Divider()
            Button("Reveal Directory in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: tab.rootDirectory)])
            }
            Button("Close Tab", role: .destructive) {
                viewModel.closeTab(tab.id)
            }
        }
    }
}
