import Foundation

public struct PersistedSession: Codable, Equatable, Sendable {
    public let tabs: [TerminalTab]
    public let selectedTabID: UUID?
    public let savedAt: Date

    public init(tabs: [TerminalTab], selectedTabID: UUID?, savedAt: Date = Date()) {
        self.tabs = tabs
        self.selectedTabID = selectedTabID
        self.savedAt = savedAt
    }
}

public enum SessionStore {
    public static var defaultURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("Squad", isDirectory: true)
            .appendingPathComponent("session.json")
    }

    public static func load(from url: URL = defaultURL) -> PersistedSession? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard var session = try? decoder.decode(PersistedSession.self, from: data) else {
            return nil
        }

        // Reset transient runtime flags when restoring a previous session
        let sanitizedTabs: [TerminalTab] = session.tabs.map { tab in
            var t = tab
            t.unreadAttention = false
            for (paneID, var pane) in t.panes {
                pane.agentState = .none
                pane.agentStatusDetail = nil
                pane.isRunning = true
                pane.exitCode = nil
                t.panes[paneID] = pane
            }
            return t
        }
        session = PersistedSession(tabs: sanitizedTabs, selectedTabID: session.selectedTabID, savedAt: session.savedAt)
        return session
    }

    public static func save(_ session: PersistedSession, to url: URL = defaultURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(session)
        try data.write(to: url, options: .atomic)
    }
}
