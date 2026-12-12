import Foundation

/// Scans a project directory for common dev-server and run commands without modifying files.
public enum ProjectRunnerDetector {
    public static func detectCommands(in directory: String) -> [ProjectRunCommand] {
        let expanded = (directory as NSString).expandingTildeInPath
        let dirURL = URL(fileURLWithPath: expanded, isDirectory: true)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir), isDir.boolValue else {
            return []
        }

        var commands: [ProjectRunCommand] = []
        var seenCmds = Set<String>()

        func appendCommand(name: String, cmd: String, primary: Bool = false) {
            let trimmed = cmd.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !seenCmds.contains(trimmed) else { return }
            seenCmds.insert(trimmed)
            commands.append(ProjectRunCommand(
                id: ProjectRunCommand.deterministicID(directory: expanded, command: trimmed),
                projectDirectory: expanded,
                name: name,
                command: trimmed,
                isAutoDetected: true,
                isPinnedPrimary: primary
            ))
        }

        // 1. Node / JS / TS (package.json)
        let packageJSON = dirURL.appendingPathComponent("package.json")
        if let data = try? Data(contentsOf: packageJSON),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let scripts = root["scripts"] as? [String: String] {
            let pm = detectPackageManager(in: dirURL)
            let priorityOrder = ["dev", "start", "serve", "preview", "watch"]
            for scriptName in priorityOrder where scripts[scriptName] != nil {
                let runCmd = (pm == "npm" && scriptName == "start") ? "npm start" : "\(pm) run \(scriptName)"
                appendCommand(
                    name: "\(pm) \(scriptName)",
                    cmd: runCmd,
                    primary: commands.isEmpty
                )
            }
        }

        // 2. Maven (pom.xml)
        if FileManager.default.fileExists(atPath: dirURL.appendingPathComponent("pom.xml").path) {
            let hasWrapper = FileManager.default.fileExists(atPath: dirURL.appendingPathComponent("mvnw").path)
            let cmd = hasWrapper ? "./mvnw spring-boot:run" : "mvn spring-boot:run"
            appendCommand(name: "Spring Boot Run", cmd: cmd, primary: commands.isEmpty)
        }

        // 3. Gradle (build.gradle / build.gradle.kts)
        if FileManager.default.fileExists(atPath: dirURL.appendingPathComponent("build.gradle").path)
            || FileManager.default.fileExists(atPath: dirURL.appendingPathComponent("build.gradle.kts").path) {
            let hasWrapper = FileManager.default.fileExists(atPath: dirURL.appendingPathComponent("gradlew").path)
            let base = hasWrapper ? "./gradlew" : "gradle"
            appendCommand(name: "Gradle bootRun", cmd: "\(base) bootRun", primary: commands.isEmpty)
            appendCommand(name: "Gradle run", cmd: "\(base) run")
        }

        // 4. Swift Package Manager (Package.swift)
        if FileManager.default.fileExists(atPath: dirURL.appendingPathComponent("Package.swift").path) {
            if FileManager.default.fileExists(atPath: dirURL.appendingPathComponent("scripts/bundle.sh").path) {
                appendCommand(name: "Bundle & Run", cmd: "./scripts/bundle.sh", primary: commands.isEmpty)
            }
            appendCommand(name: "swift run", cmd: "swift run", primary: commands.isEmpty)
        }

        // 5. Rust (Cargo.toml)
        if FileManager.default.fileExists(atPath: dirURL.appendingPathComponent("Cargo.toml").path) {
            appendCommand(name: "cargo run", cmd: "cargo run", primary: commands.isEmpty)
        }

        // 6. Flutter (pubspec.yaml)
        if FileManager.default.fileExists(atPath: dirURL.appendingPathComponent("pubspec.yaml").path) {
            appendCommand(name: "flutter run", cmd: "flutter run", primary: commands.isEmpty)
        }

        // 7. Python (manage.py / pyproject.toml)
        if FileManager.default.fileExists(atPath: dirURL.appendingPathComponent("manage.py").path) {
            appendCommand(name: "Django Server", cmd: "python3 manage.py runserver", primary: commands.isEmpty)
        } else if let pyData = try? String(contentsOf: dirURL.appendingPathComponent("pyproject.toml"), encoding: .utf8) {
            if pyData.contains("fastapi") || pyData.contains("uvicorn") {
                appendCommand(name: "Uvicorn Dev", cmd: "uvicorn main:app --reload", primary: commands.isEmpty)
            }
        }

        // 8. Makefile targets
        if let makefile = try? String(contentsOf: dirURL.appendingPathComponent("Makefile"), encoding: .utf8) {
            for target in ["dev", "run", "serve", "start"] {
                if makefile.range(of: #"(?m)^"# + target + #"\s*:"#, options: .regularExpression) != nil {
                    appendCommand(name: "make \(target)", cmd: "make \(target)", primary: commands.isEmpty)
                }
            }
        }

        // 9. Docker Compose
        let composeCandidates = ["docker-compose.yml", "docker-compose.yaml", "compose.yml", "compose.yaml"]
        if composeCandidates.contains(where: { FileManager.default.fileExists(atPath: dirURL.appendingPathComponent($0).path) }) {
            appendCommand(name: "docker compose up", cmd: "docker compose up", primary: commands.isEmpty)
        }

        return commands
    }

    private static func detectPackageManager(in dirURL: URL) -> String {
        let fm = FileManager.default
        if fm.fileExists(atPath: dirURL.appendingPathComponent("pnpm-lock.yaml").path) {
            return "pnpm"
        }
        if fm.fileExists(atPath: dirURL.appendingPathComponent("bun.lockb").path)
            || fm.fileExists(atPath: dirURL.appendingPathComponent("bun.lock").path) {
            return "bun"
        }
        if fm.fileExists(atPath: dirURL.appendingPathComponent("yarn.lock").path) {
            return "yarn"
        }
        return "npm"
    }
}
