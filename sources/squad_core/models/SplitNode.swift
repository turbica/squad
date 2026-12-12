import Foundation

public enum SplitOrientation: String, Codable, Equatable, Sendable {
    case horizontal // side-by-side (left | right)
    case vertical   // stacked (top / bottom)
}

/// Recursive binary tree representing split panes inside a terminal tab.
public indirect enum SplitNode: Identifiable, Codable, Equatable, Sendable {
    case leaf(paneID: UUID)
    case split(id: UUID, orientation: SplitOrientation, ratio: Double, first: SplitNode, second: SplitNode)

    public var id: UUID {
        switch self {
        case .leaf(let paneID):
            return paneID
        case .split(let id, _, _, _, _):
            return id
        }
    }

    public func allPaneIDs() -> [UUID] {
        switch self {
        case .leaf(let paneID):
            return [paneID]
        case .split(_, _, _, let first, let second):
            return first.allPaneIDs() + second.allPaneIDs()
        }
    }

    public func contains(paneID: UUID) -> Bool {
        switch self {
        case .leaf(let id):
            return id == paneID
        case .split(_, _, _, let first, let second):
            return first.contains(paneID: paneID) || second.contains(paneID: paneID)
        }
    }

    /// Replaces the leaf matching `targetPaneID` with a split containing the target and `newPaneID`.
    public func splitting(
        paneID targetPaneID: UUID,
        orientation: SplitOrientation,
        newPaneID: UUID,
        splitID: UUID = UUID(),
        ratio: Double = 0.5
    ) -> SplitNode {
        switch self {
        case .leaf(let id):
            if id == targetPaneID {
                return .split(
                    id: splitID,
                    orientation: orientation,
                    ratio: min(max(ratio, 0.15), 0.85),
                    first: .leaf(paneID: id),
                    second: .leaf(paneID: newPaneID)
                )
            }
            return self
        case .split(let id, let orient, let r, let first, let second):
            return .split(
                id: id,
                orientation: orient,
                ratio: r,
                first: first.splitting(paneID: targetPaneID, orientation: orientation, newPaneID: newPaneID, splitID: splitID, ratio: ratio),
                second: second.splitting(paneID: targetPaneID, orientation: orientation, newPaneID: newPaneID, splitID: splitID, ratio: ratio)
            )
        }
    }

    /// Removes `targetPaneID` and collapses its parent split to the remaining sibling.
    /// Returns `nil` if the entire tree consisted solely of `targetPaneID`.
    public func removing(paneID targetPaneID: UUID) -> SplitNode? {
        switch self {
        case .leaf(let id):
            return id == targetPaneID ? nil : self
        case .split(let id, let orient, let r, let first, let second):
            let updatedFirst = first.removing(paneID: targetPaneID)
            let updatedSecond = second.removing(paneID: targetPaneID)
            switch (updatedFirst, updatedSecond) {
            case (nil, nil):
                return nil
            case (nil, let remaining?):
                return remaining
            case (let remaining?, nil):
                return remaining
            case (let f?, let s?):
                return .split(id: id, orientation: orient, ratio: r, first: f, second: s)
            }
        }
    }

    public func updatingRatio(splitID targetSplitID: UUID, ratio newRatio: Double) -> SplitNode {
        let clamped = min(max(newRatio, 0.15), 0.85)
        switch self {
        case .leaf:
            return self
        case .split(let id, let orient, let r, let first, let second):
            return .split(
                id: id,
                orientation: orient,
                ratio: id == targetSplitID ? clamped : r,
                first: first.updatingRatio(splitID: targetSplitID, ratio: clamped),
                second: second.updatingRatio(splitID: targetSplitID, ratio: clamped)
            )
        }
    }

    public func equalized() -> SplitNode {
        switch self {
        case .leaf:
            return self
        case .split(let id, let orient, _, let first, let second):
            return .split(
                id: id,
                orientation: orient,
                ratio: 0.5,
                first: first.equalized(),
                second: second.equalized()
            )
        }
    }

    public func adjacentPane(from currentPaneID: UUID, delta: Int) -> UUID? {
        let ids = allPaneIDs()
        guard ids.count > 1, let idx = ids.firstIndex(of: currentPaneID) else {
            return ids.first
        }
        let nextIndex = (idx + delta % ids.count + ids.count) % ids.count
        return ids[nextIndex]
    }
}
