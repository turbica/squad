import SwiftUI
import SquadCore

struct CommandPaletteItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let shortcut: String?
    let execute: () -> Void
}

struct CommandPaletteView: View {
    @ObservedObject var viewModel: WorkspaceViewModel
    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @FocusState private var isFocused: Bool

    var body: some View {
        let theme = viewModel.activeTheme
        let items = filteredItems()

        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture {
                    viewModel.isCommandPaletteOpen = false
                }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(theme.accentColor)

                    TextField("Type a command, tab, subscription, or theme...", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .foregroundColor(theme.fgColor)
                        .focused($isFocused)
                        .onChange(of: query) {
                            selectedIndex = 0
                        }
                        .onSubmit {
                            runSelected(items)
                        }

                    Button {
                        viewModel.isCommandPaletteOpen = false
                    } label: {
                        Text("ESC")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .foregroundColor(theme.mutedFgColor)
                            .background(RoundedRectangle(cornerRadius: 4).fill(theme.elevatedSurfaceColor))
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)

                Divider()
                    .overlay(theme.borderColor)

                ScrollView {
                    LazyVStack(spacing: 2) {
                        if items.isEmpty {
                            Text("No matching commands")
                                .font(.system(size: 12.5))
                                .foregroundColor(theme.mutedFgColor)
                                .padding(.vertical, 24)
                        } else {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                HStack(spacing: 10) {
                                    Image(systemName: item.icon)
                                        .font(.system(size: 12.5))
                                        .foregroundColor(index == selectedIndex ? theme.accentColor : theme.mutedFgColor)
                                        .frame(width: 18)

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.title)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundColor(theme.fgColor)
                                        if !item.subtitle.isEmpty {
                                            Text(item.subtitle)
                                                .font(.system(size: 10.5))
                                                .foregroundColor(theme.subtleFgColor)
                                        }
                                    }

                                    Spacer()

                                    if let shortcut = item.shortcut {
                                        Text(shortcut)
                                            .font(.system(size: 11, design: .monospaced))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .foregroundColor(theme.mutedFgColor)
                                            .background(RoundedRectangle(cornerRadius: 4).fill(theme.elevatedSurfaceColor))
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(index == selectedIndex ? theme.accentColor.opacity(0.18) : Color.clear)
                                )
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    item.execute()
                                    viewModel.isCommandPaletteOpen = false
                                }
                            }
                        }
                    }
                    .padding(8)
                }
                .frame(maxHeight: 360)
            }
            .frame(width: 560)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(theme.panelColor)
                    .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(theme.borderColor, lineWidth: 1)
            )
            .padding(.top, 70)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .onAppear {
            isFocused = true
        }
        .onKeyPress(.downArrow) {
            if !items.isEmpty {
                selectedIndex = (selectedIndex + 1) % items.count
            }
            return .handled
        }
        .onKeyPress(.upArrow) {
            if !items.isEmpty {
                selectedIndex = (selectedIndex - 1 + items.count) % items.count
            }
            return .handled
        }
    }

    private func runSelected(_ items: [CommandPaletteItem]) {
        guard !items.isEmpty else { return }
        let idx = min(max(selectedIndex, 0), items.count - 1)
        items[idx].execute()
        viewModel.isCommandPaletteOpen = false
    }

    private func allItems() -> [CommandPaletteItem] {
        var list: [CommandPaletteItem] = []

        // Subscription quick launches
        for profile in viewModel.settings.subscriptionProfiles where profile.isEnabled {
            list.append(CommandPaletteItem(
                id: "launch-\(profile.id.uuidString)",
                title: "Launch \(profile.name)",
                subtitle: "Start \(profile.provider.displayName) session in active project",
                icon: profile.iconName,
                shortcut: nil
            ) {
                viewModel.launchSubscriptionProfile(profile)
            })
        }

        // Project Run Commands
        for cmd in viewModel.activeProjectRunCommands {
            let isRunning = viewModel.runnerStates[cmd.id]?.status == .running
            list.append(CommandPaletteItem(
                id: "runner-\(cmd.id.uuidString)",
                title: isRunning ? "Restart Server: \(cmd.name)" : "Run Server: \(cmd.name)",
                subtitle: cmd.command,
                icon: isRunning ? "arrow.clockwise" : "play.fill",
                shortcut: nil
            ) {
                if isRunning {
                    viewModel.restartRunner(cmd)
                } else {
                    viewModel.startRunner(cmd, openDrawer: true)
                }
            })
        }

        // Core Actions
        let actionEntries: [(KeybindAction, String, String)] = [
            (.toggleServicesView, "Open Services Manager", "server.rack"),
            (.runProject, "Run Project Server", "play.fill"),
            (.toggleRunnerDrawer, "Toggle Server Logs Drawer", "rectangle.bottomthird.inset.filled"),
            (.stopProjectRunner, "Stop Active Project Server", "stop.fill"),
            (.newTab, "New Terminal Tab", "plus.square"),
            (.newSplitRight, "Split Terminal Right", "rectangle.split.2x1"),
            (.newSplitDown, "Split Terminal Down", "rectangle.split.1x2"),
            (.equalizeSplits, "Equalize Splits", "rectangle.3.group"),
            (.jumpWaitingAgent, "Jump to Waiting Agent", "exclamationmark.bubble.fill"),
            (.toggleSidebar, "Toggle Left Sidebar", "sidebar.left"),
            (.toggleInspector, "Toggle Right Inspector", "sidebar.right"),
            (.toggleFullscreenTerminal, "Toggle Full-Terminal Mode", "arrow.up.left.and.arrow.down.right"),
            (.togglePaneZoom, "Zoom / Restore Active Split Pane", "plus.magnifyingglass"),
            (.find, "Find in Terminal", "magnifyingglass"),
            (.reloadConfig, "Reload Ghostty Config", "arrow.clockwise"),
            (.openSettings, "Open Settings", "gearshape"),
            (.closeSurface, "Close Focused Pane / Tab", "xmark.square")
        ]
        for (action, title, icon) in actionEntries {
            let shortcut = viewModel.settings.keybindings.first(where: { $0.action == action && $0.isEnabled })?.trigger.displayShortcut
            list.append(CommandPaletteItem(
                id: "action-\(action.id)",
                title: title,
                subtitle: action.ghosttyString,
                icon: icon,
                shortcut: shortcut
            ) {
                viewModel.perform(action: action)
            })
        }

        // Grouping modes
        let groupings: [(String, GroupingAxis, GroupingAxis)] = [
            ("Group Sidebar: Project ▸ Agent State", .project, .agentState),
            ("Group Sidebar: Agent State ▸ Project", .agentState, .project),
            ("Group Sidebar: Project Only", .project, .none),
            ("Group Sidebar: Agent State Only", .agentState, .none),
            ("Group Sidebar: Flat List", .none, .none)
        ]
        for (label, primary, secondary) in groupings {
            list.append(CommandPaletteItem(
                id: "group-\(primary.rawValue)-\(secondary.rawValue)",
                title: label,
                subtitle: "Sidebar organization",
                icon: "list.bullet.indent",
                shortcut: nil
            ) {
                viewModel.settings.groupingConfig.primary = primary
                viewModel.settings.groupingConfig.secondary = secondary
                viewModel.applySettingsChange()
            })
        }

        if !viewModel.allRunningRunners.isEmpty {
            list.append(CommandPaletteItem(
                id: "runner-restart-all",
                title: "Restart All Running Services (\(viewModel.allRunningRunners.count))",
                subtitle: "Restart every active project server",
                icon: "arrow.clockwise",
                shortcut: nil
            ) {
                viewModel.restartAllRunningRunners()
            })
            list.append(CommandPaletteItem(
                id: "runner-stop-all",
                title: "Stop All Running Services (\(viewModel.allRunningRunners.count))",
                subtitle: "Terminate every background runner process",
                icon: "stop.fill",
                shortcut: nil
            ) {
                viewModel.stopAllRunners()
            })
        }

        // Open Tabs
        for tab in viewModel.tabs {
            list.append(CommandPaletteItem(
                id: "tab-\(tab.id.uuidString)",
                title: "Switch to Tab: \(tab.displayTitle)",
                subtitle: "\(tab.rootDirectory) • \(tab.effectiveAgentState.displayName)",
                icon: "terminal",
                shortcut: nil
            ) {
                viewModel.selectTab(tab.id)
            })
        }

        // Themes
        for theme in viewModel.availableThemes {
            list.append(CommandPaletteItem(
                id: "theme-\(theme.id)",
                title: "Theme: \(theme.name)",
                subtitle: theme.isDark ? "Dark theme" : "Light theme",
                icon: "paintpalette",
                shortcut: nil
            ) {
                viewModel.setTheme(named: theme.name)
            })
        }

        return list
    }

    private func filteredItems() -> [CommandPaletteItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let items = allItems()
        guard !trimmed.isEmpty else { return items }
        return items.filter {
            $0.title.lowercased().contains(trimmed) || $0.subtitle.lowercased().contains(trimmed)
        }
    }
}
