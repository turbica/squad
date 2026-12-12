import SwiftUI
import AppKit
import SquadCore

struct RunnerDrawerView: View {
    enum Scope: String, CaseIterable, Identifiable {
        case project = "Project"
        case all = "All"

        var id: String { rawValue }
    }

    @ObservedObject var viewModel: WorkspaceViewModel
    @State private var scope: Scope = .project
    @State private var logQuery: String = ""
    @State private var errorsOnly: Bool = false
    @State private var autoScroll: Bool = true
    @State private var editorMode: ServiceCommandEditorSheet.Mode? = nil
    @State private var isResizeHovered: Bool = false
    @State private var dragStartHeight: CGFloat? = nil

    private var visibleCommands: [ProjectRunCommand] {
        var list = (scope == .all) ? viewModel.allKnownRunCommands : viewModel.activeProjectRunCommands
        let existingIDs = Set(list.map(\.id))
        for running in viewModel.allRunningRunners where !existingIDs.contains(running.id) {
            list.append(running.command)
        }
        return list
    }

    private var selectedCommand: ProjectRunCommand? {
        if let selectedID = viewModel.selectedRunnerID,
           let match = visibleCommands.first(where: { $0.id == selectedID }) {
            return match
        }
        if let running = viewModel.activeProjectRunningStates.first ?? viewModel.allRunningRunners.first {
            return running.command
        }
        return visibleCommands.first
    }

    private var selectedState: RunnerRuntimeState? {
        guard let cmd = selectedCommand else { return nil }
        return viewModel.runnerStates[cmd.id]
    }

