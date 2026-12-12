import SwiftUI
import AppKit
import SquadCore

struct ServicesDashboardView: View {
    enum StatusFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case running = "Running"
        case stopped = "Stopped"
        case failed = "Failed"

        var id: String { rawValue }
    }

    @ObservedObject var viewModel: WorkspaceViewModel
    @State private var statusFilter: StatusFilter = .all
    @State private var searchQuery: String = ""
    @State private var logSearchQuery: String = ""
    @State private var errorsOnlyLogs: Bool = false
    @State private var autoScrollLogs: Bool = true
    @State private var wrapLogs: Bool = true
    @State private var editorMode: ServiceCommandEditorSheet.Mode? = nil

    private var selectedCommand: ProjectRunCommand? {
        let all = viewModel.allKnownRunCommands
        if let selectedID = viewModel.selectedRunnerID,
           let match = all.first(where: { $0.id == selectedID }) {
            return match
        }
        if let firstRunning = viewModel.allRunningRunners.first {
            return firstRunning.command
        }
        return all.first
    }

    private var selectedState: RunnerRuntimeState? {
        guard let cmd = selectedCommand else { return nil }
        return viewModel.runnerStates[cmd.id]
    }

    private var filteredGroups: [WorkspaceViewModel.ServiceProjectGroup] {
        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return viewModel.allServiceProjectGroups.compactMap { group in
            let cmds = group.commands.filter { cmd in
                let st = viewModel.runnerStates[cmd.id]
                let status = st?.status ?? .stopped
                switch statusFilter {
                case .all: break
                case .running: if status != .running { return false }
                case .stopped: if status != .stopped { return false }
                case .failed: if status != .failed { return false }
                }
                if needle.isEmpty { return true }
                if cmd.name.localizedCaseInsensitiveContains(needle)
                    || cmd.command.localizedCaseInsensitiveContains(needle)
                    || group.projectName.localizedCaseInsensitiveContains(needle)
                    || group.directory.localizedCaseInsensitiveContains(needle) {
                    return true
                }
                if let urls = st?.detectedURLs, urls.contains(where: { $0.localizedCaseInsensitiveContains(needle) }) {
                    return true
                }
                return false
            }
            if cmds.isEmpty {
                return nil
            }
            return WorkspaceViewModel.ServiceProjectGroup(
                id: group.id,
                projectName: group.projectName,
                directory: group.directory,
                commands: cmds,
                runningCount: cmds.filter { viewModel.runnerStates[$0.id]?.status == .running }.count,
                failedCount: cmds.filter { viewModel.runnerStates[$0.id]?.status == .failed }.count
            )
        }
    }

    var body: some View {
        let theme = viewModel.activeTheme

        VStack(spacing: 0) {
            topHeaderBar(theme: theme)

            Divider().overlay(theme.borderColor)

            filterControlStrip(theme: theme)

            Divider().overlay(theme.borderColor)

            HStack(spacing: 0) {
                servicesListColumn(theme: theme)
                    .frame(width: 300)
                    .background(theme.panelColor.opacity(0.45))

                Divider().overlay(theme.borderColor)

                serviceDetailColumn(theme: theme)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(theme.bgColor)
        .sheet(item: $editorMode) { mode in
            ServiceCommandEditorSheet(mode: mode, viewModel: viewModel)
        }
    }

    // MARK: - Top Header Bar

    private func topHeaderBar(theme: AppTheme) -> some View {
        let sidebarIsHidden = !viewModel.settings.showLeftSidebar || viewModel.isTerminalFocusMode
        let runningTotal = viewModel.totalRunningRunnersCount
        let failedTotal = viewModel.totalFailedRunnersCount
        let totalCount = viewModel.allKnownRunCommands.count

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

            HStack(spacing: 6) {
                Image(systemName: "server.rack")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(theme.accentColor)
                Text("Services Manager")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(theme.fgColor)
                    .lineLimit(1)

                if runningTotal > 0 {
                    statusPill(label: "\(runningTotal) running", hex: "#22C55E")
                }
                if failedTotal > 0 {
                    statusPill(label: "\(failedTotal) failed", hex: "#EF4444")
                }
                Text("\(totalCount) total")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(theme.subtleFgColor)
                    .lineLimit(1)
            }
            .allowsHitTesting(false)

            Spacer(minLength: 6)

            HStack(spacing: 6) {
                Button {
                    let dir = viewModel.selectedTab?.rootDirectory ?? viewModel.settings.defaultWorkingDirectory
                    editorMode = .create(defaultDirectory: dir)
                } label: {
                    Label("New", systemImage: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .foregroundColor(theme.accentColor)
                        .background(RoundedRectangle(cornerRadius: 6).fill(theme.accentColor.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .help("Create custom service")

                Button {
                    viewModel.rescanAllProjectRunners()
                    viewModel.showBanner("Rescanned project commands")
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11.5))
                        .foregroundColor(theme.mutedFgColor)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Rescan all projects for commands")

                if runningTotal > 0 {
                    Button {
                        viewModel.restartAllRunningRunners()
                    } label: {
                        Label("Restart All", systemImage: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .foregroundColor(theme.fgColor)
                            .background(RoundedRectangle(cornerRadius: 6).fill(theme.elevatedSurfaceColor))
                    }
                    .buttonStyle(.plain)
                    .help("Restart all running services")

                    Button {
                        viewModel.stopAllRunners()
                    } label: {
                        Label("Stop All", systemImage: "stop.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .foregroundColor(Color(hex: "#EF4444"))
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: "#EF4444").opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                    .help("Stop all running services")
                }

                Divider()
                    .frame(height: 14)
                    .overlay(theme.borderColor)
                    .padding(.horizontal, 2)

                Button {
                    viewModel.toggleServicesView()
                } label: {
                    Label("Terminal", systemImage: "terminal")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .foregroundColor(theme.fgColor)
                        .background(RoundedRectangle(cornerRadius: 6).fill(theme.elevatedSurfaceColor))
                }
                .buttonStyle(.plain)
                .help("Return to Terminal (⌘⇧S)")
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

    private func filterControlStrip(theme: AppTheme) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(StatusFilter.allCases) { filter in
                    let isSelected = (statusFilter == filter)
                    Button {
                        statusFilter = filter
                    } label: {
                        Text(filter.rawValue)
                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .foregroundColor(isSelected ? theme.accentColor : theme.mutedFgColor)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(isSelected ? theme.accentColor.opacity(0.16) : theme.elevatedSurfaceColor)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundColor(theme.subtleFgColor)
                TextField("Filter services, commands, projects, or ports...", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundColor(theme.fgColor)
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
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
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(theme.panelColor.opacity(0.4))
    }

    // MARK: - Left Services List

    private func servicesListColumn(theme: AppTheme) -> some View {
        let groups = filteredGroups

        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if groups.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "server.rack")
                            .font(.system(size: 24))
                            .foregroundColor(theme.subtleFgColor)
                        Text("No services match the current filter.")
                            .font(.system(size: 12))
                            .foregroundColor(theme.mutedFgColor)
                        Button("Create Service") {
                            let dir = viewModel.selectedTab?.rootDirectory ?? viewModel.settings.defaultWorkingDirectory
                            editorMode = .create(defaultDirectory: dir)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                } else {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            projectSectionHeader(group: group, theme: theme)
                            ForEach(group.commands) { cmd in
                                serviceRow(cmd: cmd, theme: theme)
                            }
                        }
                    }
                }
            }
            .padding(10)
        }
    }

    private func projectSectionHeader(group: WorkspaceViewModel.ServiceProjectGroup, theme: AppTheme) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "folder.fill")
                .font(.system(size: 10))
                .foregroundColor(theme.accentColor)
            Text(group.projectName)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(theme.fgColor)
                .lineLimit(1)
            if group.runningCount > 0 {
                Text("\(group.runningCount)")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .foregroundColor(Color(hex: "#22C55E"))
                    .background(Capsule().fill(Color(hex: "#22C55E").opacity(0.15)))
            }
            Spacer()
            Button {
                editorMode = .create(defaultDirectory: group.directory)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(theme.mutedFgColor)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Add service in \(group.projectName)")

            Button {
                viewModel.refreshDetectedRunners(for: group.directory)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 9.5))
                    .foregroundColor(theme.subtleFgColor)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Rescan \(group.projectName)")
        }
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }

    private func serviceRow(cmd: ProjectRunCommand, theme: AppTheme) -> some View {
        let state = viewModel.runnerStates[cmd.id]
        let status = state?.status ?? .stopped
        let isSelected = selectedCommand?.id == cmd.id
        let isRunning = status == .running

        return HStack(spacing: 8) {
            Circle()
                .fill(Color(hex: status.hexColor))
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(cmd.name)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundColor(theme.fgColor)
                        .lineLimit(1)
                    if cmd.isPinnedPrimary {
                        Image(systemName: "star.fill")
                            .font(.system(size: 8.5))
                            .foregroundColor(Color(hex: "#F59E0B"))
                    }
                    Text(cmd.isAutoDetected ? "AUTO" : "CUSTOM")
                        .font(.system(size: 8, weight: .bold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .foregroundColor(cmd.isAutoDetected ? theme.subtleFgColor : theme.accentColor)
                        .background(
                            RoundedRectangle(cornerRadius: 3)
                                .fill((cmd.isAutoDetected ? theme.subtleFgColor : theme.accentColor).opacity(0.14))
                        )
                }

                HStack(spacing: 6) {
                    Text(cmd.command)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(theme.mutedFgColor)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if let port = state?.primaryPortLabel, isRunning {
                        Text(port)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundColor(Color(hex: "#22C55E"))
                    }
                    if let pid = state?.pid, isRunning {
                        Text("PID \(pid)")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundColor(theme.subtleFgColor)
                    }
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 4) {
                if isRunning {
                    Button {
                        viewModel.restartRunner(cmd)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10))
                            .foregroundColor(theme.mutedFgColor)
                            .frame(width: 20, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Restart")

                    Button {
                        viewModel.stopRunner(cmd.id)
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 9.5))
                            .foregroundColor(Color(hex: "#EF4444"))
                            .frame(width: 20, height: 20)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: "#EF4444").opacity(0.14)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Stop")
                } else {
                    Button {
                        viewModel.startRunner(cmd, openDrawer: false)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 9.5))
                            .foregroundColor(Color(hex: "#22C55E"))
                            .frame(width: 20, height: 20)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: "#22C55E").opacity(0.14)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Start")
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6.5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isSelected ? theme.accentColor.opacity(0.16) : theme.elevatedSurfaceColor.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(isSelected ? theme.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            viewModel.selectedRunnerID = cmd.id
        }
    }

    // MARK: - Right Inspector + Pro Log Console

    @ViewBuilder
    private func serviceDetailColumn(theme: AppTheme) -> some View {
        if let cmd = selectedCommand {
            let state = selectedState
            let filteredLines = RunnerLogFilter.filter(
                lines: state?.logLines ?? [],
                query: logSearchQuery,
                errorsOnly: errorsOnlyLogs
            )

            VStack(spacing: 0) {
                serviceOverviewHeader(cmd: cmd, state: state, theme: theme)
                Divider().overlay(theme.borderColor)
                serviceLogToolbar(cmd: cmd, state: state, filteredLines: filteredLines, theme: theme)
                Divider().overlay(theme.borderColor)
                serviceLogContent(cmd: cmd, state: state, filteredLines: filteredLines, theme: theme)
            }
        } else {
            VStack(spacing: 12) {
                Image(systemName: "server.rack")
                    .font(.system(size: 36))
                    .foregroundColor(theme.subtleFgColor)
                Text("Select or create a service to manage")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(theme.mutedFgColor)
                Button("New Service") {
                    let dir = viewModel.selectedTab?.rootDirectory ?? viewModel.settings.defaultWorkingDirectory
                    editorMode = .create(defaultDirectory: dir)
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.bgColor)
        }
    }

    private func serviceOverviewHeader(cmd: ProjectRunCommand, state: RunnerRuntimeState?, theme: AppTheme) -> some View {
        let status = state?.status ?? .stopped
        let isRunning = (status == .running)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Text(cmd.name)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(theme.fgColor)
                        statusPill(label: status.displayName, hex: status.hexColor)

                        if let pid = state?.pid, isRunning {
                            Text("PID \(pid)")
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .foregroundColor(theme.mutedFgColor)
                                .background(RoundedRectangle(cornerRadius: 5).fill(theme.elevatedSurfaceColor))
                        }

                        if let st = state, st.startedAt != nil {
                            ServiceUptimeBadge(state: st, theme: theme)
                        }

                        if let code = state?.lastExitCode, !isRunning {
                            Text("Exit \(code)")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .foregroundColor(code == 0 ? theme.mutedFgColor : Color(hex: "#EF4444"))
                                .background(RoundedRectangle(cornerRadius: 5).fill(theme.elevatedSurfaceColor))
                        }
                    }

                    HStack(spacing: 6) {
                        Image(systemName: "folder")
                            .font(.system(size: 10.5))
                            .foregroundColor(theme.accentColor)
                        Text(abbreviateHome(cmd.projectDirectory))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(theme.mutedFgColor)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Button("Terminal") {
                            viewModel.openTerminalInProject(cmd.projectDirectory)
                        }
                        .font(.system(size: 10.5, weight: .medium))
                        .buttonStyle(.borderless)

                        Button("Finder") {
                            viewModel.revealDirectoryInFinder(cmd.projectDirectory)
                        }
                        .font(.system(size: 10.5, weight: .medium))
                        .buttonStyle(.borderless)
                    }
                }

                Spacer()
            }

            HStack(spacing: 8) {
                Text("$ \(cmd.command)")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(theme.fgColor)
                    .textSelection(.enabled)
                    .lineLimit(2)
                Spacer()
                if !cmd.environment.isEmpty {
                    Text("\(cmd.environment.count) env var(s)")
                        .font(.system(size: 10, weight: .medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .foregroundColor(theme.accentColor)
                        .background(Capsule().fill(theme.accentColor.opacity(0.14)))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(theme.elevatedSurfaceColor))

            serviceActionButtons(cmd: cmd, state: state, isRunning: isRunning, theme: theme)

            if let urls = state?.detectedURLs, !urls.isEmpty {
                serviceDetectedURLsRow(urls: urls)
            }
        }
        .padding(14)
        .background(theme.panelColor.opacity(0.65))
    }

    private func serviceActionButtons(cmd: ProjectRunCommand, state: RunnerRuntimeState?, isRunning: Bool, theme: AppTheme) -> some View {
        HStack(spacing: 6) {
            if isRunning {
                Button {
                    viewModel.stopRunner(cmd.id)
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                }
                .buttonStyle(.bordered)
                .tint(Color(hex: "#EF4444"))
                .controlSize(.small)

                Button {
                    viewModel.forceKillRunner(cmd.id)
                } label: {
                    Label("Force Kill", systemImage: "bolt.slash.fill")
                }
                .buttonStyle(.bordered)
                .tint(Color(hex: "#F59E0B"))
                .controlSize(.small)
                .help("Send SIGKILL immediately to process group")

                Button {
                    viewModel.restartRunner(cmd)
                } label: {
                    Label("Restart", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } else {
                Button {
                    viewModel.startRunner(cmd, openDrawer: false)
                } label: {
                    Label("Start Service", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(hex: "#22C55E"))
                .controlSize(.small)
            }

            Divider().frame(height: 16).overlay(theme.borderColor)

            Button {
                editorMode = .edit(cmd)
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            if !cmd.isPinnedPrimary {
                Button {
                    viewModel.pinPrimaryRunCommand(cmd)
                } label: {
                    Label("Pin Primary", systemImage: "star")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Button {
                viewModel.duplicateRunCommand(cmd)
            } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

            if !cmd.isAutoDetected {
                Button {
                    viewModel.deleteCustomRunCommand(cmd.id)
                } label: {
                    Label("Delete", systemImage: "trash")
                        .foregroundColor(Color(hex: "#EF4444"))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } else if !isRunning && state != nil {
                Button("Clear History") {
                    viewModel.removeRunnerHistory(cmd.id)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    private func serviceDetectedURLsRow(urls: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(urls, id: \.self) { urlStr in
                    HStack(spacing: 4) {
                        Button {
                            if let url = URL(string: urlStr) {
                                NSWorkspace.shared.open(url)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "globe")
                                    .font(.system(size: 10))
                                Text(urlStr)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            }
                        }
                        .buttonStyle(.plain)

                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(urlStr, forType: .string)
                            viewModel.showBanner("Copied \(urlStr)")
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 9.5))
                                .opacity(0.75)
                        }
                        .buttonStyle(.plain)
                        .help("Copy URL")
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .foregroundColor(Color(hex: "#22C55E"))
                    .background(Capsule().fill(Color(hex: "#22C55E").opacity(0.14)))
                }
            }
        }
    }

    private func serviceLogToolbar(cmd: ProjectRunCommand, state: RunnerRuntimeState?, filteredLines: [FilteredLogLine], theme: AppTheme) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10.5))
                    .foregroundColor(theme.subtleFgColor)
                TextField("Search logs...", text: $logSearchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                if !logSearchQuery.isEmpty {
                    Button {
                        logSearchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10.5))
                            .foregroundColor(theme.subtleFgColor)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .frame(maxWidth: 240)
            .background(RoundedRectangle(cornerRadius: 6).fill(theme.elevatedSurfaceColor))

            Button {
                errorsOnlyLogs.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                    Text("Errors")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .foregroundColor(errorsOnlyLogs ? Color(hex: "#EF4444") : theme.mutedFgColor)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(errorsOnlyLogs ? Color(hex: "#EF4444").opacity(0.16) : theme.elevatedSurfaceColor)
                )
            }
            .buttonStyle(.plain)

            Spacer()

            Text("\(filteredLines.count)/\(state?.logLines.count ?? 0) lines")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundColor(theme.subtleFgColor)

            Button {
                autoScrollLogs.toggle()
            } label: {
                Image(systemName: "arrow.down.to.line")
                    .font(.system(size: 11))
                    .foregroundColor(autoScrollLogs ? theme.accentColor : theme.mutedFgColor)
                    .frame(width: 22, height: 22)
                    .background(RoundedRectangle(cornerRadius: 5).fill(autoScrollLogs ? theme.accentColor.opacity(0.15) : Color.clear))
            }
            .buttonStyle(.plain)
            .help(autoScrollLogs ? "Auto-scroll enabled" : "Auto-scroll paused")

            Button {
                wrapLogs.toggle()
            } label: {
                Image(systemName: "text.word.spacing")
                    .font(.system(size: 11))
                    .foregroundColor(wrapLogs ? theme.accentColor : theme.mutedFgColor)
                    .frame(width: 22, height: 22)
                    .background(RoundedRectangle(cornerRadius: 5).fill(wrapLogs ? theme.accentColor.opacity(0.15) : Color.clear))
            }
            .buttonStyle(.plain)
            .help("Toggle line wrapping")

            Button {
                let text = filteredLines.map(\.text).joined(separator: "\n")
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                viewModel.showBanner("Copied \(filteredLines.count) log line(s)")
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 10.5))
                    .foregroundColor(theme.mutedFgColor)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help("Copy visible logs")

            Button {
                viewModel.clearRunnerLogs(cmd.id)
            } label: {
                Image(systemName: "eraser")
                    .font(.system(size: 11))
                    .foregroundColor(theme.mutedFgColor)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help("Clear logs")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(theme.panelColor.opacity(0.35))
    }

    @ViewBuilder
    private func serviceLogContent(cmd: ProjectRunCommand, state: RunnerRuntimeState?, filteredLines: [FilteredLogLine], theme: AppTheme) -> some View {
        if filteredLines.isEmpty {
            VStack(spacing: 8) {
                Text(state == nil ? "Service has not been started yet." : "No log lines match the active filter.")
                    .font(.system(size: 12))
                    .foregroundColor(theme.mutedFgColor)
                if state == nil {
                    Button("Start \(cmd.name)") {
                        viewModel.startRunner(cmd, openDrawer: false)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.bgColor)
        } else {
            logScrollView(filteredLines: filteredLines, theme: theme)
        }
    }

    @ViewBuilder
    private func logScrollView(filteredLines: [FilteredLogLine], theme: AppTheme) -> some View {
        ScrollViewReader { proxy in
            let content = LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(filteredLines) { entry in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(entry.lineNumber)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(theme.subtleFgColor)
                            .frame(width: 40, alignment: .trailing)

                        Text(entry.text)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundColor(lineColor(entry.text, theme: theme))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .id(entry.id)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            Group {
                if wrapLogs {
                    ScrollView(.vertical) {
                        content
                    }
                } else {
                    ScrollView([.vertical, .horizontal]) {
                        content
                    }
                }
            }
            .background(theme.bgColor)
            .onChange(of: filteredLines.last?.id) {
                if autoScrollLogs, let lastID = filteredLines.last?.id {
                    proxy.scrollTo(lastID, anchor: .bottom)
                }
            }
        }
    }

    private func statusPill(label: String, hex: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(Color(hex: hex))
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 10.5, weight: .semibold))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .foregroundColor(Color(hex: hex))
        .background(Capsule().fill(Color(hex: hex).opacity(0.14)))
    }

    private func lineColor(_ line: String, theme: AppTheme) -> Color {
        if RunnerLogFilter.isErrorLine(line) {
            return Color(hex: "#EF4444")
        }
        if RunnerLogFilter.isWarningLine(line) {
            return Color(hex: "#F59E0B")
        }
        if line.hasPrefix("$ ") || line.contains("http://localhost") || line.contains("http://127.0.0.1") {
            return theme.accentColor
        }
        return theme.fgColor
    }

    private func abbreviateHome(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}

struct ServiceUptimeBadge: View {
    let state: RunnerRuntimeState
    let theme: AppTheme

    var body: some View {
        if state.status == .running {
            TimelineView(.periodic(from: .now, by: 1.0)) { context in
                if let label = state.formattedUptime(now: context.date) {
                    badgeView(label)
                }
            }
        } else if let label = state.formattedUptime() {
            badgeView(label)
        }
    }

    private func badgeView(_ text: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "clock")
                .font(.system(size: 9))
            Text(text)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .foregroundColor(theme.mutedFgColor)
        .background(RoundedRectangle(cornerRadius: 5).fill(theme.elevatedSurfaceColor))
    }
}
