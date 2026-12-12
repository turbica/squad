import Foundation

public struct ProviderMetricBar: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let valueText: String
    public let subtitle: String?
    public let progress: Double
    public let accentHex: String

    public init(
        id: String,
        label: String,
        valueText: String,
        subtitle: String? = nil,
        progress: Double,
        accentHex: String
    ) {
        self.id = id
        self.label = label
        self.valueText = valueText
        self.subtitle = subtitle
        self.progress = min(max(progress, 0.0), 1.0)
        self.accentHex = accentHex
    }
}

public struct UsageRecord: Codable, Equatable, Sendable {
    public let timestamp: Date
    public let provider: ProviderKind
    public let model: String
    public let inputTokens: Int
    public let outputTokens: Int
    public let cacheReadTokens: Int
    public let cacheCreationTokens: Int
    public let estimatedCostUSD: Double
    public let sessionID: String?
    public let messageID: String?

    public init(
        timestamp: Date,
        provider: ProviderKind,
        model: String,
        inputTokens: Int,
        outputTokens: Int,
        cacheReadTokens: Int = 0,
        cacheCreationTokens: Int = 0,
        estimatedCostUSD: Double? = nil,
        sessionID: String? = nil,
        messageID: String? = nil
    ) {
        self.timestamp = timestamp
        self.provider = provider
        self.model = model
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cacheReadTokens = cacheReadTokens
        self.cacheCreationTokens = cacheCreationTokens
        self.estimatedCostUSD = estimatedCostUSD ?? UsagePricing.estimateCostUSD(
            provider: provider,
            model: model,
            inputTokens: inputTokens,
            outputTokens: outputTokens,
            cacheReadTokens: cacheReadTokens,
            cacheCreationTokens: cacheCreationTokens
        )
        self.sessionID = sessionID
        self.messageID = messageID
    }

    public var totalTokens: Int {
        inputTokens + outputTokens + cacheReadTokens + cacheCreationTokens
    }
}

public struct DailyUsagePoint: Identifiable, Equatable, Sendable {
    public let id: String
    public let date: Date
    public let label: String
    public let provider: ProviderKind
    public let tokens: Int
    public let estimatedCostUSD: Double
    public let sessions: Int
}

public struct ModelUsageBreakdown: Identifiable, Equatable, Sendable {
    public var id: String { "\(provider.rawValue)-\(model)" }
    public let provider: ProviderKind
    public let model: String
    public let tokens: Int
    public let estimatedCostUSD: Double
}

public struct ProviderUsageSummary: Identifiable, Equatable, Sendable {
    public var id: String { provider.rawValue }
    public let provider: ProviderKind
    public let fiveHourTokens: Int
    public let fiveHourMessages: Int
    public let fiveHourMessageLimit: Int
    public let sevenDayTokens: Int
    public let sevenDayTokenLimit: Int
    public let thirtyDayTokens: Int
    public let thirtyDayCostUSD: Double
    public let thirtyDaySessionCount: Int
    public let monthlyBudgetUSD: Double
    public let hasLocalData: Bool

    public let primaryUsedFraction: Double
    public let primaryDisplayLabel: String
    public let metricBars: [ProviderMetricBar]
    public let isLiveQuota: Bool
    public let statusBanner: String?
    public let sourceDescription: String

    public init(
        provider: ProviderKind,
        fiveHourTokens: Int,
        fiveHourMessages: Int,
        fiveHourMessageLimit: Int,
        sevenDayTokens: Int,
        sevenDayTokenLimit: Int,
        thirtyDayTokens: Int,
        thirtyDayCostUSD: Double,
        thirtyDaySessionCount: Int,
        monthlyBudgetUSD: Double,
        hasLocalData: Bool,
        primaryUsedFraction: Double? = nil,
        primaryDisplayLabel: String? = nil,
        metricBars: [ProviderMetricBar] = [],
        isLiveQuota: Bool = false,
        statusBanner: String? = nil,
        sourceDescription: String = ""
    ) {
        self.provider = provider
        self.fiveHourTokens = fiveHourTokens
        self.fiveHourMessages = fiveHourMessages
        self.fiveHourMessageLimit = fiveHourMessageLimit
        self.sevenDayTokens = sevenDayTokens
        self.sevenDayTokenLimit = sevenDayTokenLimit
        self.thirtyDayTokens = thirtyDayTokens
        self.thirtyDayCostUSD = thirtyDayCostUSD
        self.thirtyDaySessionCount = thirtyDaySessionCount
        self.monthlyBudgetUSD = monthlyBudgetUSD
        self.hasLocalData = hasLocalData

        let fallbackRatio = max(
            fiveHourMessageLimit > 0 ? min(Double(fiveHourMessages) / Double(fiveHourMessageLimit), 1.0) : 0.0,
            sevenDayTokenLimit > 0 ? min(Double(sevenDayTokens) / Double(sevenDayTokenLimit), 1.0) : 0.0
        )
        let resolvedRatio = min(max(primaryUsedFraction ?? fallbackRatio, 0.0), 1.0)
        self.primaryUsedFraction = resolvedRatio
        self.primaryDisplayLabel = primaryDisplayLabel ?? "\(Int((resolvedRatio * 100.0).rounded()))%"
        self.metricBars = metricBars
        self.isLiveQuota = isLiveQuota
        self.statusBanner = statusBanner
        self.sourceDescription = sourceDescription
    }

    public var fiveHourProgress: Double {
        guard fiveHourMessageLimit > 0 else { return 0 }
        return min(Double(fiveHourMessages) / Double(fiveHourMessageLimit), 1.0)
    }

    public var sevenDayProgress: Double {
        guard sevenDayTokenLimit > 0 else { return 0 }
        return min(Double(sevenDayTokens) / Double(sevenDayTokenLimit), 1.0)
    }

    public var budgetProgress: Double {
        guard monthlyBudgetUSD > 0 else { return 0 }
        return min(thirtyDayCostUSD / monthlyBudgetUSD, 1.0)
    }
}

public struct UsageMetricsSnapshot: Equatable, Sendable {
    public let generatedAt: Date
    public let summaries: [ProviderKind: ProviderUsageSummary]
    public let dailyPoints: [DailyUsagePoint]
    public let modelBreakdown: [ModelUsageBreakdown]
    public let sourceNote: String

    public static let empty = UsageMetricsSnapshot(
        generatedAt: Date(),
        summaries: [:],
        dailyPoints: [],
        modelBreakdown: [],
        sourceNote: "Waiting for quota sync"
    )
}

