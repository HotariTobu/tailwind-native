import SwiftUI

/// Parent-facing layout declarations for the same original element.
enum TWElementLayoutTraitOperation: Sendable {
    case absolute(TWAbsolutePosition?)
    case gridCell(TWGridCell)
    case autoMargins(Set<TW.Edge>)
}

struct TWElementParentLayoutTraits: Sendable {
    private(set) var hasAbsolute = false
    private(set) var absolutePosition: TWAbsolutePosition?
    private(set) var gridCell: TWGridCell?
    private(set) var autoMargins: Set<TW.Edge>?

    mutating func apply(_ operation: TWElementLayoutTraitOperation) {
        switch operation {
        case let .absolute(position):
            hasAbsolute = true
            absolutePosition = position
        case let .gridCell(cell):
            gridCell = cell
        case let .autoMargins(edges):
            autoMargins = edges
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

    func publication(mounted: TWGridCell?) -> Self? {
        guard hasAbsolute || gridCell != nil || autoMargins != nil else { return nil }
        var result = self
        result.gridCell = resolvedGridCell(mounted:mounted)
        return result
    }

    func applying(to original: TWSizingTraits) -> TWSizingTraits {
        var result = original
        if hasAbsolute { result.absolutePosition = absolutePosition }
        if let autoMargins { result.autoMargins = autoMargins }
        // A Grid modifier outside the owner still exposes its live cell
        // directly. Otherwise use the one captured from the original leaf
        // before the owner inserted its Layout.
        let mounted = original.gridCell?.stretchContext != nil ? original.gridCell : nil
        if let cell = resolvedGridCell(mounted: mounted) { result.gridCell = cell }
        return result
    }
}

struct TWElementParentLayoutTraitsKey: LayoutValueKey {
    static let defaultValue: TWElementParentLayoutTraits? = nil
}
