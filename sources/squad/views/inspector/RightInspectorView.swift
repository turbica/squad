import SwiftUI
import SquadCore

struct RightInspectorView: View {
    @ObservedObject var viewModel: WorkspaceViewModel

    var body: some View {
        let theme = viewModel.activeTheme

        VStack(spacing: 0) {
            if let previewURL = viewModel.selectedPreviewURL,
               let content = viewModel.previewContent,
               viewModel.settings.enableQuickFilePreview {
                FileExplorerView(viewModel: viewModel)
                    .frame(maxHeight: .infinity)

                Divider()
                    .overlay(theme.borderColor)

                FilePreviewView(url: previewURL, content: content, viewModel: viewModel)
                    .frame(height: 240)
            } else {
                FileExplorerView(viewModel: viewModel)
                    .frame(maxHeight: .infinity)
            }
        }
    }
}