// MARK: - Live Quota Snapshots & Parsers

public struct AgyQuotaSnapshot: Codable, Equatable, Sendable {
    public let fetchedAt: Date
    public let geminiPrimaryUsedFraction: Double
    public let geminiBars: [ProviderMetricBar]
    public let claudeGPTBars: [ProviderMetricBar]

    public init(
        fetchedAt: Date = Date(),
        geminiPrimaryUsedFraction: Double,
        geminiBars: [ProviderMetricBar],
        claudeGPTBars: [ProviderMetricBar]
    ) {
        self.fetchedAt = fetchedAt
        self.geminiPrimaryUsedFraction = min(max(geminiPrimaryUsedFraction, 0.0), 1.0)
        self.geminiBars = geminiBars
        self.claudeGPTBars = claudeGPTBars
    }
}

public struct ClaudeQuotaSnapshot: Codable, Equatable, Sendable {
    public let fetchedAt: Date
    public let primaryUsedFraction: Double
    public let bars: [ProviderMetricBar]
    public let sourceLabel: String

    public init(
        fetchedAt: Date = Date(),
        primaryUsedFraction: Double,
        bars: [ProviderMetricBar],
        sourceLabel: String = "Claude OAuth"
    ) {
        self.fetchedAt = fetchedAt
        self.primaryUsedFraction = min(max(primaryUsedFraction, 0.0), 1.0)
        self.bars = bars
        self.sourceLabel = sourceLabel
    }
}

public struct MetricsLiveCache: Codable, Equatable, Sendable {
    public var agyQuota: AgyQuotaSnapshot?
    public var claudeQuota: ClaudeQuotaSnapshot?
    public var claudeAuthBanner: String?
    public var lastFetchAttempt: Date?

    public init(
        agyQuota: AgyQuotaSnapshot? = nil,
        claudeQuota: ClaudeQuotaSnapshot? = nil,
        claudeAuthBanner: String? = nil,
        lastFetchAttempt: Date? = nil
    ) {
        self.agyQuota = agyQuota
        self.claudeQuota = claudeQuota
        self.claudeAuthBanner = claudeAuthBanner
        self.lastFetchAttempt = lastFetchAttempt
    }
}

public enum AgyUsageParser {
    public static func parse(data: Data, now: Date = Date()) -> AgyQuotaSnapshot? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let command = root["command"] as? [String: Any],
              let dataObj = command["data"] as? [String: Any],
              let groups = dataObj["groups"] as? [[String: Any]] else {
            return nil
        }

        var geminiBars: [ProviderMetricBar] = []
        var claudeGPTBars: [ProviderMetricBar] = []
        var geminiMaxUsed: Double = 0.0

        for group in groups {
            let groupName = (group["name"] as? String) ?? ""
            let lowerGroup = groupName.lowercased()
            let isGeminiGroup = lowerGroup.contains("gemini")
            let buckets = (group["buckets"] as? [[String: Any]]) ?? []

            // Order 5h before weekly for clean presentation
            let orderedBuckets = buckets.sorted { lhs, rhs in
                let lw = ((lhs["window"] as? String) ?? "") == "5h" ? 0 : 1
                let rw = ((rhs["window"] as? String) ?? "") == "5h" ? 0 : 1
                return lw < rw
            }

            for bucket in orderedBuckets {
                guard let remainingRaw = bucket["remaining_fraction"] as? Double else { continue }
                let remaining = min(max(remainingRaw, 0.0), 1.0)
                let used = min(max(1.0 - remaining, 0.0), 1.0)
                let usedPct = Int((used * 100.0).rounded())
                let remainingPct = Int((remaining * 100.0).rounded())

                let window = (bucket["window"] as? String) ?? ""
                let windowLabel = window == "5h" ? "5h Window" : (window == "weekly" ? "Weekly Limit" : ((bucket["name"] as? String) ?? "Quota"))
                let resetStr = (bucket["reset_time"] as? String).flatMap { UsageDateFormatting.formatCountdown(isoTimestamp: $0, now: now) }

                let prefix = isGeminiGroup ? "Gemini" : "Claude/GPT (AGY)"
                let accent = isGeminiGroup ? "#4285F4" : "#A855F7"
                let bar = ProviderMetricBar(
                    id: (bucket["id"] as? String) ?? "\(prefix)-\(window)",
                    label: "\(prefix) · \(windowLabel)",
                    valueText: "\(usedPct)% used (\(remainingPct)% left)",
                    subtitle: resetStr,
                    progress: used,
                    accentHex: accent
                )

                if isGeminiGroup {
                    geminiBars.append(bar)
                    geminiMaxUsed = max(geminiMaxUsed, used)
                } else {
                    claudeGPTBars.append(bar)
                }
            }
        }

        guard !geminiBars.isEmpty || !claudeGPTBars.isEmpty else { return nil }
        return AgyQuotaSnapshot(
            fetchedAt: now,
            geminiPrimaryUsedFraction: geminiMaxUsed,
            geminiBars: geminiBars,
            claudeGPTBars: claudeGPTBars
        )
    }
}

public enum ClaudeOAuthUsageParser {
    public static func parse(data: Data, now: Date = Date()) -> ClaudeQuotaSnapshot? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        // Ignore API error payloads
        if root["error"] != nil { return nil }

        var bars: [ProviderMetricBar] = []
        var maxPrimaryUsed: Double = 0.0

        func addWindow(key: String, label: String, accentHex: String, contributesToPrimary: Bool) {
            guard let windowObj = root[key] as? [String: Any],
                  let utilPct = windowObj["utilization"] as? Double else {
                return
            }
            let used = min(max(utilPct / 100.0, 0.0), 1.0)
            let pctInt = Int(utilPct.rounded())
            let resetText = (windowObj["resets_at"] as? String).flatMap { UsageDateFormatting.formatCountdown(isoTimestamp: $0, now: now) }
            if contributesToPrimary {
                maxPrimaryUsed = max(maxPrimaryUsed, used)
            }
            bars.append(ProviderMetricBar(
                id: "claude-\(key)",
                label: label,
                valueText: "\(pctInt)% used",
                subtitle: resetText,
                progress: used,
                accentHex: accentHex
            ))
        }

