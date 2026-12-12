import XCTest
@testable import SquadCore

final class GitAndSessionTests: XCTestCase {
    func testGitStatusPorcelainParser() {
        let output = """
        ## main...origin/main [ahead 2, behind 1]
         M sources/App.swift
        A  sources/New.swift
        ?? README.md
        R  old.txt -> new.txt
        UU conflict.swift
        """
        let status = GitStatusParser.parse(output)
        XCTAssertEqual(status.branch, "main")
        XCTAssertEqual(status.ahead, 2)
        XCTAssertEqual(status.behind, 1)
        XCTAssertEqual(status.dirtyCount, 5)
        XCTAssertEqual(status.fileStatuses["sources/App.swift"], .modified)
        XCTAssertEqual(status.fileStatuses["sources/New.swift"], .added)
        XCTAssertEqual(status.fileStatuses["README.md"], .untracked)
        XCTAssertEqual(status.fileStatuses["new.txt"], .renamed)
        XCTAssertEqual(status.fileStatuses["conflict.swift"], .conflicted)
    }

    func testSessionStoreRoundTripResetsTransientAgentState() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let sessionURL = tmpDir.appendingPathComponent("session.json")
        var tab = TerminalTab(title: "Work", rootDirectory: "/tmp", agentKind: .claude, agentState: .running)
        tab.unreadAttention = true

        try SessionStore.save(PersistedSession(tabs: [tab], selectedTabID: tab.id), to: sessionURL)
        let loaded = SessionStore.load(from: sessionURL)
        XCTAssertNotNil(loaded)
        XCTAssertEqual(loaded?.tabs.count, 1)
        XCTAssertEqual(loaded?.selectedTabID, tab.id)
        XCTAssertEqual(loaded?.tabs.first?.unreadAttention, false)
        XCTAssertEqual(loaded?.tabs.first?.focusedPane?.agentState, AgentState.none)
    }

    func testHookInstallerSafeMergeAndRemoval() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)

        let claudeSettings = tmpDir.appendingPathComponent("claude-settings.json")
        let hookScript = tmpDir.appendingPathComponent("squad-hook.sh")

        // Pre-existing user setting & hook must be preserved
        let existing = """
        {
          "theme": "dark",
          "hooks": {
            "PreToolUse": [
              {
                "matcher": "Bash",
                "hooks": [{"type": "command", "command": "echo user-hook"}]
              }
            ]
          }
        }
        """
        try existing.write(to: claudeSettings, atomically: true, encoding: .utf8)

        try HookInstaller.setClaudeHooksEnabled(true, settingsURL: claudeSettings, scriptURL: hookScript)
        XCTAssertTrue(HookInstaller.isClaudeHookInstalled(settingsURL: claudeSettings))
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: hookScript.path))

        let afterInstall = try String(contentsOf: claudeSettings, encoding: .utf8)
        XCTAssertTrue(afterInstall.contains("echo user-hook"))
        XCTAssertTrue(afterInstall.contains("squad-hook.sh"))

        try HookInstaller.setClaudeHooksEnabled(false, settingsURL: claudeSettings, scriptURL: hookScript)
        XCTAssertFalse(HookInstaller.isClaudeHookInstalled(settingsURL: claudeSettings))
        let afterRemove = try String(contentsOf: claudeSettings, encoding: .utf8)
        XCTAssertTrue(afterRemove.contains("echo user-hook"))
        XCTAssertFalse(afterRemove.contains("squad-hook.sh"))
    }
}
