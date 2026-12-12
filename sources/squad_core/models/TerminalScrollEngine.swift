import Foundation

/// Tracked DECSET/DECRST mouse and alternate-screen flags parsed directly from PTY output.
/// Needed because SwiftTerm's `resetMode` clears all mouse reporting when any single mouse mode resets.
public struct TerminalMouseModeState: Equatable, Sendable {
    public var mode9: Bool = false
    public var mode1000: Bool = false
    public var mode1002: Bool = false
    public var mode1003: Bool = false
    public var sgr1006: Bool = false
    public var sgrPixel1016: Bool = false
    public var altScreen: Bool = false
    public var marginMode: Bool = false

    public init() {}

    public var isAnyMouseModeActive: Bool {
        mode9 || mode1000 || mode1002 || mode1003
    }

    public var isSGRActive: Bool {
        sgr1006 || sgrPixel1016
    }

    public func encodeWheelEvent(up: Bool, col: Int, row: Int, pixelX: Int, pixelY: Int) -> String? {
        let btn = up ? 64 : 65
        if sgrPixel1016 {
            return "\u{1B}[<\(btn);\(pixelX);\(pixelY)M"
        } else if sgr1006 {
            return "\u{1B}[<\(btn);\(col + 1);\(row + 1)M"
        }
        return nil
    }
}

/// Parses CSI `?` (`h`/`l`) private mode sequences across chunk boundaries.
public struct TerminalMouseModeTracker: Sendable {
    public private(set) var state = TerminalMouseModeState()
    private var pendingBytes: [UInt8] = []

    public init() {}

    public mutating func reset() {
        state = TerminalMouseModeState()
        pendingBytes.removeAll(keepingCapacity: false)
    }

    public mutating func feed(_ bytes: ArraySlice<UInt8>) {
        guard !bytes.isEmpty || !pendingBytes.isEmpty else { return }
        let combined: [UInt8]
        if pendingBytes.isEmpty {
            combined = Array(bytes)
        } else {
            combined = pendingBytes + bytes
            pendingBytes.removeAll(keepingCapacity: true)
        }

        let count = combined.count
        var i = 0

        while i < count {
            if combined[i] != 0x1B {
                i += 1
                continue
            }

            if i + 1 >= count {
                pendingBytes = Array(combined[i..<count])
                break
            }
            if combined[i + 1] != 0x5B { // '['
                i += 1
                continue
            }
            if i + 2 >= count {
                pendingBytes = Array(combined[i..<count])
                break
            }
            if combined[i + 2] != 0x3F { // '?'
                i += 2
                continue
            }

            var j = i + 3
            while j < count && j - i <= 32 {
                let b = combined[j]
                if (b >= 0x30 && b <= 0x39) || b == 0x3B { // '0'-'9' or ';'
                    j += 1
                } else {
                    break
                }
            }

            if j >= count {
                if count - i <= 32 {
                    pendingBytes = Array(combined[i..<count])
                }
                break
            }

            let finalByte = combined[j]
            if finalByte == 0x68 || finalByte == 0x6C { // 'h' or 'l'
                let enabled = (finalByte == 0x68)
                var k = i + 3
                var code = 0
                var hasDigits = false
                while k < j {
                    let b = combined[k]
                    if b >= 0x30 && b <= 0x39 {
                        if code < 100_000 {
                            code = code * 10 + Int(b - 0x30)
                        }
                        hasDigits = true
                    } else if b == 0x3B { // ';'
                        if hasDigits {
                            applyMode(code: code, enabled: enabled)
                            code = 0
                            hasDigits = false
                        }
                    }
                    k += 1
                }
                if hasDigits {
                    applyMode(code: code, enabled: enabled)
                }
                i = j + 1
            } else {
                i = i + 3
            }
        }
    }

    private mutating func applyMode(code: Int, enabled: Bool) {
        switch code {
        case 9:
            state.mode9 = enabled
        case 1000:
            state.mode1000 = enabled
        case 1002:
            state.mode1002 = enabled
        case 1003:
            state.mode1003 = enabled
        case 1006:
            state.sgr1006 = enabled
        case 1016:
            state.sgrPixel1016 = enabled
        case 47, 1047, 1049:
            state.altScreen = enabled
        case 69:
            state.marginMode = enabled
        default:
            break
        }
    }
}

/// Action produced by resolving scroll wheel deltas against the active terminal mode.
public enum TerminalScrollAction: Equatable {
    case mouseWheel(buttonFlag: Int, count: Int)
    case alternateArrowKeys(sequence: String, count: Int)
    case scrollback(lines: Int)
    case none
}

/// Accumulates high-precision trackpad scroll deltas into discrete terminal lines
/// while passing discrete mouse-wheel notches through cleanly.
public struct TerminalScrollAccumulator: Sendable {
    private var remainder: Double = 0

    public init() {}

    public mutating func reset() {
        remainder = 0
    }

    public mutating func consume(
        scrollingDeltaY: Double,
        legacyDeltaY: Double,
        hasPreciseDeltas: Bool,
        stepPoints: Double,
        resetGesture: Bool
    ) -> Int {
        if resetGesture {
            remainder = 0
        }

        if hasPreciseDeltas {
            if scrollingDeltaY == 0 {
                return 0
            }
            if (remainder > 0 && scrollingDeltaY < 0) || (remainder < 0 && scrollingDeltaY > 0) {
                remainder = 0
            }
            let step = max(stepPoints, 4.0)
            let total = remainder + scrollingDeltaY
            let lines = Int(total / step)
            remainder = total - Double(lines) * step
            return lines
        } else {
            remainder = 0
            let raw = scrollingDeltaY != 0 ? scrollingDeltaY : legacyDeltaY
            if raw == 0 {
                return 0
            }
            let mag = max(1, Int(abs(raw).rounded()))
            return raw > 0 ? mag : -mag
        }
    }

    public static func resolveAction(
        lines: Int,
        mouseModeActive: Bool,
        allowMouseReporting: Bool,
        shiftPressed: Bool,
        isAlternateBuffer: Bool,
        applicationCursor: Bool
    ) -> TerminalScrollAction {
        if lines == 0 {
            return .none
        }
        if mouseModeActive && allowMouseReporting && !shiftPressed {
            return .mouseWheel(buttonFlag: lines > 0 ? 64 : 65, count: min(abs(lines), 8))
        }
        if isAlternateBuffer {
            let seq = lines > 0
                ? (applicationCursor ? "\u{1B}OA" : "\u{1B}[A")
                : (applicationCursor ? "\u{1B}OB" : "\u{1B}[B")
            return .alternateArrowKeys(sequence: seq, count: min(abs(lines), 8))
        }
        return .scrollback(lines: lines)
    }
}
