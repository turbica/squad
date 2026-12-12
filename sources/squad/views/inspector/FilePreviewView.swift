import SwiftUI
import AppKit
import SquadCore

struct FilePreviewView: View {
    let url: URL
    let content: FilePreviewContent
    @ObservedObject var viewModel: WorkspaceViewModel

    var body: some View {
        let theme = viewModel.activeTheme

        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "doc.text")
                    .font(.system(size: 11))
                    .foregroundColor(theme.accentColor)
                Text(url.lastPathComponent)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(theme.fgColor)
                    .lineLimit(1)

                Spacer()

                Button {
                    viewModel.insertPathInFocusedTerminal(url)
                } label: {
                    Image(systemName: "terminal")
                        .font(.system(size: 10.5))
                        .foregroundColor(theme.mutedFgColor)
                }
                .buttonStyle(.plain)
                .help("Insert path in terminal")

                Button {
                    viewModel.openInExternalEditor(url: url)
                } label: {
                    Image(systemName: "arrow.up.forward.square")
                        .font(.system(size: 10.5))
                        .foregroundColor(theme.mutedFgColor)
                }
                .buttonStyle(.plain)
                .help("Open in external editor")

                Button {
                    viewModel.closeFilePreview()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5))
                        .foregroundColor(theme.mutedFgColor)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(theme.elevatedSurfaceColor)

            Divider()
                .overlay(theme.borderColor)

            Group {
                switch content {
                case .text(let text, let language, let truncated):
                    ScrollView([.vertical, .horizontal]) {
                        VStack(alignment: .leading, spacing: 6) {
                            if truncated {
                                Text("Preview truncated at 256 KB (\(language))")
                                    .font(.system(size: 10))
                                    .foregroundColor(Color(hex: "#F59E0B"))
                            }
                            Text(text)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(theme.fgColor)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(8)
                    }

                case .image(let imgURL):
                    if let nsImage = NSImage(contentsOf: imgURL) {
                        Image(nsImage: nsImage)
                            .resizable()
                            .scaledToFit()
                            .padding(10)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Text("Unable to decode image")
                            .font(.system(size: 11.5))
                            .foregroundColor(theme.mutedFgColor)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }

                case .binary(let byteCount):
                    VStack(spacing: 6) {
                        Image(systemName: "doc.zipper")
                            .font(.system(size: 20))
                            .foregroundColor(theme.subtleFgColor)
                        Text("Binary file (\(ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)))")
                            .font(.system(size: 11.5))
                            .foregroundColor(theme.mutedFgColor)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                case .error(let message):
                    Text(message)
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: "#EF4444"))
                        .padding(10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }
}
