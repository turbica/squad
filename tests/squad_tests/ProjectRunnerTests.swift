import XCTest
@testable import SquadCore

final class ProjectRunnerTests: XCTestCase {
    func testDetectCommandsForMultipleProjectTypes() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        // Node + pnpm
        let nodeDir = tmp.appendingPathComponent("web", isDirectory: true)
        try FileManager.default.createDirectory(at: nodeDir, withIntermediateDirectories: true)
        try "{\"scripts\":{\"dev\":\"vite\",\"build\":\"vite build\"}}".write(to: nodeDir.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        try "".write(to: nodeDir.appendingPathComponent("pnpm-lock.yaml"), atomically: true, encoding: .utf8)

        let nodeCmds = ProjectRunnerDetector.detectCommands(in: nodeDir.path)
        XCTAssertEqual(nodeCmds.first?.command, "pnpm run dev")
        XCTAssertTrue(nodeCmds.first?.isPinnedPrimary ?? false)

        // Maven + wrapper
        let javaDir = tmp.appendingPathComponent("api", isDirectory: true)
        try FileManager.default.createDirectory(at: javaDir, withIntermediateDirectories: true)
        try "<project/>".write(to: javaDir.appendingPathComponent("pom.xml"), atomically: true, encoding: .utf8)
        try "#!/bin/sh".write(to: javaDir.appendingPathComponent("mvnw"), atomically: true, encoding: .utf8)

        let javaCmds = ProjectRunnerDetector.detectCommands(in: javaDir.path)
        XCTAssertEqual(javaCmds.first?.command, "./mvnw spring-boot:run")

        // Swift + Cargo + Flutter + Makefile + Docker
        let multiDir = tmp.appendingPathComponent("multi", isDirectory: true)
        try FileManager.default.createDirectory(at: multiDir, withIntermediateDirectories: true)
        try "// swift".write(to: multiDir.appendingPathComponent("Package.swift"), atomically: true, encoding: .utf8)
        try "[package]".write(to: multiDir.appendingPathComponent("Cargo.toml"), atomically: true, encoding: .utf8)
        try "name: app".write(to: multiDir.appendingPathComponent("pubspec.yaml"), atomically: true, encoding: .utf8)
        try "dev:\n\techo hi\n".write(to: multiDir.appendingPathComponent("Makefile"), atomically: true, encoding: .utf8)
        try "services: {}".write(to: multiDir.appendingPathComponent("docker-compose.yml"), atomically: true, encoding: .utf8)

        let multiCmds = ProjectRunnerDetector.detectCommands(in: multiDir.path).map(\.command)
        XCTAssertTrue(multiCmds.contains("swift run"))
        XCTAssertTrue(multiCmds.contains("cargo run"))
        XCTAssertTrue(multiCmds.contains("flutter run"))
        XCTAssertTrue(multiCmds.contains("make dev"))
        XCTAssertTrue(multiCmds.contains("docker compose up"))
    }

    func testRunnerURLDetectorNormalizesHosts() {
        let log = "VITE v5.4 ready in 120ms -> Local: http://0.0.0.0:5173/app and API at http://127.0.0.1:8080"
        let urls = RunnerURLDetector.extractURLs(from: log)
        XCTAssertEqual(urls, ["http://localhost:5173/app", "http://127.0.0.1:8080"])

        let barePorts = RunnerURLDetector.extractURLs(from: "Tomcat started on port 8081; Listening on :3000")
        XCTAssertEqual(barePorts, ["http://localhost:8081", "http://localhost:3000"])
    }

    func testRunnerStoreRoundTrip() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let url = tmp.appendingPathComponent("runners.json")

