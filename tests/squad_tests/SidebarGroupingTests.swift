import XCTest
@testable import SquadCore

final class SidebarGroupingTests: XCTestCase {
    private func makeTab(project: String, title: String, state: AgentState, kind: AgentKind = .claude) -> TerminalTab {
        var tab = TerminalTab(title: title, rootDirectory: project, agentKind: kind, agentState: state)
        if let paneID = tab.panes.keys.first {
            tab.panes[paneID]?.agentState = state
            tab.panes[paneID]?.agentKind = kind
        }
        return tab
    }

    func testProjectThenStateNestedGrouping() {
        let tabs = [
            makeTab(project: "/tmp/alpha", title: "a1", state: .running),
            makeTab(project: "/tmp/alpha", title: "a2", state: .waitingForInput),
            makeTab(project: "/tmp/beta", title: "b1", state: .idle)
        ]
        let config = SidebarGroupingConfig(primary: .project, secondary: .agentState, hideEmptyGroups: true)
        let result = SidebarGrouper.buildTree(tabs: tabs, config: config)

        guard case .grouped(let groups) = result else {
            return XCTFail("Expected grouped result")
        }
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups[0].title, "alpha")
        XCTAssertEqual(groups[0].children.count, 2)
        // Waiting for input has priority 0 so it appears before running
        XCTAssertEqual(groups[0].children[0].kind, .agentState(.waitingForInput))
        XCTAssertEqual(groups[0].children[1].kind, .agentState(.running))
        XCTAssertEqual(groups[1].title, "beta")
        XCTAssertEqual(groups[1].children.count, 1)
    }

    func testStateThenProjectNestedGrouping() {
        let tabs = [
            makeTab(project: "/tmp/alpha", title: "a1", state: .waitingForInput),
            makeTab(project: "/tmp/beta", title: "b1", state: .waitingForInput),
            makeTab(project: "/tmp/alpha", title: "a2", state: .running)
        ]
        let config = SidebarGroupingConfig(primary: .agentState, secondary: .project, hideEmptyGroups: true)
        let result = SidebarGrouper.buildTree(tabs: tabs, config: config)

        guard case .grouped(let groups) = result else {
            return XCTFail("Expected grouped result")
        }
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups[0].kind, .agentState(.waitingForInput))
        XCTAssertEqual(groups[0].children.count, 2)
        XCTAssertEqual(groups[1].kind, .agentState(.running))
        XCTAssertEqual(groups[1].children.count, 1)
    }

    func testSingleAxisProjectAndStateModes() {
        let tabs = [
            makeTab(project: "/tmp/alpha", title: "a1", state: .running),
            makeTab(project: "/tmp/alpha", title: "a2", state: .idle)
        ]

        if case .grouped(let projectOnly) = SidebarGrouper.buildTree(
            tabs: tabs,
            config: SidebarGroupingConfig(primary: .project, secondary: .none)
        ) {
            XCTAssertEqual(projectOnly.count, 1)
            XCTAssertTrue(projectOnly[0].children.isEmpty)
            XCTAssertEqual(projectOnly[0].tabs.count, 2)
        } else {
            XCTFail("Expected project-only groups")
        }

        if case .grouped(let stateOnly) = SidebarGrouper.buildTree(
            tabs: tabs,
            config: SidebarGroupingConfig(primary: .agentState, secondary: .none)
        ) {
            XCTAssertEqual(stateOnly.count, 2)
        } else {
            XCTFail("Expected state-only groups")
        }
    }

    func testFlatModeFilteringAndSearch() {
        let tabs = [
            makeTab(project: "/tmp/alpha", title: "Claude Auth", state: .waitingForInput, kind: .claude),
            makeTab(project: "/tmp/beta", title: "Gemini Tests", state: .running, kind: .gemini),
            makeTab(project: "/tmp/gamma", title: "Shell", state: .none, kind: .none)
        ]

        if case .flat(let flatAll) = SidebarGrouper.buildTree(
            tabs: tabs,
            config: SidebarGroupingConfig(primary: .none, secondary: .none)
        ) {
            XCTAssertEqual(flatAll.count, 3)
            XCTAssertEqual(flatAll[0].effectiveAgentState, .waitingForInput)
        } else {
            XCTFail("Expected flat result")
        }

        if case .flat(let waitingOnly) = SidebarGrouper.buildTree(
            tabs: tabs,
            config: SidebarGroupingConfig(primary: .none, secondary: .none),
            filterMode: .waitingForInput
        ) {
            XCTAssertEqual(waitingOnly.count, 1)
            XCTAssertEqual(waitingOnly[0].title, "Claude Auth")
        } else {
            XCTFail("Expected filtered flat result")
        }

        if case .flat(let searched) = SidebarGrouper.buildTree(
            tabs: tabs,
            config: SidebarGroupingConfig(primary: .none, secondary: .none),
            searchQuery: "gemini"
        ) {
            XCTAssertEqual(searched.count, 1)
            XCTAssertEqual(searched[0].title, "Gemini Tests")
        } else {
            XCTFail("Expected search flat result")
        }
    }

    func testDuplicateAxesSanitization() {
        var cfg = SidebarGroupingConfig(primary: .project, secondary: .project)
        cfg.sanitize()
        XCTAssertEqual(cfg.secondary, .none)
    }
}
