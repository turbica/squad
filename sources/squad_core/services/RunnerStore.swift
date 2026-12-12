import Foundation

public enum RunnerStore {
    public static var defaultURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("Squad", isDirectory: true)
            .appendingPathComponent("runners.json")
    }

    public static func load(from url: URL = defaultURL) -> [ProjectRunCommand] {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([ProjectRunCommand].self, from: data) else {
            return []
        }
        return decoded
    }

    public static func save(_ commands: [ProjectRunCommand], to url: URL = defaultURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(commands)
        try data.write(to: url, options: .atomic)
    }
}
