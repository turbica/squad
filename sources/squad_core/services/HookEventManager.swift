import Foundation

/// Event payload written by `~/.config/squad/bin/squad-hook.sh` when Claude/Gemini hooks fire.
public struct HookEventPayload: Codable, Equatable, Sendable {
    public let paneId: String
    public let tabId: String?
    public let agent: String
    public let state: String
    public let detail: String?
    public let timestamp: TimeInterval

    public init(
        paneId: String,
        tabId: String? = nil,
        agent: String,
        state: String,
        detail: String? = nil,
        timestamp: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.paneId = paneId
        self.tabId = tabId
        self.agent = agent
        self.state = state
        self.detail = detail
        self.timestamp = timestamp
    }

    public var parsedPaneUUID: UUID? {
        UUID(uuidString: paneId)
    }

    public var parsedAgentKind: AgentKind {
        AgentKind(rawValue: agent.lowercased()) ?? .custom
    }

    public var parsedAgentState: AgentState {
        switch state.lowercased() {
        case "running": return .running
        case "waiting", "waitingforinput", "waiting_for_input": return .waitingForInput
        case "idle": return .idle
        case "none": return .none
        default: return .running
        }
    }
}

/// Watches `~/.config/squad/events/` for JSON hook event files emitted by CLI agents.
public final class HookEventManager {
    public let eventsDirectory: URL
    private var source: DispatchSourceFileSystemObject?
    private var directoryFD: Int32 = -1
    private var fallbackTimer: Timer?
    private let onEvent: (HookEventPayload) -> Void

    public static var defaultEventsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/squad/events", isDirectory: true)
    }

    public static var defaultPIDsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/squad/pids", isDirectory: true)
    }

    public init(eventsDirectory: URL = HookEventManager.defaultEventsDirectory, onEvent: @escaping (HookEventPayload) -> Void) {
        self.eventsDirectory = eventsDirectory
        self.onEvent = onEvent
    }

    deinit {
        stop()
    }

    public func start() {
        stop()
        try? FileManager.default.createDirectory(at: eventsDirectory, withIntermediateDirectories: true)

        directoryFD = open(eventsDirectory.path, O_EVTONLY)
        if directoryFD >= 0 {
            let src = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: directoryFD,
                eventMask: [.write, .extend, .rename],
                queue: DispatchQueue.global(qos: .utility)
            )
            src.setEventHandler { [weak self] in
                self?.drainEvents()
            }
            src.setCancelHandler { [fd = directoryFD] in
                if fd >= 0 { close(fd) }
            }
            src.resume()
            source = src
        }

        // Lightweight fallback poll ensures no event is missed across coalesced writes.
        fallbackTimer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            self?.drainEvents()
        }
        drainEvents()
    }

    public func stop() {
        source?.cancel()
        source = nil
        directoryFD = -1
        fallbackTimer?.invalidate()
        fallbackTimer = nil
    }

    public func drainEvents() {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: eventsDirectory,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        let jsonFiles = urls
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        let decoder = JSONDecoder()
        for url in jsonFiles {
            guard let data = try? Data(contentsOf: url),
                  let payload = try? decoder.decode(HookEventPayload.self, from: data) else {
                try? FileManager.default.removeItem(at: url)
                continue
            }
            try? FileManager.default.removeItem(at: url)
            DispatchQueue.main.async { [onEvent] in
                onEvent(payload)
            }
        }
    }
}

/// Safely installs and uninstalls Squad status hooks in `~/.claude/settings.json` and `~/.gemini/settings.json`.
public enum HookInstaller {
    private static let hookMarker = "squad-hook.sh"

