import SwiftUI

/// Parent-facing layout declarations for the same original element.
enum TWElementLayoutTraitOperation: Sendable {
    case absolute(TWAbsolutePosition?)
    case gridCell(TWGridCell)
    case autoMargins(Set<TW.Edge>)
    case grow(Double)
    case shrink(Double)
    case basis(TW.FlexBasis)
    case order(Int)
    case selfAlignment(TW.Align, safe:Bool)
}

struct TWElementParentLayoutTraits: Sendable {
    private(set) var hasAbsolute = false
    private(set) var absolutePosition: TWAbsolutePosition?
    private(set) var gridCell: TWGridCell?
    private(set) var autoMargins: Set<TW.Edge>?
    private var grow: Double?
    private var shrink: Double?
    private var basis: TW.FlexBasis?
    private var order: Int?
    private var alignment: TW.Align?
    private var alignmentSafe: Bool?

    mutating func apply(_ operation: TWElementLayoutTraitOperation) {
        switch operation {
        case let .absolute(position):
            hasAbsolute = true
            absolutePosition = position
        case let .gridCell(cell):
            gridCell = cell
        case let .autoMargins(edges):
            autoMargins = edges
        case let .grow(value): grow = value
        case let .shrink(value): shrink = value
        case let .basis(value): basis = value
        case let .order(value): order = value
        case let .selfAlignment(value,safe): alignment = value; alignmentSafe = safe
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
        guard hasAbsolute || gridCell != nil || autoMargins != nil || grow != nil || shrink != nil
            || basis != nil || order != nil || alignment != nil else { return nil }
        var result = self
        result.gridCell = resolvedGridCell(mounted:mounted)
        return result
    }

    func applying(to original: TWSizingTraits) -> TWSizingTraits {
        var result = original
        if hasAbsolute { result.absolutePosition = absolutePosition }
        if let autoMargins { result.autoMargins = autoMargins }
        if let grow { result.grow = grow }
        if let shrink { result.shrink = shrink }
        if let basis { result.basis = basis }
        if let order { result.order = order }
        if let alignment { result.alignment = alignment; result.alignmentSafe = alignmentSafe }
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
