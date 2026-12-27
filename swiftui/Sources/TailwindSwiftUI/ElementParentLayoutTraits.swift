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
    case subgridRows(Bool)
    case subgridColumns(Bool)
    case columnBreakBefore(Bool)
    case columnBreakAfter(Bool)
    case columnSpanAll(Bool)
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
    private(set) var subgridRows: Bool?
    private(set) var subgridColumns: Bool?
    private var mountedSubgridRows: TWSubgridTracksContext?
    private var mountedSubgridColumns: TWSubgridTracksContext?
    private var columnBreakBefore: Bool?
    private var columnBreakAfter: Bool?
    private var columnSpanAll: Bool?

    var columnFragment: TWColumnFragment {
        TWColumnFragment(before: columnBreakBefore ?? false, after: columnBreakAfter ?? false,
                         spansAll: columnSpanAll ?? false)
    }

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
        case let .subgridRows(enabled): subgridRows = enabled
        case let .subgridColumns(enabled): subgridColumns = enabled
        case let .columnBreakBefore(enabled): columnBreakBefore = enabled
        case let .columnBreakAfter(enabled): columnBreakAfter = enabled
        case let .columnSpanAll(enabled): columnSpanAll = enabled
        }
    }

    func resolvedGridCell(mounted: TWGridCell?) -> TWGridCell? {
        guard var cell = gridCell else { return nil }
        if let mounted {
            cell.stretchContext = mounted.stretchContext
            cell.ownedInlineStretchContext = mounted.ownedInlineStretchContext
            cell.sourceAware = mounted.sourceAware
            cell.intrinsicSource = mounted.intrinsicSource ?? cell.intrinsicSource
        }
        return cell
    }

    /// A utility applied to a native collection sizes each original leaf.
    /// Keep that leaf's Flex and column roles unless this scope explicitly replaces them.
    func inheritingCollectionRoles(from mounted: Self?) -> Self {
        guard let mounted else { return self }
        var result = self
        result.grow = grow ?? mounted.grow
        result.shrink = shrink ?? mounted.shrink
        result.basis = basis ?? mounted.basis
        result.order = order ?? mounted.order
        result.columnBreakBefore = columnBreakBefore ?? mounted.columnBreakBefore
        result.columnBreakAfter = columnBreakAfter ?? mounted.columnBreakAfter
        result.columnSpanAll = columnSpanAll ?? mounted.columnSpanAll
        if alignment == nil {
            result.alignment = mounted.alignment
            result.alignmentSafe = mounted.alignmentSafe
        }
        return result
    }

    func publication(mounted: TWGridCell?, rows: TWSubgridTracksContext?, columns: TWSubgridTracksContext?) -> Self? {
        guard hasAbsolute || gridCell != nil || autoMargins != nil || grow != nil || shrink != nil
            || basis != nil || order != nil || alignment != nil || subgridRows != nil || subgridColumns != nil
            || columnBreakBefore != nil || columnBreakAfter != nil || columnSpanAll != nil else { return nil }
        var result = self
        result.gridCell = resolvedGridCell(mounted:mounted)
        result.mountedSubgridRows = rows
        result.mountedSubgridColumns = columns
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
        if let subgridRows { result.subgridRows = subgridRows ? original.subgridRows ?? mountedSubgridRows : nil }
        if let subgridColumns { result.subgridColumns = subgridColumns ? original.subgridColumns ?? mountedSubgridColumns : nil }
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