    public static var defaultHookScriptURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/squad/bin/squad-hook.sh")
    }

    public static var claudeSettingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/settings.json")
    }

    public static var geminiSettingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/settings.json")
    }

    @discardableResult
    public static func ensureHookScript(at scriptURL: URL = defaultHookScriptURL) throws -> URL {
        let dir = scriptURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let script = """
        #!/bin/sh
        # Squad agent status bridge (safe no-op outside Squad)
        if [ -z "$SQUAD_PANE_ID" ] || [ -z "$SQUAD_EVENTS_DIR" ]; then
          exit 0
        fi
        AGENT="${1:-custom}"
        EVENT="${2:-running}"
        case "$EVENT" in
          PreToolUse|UserPromptSubmit|BeforeTool|running)
            STATE="running"
            DETAIL="Executing $EVENT"
            ;;
          Notification|waiting)
            STATE="waitingForInput"
            DETAIL="Waiting for user input"
            ;;
          Stop|AfterAgent|idle)
            STATE="idle"
            DETAIL="Turn finished"
            ;;
          *)
            STATE="running"
            DETAIL="$EVENT"
            ;;
        esac
        mkdir -p "$SQUAD_EVENTS_DIR"
        TS=$(date +%s)
        RAND="$$_$(date +%s)"
        TMP="$SQUAD_EVENTS_DIR/.tmp_${RAND}.json"
        OUT="$SQUAD_EVENTS_DIR/${TS}_${RAND}.json"
        printf '{"paneId":"%s","tabId":"%s","agent":"%s","state":"%s","detail":"%s","timestamp":%s}\n' \
          "$SQUAD_PANE_ID" "${SQUAD_TAB_ID:-}" "$AGENT" "$STATE" "$DETAIL" "$TS" > "$TMP" && mv "$TMP" "$OUT"
        exit 0
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        return scriptURL
    }

    public static func isClaudeHookInstalled(settingsURL: URL = claudeSettingsURL) -> Bool {
        containsSquadHook(at: settingsURL)
    }

    public static func isGeminiHookInstalled(settingsURL: URL = geminiSettingsURL) -> Bool {
        containsSquadHook(at: settingsURL)
    }

    public static func setClaudeHooksEnabled(
        _ enabled: Bool,
        settingsURL: URL = claudeSettingsURL,
        scriptURL: URL = defaultHookScriptURL
    ) throws {
        if enabled {
            try ensureHookScript(at: scriptURL)
            try mergeHooks(
                in: settingsURL,
                entries: [
                    ("PreToolUse", "\"\(scriptURL.path)\" claude PreToolUse"),
                    ("UserPromptSubmit", "\"\(scriptURL.path)\" claude UserPromptSubmit"),
                    ("Notification", "\"\(scriptURL.path)\" claude Notification"),
                    ("Stop", "\"\(scriptURL.path)\" claude Stop")
                ]
            )
        } else {
            try removeSquadHooks(from: settingsURL)
        }
    }

    public static func setGeminiHooksEnabled(
        _ enabled: Bool,
        settingsURL: URL = geminiSettingsURL,
        scriptURL: URL = defaultHookScriptURL
    ) throws {
        if enabled {
            try ensureHookScript(at: scriptURL)
            try mergeHooks(
                in: settingsURL,
                entries: [
                    ("BeforeTool", "\"\(scriptURL.path)\" gemini BeforeTool"),
                    ("Notification", "\"\(scriptURL.path)\" gemini Notification"),
                    ("AfterAgent", "\"\(scriptURL.path)\" gemini AfterAgent")
                ]
            )
        } else {
            try removeSquadHooks(from: settingsURL)
        }
    }

    private static func containsSquadHook(at url: URL) -> Bool {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return false }
        return text.contains(hookMarker)
    }

    private static func readJSONDict(at url: URL) throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return [:]
        }
        let data = try Data(contentsOf: url)
        guard !data.isEmpty else { return [:] }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "SquadHooks", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid JSON object in \(url.path)"])
        }
        return obj
    }

    private static func writeJSONDict(_ dict: [String: Any], to url: URL) throws {
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: url.path) {
            let backup = url.appendingPathExtension("squad.bak")
            if !FileManager.default.fileExists(atPath: backup.path) {
                try? FileManager.default.copyItem(at: url, to: backup)
            }
        }
        let data = try JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic)
    }

    private static func mergeHooks(in url: URL, entries: [(event: String, command: String)]) throws {
        var root = try readJSONDict(at: url)
        var hooks = (root["hooks"] as? [String: Any]) ?? [:]

        for (event, command) in entries {
            var groups = (hooks[event] as? [[String: Any]]) ?? []
            // Remove existing squad hook group before inserting fresh one
            groups.removeAll { group in
                guard let inner = group["hooks"] as? [[String: Any]] else { return false }
                return inner.contains { ($0["command"] as? String)?.contains(hookMarker) == true }
            }
            let squadGroup: [String: Any] = [
                "matcher": "",
                "hooks": [
                    [
                        "type": "command",
                        "command": command,
                        "timeout": 5
                    ]
                ]
            ]
            groups.append(squadGroup)
            hooks[event] = groups
        }

        root["hooks"] = hooks
        try writeJSONDict(root, to: url)
    }

    private static func removeSquadHooks(from url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        var root = try readJSONDict(at: url)
        guard var hooks = root["hooks"] as? [String: Any] else { return }

        for (event, value) in hooks {
            guard var groups = value as? [[String: Any]] else { continue }
            groups.removeAll { group in
                guard let inner = group["hooks"] as? [[String: Any]] else { return false }
                return inner.contains { ($0["command"] as? String)?.contains(hookMarker) == true }
            }
            if groups.isEmpty {
                hooks.removeValue(forKey: event)
            } else {
                hooks[event] = groups
            }
        }

        if hooks.isEmpty {
            root.removeValue(forKey: "hooks")
        } else {
            root["hooks"] = hooks
        }
        try writeJSONDict(root, to: url)
    }
}
