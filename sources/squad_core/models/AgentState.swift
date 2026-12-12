import Foundation

/// Execution status of an AI coding agent or shell inside a terminal pane.
public enum AgentState: String, Codable, CaseIterable, Identifiable, Sendable {
    case waitingForInput
    case running
    case idle
    case none

    public var id: String { rawValue }

    /// Sort priority when ordering states or determining a tab's aggregate state.
    /// Lower number = higher priority (appears first).
    public var priority: Int {
        switch self {
        case .waitingForInput: return 0
        case .running: return 1
        case .idle: return 2
        case .none: return 3
        }
    }

    public var displayName: String {
        switch self {
        case .waitingForInput: return "Waiting for Input"
        case .running: return "Running"
        case .idle: return "Idle"
        case .none: return "None"
        }
    }

    public var shortLabel: String {
        switch self {
        case .waitingForInput: return "Waiting"
        case .running: return "Running"
        case .idle: return "Idle"
        case .none: return "Shell"
        }
    }

    public var symbolName: String {
        switch self {
        case .waitingForInput: return "exclamationmark.bubble.fill"
        case .running: return "bolt.circle.fill"
        case .idle: return "moon.zzz.fill"
        case .none: return "terminal"
        }
    }

    public var hexColor: String {
        switch self {
        case .waitingForInput: return "#F59E0B"
        case .running: return "#22C55E"
        case .idle: return "#60A5FA"
        case .none: return "#71717A"
        }
    }
}

/// Identifies which AI agent or CLI tool is running in a pane.
public enum AgentKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case claude
    case gemini
    case antigravity
    case custom
    case none

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .claude: return "Claude Code"
        case .gemini: return "Gemini CLI"
        case .antigravity: return "Antigravity"
        case .custom: return "Custom Agent"
        case .none: return "Shell"
        }
    }

    public var badgeText: String {
        switch self {
        case .claude: return "CLAUDE"
        case .gemini: return "GEMINI"
        case .antigravity: return "AGY"
        case .custom: return "AGENT"
        case .none: return ""
        }
    }

    public var symbolName: String {
        switch self {
        case .claude: return "sparkles"
        case .gemini: return "diamond.fill"
        case .antigravity: return "orbit"
        case .custom: return "cpu"
        case .none: return "terminal"
        }
    }
}
