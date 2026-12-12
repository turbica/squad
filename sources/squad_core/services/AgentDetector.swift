import Foundation

public struct AgentHeuristicResult: Equatable, Sendable {
    public let agentKind: AgentKind
    public let agentState: AgentState
    public let detail: String?

    public init(agentKind: AgentKind, agentState: AgentState, detail: String? = nil) {
        self.agentKind = agentKind
        self.agentState = agentState
        self.detail = detail
    }
}

public struct ProcessSnapshot: Equatable, Sendable {
    public let pid: Int32
    public let ppid: Int32
    public let command: String
    public let arguments: String

    public init(pid: Int32, ppid: Int32, command: String, arguments: String) {
        self.pid = pid
        self.ppid = ppid
        self.command = command
        self.arguments = arguments
    }
}

/// Pure heuristic classifier for detecting AI agents and their state from process info and PTY output.
public enum AgentHeuristicClassifier {
    private static let waitingPatterns: [String] = [
        "(y/n)", "[y/n]", "[y/N]", "[Y/n]",
        "allow once", "allow always", "approve", "do you want to",
        "proceed?", "continue?", "enter to confirm", "press enter",
        "waiting for user", "confirm action", "select an option",
        "yes, allow", "no, deny", "would you like to"
    ]

    private static let csiRegex = try! NSRegularExpression(pattern: #"\x1B\[[0-9;?]*[ -/]*[@-~]"#)
    private static let oscRegex = try! NSRegularExpression(pattern: #"\x1B\][^\x07\x1B]*(?:\x07|\x1B\\)"#)
    private static let singleEscRegex = try! NSRegularExpression(pattern: #"\x1B[@-Z\\-_]"#)

    /// Strips ANSI CSI/OSC escape sequences so output analysis inspects clean text.
    public static func stripANSI(_ raw: String) -> String {
        var nsString = raw as NSString
        var result = csiRegex.stringByReplacingMatches(
            in: nsString as String,
            range: NSRange(location: 0, length: nsString.length),
            withTemplate: ""
        )
        nsString = result as NSString
        result = oscRegex.stringByReplacingMatches(
            in: result,
            range: NSRange(location: 0, length: nsString.length),
            withTemplate: ""
        )
        nsString = result as NSString
        result = singleEscRegex.stringByReplacingMatches(
            in: result,
            range: NSRange(location: 0, length: nsString.length),
            withTemplate: ""
        )
        return result
    }

    public static func detectAgentKind(command: String, arguments: String, terminalTitle: String = "") -> AgentKind {
        let combined = "\(command) \(arguments) \(terminalTitle)".lowercased()
        let basename = URL(fileURLWithPath: command.trimmingCharacters(in: .whitespaces)).lastPathComponent.lowercased()

        if basename == "claude" || combined.contains("/claude") || combined.contains("claude code") || combined.contains("claude-code") {
            return .claude
        }
        if basename == "gemini" || combined.contains("/gemini") || combined.contains("gemini-cli") || combined.contains("gemini cli") {
            return .gemini
        }
        if basename == "agy" || combined.contains("/agy") || combined.contains("antigravity") {
            return .antigravity
        }
        if combined.contains("codex") || combined.contains("aider") || combined.contains("opencode") {
            return .custom
        }
        return .none
    }

    public static func classify(
        detectedKind: AgentKind,
        recentOutput: String,
        secondsSinceLastOutput: TimeInterval,
        idleTimeoutSeconds: Int,
        bellTriggered: Bool = false,
        titleHint: String = ""
    ) -> AgentHeuristicResult {
        guard detectedKind != .none else {
            return AgentHeuristicResult(agentKind: .none, agentState: .none, detail: nil)
        }

        let clean = stripANSI(recentOutput)
        let tailLines = clean
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .suffix(6)
        let tailText = tailLines.joined(separator: "\n")
        let lowerTail = tailText.lowercased()
        let lowerTitle = titleHint.lowercased()

        if bellTriggered || lowerTitle.contains("waiting") || lowerTitle.contains("input") {
            return AgentHeuristicResult(
                agentKind: detectedKind,
                agentState: .waitingForInput,
                detail: "Needs input"
            )
        }

        for pattern in waitingPatterns {
            if lowerTail.contains(pattern.lowercased()) {
                return AgentHeuristicResult(
                    agentKind: detectedKind,
                    agentState: .waitingForInput,
                    detail: "Prompt: \(pattern)"
                )
            }
        }

        // Interactive prompt line ending with '>' or '?' after output paused briefly
        if let lastLine = tailLines.last,
           secondsSinceLastOutput >= 1.5,
           (lastLine == ">" || lastLine == "❯" || lastLine.hasSuffix("?") || lastLine.hasPrefix("? ")) {
            return AgentHeuristicResult(
                agentKind: detectedKind,
                agentState: .waitingForInput,
                detail: "Awaiting prompt"
            )
        }

        if secondsSinceLastOutput < 4.0 {
            return AgentHeuristicResult(
                agentKind: detectedKind,
                agentState: .running,
                detail: "Streaming output"
            )
        }

        if secondsSinceLastOutput >= Double(max(5, idleTimeoutSeconds)) {
            return AgentHeuristicResult(
                agentKind: detectedKind,
                agentState: .idle,
                detail: "Idle (\(Int(secondsSinceLastOutput))s)"
            )
        }

        return AgentHeuristicResult(
            agentKind: detectedKind,
            agentState: .running,
            detail: "Working"
        )
    }

    /// Walks the process table from `rootPID` down to find the deepest active AI agent descendant.
    public static func findAgentProcess(rootPID: Int32, in processes: [ProcessSnapshot]) -> ProcessSnapshot? {
        var childrenByPPID: [Int32: [ProcessSnapshot]] = [:]
        for proc in processes {
            childrenByPPID[proc.ppid, default: []].append(proc)
        }

        var queue: [Int32] = [rootPID]
        var visited: Set<Int32> = []
        var descendants: [ProcessSnapshot] = []

        while !queue.isEmpty {
            let current = queue.removeFirst()
            guard !visited.contains(current) else { continue }
            visited.insert(current)
            let children = childrenByPPID[current] ?? []
            descendants.append(contentsOf: children)
            queue.append(contentsOf: children.map(\.pid))
        }

        // Prefer deepest / newest agent match
        for proc in descendants.reversed() {
            if detectAgentKind(command: proc.command, arguments: proc.arguments) != .none {
                return proc
            }
        }
        return nil
    }
}

/// Queries macOS process list (`/bin/ps`) off the main thread to map shell PIDs to running AI agents.
public actor ProcessInspector {
    public init() {}

    public func readProcessTable() -> [ProcessSnapshot] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-eo", "pid=,ppid=,comm=,args="]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard let output = String(data: data, encoding: .utf8) else { return [] }
            return Self.parsePSOutput(output)
        } catch {
            return []
        }
    }

    public static func parsePSOutput(_ output: String) -> [ProcessSnapshot] {
        var snapshots: [ProcessSnapshot] = []
        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let parts = line.split(maxSplits: 3, omittingEmptySubsequences: true, whereSeparator: { $0.isWhitespace })
            guard parts.count >= 3,
                  let pid = Int32(parts[0]),
                  let ppid = Int32(parts[1]) else {
                continue
            }
            let comm = String(parts[2])
            let args = parts.count >= 4 ? String(parts[3]) : comm
            snapshots.append(ProcessSnapshot(pid: pid, ppid: ppid, command: comm, arguments: args))
        }
        return snapshots
    }
}