    var body: some View {
        let theme = viewModel.activeTheme

        VStack(spacing: 0) {
            // Draggable resize handle
            Rectangle()
                .fill(isResizeHovered ? theme.accentColor.opacity(0.6) : theme.borderColor.opacity(0.8))
                .frame(height: 4)
                .contentShape(Rectangle())
                .onHover { hovering in
                    isResizeHovered = hovering
                    if hovering {
                        NSCursor.resizeUpDown.push()
                    } else {
                        NSCursor.pop()
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            if dragStartHeight == nil {
                                dragStartHeight = viewModel.runnerDrawerHeight
                            }
                            let base = dragStartHeight ?? viewModel.runnerDrawerHeight
                            viewModel.runnerDrawerHeight = min(max(base - value.translation.height, 140), 460)
                        }
                        .onEnded { _ in
                            dragStartHeight = nil
                        }
                )

            // Drawer Header
            HStack(spacing: 7) {
                HStack(spacing: 5) {
                    Image(systemName: "server.rack")
                        .font(.system(size: 11))
                        .foregroundColor(theme.accentColor)
                    Text("Servers")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(theme.fgColor)
                }

                // Scope toggle: Project / All
                HStack(spacing: 2) {
                    ForEach(Scope.allCases) { item in
                        let isSelected = (scope == item)
                        Button {
                            scope = item
                        } label: {
                            Text(item.rawValue)
                                .font(.system(size: 9.5, weight: isSelected ? .bold : .medium))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .foregroundColor(isSelected ? theme.accentColor : theme.mutedFgColor)
                                .background(
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(isSelected ? theme.accentColor.opacity(0.16) : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(RoundedRectangle(cornerRadius: 5).fill(theme.elevatedSurfaceColor))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(visibleCommands) { cmd in
                            runnerPill(cmd: cmd, theme: theme)
                        }
                    }
                }

                Button {
                    let dir = viewModel.selectedTab?.rootDirectory ?? viewModel.settings.defaultWorkingDirectory
                    editorMode = .create(defaultDirectory: dir)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(theme.accentColor)
                        .frame(width: 22, height: 22)
                        .background(RoundedRectangle(cornerRadius: 5).fill(theme.accentColor.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .help("Add custom service")

                Spacer(minLength: 4)

                if let cmd = selectedCommand {
                    let isRunning = selectedState?.status == .running

                    if isRunning {
                        Button {
                            viewModel.restartRunner(cmd)
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11))
                                .foregroundColor(theme.mutedFgColor)
                                .frame(width: 22, height: 22)
                        }
                        .buttonStyle(.plain)
                        .help("Restart \(cmd.name)")

                        Button {
                            viewModel.stopRunner(cmd.id)
                        } label: {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 10.5))
                                .foregroundColor(Color(hex: "#EF4444"))
                                .frame(width: 22, height: 22)
                                .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: "#EF4444").opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                        .help("Stop \(cmd.name)")

                        Button {
                            viewModel.forceKillRunner(cmd.id)
                        } label: {
                            Image(systemName: "bolt.slash.fill")
                                .font(.system(size: 10))
                                .foregroundColor(Color(hex: "#F59E0B"))
                                .frame(width: 22, height: 22)
                                .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: "#F59E0B").opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                        .help("Force Kill (SIGKILL)")
                    } else {
                        Button {
                            viewModel.startRunner(cmd, openDrawer: true)
                        } label: {
                            Image(systemName: "play.fill")
                                .font(.system(size: 10.5))
                                .foregroundColor(Color(hex: "#22C55E"))
                                .frame(width: 22, height: 22)
                                .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: "#22C55E").opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                        .help("Start \(cmd.name)")
                    }

                    Button {
                        editorMode = .edit(cmd)
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 10.5))
                            .foregroundColor(theme.mutedFgColor)
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
                    .help("Edit service command & env")

                    if !cmd.isAutoDetected {
                        Button {
                            viewModel.deleteCustomRunCommand(cmd.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10.5))
                                .foregroundColor(theme.subtleFgColor)
                                .frame(width: 22, height: 22)
                        }
                        .buttonStyle(.plain)
                        .help("Delete custom command")
                    }
                }

                if viewModel.totalRunningRunnersCount > 1 {
                    Button {
                        viewModel.stopAllRunners()
                    } label: {
                        Text("Stop All")
                            .font(.system(size: 9.5, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .foregroundColor(Color(hex: "#EF4444"))
                            .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: "#EF4444").opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                    .help("Stop all running services")
                }

                Button {
                    viewModel.toggleServicesView(selecting: selectedCommand?.id)
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 10.5))
                        .foregroundColor(theme.accentColor)
                        .frame(width: 22, height: 22)
                        .background(RoundedRectangle(cornerRadius: 5).fill(theme.accentColor.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .help("Open Full Services Manager (⌘⇧S)")

                Button {
                    viewModel.isRunnerDrawerOpen = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(theme.mutedFgColor)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Hide Server Logs (⌘⇧R)")
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(theme.panelColor)

            if let cmd = selectedCommand {
                Divider().overlay(theme.borderColor)
                subControlBar(cmd: cmd, theme: theme)
            }

            Divider().overlay(theme.borderColor)

            // Log Stream
            if let cmd = selectedCommand {
                let rawLines = selectedState?.logLines ?? []
                let filteredLines = RunnerLogFilter.filter(lines: rawLines, query: logQuery, errorsOnly: errorsOnly)
                if rawLines.isEmpty {
                    VStack(spacing: 6) {
                        Text("\(cmd.name) — \(cmd.command)")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundColor(theme.mutedFgColor)
                        Button("Start Server") {
                            viewModel.startRunner(cmd, openDrawer: true)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.bgColor)
                } else if filteredLines.isEmpty {
                    VStack(spacing: 4) {
                        Text("No log lines match the filter.")
                            .font(.system(size: 11.5))
                            .foregroundColor(theme.mutedFgColor)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.bgColor)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 2) {
                                ForEach(filteredLines) { entry in
                                    HStack(alignment: .top, spacing: 6) {
                                        Text("\(entry.lineNumber)")
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundColor(theme.subtleFgColor)
                                            .frame(width: 32, alignment: .trailing)
                                        Text(entry.text)
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundColor(lineColor(entry.text, theme: theme))
                                            .textSelection(.enabled)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .id(entry.id)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                        }
                        .background(theme.bgColor)
                        .onChange(of: filteredLines.last?.id) {
                            if autoScroll, let lastID = filteredLines.last?.id {
                                proxy.scrollTo(lastID, anchor: .bottom)
                            }
                        }
                    }
                }
            } else {
                VStack(spacing: 8) {
                    Text("No run commands detected for this project.")
                        .font(.system(size: 12))
                        .foregroundColor(theme.mutedFgColor)
                    Button("Add Run Command") {
                        let dir = viewModel.selectedTab?.rootDirectory ?? viewModel.settings.defaultWorkingDirectory
                        editorMode = .create(defaultDirectory: dir)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.bgColor)
            }
        }
        .frame(height: viewModel.runnerDrawerHeight)
        .sheet(item: $editorMode) { mode in
            ServiceCommandEditorSheet(mode: mode, viewModel: viewModel)
        }
    }

    private func subControlBar(cmd: ProjectRunCommand, theme: AppTheme) -> some View {
        let state = selectedState
        let rawCount = state?.logLines.count ?? 0

        return HStack(spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 9.5))
                    .foregroundColor(theme.subtleFgColor)
                TextField("Filter logs...", text: $logQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 10.5))
                if !logQuery.isEmpty {
                    Button {
                        logQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 9.5))
                            .foregroundColor(theme.subtleFgColor)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .frame(width: 170)
            .background(RoundedRectangle(cornerRadius: 5).fill(theme.elevatedSurfaceColor))

            Button {
                errorsOnly.toggle()
            } label: {
                Text("Errors")
                    .font(.system(size: 9.5, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .foregroundColor(errorsOnly ? Color(hex: "#EF4444") : theme.mutedFgColor)
                    .background(
                        RoundedRectangle(cornerRadius: 5)
                            .fill(errorsOnly ? Color(hex: "#EF4444").opacity(0.16) : theme.elevatedSurfaceColor)
                    )
            }
            .buttonStyle(.plain)

            if let pid = state?.pid, state?.status == .running {
                Text("PID \(pid)")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundColor(theme.subtleFgColor)
            }

            if let st = state, st.startedAt != nil {
                ServiceUptimeBadge(state: st, theme: theme)
            }

            if let urls = state?.detectedURLs, !urls.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(urls, id: \.self) { urlStr in
                            Button {
                                if let url = URL(string: urlStr) {
                                    NSWorkspace.shared.open(url)
                                }
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "globe")
                                        .font(.system(size: 9))
                                    Text(URL(string: urlStr)?.port.map { ":\($0)" } ?? urlStr)
                                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .foregroundColor(Color(hex: "#22C55E"))
                                .background(Capsule().fill(Color(hex: "#22C55E").opacity(0.14)))
                            }
                            .buttonStyle(.plain)
                            .help("Open \(urlStr)")
                        }
                    }
                }
            }

            Spacer(minLength: 4)

            Text("\(rawCount) lines")
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundColor(theme.subtleFgColor)

            Button {
                autoScroll.toggle()
            } label: {
                Image(systemName: "arrow.down.to.line")
                    .font(.system(size: 10))
                    .foregroundColor(autoScroll ? theme.accentColor : theme.mutedFgColor)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .help(autoScroll ? "Auto-scroll enabled" : "Auto-scroll paused")

            Button {
                viewModel.clearRunnerLogs(cmd.id)
            } label: {
                Image(systemName: "eraser")
                    .font(.system(size: 10))
                    .foregroundColor(theme.mutedFgColor)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .help("Clear logs")

            Button {
                let text = (state?.logLines ?? []).joined(separator: "\n")
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                viewModel.showBanner("Copied logs")
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 10))
                    .foregroundColor(theme.mutedFgColor)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .help("Copy logs")
        }
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(theme.panelColor.opacity(0.55))
    }

    private func runnerPill(cmd: ProjectRunCommand, theme: AppTheme) -> some View {
        let state = viewModel.runnerStates[cmd.id]
        let status = state?.status ?? .stopped
        let isSelected = selectedCommand?.id == cmd.id

        return Button {
            viewModel.selectedRunnerID = cmd.id
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(Color(hex: status.hexColor))
                    .frame(width: 6.5, height: 6.5)
                if scope == .all {
                    Text("\(cmd.projectName):")
                        .font(.system(size: 9.5, weight: .regular))
                        .foregroundColor(theme.subtleFgColor)
                }
                Text(cmd.name)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(isSelected ? theme.fgColor : theme.mutedFgColor)
                if let port = state?.primaryPortLabel, status == .running {
                    Text(port)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(hex: "#22C55E"))
                }
            }
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? theme.accentColor.opacity(0.18) : theme.elevatedSurfaceColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(isSelected ? theme.accentColor.opacity(0.4) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help("\(cmd.command) (\(cmd.projectDirectory))")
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
}
