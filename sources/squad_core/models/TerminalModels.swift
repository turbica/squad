import Foundation

/// A single terminal PTY session inside a tab (tabs have 1 or more split panes).
public struct TerminalPane: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var workingDirectory: String
    public var liveDirectory: String
    public var initialCommand: String?
    public var environment: [String: String]
    public var subscriptionProfileID: UUID?
    public var agentKind: AgentKind
    public var agentState: AgentState
    public var agentStatusDetail: String?
    public var terminalTitle: String
    public var lastActivityAt: Date
    public var isRunning: Bool
    public var exitCode: Int32?

    public init(
        id: UUID = UUID(),
        workingDirectory: String,
        liveDirectory: String? = nil,
        initialCommand: String? = nil,
        environment: [String: String] = [:],
        subscriptionProfileID: UUID? = nil,
        agentKind: AgentKind = .none,
        agentState: AgentState = .none,
        agentStatusDetail: String? = nil,
        terminalTitle: String = "",
        lastActivityAt: Date = Date(),
        isRunning: Bool = true,
        exitCode: Int32? = nil
    ) {
        self.id = id
        self.workingDirectory = workingDirectory
        self.liveDirectory = liveDirectory ?? workingDirectory
        self.initialCommand = initialCommand
        self.environment = environment
        self.subscriptionProfileID = subscriptionProfileID
        self.agentKind = agentKind
        self.agentState = agentState
        self.agentStatusDetail = agentStatusDetail
        self.terminalTitle = terminalTitle
        self.lastActivityAt = lastActivityAt
        self.isRunning = isRunning
        self.exitCode = exitCode
    }
}

/// A tab in the left sidebar representing a terminal workspace anchored to a project directory.
public struct TerminalTab: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var customTitle: String?
    public var rootDirectory: String
    public var rootSplit: SplitNode
    public var panes: [UUID: TerminalPane]
    public var focusedPaneID: UUID
    public var createdAt: Date
    public var gitBranch: String?
    public var gitDirtyCount: Int
    public var unreadAttention: Bool

    public init(
        id: UUID = UUID(),
        title: String? = nil,
        customTitle: String? = nil,
        rootDirectory: String,
        initialCommand: String? = nil,
        environment: [String: String] = [:],
        subscriptionProfileID: UUID? = nil,
        agentKind: AgentKind = .none,
        agentState: AgentState = .none
    ) {
        let paneID = UUID()
        let normalizedDir = (rootDirectory as NSString).expandingTildeInPath
        let pane = TerminalPane(
            id: paneID,
            workingDirectory: normalizedDir,
            initialCommand: initialCommand,
            environment: environment,
            subscriptionProfileID: subscriptionProfileID,
            agentKind: agentKind,
            agentState: agentState
        )
        self.id = id
        self.rootDirectory = normalizedDir
        self.customTitle = customTitle
        self.title = title ?? Self.deriveProjectName(from: normalizedDir)
        self.rootSplit = .leaf(paneID: paneID)
        self.panes = [paneID: pane]
        self.focusedPaneID = paneID
        self.createdAt = Date()
        self.gitBranch = nil
        self.gitDirtyCount = 0
        self.unreadAttention = false
    }

    public static func deriveProjectName(from path: String) -> String {
        let trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmed.isEmpty { return "/" }
        return URL(fileURLWithPath: path).lastPathComponent
    }

    public var projectName: String {
        Self.deriveProjectName(from: rootDirectory)
    }

    public var displayTitle: String {
        if let custom = customTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }
        if let focused = panes[focusedPaneID], !focused.terminalTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return focused.terminalTitle
        }
        return title
    }

    public var focusedPane: TerminalPane? {
        panes[focusedPaneID] ?? panes.values.first
    }

    public var paneCount: Int {
        panes.count
    }

    /// Highest-urgency agent state across all panes in this tab.
    public var effectiveAgentState: AgentState {
        panes.values
            .map(\.agentState)
            .min(by: { $0.priority < $1.priority }) ?? .none
    }

    /// Dominant agent kind in this tab (prefers focused pane if it has an agent).
    public var effectiveAgentKind: AgentKind {
        if let focused = panes[focusedPaneID], focused.agentKind != .none {
            return focused.agentKind
        }
        return panes.values.first(where: { $0.agentKind != .none })?.agentKind ?? .none
    }

    public var activeWorkingDirectory: String {
        focusedPane?.liveDirectory ?? rootDirectory
    }
}
