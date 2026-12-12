import XCTest
@testable import SquadCore

final class TerminalScrollTests: XCTestCase {
    func testPreciseTrackpadAccumulationAndDirectionReversal() {
        var acc = TerminalScrollAccumulator()

        // Sub-threshold deltas accumulate cleanly toward 18pt
        XCTAssertEqual(acc.consume(scrollingDeltaY: 6.0, legacyDeltaY: 0, hasPreciseDeltas: true, stepPoints: 18.0, resetGesture: false), 0)
        XCTAssertEqual(acc.consume(scrollingDeltaY: 6.0, legacyDeltaY: 0, hasPreciseDeltas: true, stepPoints: 18.0, resetGesture: false), 0)
        XCTAssertEqual(acc.consume(scrollingDeltaY: 8.0, legacyDeltaY: 0, hasPreciseDeltas: true, stepPoints: 18.0, resetGesture: false), 1)

        // Residual 2.0pt carries forward: 2 + 16 = 18 -> 1
        XCTAssertEqual(acc.consume(scrollingDeltaY: 16.0, legacyDeltaY: 0, hasPreciseDeltas: true, stepPoints: 18.0, resetGesture: false), 1)

        // Immediate direction reversal drops positive remainder without lag
        XCTAssertEqual(acc.consume(scrollingDeltaY: 10.0, legacyDeltaY: 0, hasPreciseDeltas: true, stepPoints: 18.0, resetGesture: false), 0)
        XCTAssertEqual(acc.consume(scrollingDeltaY: -18.0, legacyDeltaY: 0, hasPreciseDeltas: true, stepPoints: 18.0, resetGesture: false), -1)

        // Gesture begin resets residual remainder
        _ = acc.consume(scrollingDeltaY: 15.0, legacyDeltaY: 0, hasPreciseDeltas: true, stepPoints: 18.0, resetGesture: false)
        XCTAssertEqual(acc.consume(scrollingDeltaY: 4.0, legacyDeltaY: 0, hasPreciseDeltas: true, stepPoints: 18.0, resetGesture: true), 0)
    }

    func testDiscreteMouseWheelNotchesPassThrough() {
        var acc = TerminalScrollAccumulator()
        XCTAssertEqual(acc.consume(scrollingDeltaY: 3.0, legacyDeltaY: 3.0, hasPreciseDeltas: false, stepPoints: 18.0, resetGesture: false), 3)
        XCTAssertEqual(acc.consume(scrollingDeltaY: 0.0, legacyDeltaY: -2.0, hasPreciseDeltas: false, stepPoints: 18.0, resetGesture: false), -2)
        XCTAssertEqual(acc.consume(scrollingDeltaY: 0.0, legacyDeltaY: 0.0, hasPreciseDeltas: false, stepPoints: 18.0, resetGesture: false), 0)
    }

    func testResolveActionRespectsMouseModeShiftAndAltScreen() {
        XCTAssertEqual(
            TerminalScrollAccumulator.resolveAction(lines: 0, mouseModeActive: true, allowMouseReporting: true, shiftPressed: false, isAlternateBuffer: true, applicationCursor: false),
            .none
        )

        // Mouse mode -> SGR wheel 64 (up) / 65 (down)
        XCTAssertEqual(
            TerminalScrollAccumulator.resolveAction(lines: 2, mouseModeActive: true, allowMouseReporting: true, shiftPressed: false, isAlternateBuffer: true, applicationCursor: false),
            .mouseWheel(buttonFlag: 64, count: 2)
        )
        XCTAssertEqual(
            TerminalScrollAccumulator.resolveAction(lines: -12, mouseModeActive: true, allowMouseReporting: true, shiftPressed: false, isAlternateBuffer: true, applicationCursor: false),
            .mouseWheel(buttonFlag: 65, count: 8)
        )

        // Shift bypasses mouse reporting -> normal scrollback if not alt buffer
        XCTAssertEqual(
            TerminalScrollAccumulator.resolveAction(lines: 3, mouseModeActive: true, allowMouseReporting: true, shiftPressed: true, isAlternateBuffer: false, applicationCursor: false),
            .scrollback(lines: 3)
        )

        // Alternate screen without mouse reporting -> cursor arrow sequences
        XCTAssertEqual(
            TerminalScrollAccumulator.resolveAction(lines: 2, mouseModeActive: false, allowMouseReporting: true, shiftPressed: false, isAlternateBuffer: true, applicationCursor: false),
            .alternateArrowKeys(sequence: "\u{1B}[A", count: 2)
        )
        XCTAssertEqual(
            TerminalScrollAccumulator.resolveAction(lines: -2, mouseModeActive: false, allowMouseReporting: true, shiftPressed: false, isAlternateBuffer: true, applicationCursor: true),
            .alternateArrowKeys(sequence: "\u{1B}OB", count: 2)
        )

        // Normal shell scrollback
        XCTAssertEqual(
            TerminalScrollAccumulator.resolveAction(lines: 4, mouseModeActive: false, allowMouseReporting: true, shiftPressed: false, isAlternateBuffer: false, applicationCursor: false),
            .scrollback(lines: 4)
        )
    }

    func testMouseModeTrackerHandlesAgyPartialResetsAndSplitChunks() {
        var tracker = TerminalMouseModeTracker()

        // agy enables 1002 + 1006 + 1049, then clears 1003l (which must NOT clear 1002 or 1006)
        let first = "\u{1B}[?1049h\u{1B}[?1002h\u{1B}[?1006h\u{1B}[?1003l"
        tracker.feed(Array(first.utf8)[...])
        XCTAssertTrue(tracker.state.altScreen)
        XCTAssertTrue(tracker.state.mode1002)
        XCTAssertFalse(tracker.state.mode1003)
        XCTAssertTrue(tracker.state.sgr1006)
        XCTAssertTrue(tracker.state.isAnyMouseModeActive)
        XCTAssertEqual(tracker.state.encodeWheelEvent(up: true, col: 4, row: 9, pixelX: 40, pixelY: 180), "\u{1B}[<64;5;10M")
        XCTAssertEqual(tracker.state.encodeWheelEvent(up: false, col: 4, row: 9, pixelX: 40, pixelY: 180), "\u{1B}[<65;5;10M")

        // Compound & split chunk sequences: ?1002;1006l split across chunks
        let chunkA = Array("\u{1B}[?10".utf8)
        let chunkB = Array("02;1006l\u{1B}[?1049l".utf8)
        tracker.feed(chunkA[...])
        XCTAssertTrue(tracker.state.isAnyMouseModeActive)
        tracker.feed(chunkB[...])
        XCTAssertFalse(tracker.state.isAnyMouseModeActive)
        XCTAssertFalse(tracker.state.sgr1006)
        XCTAssertFalse(tracker.state.altScreen)
        XCTAssertNil(tracker.state.encodeWheelEvent(up: true, col: 0, row: 0, pixelX: 0, pixelY: 0))

        // DECSLRM (?69h / ?69l) tracking
        tracker.feed(Array("\u{1B}[?69h".utf8)[...])
        XCTAssertTrue(tracker.state.marginMode)
        tracker.feed(Array("\u{1B}[?69l".utf8)[...])
        XCTAssertFalse(tracker.state.marginMode)
    }
}
