import SwiftUI
import SquadCore

struct TerminalWorkspaceView: View {
    @ObservedObject var viewModel: WorkspaceViewModel

    var body: some View {
        let theme = viewModel.activeTheme

        VStack(spacing: 0) {
            workspaceToolbar(theme: theme)

            Divider()
                .overlay(theme.borderColor)

            ZStack(alignment: .topTrailing) {
                if let tab = viewModel.selectedTab {
                    SplitContainerView(tab: tab, node: tab.rootSplit, viewModel: viewModel)
                        .id(tab.id)
                } else {
                    emptyWorkspace(theme: theme)
                }

                if viewModel.isTerminalSearchOpen {
                    TerminalSearchBar(viewModel: viewModel)
                        .frame(width: 340)
                        .padding(.top, 10)
                        .padding(.trailing, 14)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if viewModel.isRunnerDrawerOpen {
                Divider()
                    .overlay(theme.borderColor)
                RunnerDrawerView(viewModel: viewModel)
            }
        }
    }

    private func workspaceToolbar(theme: AppTheme) -> some View {
        let sidebarIsHidden = !viewModel.settings.showLeftSidebar || viewModel.isTerminalFocusMode

        return HStack(spacing: 8) {
            if sidebarIsHidden {
                Button {
                    viewModel.toggleSidebar()
                } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13))
                        .foregroundColor(theme.mutedFgColor)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Show Left Sidebar (⌘B)")
            }

            if let tab = viewModel.selectedTab {
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                        .font(.system(size: 11))
                        .foregroundColor(theme.accentColor)
                    Text(abbreviateHome(tab.activeWorkingDirectory))
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundColor(theme.fgColor)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if let branch = tab.gitBranch, !branch.isEmpty {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.system(size: 9.5))
                            Text(branch)
                                .font(.system(size: 10.5, weight: .medium))
                            if tab.gitDirtyCount > 0 {
                                Text("*\(tab.gitDirtyCount)")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(Color(hex: "#F59E0B"))
                            }
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .foregroundColor(theme.mutedFgColor)
                        .background(Capsule().fill(theme.elevatedSurfaceColor))
                    }

                    let state = tab.effectiveAgentState
                    if tab.effectiveAgentKind != .none || state != .none {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color(hex: state.hexColor))
                                .frame(width: 6.5, height: 6.5)
                            Text(state.shortLabel)
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .foregroundColor(Color(hex: state.hexColor))
                        .background(Capsule().fill(Color(hex: state.hexColor).opacity(0.14)))
                        .help("\(tab.effectiveAgentKind.displayName): \(state.displayName)")
                    }
                }
                .allowsHitTesting(false)
            }

            Spacer(minLength: 6)

            HStack(spacing: 5) {
                runnerToolbarControl(theme: theme)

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
                    .foregroundColor(viewModel.totalRunningRunnersCount > 0 ? Color(hex: "#22C55E") : theme.mutedFgColor)
                    .padding(.horizontal, viewModel.totalRunningRunnersCount > 0 ? 6 : 4)
                    .frame(height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(viewModel.totalRunningRunnersCount > 0 ? Color(hex: "#22C55E").opacity(0.12) : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open Services Manager (⌘⇧S)")

                Divider()
                    .frame(height: 14)
                    .overlay(theme.borderColor)
                    .padding(.horizontal, 2)

                Button {
                    viewModel.perform(action: .newSplitRight)
                } label: {
                    Image(systemName: "rectangle.split.2x1")
                        .font(.system(size: 12.5))
                        .foregroundColor(theme.mutedFgColor)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Split Right (⌘D)")

                Button {
                    viewModel.perform(action: .newSplitDown)
                } label: {
                    Image(systemName: "rectangle.split.1x2")
                        .font(.system(size: 12.5))
                        .foregroundColor(theme.mutedFgColor)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Split Down (⌘⇧D)")

                if (viewModel.selectedTab?.paneCount ?? 1) > 1 {
                    Button {
                        viewModel.closeFocusedPaneOrTab()
                    } label: {
                        Image(systemName: "xmark.square")
                            .font(.system(size: 12.5))
                            .foregroundColor(theme.mutedFgColor)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Close Focused Split Pane (⌘W)")
                }

                Button {
                    viewModel.perform(action: .find)
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundColor(viewModel.isTerminalSearchOpen ? theme.accentColor : theme.mutedFgColor)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Find in Terminal (⌘F)")

                Button {
                    viewModel.toggleTerminalFocusMode()
                } label: {
                    Image(systemName: viewModel.isTerminalFocusMode ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 12))
                        .foregroundColor(viewModel.isTerminalFocusMode ? theme.accentColor : theme.mutedFgColor)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(viewModel.isTerminalFocusMode ? "Exit Full-Terminal Mode (⌘⇧F)" : "Full-Terminal Mode (⌘⇧F)")

                Button {
                    viewModel.toggleInspector()
                } label: {
                    Image(systemName: "sidebar.right")
                        .font(.system(size: 13))
                        .foregroundColor((viewModel.settings.showRightInspector && !viewModel.isTerminalFocusMode) ? theme.accentColor : theme.mutedFgColor)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Toggle Right Panel (⌘⇧E)")
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.leading, sidebarIsHidden ? 72 : 12)
        .padding(.trailing, 12)
        .frame(height: 38)
        .background(
            ZStack {
                theme.panelColor.opacity(0.75)
                WindowTitlebarDragView()
            }
        )
    }

    @ViewBuilder
    private func runnerToolbarControl(theme: AppTheme) -> some View {
        let running = viewModel.activeProjectRunningStates
        let commands = viewModel.activeProjectRunCommands

        if let firstRunning = running.first {
            HStack(spacing: 4) {
                Button {
                    viewModel.selectedRunnerID = firstRunning.id
                    viewModel.isRunnerDrawerOpen.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color(hex: "#22C55E"))
                            .frame(width: 6.5, height: 6.5)
                        Text(firstRunning.primaryPortLabel ?? firstRunning.command.name)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    }
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .foregroundColor(Color(hex: "#22C55E"))
                    .background(Capsule().fill(Color(hex: "#22C55E").opacity(0.14)))
                }
                .buttonStyle(.plain)
                .help("Toggle server logs (⌘⇧R)")

                if let urlStr = firstRunning.detectedURLs.first, let url = URL(string: urlStr) {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Image(systemName: "arrow.up.forward.app")
                            .font(.system(size: 11.5))
                            .foregroundColor(Color(hex: "#22C55E"))
                            .frame(width: 20, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Open \(urlStr)")
                }

                Button {
                    viewModel.restartRunner(firstRunning.command)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11))
                        .foregroundColor(theme.mutedFgColor)
                        .frame(width: 20, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Restart \(firstRunning.command.name)")

                Button {
                    viewModel.stopRunner(firstRunning.id)
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 10))
                        .foregroundColor(Color(hex: "#EF4444"))
                        .frame(width: 20, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Stop \(firstRunning.command.name) (⌘⇧X)")
            }
        } else {
            HStack(spacing: 2) {
                Button {
                    viewModel.startPrimaryProjectRunner()
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 11))
                        .foregroundColor(commands.isEmpty ? theme.mutedFgColor : Color(hex: "#22C55E"))
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill((commands.isEmpty ? theme.mutedFgColor : Color(hex: "#22C55E")).opacity(0.14))
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(commands.first.map { "Run \($0.name) (⌘R)" } ?? "Run Project Server (⌘R)")

                Menu {
                    if !commands.isEmpty {
                        ForEach(commands) { cmd in
                            Button {
                                viewModel.startRunner(cmd, openDrawer: true)
                            } label: {
                                Text("\(cmd.name)  (\(cmd.command))")
                            }
                        }
                        Divider()
                    }
                    Button("Open Server Drawer / Add Command...") {
                        viewModel.isRunnerDrawerOpen = true
                    }
                    Button("Open Services Manager (⌘⇧S)") {
                        viewModel.toggleServicesView()
                    }
                    if let dir = viewModel.selectedTab?.rootDirectory {
                        Button("Rescan Project Commands") {
                            viewModel.refreshDetectedRunners(for: dir)
                        }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(theme.mutedFgColor)
                        .frame(width: 14, height: 22)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Choose server command")
            }
        }
    }

    private func emptyWorkspace(theme: AppTheme) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "terminal")
                .font(.system(size: 36))
                .foregroundColor(theme.subtleFgColor)
            Text("No terminal tab selected")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(theme.mutedFgColor)
            Button("New Terminal Tab") {
                viewModel.createTab()
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func abbreviateHome(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}