        addWindow(key: "five_hour", label: "5h Session Limit", accentHex: "#D97757", contributesToPrimary: true)
        addWindow(key: "seven_day", label: "7d Weekly Limit", accentHex: "#D97757", contributesToPrimary: true)
        addWindow(key: "seven_day_opus", label: "7d Opus Limit", accentHex: "#F59E0B", contributesToPrimary: false)
        addWindow(key: "seven_day_sonnet", label: "7d Sonnet Limit", accentHex: "#FB923C", contributesToPrimary: false)

        if let extra = root["extra_usage"] as? [String: Any],
           (extra["is_enabled"] as? Bool) == true,
           let utilPct = extra["utilization"] as? Double {
            let used = min(max(utilPct / 100.0, 0.0), 1.0)
            let usedCredits = extra["used_credits"] as? Double
            let monthlyLimit = extra["monthly_limit"] as? Double
            let valueStr: String
            if let usedCredits, let monthlyLimit {
                valueStr = String(format: "$%.2f / $%.0f (%d%%)", usedCredits / 100.0, monthlyLimit / 100.0, Int(utilPct.rounded()))
            } else {
                valueStr = "\(Int(utilPct.rounded()))% used"
            }
            bars.append(ProviderMetricBar(
                id: "claude-extra_usage",
                label: "Extra Usage",
                valueText: valueStr,
                subtitle: nil,
                progress: used,
                accentHex: "#F59E0B"
            ))
        }

        guard !bars.isEmpty else { return nil }
        return ClaudeQuotaSnapshot(
            fetchedAt: now,
            primaryUsedFraction: maxPrimaryUsed,
            bars: bars,
            sourceLabel: "Claude OAuth"
        )
    }
}

public enum ClaudeLiveBridgeParser {
    public static func parse(data: Data, now: Date = Date(), maxAgeSeconds: TimeInterval = 1200) -> ClaudeQuotaSnapshot? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rateLimits = root["rate_limits"] as? [String: Any] else {
            return nil
        }

        if let ts = root["updated_at"] as? TimeInterval {
            let updatedAt = Date(timeIntervalSince1970: ts)
            if now.timeIntervalSince(updatedAt) > maxAgeSeconds {
                return nil
            }
        }

        var bars: [ProviderMetricBar] = []
        var maxUsed: Double = 0.0

        func addLimit(key: String, label: String) {
            guard let obj = rateLimits[key] as? [String: Any],
                  let pct = obj["used_percentage"] as? Double else { return }
            let used = min(max(pct / 100.0, 0.0), 1.0)
            maxUsed = max(maxUsed, used)
            var resetText: String?
            if let epoch = obj["resets_at"] as? Double {
                resetText = UsageDateFormatting.formatCountdown(date: Date(timeIntervalSince1970: epoch), now: now)
            } else if let iso = obj["resets_at"] as? String {
                resetText = UsageDateFormatting.formatCountdown(isoTimestamp: iso, now: now)
            }
            bars.append(ProviderMetricBar(
                id: "claude-bridge-\(key)",
                label: label,
                valueText: "\(Int(pct.rounded()))% used",
                subtitle: resetText,
                progress: used,
                accentHex: "#D97757"
            ))
        }

        addLimit(key: "five_hour", label: "5h Session Limit")
        addLimit(key: "seven_day", label: "7d Weekly Limit")

        guard !bars.isEmpty else { return nil }
        return ClaudeQuotaSnapshot(
            fetchedAt: now,
            primaryUsedFraction: maxUsed,
            bars: bars,
            sourceLabel: "Claude Live Session"
        )
    }
}

enum UsageDateFormatting {
    private static let isoWithFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoBasic: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parseISO(_ raw: String) -> Date? {
        isoWithFrac.date(from: raw) ?? isoBasic.date(from: raw)
    }

    static func formatCountdown(isoTimestamp: String, now: Date) -> String? {
        guard let target = parseISO(isoTimestamp) else { return nil }
        return formatCountdown(date: target, now: now)
    }

    static func formatCountdown(date target: Date, now: Date) -> String {
        let seconds = Int(target.timeIntervalSince(now))
        if seconds <= 0 {
            return "Resets soon"
        }
        let totalMinutes = seconds / 60
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        if hours >= 24 {
            let days = hours / 24
            let remHours = hours % 24
            return "Resets in \(days)d \(remHours)h"
        }
        if hours > 0 {
            return String(format: "Resets in %dh %02dm", hours, mins)
        }
        return "Resets in \(max(1, mins))m"
    }

    static func formatCompactTokens(_ count: Int) -> String {
        if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000.0)
        }
        if count >= 1_000 {
            return String(format: "%.1fK", Double(count) / 1_000.0)
        }
        return "\(count)"
    }
}

public enum UsagePricing {
    /// Approximate per-1M-token USD pricing for local subscription/API cost estimation.
    public static func estimateCostUSD(
        provider: ProviderKind,
        model: String,
        inputTokens: Int,
        outputTokens: Int,
        cacheReadTokens: Int = 0,
        cacheCreationTokens: Int = 0
    ) -> Double {
        let lower = model.lowercased()
        let rates: (input: Double, output: Double, cacheRead: Double, cacheCreate: Double)
        switch provider {
        case .claude:
            if lower.contains("opus") {
                rates = (15.0, 75.0, 1.5, 18.75)
            } else if lower.contains("haiku") {
                rates = (0.8, 4.0, 0.08, 1.0)
            } else {
                rates = (3.0, 15.0, 0.3, 3.75)
            }
        case .gemini, .antigravity:
            if lower.contains("flash") {
                rates = (0.15, 0.60, 0.0375, 0.15)
            } else {
                rates = (1.25, 10.0, 0.31, 1.25)
            }
        case .custom:
            rates = (2.0, 8.0, 0.2, 2.0)
        }

        let m = 1_000_000.0
        return (Double(inputTokens) / m) * rates.input
            + (Double(outputTokens) / m) * rates.output
            + (Double(cacheReadTokens) / m) * rates.cacheRead
            + (Double(cacheCreationTokens) / m) * rates.cacheCreate
    }
}

public struct SquadLedgerEvent: Codable, Equatable, Sendable {
    public let timestamp: Date
    public let provider: ProviderKind
    public let profileName: String
    public let model: String
    public let sessionID: String
    public let estimatedInputTokens: Int
    public let estimatedOutputTokens: Int

    public init(
        timestamp: Date = Date(),
        provider: ProviderKind,
        profileName: String,
        model: String,
        sessionID: String,
        estimatedInputTokens: Int = 0,
        estimatedOutputTokens: Int = 0
    ) {
        self.timestamp = timestamp
        self.provider = provider
        self.profileName = profileName
        self.model = model
        self.sessionID = sessionID
        self.estimatedInputTokens = estimatedInputTokens
        self.estimatedOutputTokens = estimatedOutputTokens
    }
}

