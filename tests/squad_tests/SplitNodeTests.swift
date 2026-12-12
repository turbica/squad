import XCTest
@testable import SquadCore

final class SplitNodeTests: XCTestCase {
    func testSplitRemoveUpdateRatioAndEqualize() {
        let p1 = UUID()
        let p2 = UUID()
        let p3 = UUID()
        let split1 = UUID()
        let split2 = UUID()

        let root = SplitNode.leaf(paneID: p1)
            .splitting(paneID: p1, orientation: .horizontal, newPaneID: p2, splitID: split1)
            .splitting(paneID: p2, orientation: .vertical, newPaneID: p3, splitID: split2)

        XCTAssertEqual(root.allPaneIDs(), [p1, p2, p3])
        XCTAssertTrue(root.contains(paneID: p3))
        XCTAssertEqual(root.adjacentPane(from: p1, delta: 1), p2)
        XCTAssertEqual(root.adjacentPane(from: p1, delta: -1), p3)

        let resized = root.updatingRatio(splitID: split1, ratio: 0.99)
        if case .split(_, _, let ratio, _, _) = resized {
            XCTAssertEqual(ratio, 0.85, accuracy: 0.001) // clamped to 0.85
        } else {
            XCTFail("Expected root split")
        }

        let equalized = resized.equalized()
        if case .split(_, _, let ratio, _, _) = equalized {
            XCTAssertEqual(ratio, 0.5, accuracy: 0.001)
        }

        let afterRemovingP2 = equalized.removing(paneID: p2)
        XCTAssertEqual(afterRemovingP2?.allPaneIDs(), [p1, p3])

        let collapsed = afterRemovingP2?.removing(paneID: p1)?.removing(paneID: p3)
        XCTAssertNil(collapsed)
    }
}
