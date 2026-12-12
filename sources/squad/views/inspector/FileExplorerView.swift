import SwiftUI
import AppKit
import UniformTypeIdentifiers
import SquadCore

@MainActor
final class FileIconCache {
    static let shared = FileIconCache()
    private var cache: [String: NSImage] = [:]

    func icon(for node: FileTreeNode) -> NSImage {
        let key: String
        if node.isDirectory {
            key = "__folder__"
        } else {
            let ext = node.url.pathExtension.lowercased()
            key = ext.isEmpty ? "__file__" : "ext:\(ext)"
        }

        if let cached = cache[key] {
            return cached
        }

        let resolved: NSImage
        if node.isDirectory {
            resolved = NSWorkspace.shared.icon(for: .folder)
        } else {
            let ext = node.url.pathExtension
            if !ext.isEmpty, let utType = UTType(filenameExtension: ext) {
                resolved = NSWorkspace.shared.icon(for: utType)
            } else {
                resolved = NSWorkspace.shared.icon(for: .data)
            }
        }
        resolved.size = NSSize(width: 14, height: 14)
        cache[key] = resolved
        return resolved
    }
}

struct FileExplorerView: View {
    @ObservedObject var viewModel: WorkspaceViewModel
    @State private var expandedDirectories: Set<String> = []
    @State private var dynamicChildren: [String: [FileTreeNode]] = [:]

    var body: some View {
        let theme = viewModel.activeTheme

        VStack(spacing: 0) {
            // Explorer Header
            HStack(spacing: 6) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 11))
                    .foregroundColor(theme.accentColor)

                Text(viewModel.selectedTab?.projectName ?? "Files")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(theme.fgColor)
                    .lineLimit(1)

                if let branch = viewModel.activeGitStatus.branch, !branch.isEmpty {
                    Text(branch)
                        .font(.system(size: 10, weight: .medium))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .foregroundColor(theme.mutedFgColor)
                        .background(Capsule().fill(theme.elevatedSurfaceColor))
                }

                Spacer()

                Button {
                    viewModel.settings.showHiddenFiles.toggle()
                    viewModel.applySettingsChange()
                } label: {
                    Image(systemName: viewModel.settings.showHiddenFiles ? "eye.fill" : "eye.slash")
                        .font(.system(size: 11))
                        .foregroundColor(viewModel.settings.showHiddenFiles ? theme.accentColor : theme.mutedFgColor)
                }
                .buttonStyle(.plain)
                .help("Toggle hidden dotfiles")

                Button {
                    dynamicChildren.removeAll()
                    viewModel.reloadFileExplorer()
                    if let dir = viewModel.selectedTab?.rootDirectory {
                        viewModel.refreshGitStatus(for: dir)
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11))
                        .foregroundColor(theme.mutedFgColor)
                }
                .buttonStyle(.plain)
                .help("Refresh File Explorer")
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(WindowTitlebarDragView())

            Divider()
                .overlay(theme.borderColor)

            if viewModel.fileTreeNodes.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 20))
                        .foregroundColor(theme.subtleFgColor)
                    Text("Directory is empty")
                        .font(.system(size: 11.5))
                        .foregroundColor(theme.mutedFgColor)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(viewModel.fileTreeNodes) { node in
                            FileTreeRowView(
                                node: node,
                                depth: 0,
                                expandedDirectories: $expandedDirectories,
                                dynamicChildren: $dynamicChildren,
                                viewModel: viewModel
                            )
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
                }
            }
        }
        .onChange(of: viewModel.selectedTab?.rootDirectory) {
            expandedDirectories.removeAll()
            dynamicChildren.removeAll()
        }
    }
}

private struct FileTreeRowView: View {
    let node: FileTreeNode
    let depth: Int
    @Binding var expandedDirectories: Set<String>
    @Binding var dynamicChildren: [String: [FileTreeNode]]
    @ObservedObject var viewModel: WorkspaceViewModel

    private var isExpanded: Bool {
        expandedDirectories.contains(node.id)
    }

    private var resolvedChildren: [FileTreeNode] {
        dynamicChildren[node.id] ?? node.children ?? []
    }

    var body: some View {
        let theme = viewModel.activeTheme
        let isSelected = viewModel.selectedPreviewURL?.path == node.url.path

        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                if node.isDirectory {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(theme.subtleFgColor)
                        .frame(width: 10)
                } else {
                    Spacer().frame(width: 10)
                }

                Image(nsImage: FileIconCache.shared.icon(for: node))
                    .resizable()
                    .frame(width: 14, height: 14)

                Text(node.name)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(nodeColor(theme: theme))
                    .lineLimit(1)

                Spacer(minLength: 4)

                if viewModel.settings.showGitBadgesInExplorer, let status = node.gitStatus {
                    Text(status.rawValue)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(hex: status.hexColor))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 0.5)
                        .background(
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color(hex: status.hexColor).opacity(0.14))
                        )
                }
            }
            .padding(.leading, CGFloat(depth * 12) + 4)
            .padding(.trailing, 6)
            .padding(.vertical, 3.5)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isSelected ? theme.accentColor.opacity(0.18) : Color.clear)
            )
            .contentShape(Rectangle())
            .onTapGesture {
                if node.isDirectory {
                    toggleDirectory()
                } else {
                    viewModel.handleFileSelection(node)
                }
            }
            .onDrag {
                NSItemProvider(object: node.url as NSURL)
            }
            .contextMenu {
                if !node.isDirectory {
                    Button("Preview in Panel") {
                        viewModel.previewFile(at: node.url)
                    }
                    Button("Open in External Editor") {
                        viewModel.openInExternalEditor(url: node.url)
                    }
                }
                Button("Insert Path in Terminal") {
                    viewModel.insertPathInFocusedTerminal(node.url)
                }
                Button("Copy Path") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(node.url.path, forType: .string)
                }
                Button("Reveal in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([node.url])
                }
            }

            if node.isDirectory && isExpanded {
                ForEach(resolvedChildren) { child in
                    FileTreeRowView(
                        node: child,
                        depth: depth + 1,
                        expandedDirectories: $expandedDirectories,
                        dynamicChildren: $dynamicChildren,
                        viewModel: viewModel
                    )
                }
            }
        }
    }

    private func toggleDirectory() {
        if isExpanded {
            expandedDirectories.remove(node.id)
        } else {
            expandedDirectories.insert(node.id)
            if (node.children == nil || node.children?.isEmpty == true),
               dynamicChildren[node.id] == nil,
               let rootDir = viewModel.selectedTab?.rootDirectory {
                let rootURL = URL(fileURLWithPath: rootDir)
                let loaded = FileExplorerService.loadDirectory(
                    rootURL: rootURL,
                    currentURL: node.url,
                    showHiddenFiles: viewModel.settings.showHiddenFiles,
                    ignoredPatterns: viewModel.settings.ignoredExplorerPatterns,
                    gitStatuses: viewModel.activeGitStatus.fileStatuses,
                    maxDepth: 1
                )
                dynamicChildren[node.id] = loaded
            }
        }
    }

    private func nodeColor(theme: AppTheme) -> Color {
        if viewModel.settings.showGitBadgesInExplorer, let status = node.gitStatus {
            return Color(hex: status.hexColor)
        }
        return theme.fgColor
    }
}
