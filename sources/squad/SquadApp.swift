import SwiftUI
import AppKit
import SquadCore

@main
struct SquadApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var viewModel: WorkspaceViewModel

    init() {
        if CommandLine.arguments.contains("--self-test") {
            let vm = WorkspaceViewModel(headlessSelfTest: true)
            let output = vm.runSelfTestDiagnostic()
            print(output)
            let ok = output.contains("\"status\" : \"ok\"") || output.contains("\"status\":\"ok\"")
            Foundation.exit(ok ? 0 : 1)
        }
        if CommandLine.arguments.contains("--metrics-test") {
            let vm = WorkspaceViewModel(headlessSelfTest: true)
            print(vm.runMetricsDiagnostic())
            Foundation.exit(0)
        }
        _viewModel = StateObject(wrappedValue: WorkspaceViewModel(headlessSelfTest: false))
    }

    var body: some Scene {
        WindowGroup("Squad") {
            MainWindowView(viewModel: viewModel)
                .frame(minWidth: 980, minHeight: 620)
                .onAppear {
                    appDelegate.viewModel = viewModel
                }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Terminal Tab") {
                    viewModel.perform(action: .newTab)
                }
                .keyboardShortcut("t", modifiers: .command)

                Button("New Tab in Folder...") {
                    viewModel.openNewTabWithFolderPicker()
                }
                .keyboardShortcut("t", modifiers: [.command, .option])

                Divider()

                Button("Split Right") {
                    viewModel.perform(action: .newSplitRight)
                }
                .keyboardShortcut("d", modifiers: .command)

                Button("Split Down") {
                    viewModel.perform(action: .newSplitDown)
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])

                Divider()

                Button("Close Pane / Tab") {
                    viewModel.perform(action: .closeSurface)
                }
                .keyboardShortcut("w", modifiers: .command)
            }

            CommandGroup(replacing: .appSettings) {
                SettingsLink {
                    Text("Settings...")
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandMenu("Agents") {
                Button("Command Palette") {
                    viewModel.perform(action: .toggleCommandPalette)
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("Jump to Waiting Agent") {
                    viewModel.perform(action: .jumpWaitingAgent)
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])

                Divider()

                ForEach(viewModel.settings.subscriptionProfiles.filter(\.isEnabled)) { profile in
                    Button("Launch \(profile.name)") {
                        viewModel.launchSubscriptionProfile(profile)
                    }
                }
            }

            CommandMenu("Run") {
                Button("Services Manager") {
                    viewModel.perform(action: .toggleServicesView)
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])

                Divider()

                Button("Run Project Server") {
                    viewModel.perform(action: .runProject)
                }
                .keyboardShortcut("r", modifiers: .command)

                Button("Toggle Server Logs Drawer") {
                    viewModel.perform(action: .toggleRunnerDrawer)
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])

                Button("Stop Active Server") {
                    viewModel.perform(action: .stopProjectRunner)
                }
                .keyboardShortcut("x", modifiers: [.command, .shift])

                Divider()

                Button("Restart All Running Services") {
                    viewModel.restartAllRunningRunners()
                }
                .disabled(viewModel.allRunningRunners.isEmpty)

                Button("Stop All Services") {
                    viewModel.stopAllRunners()
                }
                .disabled(viewModel.allRunningRunners.isEmpty)
            }

            CommandMenu("View") {
                Button("Toggle Left Sidebar") {
                    viewModel.perform(action: .toggleSidebar)
                }
                .keyboardShortcut("b", modifiers: .command)

                Button("Toggle Right Inspector") {
                    viewModel.perform(action: .toggleInspector)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])

                Button("Toggle Full-Terminal Mode") {
                    viewModel.perform(action: .toggleFullscreenTerminal)
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])

                Button("Toggle Split Pane Zoom") {
                    viewModel.perform(action: .togglePaneZoom)
                }
                .keyboardShortcut(.return, modifiers: [.command, .shift])

                Button("Reload Ghostty Config") {
                    viewModel.perform(action: .reloadConfig)
                }
                .keyboardShortcut(",", modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsWindowView(viewModel: viewModel)
                .frame(minWidth: 820, minHeight: 560)
        }
    }
}
