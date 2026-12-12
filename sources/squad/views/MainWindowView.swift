import SwiftUI
import AppKit
import SquadCore

struct MainWindowView: View {
    @ObservedObject var viewModel: WorkspaceViewModel

    var body: some View {
        let theme = viewModel.activeTheme

        ZStack {
            // Base themed background (vibrancy disabled by default for instant rendering)
            Group {
                if viewModel.settings.useWindowVibrancy {
                    VibrancyBackgroundView(isDark: theme.isDark)
                        .overlay(theme.bgColor.opacity(viewModel.settings.backgroundOpacity))
                } else {
                    theme.bgColor
                }
            }
            .ignoresSafeArea()

            HStack(spacing: 0) {
                if viewModel.settings.showLeftSidebar && !viewModel.isTerminalFocusMode {
                    SidebarView(viewModel: viewModel)
                        .frame(width: CGFloat(max(220, min(400, viewModel.settings.sidebarWidth))))
                        .background(theme.sidebarColor.opacity(viewModel.settings.useWindowVibrancy ? 0.88 : 1.0))

                    Divider()
                        .overlay(theme.borderColor)
                }

                Group {
                    if viewModel.isServicesViewOpen {
                        ServicesDashboardView(viewModel: viewModel)
                    } else {
                        TerminalWorkspaceView(viewModel: viewModel)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if viewModel.settings.showRightInspector && !viewModel.isTerminalFocusMode {
                    Divider()
                        .overlay(theme.borderColor)

                    RightInspectorView(viewModel: viewModel)
                        .frame(width: CGFloat(max(260, min(480, viewModel.settings.inspectorWidth))))
                        .background(theme.panelColor.opacity(viewModel.settings.useWindowVibrancy ? 0.90 : 1.0))
                }
            }
            .ignoresSafeArea(.container, edges: .top)

            if viewModel.isCommandPaletteOpen {
                CommandPaletteView(viewModel: viewModel)
            }

            if let message = viewModel.statusMessage {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(theme.accentColor)
                        Text(message)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(theme.fgColor)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(theme.panelColor)
                            .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(theme.borderColor, lineWidth: 1)
                    )
                    .padding(.bottom, 18)
                }
                .allowsHitTesting(false)
            }
        }
        .preferredColorScheme(theme.isDark ? .dark : .light)
    }
}

private struct VibrancyBackgroundView: NSViewRepresentable {
    let isDark: Bool

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = isDark ? .hudWindow : .sidebar
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = isDark ? .hudWindow : .sidebar
    }
}
