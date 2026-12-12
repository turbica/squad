import XCTest
@testable import SquadCore

final class AgentDetectionTests: XCTestCase {
    func testDetectAgentKindFromProcesses() {
        XCTAssertEqual(AgentHeuristicClassifier.detectAgentKind(command: "/opt/homebrew/bin/claude", arguments: "claude --dangerously-skip-permissions"), .claude)
        XCTAssertEqual(AgentHeuristicClassifier.detectAgentKind(command: "node", arguments: "node /usr/local/bin/gemini"), .gemini)
        XCTAssertEqual(AgentHeuristicClassifier.detectAgentKind(command: "/Users/me/.local/bin/agy", arguments: "agy"), .antigravity)
        XCTAssertEqual(AgentHeuristicClassifier.detectAgentKind(command: "zsh", arguments: "-zsh"), .none)
    }

    func testProcessTreeFindsDeepestAgentChild() {
        let ps = """
        100 1 /bin/zsh -zsh
        120 100 /usr/bin/node /usr/local/bin/claude
        135 120 /bin/sh -c npm test
        200 1 /bin/zsh -zsh
        """
        let snapshots = ProcessInspector.parsePSOutput(ps)
        let found = AgentHeuristicClassifier.findAgentProcess(rootPID: 100, in: snapshots)
        XCTAssertEqual(found?.pid, 120)
        XCTAssertNil(AgentHeuristicClassifier.findAgentProcess(rootPID: 200, in: snapshots))
    }

    func testClassifyWaitingForInputRunningAndIdle() {
        let waiting = AgentHeuristicClassifier.classify(
            detectedKind: .claude,
            recentOutput: "\u{1B}[32mTool: Edit\u{1B}[0m\nDo you want to allow this command? (y/n)",
            secondsSinceLastOutput: 2.0,
            idleTimeoutSeconds: 20
        )
        XCTAssertEqual(waiting.agentState, .waitingForInput)

        let running = AgentHeuristicClassifier.classify(
            detectedKind: .gemini,
            recentOutput: "Analyzing repository files...",
            secondsSinceLastOutput: 1.0,
            idleTimeoutSeconds: 20
        )
        XCTAssertEqual(running.agentState, .running)

        let idle = AgentHeuristicClassifier.classify(
            detectedKind: .antigravity,
            recentOutput: "Task finished.",
            secondsSinceLastOutput: 30.0,
            idleTimeoutSeconds: 20
        )
        XCTAssertEqual(idle.agentState, .idle)

        let none = AgentHeuristicClassifier.classify(
            detectedKind: .none,
            recentOutput: "ls -la",
            secondsSinceLastOutput: 1.0,
            idleTimeoutSeconds: 20
        )
        XCTAssertEqual(none.agentState, .none)
    }

    func testHookEventPayloadDecoding() throws {
        let json = """
        {"paneId":"11111111-1111-1111-1111-111111111101","agent":"claude","state":"waitingForInput","detail":"Approval needed","timestamp":1730000000}
        """
        let payload = try JSONDecoder().decode(HookEventPayload.self, from: Data(json.utf8))
        XCTAssertEqual(payload.parsedAgentKind, .claude)
        XCTAssertEqual(payload.parsedAgentState, .waitingForInput)
        XCTAssertNotNil(payload.parsedPaneUUID)
    }

    func testStripANSIRemovesCSIOscAndSingleEscapes() {
        let raw = "\u{1B}]0;Claude Code\u{07}\u{1B}[38;5;208mWorking...\u{1B}[0m\nDone!"
        let clean = AgentHeuristicClassifier.stripANSI(raw)
        XCTAssertEqual(clean, "Working...\nDone!")
    }
}
