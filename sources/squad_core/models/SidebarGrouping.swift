import Foundation

/// Axis used to group terminal tabs in the left sidebar.
public enum GroupingAxis: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case project
    case agentState

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "None (Flat)"
        case .project: return "Project Directory"
        case .agentState: return "Agent State"
        }
    }
}

/// Nestable grouping configuration (primary axis -> optional secondary axis).
public struct SidebarGroupingConfig: Codable, Equatable, Sendable {
    public var primary: GroupingAxis
    public var secondary: GroupingAxis
    public var hideEmptyGroups: Bool
    public var showAgentCounts: Bool
    public var sortProjectsAlphabetically: Bool

    public init(
        primary: GroupingAxis = .project,
        secondary: GroupingAxis = .agentState,
        hideEmptyGroups: Bool = true,
        showAgentCounts: Bool = true,
        sortProjectsAlphabetically: Bool = true
    ) {
        self.primary = primary
        self.secondary = (secondary == primary) ? .none : secondary
        self.hideEmptyGroups = hideEmptyGroups
        self.showAgentCounts = showAgentCounts
        self.sortProjectsAlphabetically = sortProjectsAlphabetically
    }

    public mutating func sanitize() {
        if primary == .none {
            secondary = .none
        } else if secondary == primary {
            secondary = .none
        }
    }

    public var presetLabel: String {
        switch (primary, secondary) {
        case (.project, .agentState): return "Project ▸ State"
        case (.agentState, .project): return "State ▸ Project"
        case (.project, .none): return "Project"
        case (.agentState, .none): return "Agent State"
        default: return "Flat"
        }
    }
}

public enum SidebarFilterMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case all
    case waitingForInput
    case running
    case activeAgents

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .all: return "All"
        case .waitingForInput: return "Waiting"
        case .running: return "Running"
        case .activeAgents: return "Agents"
        }
    }

    public func matches(_ tab: TerminalTab) -> Bool {
        switch self {
        case .all:
            return true
        case .waitingForInput:
            return tab.effectiveAgentState == .waitingForInput
        case .running:
            return tab.effectiveAgentState == .running
        case .activeAgents:
            return tab.effectiveAgentKind != .none || tab.effectiveAgentState != .none
        }
    }
}

public enum SidebarGroupKind: Equatable, Sendable {
    case project(path: String)
    case agentState(AgentState)
}

/// Recursive group node rendered by the sidebar tree.
public struct SidebarGroupNode: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let kind: SidebarGroupKind
    public let gitBranch: String?
    public let gitDirtyCount: Int
    public let children: [SidebarGroupNode]
    public let tabs: [TerminalTab]

    public var totalTabCount: Int {
        tabs.count + children.reduce(0) { $0 + $1.totalTabCount }
    }

    public var waitingCount: Int {
        let own = tabs.filter { $0.effectiveAgentState == .waitingForInput }.count
        return own + children.reduce(0) { $0 + $1.waitingCount }
    }

    public var runningCount: Int {
        let own = tabs.filter { $0.effectiveAgentState == .running }.count
        return own + children.reduce(0) { $0 + $1.runningCount }
    }
}

public enum SidebarTreeResult: Equatable, Sendable {
    case flat([TerminalTab])
    case grouped([SidebarGroupNode])
}

/// Builds a flat or nested sidebar hierarchy from open terminal tabs.
public enum SidebarGrouper {
    public static func buildTree(
        tabs: [TerminalTab],
        config: SidebarGroupingConfig,
        filterMode: SidebarFilterMode = .all,
        searchQuery: String = ""
    ) -> SidebarTreeResult {
        var sanitized = config
        sanitized.sanitize()

        let normalizedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = tabs.filter { tab in
            guard filterMode.matches(tab) else { return false }
            guard !normalizedQuery.isEmpty else { return true }
            return tab.displayTitle.lowercased().contains(normalizedQuery)
                || tab.projectName.lowercased().contains(normalizedQuery)
                || tab.rootDirectory.lowercased().contains(normalizedQuery)
                || (tab.gitBranch?.lowercased().contains(normalizedQuery) ?? false)
                || tab.effectiveAgentKind.displayName.lowercased().contains(normalizedQuery)
        }

        if sanitized.primary == .none {
            return .flat(sortTabs(filtered))
        }

        let groups = group(
            tabs: filtered,
            axis: sanitized.primary,
            subAxis: sanitized.secondary,
            idPrefix: "root",
            config: sanitized
        )
        return .grouped(groups)
    }

    private static func group(
        tabs: [TerminalTab],
        axis: GroupingAxis,
        subAxis: GroupingAxis,
        idPrefix: String,
        config: SidebarGroupingConfig
    ) -> [SidebarGroupNode] {
        switch axis {
        case .none:
            return []
        case .project:
            let byProject = Dictionary(grouping: tabs, by: { $0.rootDirectory })
            let sortedKeys = byProject.keys.sorted { lhs, rhs in
                if config.sortProjectsAlphabetically {
                    let lName = TerminalTab.deriveProjectName(from: lhs).lowercased()
                    let rName = TerminalTab.deriveProjectName(from: rhs).lowercased()
                    if lName != rName { return lName < rName }
                    return lhs < rhs
                }
                return lhs < rhs
            }
            return sortedKeys.compactMap { path in
                let projectTabs = byProject[path] ?? []
                if config.hideEmptyGroups && projectTabs.isEmpty { return nil }
                let branch = projectTabs.compactMap(\.gitBranch).first
                let dirty = projectTabs.map(\.gitDirtyCount).max() ?? 0
                let nodeID = "\(idPrefix)|project:\(path)"
                let children: [SidebarGroupNode]
                let leafTabs: [TerminalTab]
                if subAxis != .none {
                    children = group(tabs: projectTabs, axis: subAxis, subAxis: .none, idPrefix: nodeID, config: config)
                    leafTabs = []
                } else {
                    children = []
                    leafTabs = sortTabs(projectTabs)
                }
                return SidebarGroupNode(
                    id: nodeID,
                    title: TerminalTab.deriveProjectName(from: path),
                    subtitle: abbreviateHome(path),
                    kind: .project(path: path),
                    gitBranch: branch,
                    gitDirtyCount: dirty,
                    children: children,
                    tabs: leafTabs
                )
            }

        case .agentState:
            let byState = Dictionary(grouping: tabs, by: { $0.effectiveAgentState })
            return AgentState.allCases.compactMap { state in
                let stateTabs = byState[state] ?? []
                if config.hideEmptyGroups && stateTabs.isEmpty { return nil }
                let nodeID = "\(idPrefix)|state:\(state.rawValue)"
                let children: [SidebarGroupNode]
                let leafTabs: [TerminalTab]
                if subAxis != .none {
                    children = group(tabs: stateTabs, axis: subAxis, subAxis: .none, idPrefix: nodeID, config: config)
                    leafTabs = []
                } else {
                    children = []
                    leafTabs = sortTabs(stateTabs)
                }
                return SidebarGroupNode(
                    id: nodeID,
                    title: state.displayName,
                    subtitle: nil,
                    kind: .agentState(state),
                    gitBranch: nil,
                    gitDirtyCount: 0,
                    children: children,
                    tabs: leafTabs
                )
            }
        }
    }

    private static func sortTabs(_ tabs: [TerminalTab]) -> [TerminalTab] {
        tabs.sorted { lhs, rhs in
            let lp = lhs.effectiveAgentState.priority
            let rp = rhs.effectiveAgentState.priority
            if lp != rp { return lp < rp }
            return lhs.createdAt < rhs.createdAt
        }
    }

    private static func abbreviateHome(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}