        let cmd = ProjectRunCommand(projectDirectory: "/tmp/app", name: "API", command: "npm run dev", isPinnedPrimary: true)
        try RunnerStore.save([cmd], to: url)
        let loaded = RunnerStore.load(from: url)
        XCTAssertEqual(loaded, [cmd])
    }

    func testProjectRunnerManagerCapturesLogsAndStopsLongProcess() {
        let manager = ProjectRunnerManager()
        let exp = expectation(description: "Runner emits log and URL then stops")

        let cmd = ProjectRunCommand(
            projectDirectory: "/tmp",
            name: "Echo Server",
            command: "echo 'Server listening on http://0.0.0.0:4321' && sleep 10"
        )

        var sawRunningURL = false
        var sawStopped = false

        manager.onStatesChanged = { states in
            guard let state = states[cmd.id] else { return }
            if state.status == .running && state.detectedURLs.contains("http://localhost:4321") && !sawRunningURL {
                sawRunningURL = true
                manager.stop(commandID: cmd.id)
            }
            if sawRunningURL && state.status == .stopped && !sawStopped {
                sawStopped = true
                exp.fulfill()
            }
        }

        manager.start(cmd, shellPath: "/bin/sh")
        wait(for: [exp], timeout: 6.0)
        XCTAssertTrue(sawRunningURL)
        XCTAssertTrue(sawStopped)
    }

    func testRunnerKeybindsParseAndMatch() {
        XCTAssertEqual(KeybindAction.parse("run_project"), .runProject)
        XCTAssertEqual(KeybindAction.parse("toggle_runner_drawer"), .toggleRunnerDrawer)
        XCTAssertEqual(KeybindAction.parse("stop_project_runner"), .stopProjectRunner)
        XCTAssertEqual(KeybindAction.parse("toggle_services_view"), .toggleServicesView)
        XCTAssertEqual(KeybindEngine.match(modifiers: [.super], key: "r", rules: KeybindEngine.defaultRules), .runProject)
        XCTAssertEqual(KeybindEngine.match(modifiers: [.super, .shift], key: "s", rules: KeybindEngine.defaultRules), .toggleServicesView)
    }

    func testRunnerLogFilterAndUptimeFormatting() {
        let lines = [
            "$ npm run dev",
            "Server listening on port 3000",
            "WARN: deprecated option",
            "ERROR: connection refused on 5432",
            "Ready in 120ms"
        ]

        let errors = RunnerLogFilter.filter(lines: lines, query: "", errorsOnly: true)
        XCTAssertEqual(errors.count, 1)
        XCTAssertEqual(errors[0].lineNumber, 4)
        XCTAssertEqual(errors[0].text, "ERROR: connection refused on 5432")

        let queryMatch = RunnerLogFilter.filter(lines: lines, query: "3000", errorsOnly: false)
        XCTAssertEqual(queryMatch.map(\.lineNumber), [2])

        let start = Date(timeIntervalSince1970: 1_000)
        let stop = Date(timeIntervalSince1970: 1_000 + 3665) // 1h 01m 05s
        let cmd = ProjectRunCommand(projectDirectory: "/tmp/demo", name: "Demo", command: "echo hi")
        let st = RunnerRuntimeState(command: cmd, status: .stopped, startedAt: start, stoppedAt: stop)
        XCTAssertEqual(st.formattedUptime(), "1h 01m")

        let shortState = RunnerRuntimeState(command: cmd, status: .running, startedAt: start)
        XCTAssertEqual(shortState.formattedUptime(now: Date(timeIntervalSince1970: 1_042)), "42s")
        XCTAssertEqual(shortState.formattedUptime(now: Date(timeIntervalSince1970: 1_125)), "2m 05s")
    }

    func testForceKillTerminatesSigtermIgnoringProcess() {
        let manager = ProjectRunnerManager()
        let exp = expectation(description: "Runner responds to forceKill")

        let cmd = ProjectRunCommand(
            projectDirectory: "/tmp",
            name: "Stubborn Server",
            command: "trap '' TERM; echo 'Listening on port 4567'; sleep 10"
        )

        var triggeredKill = false
        manager.onStatesChanged = { states in
            guard let state = states[cmd.id] else { return }
            if state.status == .running && state.detectedURLs.contains("http://localhost:4567") && !triggeredKill {
                triggeredKill = true
                manager.forceKill(commandID: cmd.id)
            }
            if triggeredKill && state.status == .stopped {
                exp.fulfill()
            }
        }

        manager.start(cmd, shellPath: "/bin/sh")
        wait(for: [exp], timeout: 3.0)
        XCTAssertTrue(triggeredKill)
    }
}
