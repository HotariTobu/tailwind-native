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
    case selfAlignment(TW.Align, safe: Bool)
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
    private(set) var mountedSubgridRows: TWSubgridTracksContext?
    private(set) var mountedSubgridColumns: TWSubgridTracksContext?
    private var columnBreakBefore: Bool?
    private var columnBreakAfter: Bool?
    private var columnSpanAll: Bool?

    var columnFragment: TWColumnFragment {
        TWColumnFragment(
            before: columnBreakBefore ?? false, after: columnBreakAfter ?? false,
            spansAll: columnSpanAll ?? false)
    }

    mutating func apply(_ operation: TWElementLayoutTraitOperation) {
        switch operation {
        case .absolute(let position):
            hasAbsolute = true
            absolutePosition = position
        case .gridCell(let cell):
            gridCell = cell
        case .autoMargins(let edges):
            autoMargins = edges
        case .grow(let value): grow = value
        case .shrink(let value): shrink = value
        case .basis(let value): basis = value
        case .order(let value): order = value
        case .selfAlignment(let value, let safe):
            alignment = value
            alignmentSafe = safe
        case .subgridRows(let enabled): subgridRows = enabled
        case .subgridColumns(let enabled): subgridColumns = enabled
        case .columnBreakBefore(let enabled): columnBreakBefore = enabled
        case .columnBreakAfter(let enabled): columnBreakAfter = enabled
        case .columnSpanAll(let enabled): columnSpanAll = enabled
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
        guard
            hasAbsolute || gridCell != nil || autoMargins != nil || grow != nil || shrink != nil
                || basis != nil || order != nil || alignment != nil || subgridRows != nil || subgridColumns != nil
                || columnBreakBefore != nil || columnBreakAfter != nil || columnSpanAll != nil
        else { return nil }
        var result = self
        result.gridCell = resolvedGridCell(mounted: mounted)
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
        if let alignment {
            result.alignment = alignment
            result.alignmentSafe = alignmentSafe
        }
        if let subgridRows { result.subgridRows = subgridRows ? original.subgridRows ?? mountedSubgridRows : nil }
        if let subgridColumns {
            result.subgridColumns = subgridColumns ? original.subgridColumns ?? mountedSubgridColumns : nil
        }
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

private struct TWElementParentLayoutTraitsContainerKey: ContainerValueKey {
    static let defaultValue: TWElementParentLayoutTraits? = nil
}

extension ContainerValues {
    var twElementParentLayoutTraits: TWElementParentLayoutTraits? {
        get { self[TWElementParentLayoutTraitsContainerKey.self] }
        set { self[TWElementParentLayoutTraitsContainerKey.self] = newValue }
    }
}
