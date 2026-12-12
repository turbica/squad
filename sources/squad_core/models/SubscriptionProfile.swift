import Foundation

public enum ProviderKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case claude
    case gemini
    case antigravity
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .claude: return "Claude"
        case .gemini: return "Gemini"
        case .antigravity: return "Antigravity"
        case .custom: return "Custom"
        }
    }

    public var agentKind: AgentKind {
        switch self {
        case .claude: return .claude
        case .gemini: return .gemini
        case .antigravity: return .antigravity
        case .custom: return .custom
        }
    }

    public var symbolName: String {
        switch self {
        case .claude: return "sparkles"
        case .gemini: return "diamond.fill"
        case .antigravity: return "orbit"
        case .custom: return "terminal"
        }
    }
}

public enum AuthMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case subscriptionCLI
    case apiKey

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .subscriptionCLI: return "Subscription CLI"
        case .apiKey: return "API Key"
        }
    }
}

/// Configurable profile to launch an AI coding session with one click.
public struct SubscriptionProfile: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var provider: ProviderKind
    public var authMode: AuthMode
    public var command: String
    public var arguments: [String]
    public var environment: [String: String]
    public var apiKeyEnvVar: String?
    public var apiKeyValue: String?
    public var defaultDirectory: String?
    public var fiveHourMessageLimit: Int?
    public var weeklyTokenLimit: Int?
    public var monthlyTokenLimit: Int?
    public var monthlyBudgetUSD: Double?
    public var isEnabled: Bool
    public var colorHex: String
    public var iconName: String

    public init(
        id: UUID = UUID(),
        name: String,
        provider: ProviderKind,
        authMode: AuthMode = .subscriptionCLI,
        command: String,
        arguments: [String] = [],
        environment: [String: String] = [:],
        apiKeyEnvVar: String? = nil,
        apiKeyValue: String? = nil,
        defaultDirectory: String? = nil,
        fiveHourMessageLimit: Int? = nil,
        weeklyTokenLimit: Int? = nil,
        monthlyTokenLimit: Int? = nil,
        monthlyBudgetUSD: Double? = nil,
        isEnabled: Bool = true,
        colorHex: String = "#8B5CF6",
        iconName: String = "sparkles"
    ) {
        self.id = id
        self.name = name
        self.provider = provider
        self.authMode = authMode
        self.command = command
        self.arguments = arguments
        self.environment = environment
        self.apiKeyEnvVar = apiKeyEnvVar
        self.apiKeyValue = apiKeyValue
        self.defaultDirectory = defaultDirectory
        self.fiveHourMessageLimit = fiveHourMessageLimit
        self.weeklyTokenLimit = weeklyTokenLimit
        self.monthlyTokenLimit = monthlyTokenLimit
        self.monthlyBudgetUSD = monthlyBudgetUSD
        self.isEnabled = isEnabled
        self.colorHex = colorHex
        self.iconName = iconName
    }

    /// Shell-ready command line combining `command` and `arguments`.
    public var fullCommandLine: String {
        let trimmedCmd = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCmd.isEmpty else { return "" }
        if arguments.isEmpty {
            return trimmedCmd
        }
        let joinedArgs = arguments.map { arg in
            if arg.contains(" ") || arg.contains("\"") {
                return "'" + arg.replacingOccurrences(of: "'", with: "'\\''") + "'"
            }
            return arg
        }.joined(separator: " ")
        return "\(trimmedCmd) \(joinedArgs)"
    }

    public func resolvedEnvironment() -> [String: String] {
        var env = environment
        if authMode == .apiKey,
           let keyVar = apiKeyEnvVar?.trimmingCharacters(in: .whitespacesAndNewlines),
           !keyVar.isEmpty,
           let keyVal = apiKeyValue, !keyVal.isEmpty {
            env[keyVar] = keyVal
        }
        return env
    }

    public static var defaults: [SubscriptionProfile] {
        [
            SubscriptionProfile(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111101")!,
                name: "Claude Code (Pro/Max)",
                provider: .claude,
                authMode: .subscriptionCLI,
                command: "claude",
                arguments: [],
                fiveHourMessageLimit: 45,
                weeklyTokenLimit: 5_000_000,
                monthlyTokenLimit: 20_000_000,
                monthlyBudgetUSD: 100,
                isEnabled: true,
                colorHex: "#D97757",
                iconName: "sparkles"
            ),
            SubscriptionProfile(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111102")!,
                name: "Gemini CLI (Google AI)",
                provider: .gemini,
                authMode: .subscriptionCLI,
                command: "gemini",
                arguments: [],
                fiveHourMessageLimit: 120,
                weeklyTokenLimit: 10_000_000,
                monthlyTokenLimit: 40_000_000,
                monthlyBudgetUSD: 25,
                isEnabled: false,
                colorHex: "#4285F4",
                iconName: "diamond.fill"
            ),
            SubscriptionProfile(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111103")!,
                name: "Antigravity (agy)",
                provider: .antigravity,
                authMode: .subscriptionCLI,
                command: "agy",
                arguments: [],
                fiveHourMessageLimit: 100,
                weeklyTokenLimit: 8_000_000,
                monthlyTokenLimit: 30_000_000,
                isEnabled: true,
                colorHex: "#A855F7",
                iconName: "orbit"
            ),
            SubscriptionProfile(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111104")!,
                name: "Claude (API Key)",
                provider: .claude,
                authMode: .apiKey,
                command: "claude",
                arguments: [],
                apiKeyEnvVar: "ANTHROPIC_API_KEY",
                monthlyTokenLimit: 25_000_000,
                monthlyBudgetUSD: 50,
                isEnabled: false,
                colorHex: "#EA580C",
                iconName: "key.fill"
            ),
            SubscriptionProfile(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111105")!,
                name: "Gemini (API Key)",
                provider: .gemini,
                authMode: .apiKey,
                command: "gemini",
                arguments: [],
                apiKeyEnvVar: "GEMINI_API_KEY",
                monthlyTokenLimit: 30_000_000,
                monthlyBudgetUSD: 50,
                isEnabled: false,
                colorHex: "#0EA5E9",
                iconName: "key.fill"
            )
        ]
    }
}
