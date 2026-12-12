import SwiftUI
import AppKit
import SquadCore

struct ServiceCommandEditorSheet: View {
    enum Mode: Identifiable {
        case create(defaultDirectory: String)
        case edit(ProjectRunCommand)

        var id: String {
            switch self {
            case .create(let dir): return "create:\(dir)"
            case .edit(let cmd): return "edit:\(cmd.id.uuidString)"
            }
        }
    }

    private struct EnvDraft: Identifiable {
        let id = UUID()
        var key: String
        var value: String
    }

    let mode: Mode
    @ObservedObject var viewModel: WorkspaceViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var command: String = ""
    @State private var directory: String = ""
    @State private var isPinnedPrimary: Bool = false
    @State private var envVars: [EnvDraft] = []
    @State private var existingID: UUID? = nil

    var body: some View {
        let theme = viewModel.activeTheme

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: existingID == nil ? "plus.circle.fill" : "slider.horizontal.3")
                    .font(.system(size: 15))
                    .foregroundColor(theme.accentColor)
                Text(existingID == nil ? "New Project Service" : "Edit Service")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(theme.fgColor)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(theme.mutedFgColor)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Service Name")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(theme.mutedFgColor)
                    TextField("e.g. Frontend Dev / API Server", text: $name)
                        .textFieldStyle(.roundedBorder)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Command")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(theme.mutedFgColor)
                    TextField("e.g. npm run dev -- --port 3000", text: $command)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Working Directory")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(theme.mutedFgColor)
                    HStack(spacing: 6) {
                        TextField("/path/to/project", text: $directory)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5, design: .monospaced))

                        if !viewModel.allKnownProjectDirectories.isEmpty {
                            Menu {
                                ForEach(viewModel.allKnownProjectDirectories, id: \.self) { dir in
                                    Button(abbreviateHome(dir)) {
                                        directory = dir
                                    }
                                }
                            } label: {
                                Image(systemName: "chevron.down.circle")
                                    .font(.system(size: 13))
                                    .foregroundColor(theme.mutedFgColor)
                                    .frame(width: 24, height: 24)
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .help("Pick known project folder")
                        }

                        Button("Browse...") {
                            pickDirectory()
                        }
                        .controlSize(.small)
                    }
                }

                Toggle("Pin as project primary command (⌘R)", isOn: $isPinnedPrimary)
                    .font(.system(size: 12))

                Divider().overlay(theme.borderColor)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Environment Variables")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(theme.mutedFgColor)
                        Spacer()
                        Button {
                            envVars.append(EnvDraft(key: "", value: ""))
                        } label: {
                            Label("Add Variable", systemImage: "plus")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .buttonStyle(.borderless)
                    }

                    if envVars.isEmpty {
                        Text("Optional KEY=VALUE overrides injected when this service starts.")
                            .font(.system(size: 11))
                            .foregroundColor(theme.subtleFgColor)
                    } else {
                        ScrollView {
                            VStack(spacing: 6) {
                                ForEach($envVars) { $entry in
                                    HStack(spacing: 6) {
                                        TextField("KEY", text: $entry.key)
                                            .textFieldStyle(.roundedBorder)
                                            .font(.system(size: 11, design: .monospaced))
                                            .frame(width: 150)
                                        Text("=")
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundColor(theme.mutedFgColor)
                                        TextField("VALUE", text: $entry.value)
                                            .textFieldStyle(.roundedBorder)
                                            .font(.system(size: 11, design: .monospaced))
                                        Button {
                                            envVars.removeAll { $0.id == entry.id }
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 11))
                                                .foregroundColor(theme.subtleFgColor)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .frame(maxHeight: 130)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                Button("Save") {
                    commit(startImmediately: false)
                }
                .disabled(command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button("Save & Run") {
                    commit(startImmediately: true)
                }
                .buttonStyle(.borderedProminent)
                .disabled(command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(18)
        .frame(width: 500)
        .onAppear {
            loadInitialState()
        }
    }

    private func loadInitialState() {
        switch mode {
        case .create(let defaultDir):
            existingID = nil
            name = ""
            command = ""
            directory = defaultDir
            isPinnedPrimary = false
            envVars = []
        case .edit(let cmd):
            existingID = cmd.id
            name = cmd.name
            command = cmd.command
            directory = cmd.projectDirectory
            isPinnedPrimary = cmd.isPinnedPrimary
            envVars = cmd.environment
                .sorted { $0.key < $1.key }
                .map { EnvDraft(key: $0.key, value: $0.value) }
        }
    }

    private func pickDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Select Service Folder"
        let current = (directory as NSString).expandingTildeInPath
        if FileManager.default.fileExists(atPath: current) {
            panel.directoryURL = URL(fileURLWithPath: current)
        }
        if panel.runModal() == .OK, let url = panel.url {
            directory = url.path
        }
    }

    private func commit(startImmediately: Bool) {
        var envDict: [String: String] = [:]
        for item in envVars {
            let k = item.key.trimmingCharacters(in: .whitespacesAndNewlines)
            if !k.isEmpty {
                envDict[k] = item.value
            }
        }
        let targetDir = directory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? viewModel.settings.defaultWorkingDirectory
            : directory
        let saved = ProjectRunCommand(
            id: existingID ?? UUID(),
            projectDirectory: targetDir,
            name: name,
            command: command,
            environment: envDict,
            isAutoDetected: false,
            isPinnedPrimary: isPinnedPrimary
        )
        viewModel.saveRunCommand(saved, startImmediately: startImmediately)
        dismiss()
    }

    private func abbreviateHome(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}
