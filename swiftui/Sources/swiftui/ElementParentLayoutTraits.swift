import SwiftUI

/// Parent-facing layout declarations for the same original element.
enum TWElementLayoutTraitOperation: Sendable {
    case absolute(TWAbsolutePosition?)
    case gridCell(TWGridCell)
}

struct TWElementParentLayoutTraits: Sendable {
    private(set) var hasAbsolute = false
    private(set) var absolutePosition: TWAbsolutePosition?
    private(set) var gridCell: TWGridCell?

    mutating func apply(_ operation: TWElementLayoutTraitOperation) {
        switch operation {
        case let .absolute(position):
            hasAbsolute = true
            absolutePosition = position
        case let .gridCell(cell):
            gridCell = cell
        }
    }

    func resolvedGridCell(mounted: TWGridCell?) -> TWGridCell? {
        guard var cell = gridCell else { return nil }
        if let mounted {
            cell.stretchContext = mounted.stretchContext
            cell.sourceAware = mounted.sourceAware
            cell.intrinsicSource = mounted.intrinsicSource ?? cell.intrinsicSource
        }
        return cell
    }

    func applying(to original: TWSizingTraits) -> TWSizingTraits {
        var result = original
        if hasAbsolute { result.absolutePosition = absolutePosition }
        if let cell = resolvedGridCell(mounted: original.gridCell) { result.gridCell = cell }
        return result
    }
}

struct TWElementParentLayoutTraitsKey: LayoutValueKey {
    static let defaultValue: TWElementParentLayoutTraits? = nil
}

private struct TWElementMountedGridCellKey: ContainerValueKey {
    static let defaultValue: TWGridCell? = nil
}

extension ContainerValues {
    /// The existing Grid modifier publishes its own mounted context at the leaf.
    var twElementMountedGridCell: TWGridCell? {
        get { self[TWElementMountedGridCellKey.self] }
        set { self[TWElementMountedGridCellKey.self] = newValue }
    }
}
