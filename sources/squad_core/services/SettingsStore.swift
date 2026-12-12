import Foundation

public enum SettingsStore {
    public static var defaultURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("Squad", isDirectory: true)
            .appendingPathComponent("settings.json")
    }

    public static func load(
        from url: URL = defaultURL,
        ghosttyConfigURL: URL = GhosttyConfigParser.defaultSquadConfigURL
    ) -> SquadSettings {
        var settings: SquadSettings
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(SquadSettings.self, from: data) {
            settings = decoded
        } else {
            settings = SquadSettings()
        }

        // If ~/.config/squad/config exists, overlay Ghostty directives on top
        if let rawConfig = try? String(contentsOf: ghosttyConfigURL, encoding: .utf8) {
            let parsed = GhosttyConfigParser.parse(rawConfig, base: settings.toGhosttyConfig())
            settings.apply(ghosttyConfig: parsed)
        } else {
            try? writeGhosttyConfig(settings.toGhosttyConfig(), to: ghosttyConfigURL)
        }
        return settings
    }

    public static func save(
        _ settings: SquadSettings,
        to url: URL = defaultURL,
        ghosttyConfigURL: URL = GhosttyConfigParser.defaultSquadConfigURL
    ) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(settings)
        try data.write(to: url, options: .atomic)
        try writeGhosttyConfig(settings.toGhosttyConfig(), to: ghosttyConfigURL)
    }

    public static func reloadFromGhosttyConfig(
        into settings: SquadSettings,
        ghosttyConfigURL: URL = GhosttyConfigParser.defaultSquadConfigURL
    ) -> SquadSettings {
        guard let raw = try? String(contentsOf: ghosttyConfigURL, encoding: .utf8) else {
            return settings
        }
        var updated = settings
        let parsed = GhosttyConfigParser.parse(raw, base: settings.toGhosttyConfig())
        updated.apply(ghosttyConfig: parsed)
        return updated
    }

    public static func importGhosttyUserConfig(
        into settings: SquadSettings,
        sourceURL: URL = GhosttyConfigParser.defaultGhosttyConfigURL
    ) throws -> SquadSettings {
        let raw = try String(contentsOf: sourceURL, encoding: .utf8)
        var updated = settings
        let parsed = GhosttyConfigParser.parse(raw, base: settings.toGhosttyConfig())
        updated.apply(ghosttyConfig: parsed)
        return updated
    }

    private static func writeGhosttyConfig(_ config: GhosttyConfig, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let serialized = GhosttyConfigParser.serialize(config)
        try serialized.write(to: url, atomically: true, encoding: .utf8)
    }
}
