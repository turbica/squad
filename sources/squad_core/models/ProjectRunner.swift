import Foundation

public struct ProjectRunCommand: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var projectDirectory: String
    public var name: String
    public var command: String
    public var environment: [String: String]
    public var isAutoDetected: Bool
    public var isPinnedPrimary: Bool

    public init(
        id: UUID = UUID(),
        projectDirectory: String,
        name: String,
        command: String,
        environment: [String: String] = [:],
        isAutoDetected: Bool = false,
        isPinnedPrimary: Bool = false
    ) {
        self.id = id
        self.projectDirectory = (projectDirectory as NSString).expandingTildeInPath
        self.name = name
        self.command = command
        self.environment = environment
        self.isAutoDetected = isAutoDetected
        self.isPinnedPrimary = isPinnedPrimary
    }

    public var projectName: String {
        let name = URL(fileURLWithPath: projectDirectory).lastPathComponent
        return name.isEmpty ? projectDirectory : name
    }

    /// Produces a deterministic UUID for auto-detected commands so repeated scans keep state & selection stable.
    public static func deterministicID(directory: String, command: String) -> UUID {
        let seed = "\(directory)|\(command)"
        var hash1: UInt64 = 14695981039346656037
        var hash2: UInt64 = 1099511628211
        for byte in seed.utf8 {
            hash1 ^= UInt64(byte)
            hash1 = hash1 &* 1099511628211
            hash2 = hash2 &* 6364136223846793005 &+ UInt64(byte) &+ 1
        }
        let hex = String(format: "%016llx%016llx", hash1, hash2)
        let formatted = "\(hex.prefix(8))-\(hex.dropFirst(8).prefix(4))-4\(hex.dropFirst(13).prefix(3))-a\(hex.dropFirst(17).prefix(3))-\(hex.dropFirst(20).prefix(12))"
        return UUID(uuidString: formatted) ?? UUID()
    }
}

public enum RunnerStatus: String, Codable, Equatable, Sendable {
    case stopped
    case running
    case failed

    public var displayName: String {
        switch self {
        case .stopped: return "Stopped"
        case .running: return "Running"
        case .failed: return "Failed"
        }
    }

    public var hexColor: String {
        switch self {
        case .stopped: return "#71717A"
        case .running: return "#22C55E"
        case .failed: return "#EF4444"
        }
    }
}

public struct RunnerRuntimeState: Identifiable, Equatable, Sendable {
    public var id: UUID { command.id }
    public var command: ProjectRunCommand
    public var status: RunnerStatus
    public var pid: Int32?
    public var startedAt: Date?
    public var stoppedAt: Date?
    public var lastExitCode: Int32?
    public var detectedURLs: [String]
    public var logLines: [String]

    public init(
        command: ProjectRunCommand,
        status: RunnerStatus = .stopped,
        pid: Int32? = nil,
        startedAt: Date? = nil,
        stoppedAt: Date? = nil,
        lastExitCode: Int32? = nil,
        detectedURLs: [String] = [],
        logLines: [String] = []
    ) {
        self.command = command
        self.status = status
        self.pid = pid
        self.startedAt = startedAt
        self.stoppedAt = stoppedAt
        self.lastExitCode = lastExitCode
        self.detectedURLs = detectedURLs
        self.logLines = logLines
    }

    public func uptimeDuration(now: Date = Date()) -> TimeInterval? {
        guard let startedAt else { return nil }
        let endDate = (status == .running) ? now : (stoppedAt ?? now)
        return max(0, endDate.timeIntervalSince(startedAt))
    }

    public func formattedUptime(now: Date = Date()) -> String? {
        guard let duration = uptimeDuration(now: now) else { return nil }
        let totalSeconds = Int(duration)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%dh %02dm", hours, minutes)
        }
        if minutes > 0 {
            return String(format: "%dm %02ds", minutes, seconds)
        }
        return "\(seconds)s"
    }

    public var primaryPortLabel: String? {
        guard let first = detectedURLs.first,
              let url = URL(string: first),
              let port = url.port else {
            return nil
        }
        return ":\(port)"
    }
}

public struct FilteredLogLine: Identifiable, Equatable, Sendable {
    public let id: Int
    public let lineNumber: Int
    public let text: String

    public init(id: Int, lineNumber: Int, text: String) {
        self.id = id
        self.lineNumber = lineNumber
        self.text = text
    }
}

public enum RunnerLogFilter {
    public static func isErrorLine(_ line: String) -> Bool {
        let lower = line.lowercased()
        return lower.contains("error")
            || lower.contains("exception")
            || lower.contains("fatal")
            || lower.contains("failed")
            || lower.contains("panic")
            || line.hasPrefix("[Exited")
    }

    public static func isWarningLine(_ line: String) -> Bool {
        let lower = line.lowercased()
        return lower.contains("warn") || lower.contains("deprecated")
    }

    public static func filter(lines: [String], query: String, errorsOnly: Bool) -> [FilteredLogLine] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var results: [FilteredLogLine] = []
        results.reserveCapacity(lines.count)
        for (idx, line) in lines.enumerated() {
            if errorsOnly && !isErrorLine(line) {
                continue
            }
            if !needle.isEmpty && line.range(of: needle, options: [.caseInsensitive]) == nil {
                continue
            }
            results.append(FilteredLogLine(id: idx, lineNumber: idx + 1, text: line))
        }
        return results
    }
}

public enum RunnerURLDetector {
    private static let urlRegex = try! NSRegularExpression(
        pattern: #"https?://(?:localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1?\]):\d{2,5}(?:/[^\s\)\]"'<>]*)?"#,
        options: [.caseInsensitive]
    )
    private static let hostPortRegex = try! NSRegularExpression(
        pattern: #"\b(?:localhost|127\.0\.0\.1):(\d{2,5})\b"#,
        options: [.caseInsensitive]
    )
    private static let barePortRegex = try! NSRegularExpression(
        pattern: #"(?:listening|started|running|serving)\s+(?:on\s+)?(?:port\s+|:)(\d{2,5})\b"#,
        options: [.caseInsensitive]
    )

    public static func extractURLs(from text: String) -> [String] {
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        var results: [String] = []

        for match in urlRegex.matches(in: text, range: fullRange) {
            var raw = nsText.substring(with: match.range)
            raw = raw.replacingOccurrences(of: "://0.0.0.0:", with: "://localhost:")
            raw = raw.replacingOccurrences(of: "://[::]:", with: "://localhost:")
            raw = raw.replacingOccurrences(of: "://[::1]:", with: "://localhost:")
            if !results.contains(raw) {
                results.append(raw)
            }
        }

        func appendPortCandidate(_ portStr: String) {
            guard let port = Int(portStr), (1...65535).contains(port) else { return }
            let candidate = "http://localhost:\(port)"
            let alreadyCovered = results.contains { existing in
                URL(string: existing)?.port == port
            }
            if !alreadyCovered {
                results.append(candidate)
            }
        }

        for regex in [hostPortRegex, barePortRegex] {
            for match in regex.matches(in: text, range: fullRange) where match.numberOfRanges > 1 {
                let portStr = nsText.substring(with: match.range(at: 1))
                appendPortCandidate(portStr)
            }
        }

        return results
    }
}
