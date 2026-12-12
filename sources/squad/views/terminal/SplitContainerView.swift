import SwiftUI
import SquadCore

struct SplitContainerView: View {
    let tab: TerminalTab
    let node: SplitNode
    @ObservedObject var viewModel: WorkspaceViewModel

    var body: some View {
        if let zoomedID = viewModel.zoomedPaneID,
           tab.panes[zoomedID] != nil,
           tab.paneCount > 1 {
            paneLeafView(paneID: zoomedID)
        } else {
            splitTreeView(node: node)
        }
    }

    private func splitTreeView(node: SplitNode) -> AnyView {
        switch node {
        case .leaf(let paneID):
            return AnyView(paneLeafView(paneID: paneID))

        case .split(let splitID, let orientation, let ratio, let first, let second):
            return AnyView(
                GeometryReader { geo in
                    let totalSize = orientation == .horizontal ? geo.size.width : geo.size.height
                    let dividerSize: CGFloat = 5
                    let usable = max(totalSize - dividerSize, 40)
                    let firstSize = usable * CGFloat(ratio)

                    if orientation == .horizontal {
                        HStack(spacing: 0) {
                            splitTreeView(node: first)
                                .frame(width: firstSize)

                            SplitDividerView(orientation: .horizontal, theme: viewModel.activeTheme) { delta in
                                let newRatio = (Double(firstSize) + Double(delta)) / Double(usable)
                                viewModel.updateSplitRatio(tabID: tab.id, splitID: splitID, ratio: newRatio)
                            }

                            splitTreeView(node: second)
                                .frame(maxWidth: .infinity)
                        }
                    } else {
                        VStack(spacing: 0) {
                            splitTreeView(node: first)
                                .frame(height: firstSize)

                            SplitDividerView(orientation: .vertical, theme: viewModel.activeTheme) { delta in
                                let newRatio = (Double(firstSize) + Double(delta)) / Double(usable)
                                viewModel.updateSplitRatio(tabID: tab.id, splitID: splitID, ratio: newRatio)
                            }

                            splitTreeView(node: second)
                                .frame(maxHeight: .infinity)
                        }
                    }
                }
            )
        }
    }

    @ViewBuilder
    private func paneLeafView(paneID: UUID) -> some View {
        if let pane = tab.panes[paneID] {
            let theme = viewModel.activeTheme
            let isFocused = tab.focusedPaneID == paneID
            let isZoomed = viewModel.zoomedPaneID == paneID
            let showPaneHeader = tab.paneCount > 1 || isZoomed

            VStack(spacing: 0) {
                if showPaneHeader {
                    paneHeaderBar(pane: pane, isFocused: isFocused, isZoomed: isZoomed, theme: theme)
                    Divider().overlay(theme.borderColor)
                }

                ZStack {
                    TerminalHostNSView(
                        pane: pane,
                        tabID: tab.id,
                        isFocused: isFocused && viewModel.selectedTab?.id == tab.id,
                        settings: viewModel.settings,
                        theme: theme,
                        registry: viewModel.registry
                    )

                    if !pane.isRunning {
                        exitedPaneOverlay(pane: pane, theme: theme)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .overlay(
                Group {
                    if tab.paneCount > 1 && !isZoomed {
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(
                                isFocused ? theme.accentColor.opacity(0.65) : theme.borderColor.opacity(0.4),
                                lineWidth: isFocused ? 1.5 : 1
                            )
                            .allowsHitTesting(false)
                    }
                }
            )
        } else {
            Color.clear
        }
    }

    private func paneHeaderBar(pane: TerminalPane, isFocused: Bool, isZoomed: Bool, theme: AppTheme) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color(hex: pane.agentState.hexColor))
                .frame(width: 6.5, height: 6.5)

            Text(paneTitle(pane))
                .font(.system(size: 10.5, weight: isFocused ? .semibold : .regular))
                .foregroundColor(isFocused ? theme.fgColor : theme.mutedFgColor)
                .lineLimit(1)

            if pane.agentKind != .none {
                Text(pane.agentKind.badgeText)
                    .font(.system(size: 8.5, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .foregroundColor(Color(hex: pane.agentState.hexColor))
                    .background(
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color(hex: pane.agentState.hexColor).opacity(0.14))
                    )
            }

            Spacer()

            Button {
                viewModel.togglePaneZoom(pane.id)
            } label: {
                Image(systemName: isZoomed ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(isZoomed ? theme.accentColor : theme.mutedFgColor)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isZoomed ? "Restore split layout (⌘⇧↩)" : "Zoom this pane (⌘⇧↩)")

            Button {
                viewModel.closePane(pane.id, in: tab.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(theme.mutedFgColor)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Close split pane (⌘W)")
        }
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(isFocused ? theme.elevatedSurfaceColor : theme.panelColor.opacity(0.6))
        .contentShape(Rectangle())
        .onTapGesture {
            viewModel.focusPane(pane.id, in: tab.id)
        }
    }

    private func exitedPaneOverlay(pane: TerminalPane, theme: AppTheme) -> some View {
        VStack(spacing: 10) {
            Text(pane.agentStatusDetail ?? "Terminal session ended")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(theme.fgColor)
            HStack(spacing: 8) {
                Button("Restart Shell") {
                    viewModel.restartPane(pane.id, in: tab.id)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                if tab.paneCount > 1 || viewModel.tabs.count > 1 {
                    Button("Close Pane") {
                        viewModel.closePane(pane.id, in: tab.id)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme.panelColor.opacity(0.95))
                .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(theme.borderColor, lineWidth: 1)
        )
    }

    private func paneTitle(_ pane: TerminalPane) -> String {
        if !pane.terminalTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return pane.terminalTitle
        }
        return URL(fileURLWithPath: pane.liveDirectory).lastPathComponent
    }
}

private struct SplitDividerView: View {
    let orientation: SplitOrientation
    let theme: AppTheme
    let onDragDelta: (CGFloat) -> Void

    @State private var isHovered = false
    @State private var lastTranslation: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(isHovered ? theme.accentColor.opacity(0.6) : theme.borderColor.opacity(0.75))
            .frame(
                width: orientation == .horizontal ? 5 : nil,
                height: orientation == .vertical ? 5 : nil
            )
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    if orientation == .horizontal {
                        NSCursor.resizeLeftRight.push()
                    } else {
                        NSCursor.resizeUpDown.push()
                    }
                } else {
                    NSCursor.pop()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        let current = orientation == .horizontal ? value.translation.width : value.translation.height
                        let delta = current - lastTranslation
                        lastTranslation = current
                        onDragDelta(delta)
                    }
                    .onEnded { _ in
                        lastTranslation = 0
                    }
            )
    }
}