/// Fetches live quota from `agy usage --json` & Anthropic OAuth (`api.anthropic.com/api/oauth/usage`),
/// merges deduplicated local Claude/Gemini/Squad logs, and caches non-secret quota snapshots.
public final class UsageMetricsService: @unchecked Sendable {
    private struct CachedFileRecords {
        let modificationDate: Date
        let fileSize: UInt64
        let records: [UsageRecord]
    }

    private var fileCache: [String: CachedFileRecords] = [:]
    private let lock = NSLock()
    private var liveCache: MetricsLiveCache = MetricsLiveCache()
    private var didLoadLiveCache = false

    public static var defaultLedgerURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/squad/usage-ledger.jsonl")
    }

    public static var defaultMetricsCacheURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/squad/metrics-cache.json")
    }

    public static var defaultClaudeLiveBridgeURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/squad/claude-live-usage.json")
    }

    public init() {}

    public func recordSessionLaunch(
        provider: ProviderKind,
        profileName: String,
        sessionID: String,
        ledgerURL: URL = defaultLedgerURL
    ) {
        let model: String
        switch provider {
        case .claude: model = "claude-sonnet"
        case .gemini: model = "gemini-2.5-pro"
        case .antigravity: model = "antigravity"
        case .custom: model = "custom"
        }

        let event = SquadLedgerEvent(
            timestamp: Date(),
            provider: provider,
            profileName: profileName,
            model: model,
            sessionID: sessionID
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(event),
              var line = String(data: data, encoding: .utf8) else {
            return
        }
        line.append("\n")

        do {
            try FileManager.default.createDirectory(at: ledgerURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: ledgerURL.path) {
                let handle = try FileHandle(forWritingTo: ledgerURL)
                try handle.seekToEnd()
                if let bytes = line.data(using: .utf8) {
                    try handle.write(contentsOf: bytes)
                }
                try handle.close()
            } else {
                try line.write(to: ledgerURL, atomically: true, encoding: .utf8)
            }
        } catch {
            // Non-fatal
        }
    }

    public func collectSnapshot(
        profiles: [SubscriptionProfile],
        timeRange: MetricsTimeRange,
        now: Date = Date(),
        forceLive: Bool = false,
        includeLiveSources: Bool = true,
        claudeProjectsURL: URL? = nil,
        geminiRootURL: URL? = nil,
        ledgerURL: URL = defaultLedgerURL,
        cacheURL: URL = defaultMetricsCacheURL,
        claudeBridgeURL: URL = defaultClaudeLiveBridgeURL
    ) -> UsageMetricsSnapshot {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let claudeDir = claudeProjectsURL ?? home.appendingPathComponent(".claude/projects", isDirectory: true)
        let geminiDir = geminiRootURL ?? home.appendingPathComponent(".gemini", isDirectory: true)

        var records: [UsageRecord] = []
        var sources: [String] = []

        let claudeRecords = scanClaudeProjects(at: claudeDir, now: now)
        if !claudeRecords.isEmpty {
            records.append(contentsOf: claudeRecords)
            sources.append("Claude JSONL")
        }

        let geminiRecords = scanGeminiLogs(at: geminiDir, now: now)
        if !geminiRecords.isEmpty {
            records.append(contentsOf: geminiRecords)
            sources.append("Gemini logs")
        }

        let ledgerRecords = readLedger(at: ledgerURL)
        if !ledgerRecords.isEmpty {
            records.append(contentsOf: ledgerRecords)
            sources.append("Squad sessions")
        }

        var resolvedCache = loadLiveCacheIfNeeded(from: cacheURL)
        if includeLiveSources {
            let shouldRefreshLive: Bool
            if forceLive {
                shouldRefreshLive = true
            } else if let lastAttempt = resolvedCache.lastFetchAttempt {
                shouldRefreshLive = now.timeIntervalSince(lastAttempt) >= 30.0
            } else {
                shouldRefreshLive = true
            }

            if shouldRefreshLive {
                resolvedCache = refreshLiveSources(existing: resolvedCache, now: now, cacheURL: cacheURL)
            }
        }

        // Check optional live statusline bridge if OAuth wasn't refreshed
        var effectiveClaudeQuota = resolvedCache.claudeQuota
        var effectiveClaudeBanner = resolvedCache.claudeAuthBanner
        if let bridgeData = try? Data(contentsOf: claudeBridgeURL),
           let bridgeSnapshot = ClaudeLiveBridgeParser.parse(data: bridgeData, now: now) {
            if effectiveClaudeQuota == nil || bridgeSnapshot.fetchedAt > (effectiveClaudeQuota?.fetchedAt ?? .distantPast) {
                effectiveClaudeQuota = bridgeSnapshot
                effectiveClaudeBanner = nil
            }
        }

        if resolvedCache.agyQuota != nil {
            sources.insert("agy live quota", at: 0)
        }
        if effectiveClaudeQuota != nil {
            sources.insert("Claude live quota", at: 0)
        }

        let note = sources.isEmpty
            ? "Waiting for Claude/agy quota or sessions"
            : sources.joined(separator: " • ")

        return Self.aggregate(
            records: records,
            profiles: profiles,
            timeRange: timeRange,
            now: now,
            sourceNote: note,
            agyQuota: resolvedCache.agyQuota,
            claudeQuota: effectiveClaudeQuota,
            claudeAuthBanner: effectiveClaudeBanner
        )
    }

    // MARK: - Live Source Fetchers

    private func loadLiveCacheIfNeeded(from url: URL) -> MetricsLiveCache {
        lock.lock()
        let alreadyLoaded = didLoadLiveCache
        let current = liveCache
        lock.unlock()

        if alreadyLoaded {
            return current
        }

        var loaded = MetricsLiveCache()
        if let data = try? Data(contentsOf: url) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let decoded = try? decoder.decode(MetricsLiveCache.self, from: data) {
                loaded = decoded
            }
        }

        lock.lock()
        liveCache = loaded
        didLoadLiveCache = true
        lock.unlock()
        return loaded
    }

    private func saveLiveCache(_ cache: MetricsLiveCache, to url: URL) {
        lock.lock()
        liveCache = cache
        didLoadLiveCache = true
        lock.unlock()

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(cache) {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
    }

    private func refreshLiveSources(existing: MetricsLiveCache, now: Date, cacheURL: URL) -> MetricsLiveCache {
        var updated = existing
        updated.lastFetchAttempt = now

        let group = DispatchGroup()
        let resultLock = NSLock()
        var agyResult: AgyQuotaSnapshot?
        var claudeOutcome: ClaudeFetchOutcome = .noCredentials

        group.enter()
        DispatchQueue.global(qos: .utility).async {
            let fetched = Self.fetchAgyUsage(now: now)
            resultLock.lock()
            agyResult = fetched
            resultLock.unlock()
            group.leave()
        }

        group.enter()
        DispatchQueue.global(qos: .utility).async {
            let outcome = Self.fetchClaudeOAuthUsage(now: now)
            resultLock.lock()
            claudeOutcome = outcome
            resultLock.unlock()
            group.leave()
        }

        _ = group.wait(timeout: .now() + 14.0)

        if let agyResult {
            updated.agyQuota = agyResult
        }

        switch claudeOutcome {
        case .success(let snapshot):
            updated.claudeQuota = snapshot
            updated.claudeAuthBanner = nil
        case .expiredAuth:
            updated.claudeQuota = nil
            updated.claudeAuthBanner = "OAuth expired — run /login in Claude Code"
        case .noCredentials:
            if updated.claudeQuota == nil {
                updated.claudeAuthBanner = "Run /login in Claude Code for live 5h/7d %"
            }
        case .transientError:
            // Preserve last cached live quota if available
            break
        }

        saveLiveCache(updated, to: cacheURL)
        return updated
    }

    private enum ClaudeFetchOutcome {
        case success(ClaudeQuotaSnapshot)
        case expiredAuth
        case noCredentials
        case transientError
    }

    private static func locateAgyExecutable() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "\(home)/.local/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
            "/usr/bin/agy"
        ]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        if let pathEnv = ProcessInfo.processInfo.environment["PATH"] {
            for dir in pathEnv.split(separator: ":") {
                let candidate = "\(dir)/agy"
                if FileManager.default.isExecutableFile(atPath: candidate) {
                    return candidate
                }
            }
        }
        return nil
    }

    private static func fetchAgyUsage(now: Date) -> AgyQuotaSnapshot? {
        guard let agyPath = locateAgyExecutable() else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: agyPath)
        process.arguments = ["usage", "--json"]

        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let existingPath = env["PATH"] ?? "/usr/bin:/bin"
        env["PATH"] = "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:\(existingPath)"
        process.environment = env

        let outPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return nil
        }

        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        if done.wait(timeout: .now() + 12.0) == .timedOut {
            process.terminate()
            return nil
        }

        guard process.terminationStatus == 0 else { return nil }
        let data = outPipe.fileHandleForReading.readDataToEndOfFile()
        return AgyUsageParser.parse(data: data, now: now)
    }

    private static func readClaudeOAuthToken() -> String? {
        // 1. Keychain item stored by Claude Code CLI
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["find-generic-password", "-s", "Claude Code-credentials", "-w"]
        let outPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = FileHandle.nullDevice

        if (try? process.run()) != nil {
            let done = DispatchSemaphore(value: 0)
            process.terminationHandler = { _ in done.signal() }
            if done.wait(timeout: .now() + 3.0) == .timedOut {
                process.terminate()
            } else if process.terminationStatus == 0 {
                let data = outPipe.fileHandleForReading.readDataToEndOfFile()
                if let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   let token = extractOAuthToken(from: Data(raw.utf8)) {
                    return token
                }
            }
        }

        // 2. Fallback credentials JSON file
        let credURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/.credentials.json")
        if let fileData = try? Data(contentsOf: credURL),
           let token = extractOAuthToken(from: fileData) {
            return token
        }

        return nil
    }

    private static func extractOAuthToken(from data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let oauth = obj["claudeAiOauth"] as? [String: Any],
           let tok = oauth["accessToken"] as? String, !tok.isEmpty {
            return tok
        }
        if let tok = obj["accessToken"] as? String, !tok.isEmpty {
            return tok
        }
        return nil
    }

    private static func fetchClaudeOAuthUsage(now: Date) -> ClaudeFetchOutcome {
        guard let token = readClaudeOAuthToken() else {
            return .noCredentials
        }
        guard let url = URL(string: "https://api.anthropic.com/api/oauth/usage") else {
            return .transientError
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8.0)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("claude-code/2.1.339", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let sem = DispatchSemaphore(value: 0)
        var outcome: ClaudeFetchOutcome = .transientError

        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            defer { sem.signal() }
            if error != nil {
                outcome = .transientError
                return
            }
            guard let http = response as? HTTPURLResponse else {
                outcome = .transientError
                return
            }
            if http.statusCode == 401 || http.statusCode == 403 {
                outcome = .expiredAuth
                return
            }
            guard (200...299).contains(http.statusCode), let data else {
                outcome = .transientError
                return
            }
            if let parsed = ClaudeOAuthUsageParser.parse(data: data, now: now) {
                outcome = .success(parsed)
            } else {
                outcome = .transientError
            }
        }
        task.resume()

        if sem.wait(timeout: .now() + 9.0) == .timedOut {
            task.cancel()
            return .transientError
        }
        return outcome
    }

    // MARK: - Pure Aggregation & Local Log Parsers

    public static func aggregate(
        records: [UsageRecord],
        profiles: [SubscriptionProfile],
        timeRange: MetricsTimeRange,
        now: Date = Date(),
        sourceNote: String = "",
        agyQuota: AgyQuotaSnapshot? = nil,
        claudeQuota: ClaudeQuotaSnapshot? = nil,
        claudeAuthBanner: String? = nil
    ) -> UsageMetricsSnapshot {
        let fiveHoursAgo = now.addingTimeInterval(-5 * 3600)
        let sevenDaysAgo = now.addingTimeInterval(-7 * 86400)
        let thirtyDaysAgo = now.addingTimeInterval(-30 * 86400)

        let trackedProviders: [ProviderKind] = [.claude, .gemini, .antigravity]
        var summaries: [ProviderKind: ProviderUsageSummary] = [:]

        for provider in trackedProviders {
            // Merge Gemini and Antigravity local telemetry under Gemini summary if needed
            let providerRecords: [UsageRecord]
            if provider == .gemini {
                providerRecords = records.filter { $0.provider == .gemini || $0.provider == .antigravity }
            } else {
                providerRecords = records.filter { $0.provider == provider }
            }

            let fiveH = providerRecords.filter { $0.timestamp >= fiveHoursAgo }
            let sevenD = providerRecords.filter { $0.timestamp >= sevenDaysAgo }
            let thirtyD = providerRecords.filter { $0.timestamp >= thirtyDaysAgo }

            let matchingProfile = profiles.first(where: { $0.provider == provider && $0.isEnabled })
                ?? profiles.first(where: { $0.provider == provider })

            let fiveHourMsgCount = fiveH.filter { $0.totalTokens > 0 || $0.sessionID != nil }.count
            let sessionIDs30D = Set(thirtyD.compactMap(\.sessionID))
            let sessionCount = max(sessionIDs30D.count, thirtyD.isEmpty ? 0 : 1)

            let fiveHourTokens = fiveH.reduce(0) { $0 + $1.totalTokens }
            let sevenDayTokens = sevenD.reduce(0) { $0 + $1.totalTokens }
            let sevenDayLimit = matchingProfile?.weeklyTokenLimit ?? (provider == .claude ? 5_000_000 : 10_000_000)
            let thirtyDayTokens = thirtyD.reduce(0) { $0 + $1.totalTokens }
            let thirtyDayCostUSD = thirtyD.reduce(0.0) { $0 + $1.estimatedCostUSD }
            let monthlyBudget = matchingProfile?.monthlyBudgetUSD ?? (provider == .claude ? 100.0 : 25.0)
            let hasLocal = !providerRecords.isEmpty

            var bars: [ProviderMetricBar] = []
            var primaryFraction: Double = 0.0
            var primaryLabel = "0%"
            var isLiveQuota = false
            var statusBanner: String? = nil
            var srcDesc = "Local logs"

            if provider == .claude {
                if let claudeQuota {
                    bars.append(contentsOf: claudeQuota.bars)
                    primaryFraction = claudeQuota.primaryUsedFraction
                    primaryLabel = "\(Int((primaryFraction * 100.0).rounded()))%"
                    isLiveQuota = true
                    srcDesc = claudeQuota.sourceLabel + (hasLocal ? " + JSONL" : "")
                } else {
                    statusBanner = claudeAuthBanner
                    primaryLabel = "--"
                    srcDesc = hasLocal ? "Local JSONL only" : "Not signed in"
                }

                // Append real deduplicated local token/cost/session telemetry
                if hasLocal {
                    if fiveHourTokens > 0 {
                        bars.append(ProviderMetricBar(
                            id: "claude-local-5h-tokens",
                            label: "Local Tokens (5h)",
                            valueText: UsageDateFormatting.formatCompactTokens(fiveHourTokens),
                            progress: min(Double(fiveHourTokens) / Double(max(sevenDayLimit / 5, 1)), 1.0),
                            accentHex: "#D97757"
                        ))
                    }
                    bars.append(ProviderMetricBar(
                        id: "claude-local-7d-tokens",
                        label: "Local Tokens (7d)",
                        valueText: UsageDateFormatting.formatCompactTokens(sevenDayTokens),
                        progress: sevenDayLimit > 0 ? min(Double(sevenDayTokens) / Double(sevenDayLimit), 1.0) : 0.0,
                        accentHex: "#D97757"
                    ))
                    bars.append(ProviderMetricBar(
                        id: "claude-local-30d-cost",
                        label: "Est. API Cost (30d)",
                        valueText: String(format: "$%.2f (%@)", thirtyDayCostUSD, UsageDateFormatting.formatCompactTokens(thirtyDayTokens)),
                        progress: monthlyBudget > 0 ? min(thirtyDayCostUSD / monthlyBudget, 1.0) : 0.0,
                        accentHex: "#F59E0B"
                    ))
                    bars.append(ProviderMetricBar(
                        id: "claude-local-30d-sessions",
                        label: "Sessions (30d)",
                        valueText: "\(sessionCount)",
                        progress: min(Double(sessionCount) / 30.0, 1.0),
                        accentHex: "#22C55E"
                    ))
                }
            } else if provider == .gemini || provider == .antigravity {
                if let agyQuota {
                    bars.append(contentsOf: agyQuota.geminiBars)
                    if provider == .gemini {
                        bars.append(contentsOf: agyQuota.claudeGPTBars)
                    }
                    primaryFraction = agyQuota.geminiPrimaryUsedFraction
                    primaryLabel = "\(Int((primaryFraction * 100.0).rounded()))%"
                    isLiveQuota = true
                    srcDesc = "Live via agy usage"
                } else {
                    primaryLabel = hasLocal ? "\(Int((min(Double(sevenDayTokens) / Double(max(sevenDayLimit, 1)), 1.0) * 100.0).rounded()))%" : "--"
                    srcDesc = hasLocal ? "Local logs" : "Run agy login for live quota"
                }

                if sessionCount > 0 || sevenDayTokens > 0 {
                    if sevenDayTokens > 0 {
                        bars.append(ProviderMetricBar(
                            id: "\(provider.rawValue)-local-7d-tokens",
                            label: "Local Tokens (7d)",
                            valueText: UsageDateFormatting.formatCompactTokens(sevenDayTokens),
                            progress: sevenDayLimit > 0 ? min(Double(sevenDayTokens) / Double(sevenDayLimit), 1.0) : 0.0,
                            accentHex: "#4285F4"
                        ))
                    }
                    bars.append(ProviderMetricBar(
                        id: "\(provider.rawValue)-local-30d-sessions",
                        label: "Squad Sessions (30d)",
                        valueText: "\(sessionCount)",
                        progress: min(Double(sessionCount) / 30.0, 1.0),
                        accentHex: "#22C55E"
                    ))
                }
            }

            summaries[provider] = ProviderUsageSummary(
                provider: provider,
                fiveHourTokens: fiveHourTokens,
                fiveHourMessages: fiveHourMsgCount,
                fiveHourMessageLimit: matchingProfile?.fiveHourMessageLimit ?? (provider == .claude ? 45 : 120),
                sevenDayTokens: sevenDayTokens,
                sevenDayTokenLimit: sevenDayLimit,
                thirtyDayTokens: thirtyDayTokens,
                thirtyDayCostUSD: thirtyDayCostUSD,
                thirtyDaySessionCount: sessionCount,
                monthlyBudgetUSD: monthlyBudget,
                hasLocalData: hasLocal || isLiveQuota,
                primaryUsedFraction: primaryFraction,
                primaryDisplayLabel: primaryLabel,
                metricBars: bars,
                isLiveQuota: isLiveQuota,
                statusBanner: statusBanner,
                sourceDescription: srcDesc
            )
        }

        // Daily / Hourly chart buckets
        let calendar = Calendar.current
        var dailyPoints: [DailyUsagePoint] = []
        let chartProviders: [ProviderKind] = [.claude, .gemini]

        if timeRange == .last5Hours {
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:00"
            for offset in stride(from: -4, through: 0, by: 1) {
                guard let bucketStart = calendar.date(byAdding: .hour, value: offset, to: now),
                      let hourStart = calendar.dateInterval(of: .hour, for: bucketStart)?.start else { continue }
                let hourEnd = calendar.date(byAdding: .hour, value: 1, to: hourStart) ?? hourStart.addingTimeInterval(3600)
                let label = formatter.string(from: hourStart)
                for provider in chartProviders {
                    let bucket = records.filter {
                        $0.provider == provider && $0.timestamp >= hourStart && $0.timestamp < hourEnd
                    }
                    let sessions = Set(bucket.compactMap(\.sessionID)).count
                    dailyPoints.append(DailyUsagePoint(
                        id: "\(provider.rawValue)-\(hourStart.timeIntervalSince1970)",
                        date: hourStart,
                        label: label,
                        provider: provider,
                        tokens: bucket.reduce(0) { $0 + $1.totalTokens },
                        estimatedCostUSD: bucket.reduce(0.0) { $0 + $1.estimatedCostUSD },
                        sessions: max(sessions, bucket.isEmpty ? 0 : 1)
                    ))
                }
            }
        } else {
            let days = timeRange == .today ? 1 : (timeRange == .last7Days ? 7 : 30)
            let formatter = DateFormatter()
            formatter.dateFormat = days <= 7 ? "EEE" : "dd/MM"
            let startOfToday = calendar.startOfDay(for: now)

            for offset in stride(from: -(days - 1), through: 0, by: 1) {
                guard let dayStart = calendar.date(byAdding: .day, value: offset, to: startOfToday) else { continue }
                let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86400)
                let label = formatter.string(from: dayStart)
                for provider in chartProviders {
                    let bucket = records.filter {
                        $0.provider == provider && $0.timestamp >= dayStart && $0.timestamp < dayEnd
                    }
                    let sessions = Set(bucket.compactMap(\.sessionID)).count
                    dailyPoints.append(DailyUsagePoint(
                        id: "\(provider.rawValue)-\(dayStart.timeIntervalSince1970)",
                        date: dayStart,
                        label: label,
                        provider: provider,
                        tokens: bucket.reduce(0) { $0 + $1.totalTokens },
                        estimatedCostUSD: bucket.reduce(0.0) { $0 + $1.estimatedCostUSD },
                        sessions: max(sessions, bucket.isEmpty ? 0 : 1)
                    ))
                }
            }
        }

        let windowCutoff: Date
        switch timeRange {
        case .last5Hours: windowCutoff = fiveHoursAgo
        case .today: windowCutoff = calendar.startOfDay(for: now)
        case .last7Days: windowCutoff = sevenDaysAgo
        case .last30Days: windowCutoff = thirtyDaysAgo
        }

        var groupedByModel: [String: (provider: ProviderKind, model: String, tokens: Int, cost: Double)] = [:]
        for r in records where r.timestamp >= windowCutoff {
            let key = "\(r.provider.rawValue)|\(r.model)"
            var entry = groupedByModel[key] ?? (r.provider, r.model, 0, 0)
            entry.tokens += r.totalTokens
            entry.cost += r.estimatedCostUSD
            groupedByModel[key] = entry
        }
        let breakdown = groupedByModel.values
            .map { ModelUsageBreakdown(provider: $0.provider, model: $0.model, tokens: $0.tokens, estimatedCostUSD: $0.cost) }
            .sorted { $0.tokens > $1.tokens }

        return UsageMetricsSnapshot(
            generatedAt: now,
            summaries: summaries,
            dailyPoints: dailyPoints,
            modelBreakdown: breakdown,
            sourceNote: sourceNote
        )
    }

    /// Parses Claude Code `.jsonl` transcript lines into deduplicated `UsageRecord` items.
    /// Streaming assistant chunks share `message.id`; only the highest-token / final snapshot per `message.id` is retained.
    public static func parseClaudeJSONL(data: Data, defaultSessionID: String? = nil) -> [UsageRecord] {
        guard let text = String(data: data, encoding: .utf8) else { return [] }

        var deduplicated: [String: UsageRecord] = [:]
        var orderedKeys: [String] = []
        var anonymousCounter = 0

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty,
                  let lineData = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                continue
            }

            let message = obj["message"] as? [String: Any]
            let usage = (message?["usage"] as? [String: Any]) ?? (obj["usage"] as? [String: Any])
            guard let usage else { continue }

            let inputTokens = (usage["input_tokens"] as? Int) ?? 0
            let outputTokens = (usage["output_tokens"] as? Int) ?? 0
            let cacheRead = (usage["cache_read_input_tokens"] as? Int) ?? 0
            let cacheCreate = (usage["cache_creation_input_tokens"] as? Int) ?? 0
            guard (inputTokens + outputTokens + cacheRead + cacheCreate) > 0 else { continue }

            let model = (message?["model"] as? String) ?? (obj["model"] as? String) ?? "claude-sonnet"
            let sessionID = (obj["sessionId"] as? String) ?? defaultSessionID
            let messageID = (message?["id"] as? String) ?? (obj["uuid"] as? String)
            let explicitCost = obj["costUSD"] as? Double

            var timestamp = Date()
            if let tsString = obj["timestamp"] as? String {
                timestamp = UsageDateFormatting.parseISO(tsString) ?? timestamp
            } else if let tsNum = obj["timestamp"] as? Double {
                timestamp = Date(timeIntervalSince1970: tsNum > 1_000_000_000_000 ? tsNum / 1000.0 : tsNum)
            }

            let record = UsageRecord(
                timestamp: timestamp,
                provider: .claude,
                model: model,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                cacheReadTokens: cacheRead,
                cacheCreationTokens: cacheCreate,
                estimatedCostUSD: explicitCost,
                sessionID: sessionID,
                messageID: messageID
            )

            let dedupeKey: String
            if let messageID, !messageID.isEmpty {
                dedupeKey = "msg:\(messageID)"
            } else {
                anonymousCounter += 1
                dedupeKey = "anon:\(anonymousCounter)"
            }

            if let existing = deduplicated[dedupeKey] {
                if record.totalTokens >= existing.totalTokens {
                    deduplicated[dedupeKey] = record
                }
            } else {
                deduplicated[dedupeKey] = record
                orderedKeys.append(dedupeKey)
            }
        }

        return orderedKeys.compactMap { deduplicated[$0] }
    }

    /// Parses Gemini CLI session/log JSON payloads (supports array of entries, `{messages:[...]}`, or `{logs:[...]}`).
    public static func parseGeminiSessionJSON(data: Data, defaultSessionID: String? = nil, fallbackDate: Date = Date()) -> [UsageRecord] {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return [] }
        let topLevelSessionID = (root as? [String: Any])?["sessionId"] as? String ?? defaultSessionID

        let entries: [[String: Any]]
        if let arr = root as? [[String: Any]] {
            entries = arr
        } else if let dict = root as? [String: Any] {
            if let msgs = dict["messages"] as? [[String: Any]] {
                entries = msgs
            } else if let logs = dict["logs"] as? [[String: Any]] {
                entries = logs
            } else if let history = dict["history"] as? [[String: Any]] {
                entries = history
            } else {
                entries = [dict]
            }
        } else {
            return []
        }

        var records: [UsageRecord] = []
        for entry in entries {
            let tokensDict = (entry["tokens"] as? [String: Any])
                ?? (entry["usageMetadata"] as? [String: Any])
                ?? (entry["usage"] as? [String: Any])

            let inputTokens = (tokensDict?["input"] as? Int)
                ?? (tokensDict?["promptTokenCount"] as? Int)
                ?? (tokensDict?["input_tokens"] as? Int)
                ?? 0
            let outputTokens = (tokensDict?["output"] as? Int)
                ?? (tokensDict?["candidatesTokenCount"] as? Int)
                ?? (tokensDict?["output_tokens"] as? Int)
                ?? 0
            let cachedTokens = (tokensDict?["cached"] as? Int)
                ?? (tokensDict?["cachedContentTokenCount"] as? Int)
                ?? 0
            let totalFallback = (tokensDict?["total"] as? Int) ?? (tokensDict?["totalTokenCount"] as? Int) ?? 0

            let finalInput = inputTokens > 0 ? inputTokens : totalFallback
            guard (finalInput + outputTokens + cachedTokens) > 0 || (entry["type"] as? String) == "user" else {
                continue
            }

            var timestamp = fallbackDate
            if let tsStr = entry["timestamp"] as? String {
                timestamp = UsageDateFormatting.parseISO(tsStr) ?? fallbackDate
            } else if let tsNum = entry["timestamp"] as? Double {
                timestamp = Date(timeIntervalSince1970: tsNum > 1_000_000_000_000 ? tsNum / 1000.0 : tsNum)
            }

            let model = (entry["model"] as? String) ?? "gemini-2.5-pro"
            let sessionID = (entry["sessionId"] as? String) ?? topLevelSessionID

            records.append(UsageRecord(
                timestamp: timestamp,
                provider: .gemini,
                model: model,
                inputTokens: finalInput,
                outputTokens: outputTokens,
                cacheReadTokens: cachedTokens,
                sessionID: sessionID
            ))
        }
        return records
    }

    // MARK: - Local File Scanners

    private func scanClaudeProjects(at directory: URL, now: Date) -> [UsageRecord] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        let cutoff = now.addingTimeInterval(-31 * 86400)
        var all: [UsageRecord] = []

        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        for case let fileURL as URL in enumerator {
            guard fileURL.pathExtension == "jsonl" else { continue }
            let vals = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey])
            guard vals?.isRegularFile == true else { continue }
            let modDate = vals?.contentModificationDate ?? now
            if modDate < cutoff { continue }
            let size = UInt64(vals?.fileSize ?? 0)

            lock.lock()
            let cached = fileCache[fileURL.path]
            lock.unlock()

            if let cached, cached.modificationDate == modDate, cached.fileSize == size {
                all.append(contentsOf: cached.records)
                continue
            }

            guard let data = try? Data(contentsOf: fileURL) else { continue }
            let sessionID = fileURL.deletingPathExtension().lastPathComponent
            let parsed = Self.parseClaudeJSONL(data: data, defaultSessionID: sessionID)

            lock.lock()
            fileCache[fileURL.path] = CachedFileRecords(modificationDate: modDate, fileSize: size, records: parsed)
            lock.unlock()

            all.append(contentsOf: parsed)
        }
        return all
    }

    private func scanGeminiLogs(at directory: URL, now: Date) -> [UsageRecord] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        let cutoff = now.addingTimeInterval(-31 * 86400)
        var all: [UsageRecord] = []

        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        for case let fileURL as URL in enumerator {
            let ext = fileURL.pathExtension.lowercased()
            guard ext == "json" else { continue }
            let name = fileURL.lastPathComponent.lowercased()
            guard name.contains("log") || name.contains("session") || name.contains("chat") || fileURL.path.contains("/chats/") else {
                continue
            }

            let vals = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey])
            guard vals?.isRegularFile == true else { continue }
            let modDate = vals?.contentModificationDate ?? now
            if modDate < cutoff { continue }
            let size = UInt64(vals?.fileSize ?? 0)

            lock.lock()
            let cached = fileCache[fileURL.path]
            lock.unlock()

            if let cached, cached.modificationDate == modDate, cached.fileSize == size {
                all.append(contentsOf: cached.records)
                continue
            }

            guard let data = try? Data(contentsOf: fileURL) else { continue }
            let sessionID = fileURL.deletingLastPathComponent().lastPathComponent
            let parsed = Self.parseGeminiSessionJSON(data: data, defaultSessionID: sessionID, fallbackDate: modDate)

            lock.lock()
            fileCache[fileURL.path] = CachedFileRecords(modificationDate: modDate, fileSize: size, records: parsed)
            lock.unlock()

            all.append(contentsOf: parsed)
        }
        return all
    }

    private func readLedger(at ledgerURL: URL) -> [UsageRecord] {
        guard let text = try? String(contentsOf: ledgerURL, encoding: .utf8) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var records: [UsageRecord] = []

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty,
                  let data = line.data(using: .utf8),
                  let event = try? decoder.decode(SquadLedgerEvent.self, from: data) else {
                continue
            }
            records.append(UsageRecord(
                timestamp: event.timestamp,
                provider: event.provider,
                model: event.model,
                inputTokens: event.estimatedInputTokens,
                outputTokens: event.estimatedOutputTokens,
                sessionID: event.sessionID
            ))
        }
        return records
    }
}
