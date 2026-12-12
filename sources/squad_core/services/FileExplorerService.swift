import Foundation

public struct FileTreeNode: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let url: URL
    public let relativePath: String
    public let isDirectory: Bool
    public let sizeBytes: Int64?
    public let gitStatus: GitFileStatus?
    public var children: [FileTreeNode]?

    public init(
        url: URL,
        relativePath: String,
        isDirectory: Bool,
        sizeBytes: Int64? = nil,
        gitStatus: GitFileStatus? = nil,
        children: [FileTreeNode]? = nil
    ) {
        self.id = url.path
        self.name = url.lastPathComponent
        self.url = url
        self.relativePath = relativePath
        self.isDirectory = isDirectory
        self.sizeBytes = sizeBytes
        self.gitStatus = gitStatus
        self.children = children
    }
}

public enum FilePreviewContent: Equatable, Sendable {
    case text(content: String, language: String, truncated: Bool)
    case image(url: URL)
    case binary(byteCount: Int64)
    case error(message: String)
}

public enum FileExplorerService {
    private static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "bmp", "tiff", "icns"]
    private static let maxPreviewBytes: Int = 256 * 1024

    public static func loadDirectory(
        rootURL: URL,
        currentURL: URL? = nil,
        showHiddenFiles: Bool,
        ignoredPatterns: [String],
        gitStatuses: [String: GitFileStatus],
        maxDepth: Int = 2
    ) -> [FileTreeNode] {
        let target = currentURL ?? rootURL
        return buildNodes(
            rootPath: rootURL.standardizedFileURL.path,
            directoryURL: target.standardizedFileURL,
            showHiddenFiles: showHiddenFiles,
            ignoredPatterns: Set(ignoredPatterns),
            gitStatuses: gitStatuses,
            depthRemaining: maxDepth
        )
    }

    private static func buildNodes(
        rootPath: String,
        directoryURL: URL,
        showHiddenFiles: Bool,
        ignoredPatterns: Set<String>,
        gitStatuses: [String: GitFileStatus],
        depthRemaining: Int
    ) -> [FileTreeNode] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isHiddenKey, .fileSizeKey]
        let options: FileManager.DirectoryEnumerationOptions = showHiddenFiles ? [] : [.skipsHiddenFiles]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: keys,
            options: options
        ) else {
            return []
        }

        var nodes: [FileTreeNode] = []
        for url in urls {
            let name = url.lastPathComponent
            if ignoredPatterns.contains(name) { continue }
            if !showHiddenFiles && name.hasPrefix(".") { continue }

            let values = try? url.resourceValues(forKeys: Set(keys))
            let isDir = values?.isDirectory ?? false
            let size = values?.fileSize.map(Int64.init)

            let fullPath = url.standardizedFileURL.path
            let relPath: String
            if fullPath.hasPrefix(rootPath + "/") {
                relPath = String(fullPath.dropFirst(rootPath.count + 1))
            } else {
                relPath = name
            }

            let status = isDir
                ? directoryAggregateGitStatus(prefix: relPath + "/", gitStatuses: gitStatuses)
                : gitStatuses[relPath]

            let children: [FileTreeNode]?
            if isDir && depthRemaining > 0 {
                children = buildNodes(
                    rootPath: rootPath,
                    directoryURL: url,
                    showHiddenFiles: showHiddenFiles,
                    ignoredPatterns: ignoredPatterns,
                    gitStatuses: gitStatuses,
                    depthRemaining: depthRemaining - 1
                )
            } else {
                children = nil
            }

            nodes.append(
                FileTreeNode(
                    url: url,
                    relativePath: relPath,
                    isDirectory: isDir,
                    sizeBytes: size,
                    gitStatus: status,
                    children: children
                )
            )
        }

        return nodes.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory {
                return lhs.isDirectory && !rhs.isDirectory
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    private static func directoryAggregateGitStatus(prefix: String, gitStatuses: [String: GitFileStatus]) -> GitFileStatus? {
        for (path, status) in gitStatuses where path.hasPrefix(prefix) {
            return status
        }
        return nil
    }

    public static func loadPreview(for url: URL) -> FilePreviewContent {
        let ext = url.pathExtension.lowercased()
        if imageExtensions.contains(ext) {
            return .image(url: url)
        }

        do {
            let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
            let totalSize = (attrs[.size] as? NSNumber)?.int64Value ?? 0
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: maxPreviewBytes) ?? Data()

            if data.contains(0) {
                return .binary(byteCount: totalSize)
            }
            guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) else {
                return .binary(byteCount: totalSize)
            }
            let truncated = totalSize > Int64(maxPreviewBytes)
            return .text(content: text, language: ext.isEmpty ? "text" : ext, truncated: truncated)
        } catch {
            return .error(message: error.localizedDescription)
        }
    }
}

/// Watches a directory for file-system modifications using `DispatchSource` with debouncing.
public final class DirectoryWatcher {
    private var source: DispatchSourceFileSystemObject?
    private var fileDescriptor: Int32 = -1
    private var debounceWork: DispatchWorkItem?
    private let onChange: () -> Void

    public init(onChange: @escaping () -> Void) {
        self.onChange = onChange
    }

    deinit {
        stop()
    }

    public func watch(directoryPath: String) {
        stop()
        let expanded = (directoryPath as NSString).expandingTildeInPath
        let fd = open(expanded, O_EVTONLY)
        guard fd >= 0 else { return }
        fileDescriptor = fd

        let src = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename, .attrib],
            queue: DispatchQueue.global(qos: .utility)
        )
        src.setEventHandler { [weak self] in
            self?.scheduleCallback()
        }
        src.setCancelHandler {
            close(fd)
        }
        src.resume()
        source = src
    }

    public func stop() {
        debounceWork?.cancel()
        debounceWork = nil
        source?.cancel()
        source = nil
        fileDescriptor = -1
    }

    private func scheduleCallback() {
        debounceWork?.cancel()
        let work = DispatchWorkItem { [onChange] in
            DispatchQueue.main.async {
                onChange()
            }
        }
        debounceWork = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.35, execute: work)
    }
}
