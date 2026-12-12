import SwiftUI
import SquadCore

struct TerminalSearchBar: View {
    @ObservedObject var viewModel: WorkspaceViewModel
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        let theme = viewModel.activeTheme

        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5))
                .foregroundColor(theme.mutedFgColor)

            TextField("Find in terminal buffer...", text: $viewModel.terminalSearchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundColor(theme.fgColor)
                .focused($isSearchFocused)
                .onChange(of: viewModel.terminalSearchQuery) {
                    viewModel.runTerminalSearch()
                }
                .onSubmit {
                    viewModel.stepTerminalSearch(delta: 1)
                }

            if !viewModel.terminalSearchQuery.isEmpty {
                let total = viewModel.searchMatches.count
                let current = total > 0 ? viewModel.currentSearchMatchIndex + 1 : 0
                Text("\(current) / \(total)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(total > 0 ? theme.fgColor : Color(hex: "#EF4444"))
            }

            Button {
                viewModel.terminalSearchCaseSensitive.toggle()
                viewModel.runTerminalSearch()
            } label: {
                Text("Aa")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .foregroundColor(viewModel.terminalSearchCaseSensitive ? theme.accentColor : theme.mutedFgColor)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(viewModel.terminalSearchCaseSensitive ? theme.accentColor.opacity(0.18) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .help("Toggle Case Sensitive")

            Button {
                viewModel.stepTerminalSearch(delta: -1)
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(theme.mutedFgColor)
            }
            .buttonStyle(.plain)
            .disabled(viewModel.searchMatches.isEmpty)

            Button {
                viewModel.stepTerminalSearch(delta: 1)
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(theme.mutedFgColor)
            }
            .buttonStyle(.plain)
            .disabled(viewModel.searchMatches.isEmpty)

            Button {
                viewModel.isTerminalSearchOpen = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(theme.mutedFgColor)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(theme.panelColor)
                .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(theme.borderColor, lineWidth: 1)
        )
        .onAppear {
            isSearchFocused = true
        }
    }
}
