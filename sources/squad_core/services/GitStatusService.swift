import Foundation

public enum GitFileStatus: String, Codable, Equatable, Sendable {
    case modified = "M"
    case added = "A"
    case deleted = "D"
    case renamed = "R"
    case untracked = "?"
    case conflicted = "U"

    public var hexColor: String {
        switch self {
        case .modified: return "#F59E0B"
        case .added: return "#22C55E"
        case .deleted: return "#EF4444"
        case .renamed: return "#60A5FA"
        case .untracked: return "#A78BFA"
        case .conflicted: return "#F43F5E"
        }
    }
}

public struct GitRepositoryStatus: Equatable, Sendable {
    public let branch: String?
    public let ahead: Int
    public let behind: Int
    public let fileStatuses: [String: GitFileStatus] // relative path -> status

    public init(
        branch: String? = nil,
        ahead: Int = 0,
        behind: Int = 0,
        fileStatuses: [String: GitFileStatus] = [:]
    ) {
        self.branch = branch
        self.ahead = ahead
        self.behind = behind
        self.fileStatuses = fileStatuses
    }

    public var dirtyCount: Int {
        fileStatuses.count
    }
}

public enum GitStatusParser {
    public static func parse(_ output: String) -> GitRepositoryStatus {
        var branch: String?
        var ahead = 0
        var behind = 0
        var files: [String: GitFileStatus] = [:]

        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine
            guard !line.isEmpty else { continue }

            if line.hasPrefix("## ") {
                let header = String(line.dropFirst(3))
                if let dots = header.range(of: "...") {
                    branch = String(header[..<dots.lowerBound])
                } else if let bracket = header.firstIndex(of: "[") {
                    branch = String(header[..<bracket]).trimmingCharacters(in: .whitespaces)
                } else if header.hasPrefix("No commits yet on ") {
                    branch = String(header.dropFirst("No commits yet on ".count))
                } else if header.hasPrefix("HEAD (no branch)") {
                    branch = "HEAD (detached)"
                } else {
                    branch = header.trimmingCharacters(in: .whitespaces)
                }

                if let aheadMatch = header.range(of: #"ahead (\d+)"#, options: .regularExpression),
                   let num = Int(header[aheadMatch].replacingOccurrences(of: "ahead ", with: "")) {
                    ahead = num
                }
                if let behindMatch = header.range(of: #"behind (\d+)"#, options: .regularExpression),
                   let num = Int(header[behindMatch].replacingOccurrences(of: "behind ", with: "")) {
                    behind = num
                }
                continue
            }

            guard line.count >= 4 else { continue }
            let indexCode = line[line.startIndex]
            let workTreeCode = line[line.index(after: line.startIndex)]
            var path = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            if path.hasPrefix("\"") && path.hasSuffix("\"") && path.count >= 2 {
                path = String(path.dropFirst().dropLast())
            }
            if let arrow = path.range(of: " -> ") {
                path = String(path[arrow.upperBound...])
            }

            let status: GitFileStatus
            if indexCode == "U" || workTreeCode == "U" || (indexCode == "A" && workTreeCode == "A") || (indexCode == "D" && workTreeCode == "D") {
                status = .conflicted
            } else if indexCode == "?" && workTreeCode == "?" {
                status = .untracked
            } else if indexCode == "R" || workTreeCode == "R" {
                status = .renamed
            } else if indexCode == "A" || workTreeCode == "A" {
                status = .added
            } else if indexCode == "D" || workTreeCode == "D" {
                status = .deleted
            } else {
                status = .modified
            }
            files[path] = status
        }

        return GitRepositoryStatus(branch: branch, ahead: ahead, behind: behind, fileStatuses: files)
    }
}

public actor GitStatusService {
    public init() {}

    public func status(for directory: String) -> GitRepositoryStatus {
        let expanded = (directory as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir), isDir.boolValue else {
            return GitRepositoryStatus()
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", expanded, "status", "--porcelain=v1", "-b"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let output = String(data: data, encoding: .utf8) else {
                return GitRepositoryStatus()
            }
            return GitStatusParser.parse(output)
        } catch {
            return GitRepositoryStatus()
        }
    }
}
