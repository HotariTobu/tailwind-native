import SwiftUI
import Synchronization

extension TW {
    public enum GridMinimum: Sendable, Equatable {
        case points(Double)
        case percent(Double)
        case auto, minContent, maxContent
    }
    public enum GridMaximum: Sendable, Equatable {
        case points(Double)
        case percent(Double)
        case fr(Double)
        case auto, minContent, maxContent
    }
    /// Flexible tracks use a zero minimum, matching Tailwind numbered grid tracks.
    public enum GridTrack: Sendable, Equatable {
        case points(Double)
        case fr(Double)
        case minmax(minimum: GridMinimum, maximum: GridMaximum)
        case minContent, maxContent, auto
        /// Content-sized track capped in points, without reducing its automatic minimum.
        case fitContent(Double)
        /// Content-sized track capped by a percentage of the container axis before gaps.
        case fitContentPercent(Double)
        /// Percentage of the container axis before gaps; 100 means the full axis.
        case percent(Double)
        public static func minmax(minimum: Double, maximum: GridMaximum) -> Self {
            .minmax(minimum: .points(minimum), maximum: maximum)
        }
        public static func minmax(minimum: Double, fr: Double) -> Self {
            .minmax(minimum: .points(minimum), maximum: .fr(fr))
        }
        public static func minmax(minimum: GridMinimum, fr: Double) -> Self {
            .minmax(minimum: minimum, maximum: .fr(fr))
        }
        public static func minmax(minimum: Double, maximum: Double) -> Self {
            .minmax(minimum: .points(minimum), maximum: .points(maximum))
        }
        var minimum: GridMinimum {
            switch self {
            case .points(let value): .points(value)
            case .minmax(let minimum, _): minimum
            case .minContent: .minContent
            case .maxContent: .maxContent
            case .auto, .fitContent, .fitContentPercent: .auto
            case .fr, .percent: .points(0)
            }
        }
        var maximum: GridMaximum {
            switch self {
            case .points(let value): .points(value)
            case .fr(let value): .fr(value)
            case .minmax(_, let maximum): maximum
            case .minContent: .minContent
            case .maxContent, .fitContent, .fitContentPercent: .maxContent
            case .auto: .auto
            case .percent: .points(0)
            }
        }
        var base: CGFloat { if case .points(let value) = minimum { CGFloat(value) } else { 0 } }
        var factor: CGFloat { if case .fr(let value) = maximum { CGFloat(value) } else { 0 } }
        var isFlexible: Bool { if case .fr = maximum { true } else { false } }
        var hasIntrinsicMinimum: Bool { if case .points = minimum { false } else { true } }
        var hasIntrinsicMaximum: Bool {
            switch maximum {
            case .auto, .minContent, .maxContent: true
            default: false
            }
        }
        var isIntrinsic: Bool { hasIntrinsicMinimum || hasIntrinsicMaximum }
        var hasContentMinimum: Bool { minimum == .minContent || minimum == .maxContent }
        var hasMaxContentLimit: Bool { maximum == .auto || maximum == .maxContent }
        var stretches: Bool { maximum == .auto }
        var fitContentLimit: CGFloat { if case .fitContent(let value) = self { CGFloat(value) } else { .infinity } }
    }
    public enum GridFlow: Sendable { case row, column, rowDense, columnDense }
}

struct TWGridCell: Sendable, Equatable {
    var row = 0
    var column = 0
    var rowSpan = 1
    var columnSpan = 1
    var alignment: UnitPoint = .topLeading
    var rowEnd = 0
    var columnEnd = 0
    var autoMargins: Set<TW.Edge> = []
    var rowSpanSpecified = false
    var columnSpanSpecified = false
    var stretchWidth = false
    var stretchHeight = false
    var justifySafe = false
    var alignSafe = false
    var stretchContext: TWPreferredSizeContext? = nil
    var ownedInlineStretchContext: TWPreferredSizeContext? = nil
    var sourceAware = false
    var intrinsicSource: TWResolvedTextIntrinsicSource? = nil
}
struct TWGridCellKey: LayoutValueKey { static let defaultValue: TWGridCell? = nil }
private struct TWGridCellContainerKey: ContainerValueKey { static let defaultValue: TWGridCell? = nil }
extension ContainerValues {
    var twGridCell: TWGridCell? {
        get { self[TWGridCellContainerKey.self] }
        set { self[TWGridCellContainerKey.self] = newValue }
    }
}

extension View {
    /// Lines are one-based; negative values count from the explicit grid end, zero is automatic.
    /// Omitted spans retain auto edges for absolutely positioned children.
    public func gridItem(
        row: Int = 0, column: Int = 0, rowSpan: Int? = nil, columnSpan: Int? = nil, alignment: UnitPoint = .topLeading,
        rowEnd: Int = 0, columnEnd: Int = 0, autoMargins: Set<TW.Edge> = [], stretchWidth: Bool = false,
        stretchHeight: Bool = false, justifySafe: Bool = false, alignSafe: Bool = false
    ) -> some View {
        precondition((rowSpan ?? 1) > 0 && (columnSpan ?? 1) > 0, "Invalid grid cell or span")
        precondition(alignment.x.isFinite && alignment.y.isFinite, "Grid alignment must be finite")
        let cell = TWGridCell(
            row: row, column: column, rowSpan: rowSpan ?? 1, columnSpan: columnSpan ?? 1,
            alignment: alignment, rowEnd: rowEnd, columnEnd: columnEnd, autoMargins: autoMargins,
            rowSpanSpecified: rowSpan != nil, columnSpanSpecified: columnSpan != nil,
            stretchWidth: stretchWidth, stretchHeight: stretchHeight, justifySafe: justifySafe, alignSafe: alignSafe)
        return TWElementDeclaration(
            content: TWGridItemSizingSource(content: self, cell: cell),
            own: [.layoutTrait(.gridCell(cell))])
    }
}

#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    extension Text {
        /// Capture the immutable Text before the grid item introduces its frame and sizing context.
        @MainActor
        public func gridItem(
            row: Int = 0, column: Int = 0, rowSpan: Int? = nil, columnSpan: Int? = nil,
            alignment: UnitPoint = .topLeading, rowEnd: Int = 0, columnEnd: Int = 0, autoMargins: Set<TW.Edge> = [],
            stretchWidth: Bool = false, stretchHeight: Bool = false, justifySafe: Bool = false, alignSafe: Bool = false
        ) -> some View {
            TWImmutableTextIntrinsicView(content: self, text: self).gridItem(
                row: row, column: column,
                rowSpan: rowSpan, columnSpan: columnSpan, alignment: alignment, rowEnd: rowEnd, columnEnd: columnEnd,
                autoMargins: autoMargins, stretchWidth: stretchWidth, stretchHeight: stretchHeight,
                justifySafe: justifySafe, alignSafe: alignSafe)
        }
    }
#endif

/// An explicit native Text source can reuse the existing typed frame
/// projection even when a neutral element declaration encloses it.
@MainActor protocol TWGridNativeFrameIntrinsicProjection: View {
    func twGridNativeFrameIntrinsicSource(appending records: [TWResolvedElementRecord]) -> (any TWSizingSource)?
}

extension TWElementDeclaration: TWGridNativeFrameIntrinsicProjection
where Content: TWGridNativeFrameIntrinsicProjection {
    func twGridNativeFrameIntrinsicSource(appending records: [TWResolvedElementRecord]) -> (any TWSizingSource)? {
        content.twGridNativeFrameIntrinsicSource(appending: own + later + records)
    }
}

/// Retain sizing declarations until the native grid frame has been placed at
/// their leaf. Utility bounds then wrap that frame instead of being hidden by it.
private struct TWGridItemSizingSource<Content: View>: View, TWForEachSizingRoot {
    var content: Content
    let cell: TWGridCell
    private var projectionToken: UUID? = nil
    init(content: Content, cell: TWGridCell) {
        self.content = content
        self.cell = cell
    }
    static var twCanProjectForEachSizing: Bool { Content.self is any TWSizingSource.Type }
    func twProjectForEachSizing(_ token: UUID) -> Self {
        var copy = self
        copy.projectionToken = token
        return copy
    }
    var twNativeSizingInsets: TWNativeSizingInsets {
        (content as? any TWSizingSource)?.twNativeSizingInsets ?? TWNativeSizingInsets()
    }
    var twSizeOptions: TWSizeOptions { (content as? any TWSizingSource)?.twSizeOptions ?? TWSizeOptions() }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        if let source = content as? any TWSizingSource {
            return source.twSizedGridContent(options, metadata: metadata, context: context, theme: theme, cell: cell)
        }
        return TWPreferredSize(content: twGridItemNativeContent(content, cell: cell), options: TWSizeOptions())
            .twSizedContent(options, metadata: metadata, context: context, theme: theme)
    }
    @ViewBuilder var body: some View {
        if let carrier = content as? any TWGridNativeFrameIntrinsicProjection,
            let source = carrier.twGridNativeFrameIntrinsicSource(appending: [])
        {
            twGridNativeFrameIntrinsicItem(source, cell: cell, projectionToken: projectionToken)
        } else if let source = self as? any TWSizingSource {
            twGridItemSizingRoot(source, projectionToken: projectionToken)
        } else {
            twGridItemNativeContent(content, cell: cell)
        }
    }
}

@MainActor private func twGridNativeFrameIntrinsicItem<Source: TWSizingSource>(
    _ source: Source, cell: TWGridCell,
    projectionToken: UUID?
) -> AnyView {
    twGridItemSizingRoot(TWGridItemSizingSource(content: source, cell: cell), projectionToken: projectionToken)
}

@MainActor private func twGridItemSizingRoot<Source: TWSizingSource>(_ source: Source, projectionToken: UUID?)
    -> AnyView
{
    let root = TWPreferredSize(
        content: TWNativeSizingRoot(source: source, capturesIntrinsicText: true), options: TWSizeOptions())
    if let projectionToken { return AnyView(root.twProjectForEachSizing(projectionToken)) }
    return AnyView(root)
}

extension TWGridItemSizingSource: TWSizingSource where Content: TWSizingSource {}
extension TWGridItemSizingSource: TWTextIntrinsicSource where Content: TWTextIntrinsicSource {}
extension TWGridItemSizingSource: TWNativeSpacerSource where Content: TWNativeSpacerSource {}

@MainActor func twGridItemNativeContent<Content: View>(
    _ content: Content, cell: TWGridCell,
    sourceAware: Bool? = nil
) -> AnyView {
    #if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
        if let text = content as? Text {
            return AnyView(
                TWImmutableTextIntrinsicView(content: text, text: text, sourceOverride: cell.intrinsicSource)
                    .modifier(TWGridItem(sourceAware: true, cell: cell)))
        }
    #endif
    if let source = cell.intrinsicSource {
        return AnyView(
            TWResolvedTextIntrinsicView(content: content, source: source).modifier(
                TWGridItem(sourceAware: true, cell: cell)))
    }
    if let frame = twGridAuthoredTextFrameEnvelope(content) {
        return AnyView(frame.modifier(TWGridItem(sourceAware: true, cell: cell)))
    }
    return AnyView(
        content.modifier(TWGridItem(sourceAware: sourceAware ?? (content is any TWTextIntrinsicSource), cell: cell)))
}

// Preserve the native child measurement that an expanding frame otherwise masks.
private final class TWGridMinimumContext: Sendable {
    private struct Minimum: Sendable {
        let authored: CGFloat?
        let automatic: CGFloat?
        let native: CGFloat
    }
    private let storage = Mutex<Minimum?>(nil)
    func record(authored: CGFloat?, automatic: CGFloat?, native: CGFloat) {
        storage.withLock { $0 = Minimum(authored: authored, automatic: automatic, native: native) }
    }
    func minimum(includeAutomatic: Bool) -> CGFloat? {
        storage.withLock { value in
            guard let value else { return nil }
            return includeAutomatic ? value.automatic ?? (value.native > 0 ? value.native : nil) : value.authored
        }
    }
}
private struct TWGridMinimumBridge: Layout {
    let context: TWGridMinimumContext
    let traitsContext: TWPreferredSizeContext
    struct Cache {
        var minimumsByConfig: [TWSizingConfiguration: (authored: CGFloat?, automatic: CGFloat?, native: CGFloat)] = [:]
    }
    func makeCache(subviews: Subviews) -> Cache { Cache() }
    func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = Cache() }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let size = subviews[0].sizeThatFits(proposal)
        let config = traitsContext.configuration
        let minimums: (authored: CGFloat?, automatic: CGFloat?, native: CGFloat)
        if let cached = cache.minimumsByConfig[config] {
            minimums = cached
        } else {
            let authored = twTextIntrinsicMinimum(subviews[0])
            let automatic =
                twProjectedTextIntrinsicMinimum(subviews[0])
                ?? twTextIntrinsicMinimum(subviews[0], includeAutomatic: true)
            let native =
                proposal == ProposedViewSize(width: 0, height: nil)
                ? size.width : subviews[0].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width
            minimums = (authored, automatic, native)
            cache.minimumsByConfig[config] = minimums
        }
        context.record(authored: minimums.authored, automatic: minimums.automatic, native: minimums.native)
        var traits = TWSizingTraits(subviews[0])
        if traitsContext.axes.contains(.horizontal), traits.projectsIntrinsicWidth {
            traits.intrinsicMinimum = minimums.automatic
            traits.intrinsicEnvelopeMinimum = minimums.automatic
        }
        traitsContext.inherit(traits)
        return size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
    }
    func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing { subviews[0].spacing }
    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
        cache: inout Cache
    ) -> CGFloat? {
        subviews[0].dimensions(in: proposal)[explicit: guide]
    }
    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
        cache: inout Cache
    ) -> CGFloat? {
        subviews[0].dimensions(in: proposal)[explicit: guide]
    }
}

private final class TWGridItemOwner: ObservableObject {
    let context = TWPreferredSizeContext()
    let minimum = TWGridMinimumContext()
}

private struct TWGridItem: ViewModifier {
    @StateObject private var owner = TWGridItemOwner()
    private var context: TWPreferredSizeContext { owner.context }
    private var minimumContext: TWGridMinimumContext { owner.minimum }
    let sourceAware: Bool
    var cell: TWGridCell
    @ViewBuilder func body(content: Content) -> some View {
        let axes = context.axes
        let nativeInlineStretch = axes.contains(.horizontal) && cell.ownedInlineStretchContext == nil
        let resolved: TWGridCell = {
            var value = cell
            value.stretchContext = context
            value.sourceAware = sourceAware
            return value
        }()
        if sourceAware {
            let minimum = minimumContext
            TWTextIntrinsicProjectionLayout(
                minimum: { minimum.minimum(includeAutomatic: $0) }, horizontal: axes.contains(.horizontal)
            ) {
                TWGridMinimumBridge(context: minimumContext, traitsContext: context) { content }
                    .frame(
                        minWidth: nativeInlineStretch ? 0 : nil, maxWidth: nativeInlineStretch ? .infinity : nil,
                        minHeight: axes.contains(.vertical) ? 0 : nil,
                        maxHeight: axes.contains(.vertical) ? .infinity : nil, alignment: .topLeading)
            }
            .layoutValue(key: TWGridCellKey.self, value: resolved)
            .layoutValue(key: TWFractionContextKey.self, value: context)
            .layoutValue(key: TWTextIntrinsicContextKey.self, value: context)
            .containerValue(\.twGridCell, resolved)
            .containerValue(\.twNativeSizingContext, context)
        } else {
            content.frame(
                minWidth: nativeInlineStretch ? 0 : nil, maxWidth: nativeInlineStretch ? .infinity : nil,
                minHeight: axes.contains(.vertical) ? 0 : nil, maxHeight: axes.contains(.vertical) ? .infinity : nil,
                alignment: .topLeading
            )
            .layoutValue(key: TWGridCellKey.self, value: resolved)
            .containerValue(\.twGridCell, resolved)
        }
    }
}

private func twGridStretchAxes(_ traits: TWSizingTraits) -> Axis.Set {
    guard traits.absolutePosition == nil, let cell = traits.gridCell else { return [] }
    let margins = traits.autoMargins ?? cell.autoMargins
    var axes: Axis.Set = []
    if cell.stretchWidth && !traits.hasWidth && traits.widthFraction == nil
        && margins.isDisjoint(with: [.left, .right, .start, .end])
    {
        axes.insert(.horizontal)
    }
    if cell.stretchHeight && !traits.hasHeight && traits.heightFraction == nil
        && margins.isDisjoint(with: [.top, .bottom])
    {
        axes.insert(.vertical)
    }
    return axes
}

private func twGridStretchSize(_ available: CGFloat, minimum: CGFloat?, maximum: CGFloat?) -> CGFloat {
    let low = minimum ?? 0
    return min(max(available, low), max(low, maximum ?? .infinity))
}

private func twGridOwnedStretchContext(_ child: LayoutSubview) -> TWPreferredSizeContext? {
    guard child.twElementParentLayoutTraits?.gridCell != nil,
        child.twElementSizingMetadata != nil
    else { return nil }
    return child.twFractionContext
}

private func twConfigureGridStretch(
    _ child: LayoutSubview, traits: TWSizingTraits, axes: Axis.Set,
    width: CGFloat? = nil, height: CGFloat? = nil
) {
    child.twFlexAllocation?.setExpandsHeightToProposal(axes.contains(.vertical))
    let direct = twGridOwnedStretchContext(child)
    guard let inline = traits.gridCell?.ownedInlineStretchContext else {
        direct?.configure(
            TWSizingConfiguration(
                axes: axes, width: width, height: height,
                alignsGridStretchAtStart: true))
        return
    }
    if direct !== inline {
        direct?.configure(
            TWSizingConfiguration(
                axes: axes.subtracting(.horizontal), width: width, height: height,
                alignsGridStretchAtStart: true))
    }
    inline.configure(
        TWSizingConfiguration(
            axes: direct === inline ? axes : axes.intersection(.horizontal),
            width: width, height: height, clampsGridInlineAllocation: true, alignsGridStretchAtStart: direct === inline)
    )
}

struct TWGridResolved {
    var items: [TWGridCell]
    var columnOffset: Int
    var rowOffset: Int
}
func twGridResolve(
    _ cells: [TWGridCell], columns: Int, rows: Int, boundedColumns: Bool = false, boundedRows: Bool = false
) -> TWGridResolved {
    func axis(_ start: Int, _ end: Int, _ span: Int, _ count: Int) -> (Int?, Int) {
        func line(_ value: Int) -> Int? { value == 0 ? nil : (value > 0 ? value - 1 : count + 1 + value) }
        let first = line(start)
        let last = line(end)
        if let first, let last, first != last { return (min(first, last), abs(last - first)) }
        if let first { return (first, last == first ? 1 : span) }
        if let last { return (last - span, span) }
        return (nil, span)
    }
    let horizontal = cells.map { cell -> (Int?, Int) in
        let value = axis(cell.column, cell.columnEnd, cell.columnSpan, columns)
        guard boundedColumns else { return value }
        guard let start = value.0 else { return (nil, min(columns, value.1)) }
        let range = twSubgridTrackRange(start: start, span: value.1, count: columns)
        return (range.start, range.span)
    }
    let vertical = cells.map { cell -> (Int?, Int) in
        let value = axis(cell.row, cell.rowEnd, cell.rowSpan, rows)
        guard boundedRows else { return value }
        guard let start = value.0 else { return (nil, min(rows, value.1)) }
        let range = twSubgridTrackRange(start: start, span: value.1, count: rows)
        return (range.start, range.span)
    }
    let x = max(0, -(horizontal.compactMap { $0.0 }.min() ?? 0))
    let y = max(0, -(vertical.compactMap { $0.0 }.min() ?? 0))
    let items = cells.indices.map { index in
        var cell = cells[index]
        cell.column = horizontal[index].0.map { $0 + x + 1 } ?? 0
        cell.row = vertical[index].0.map { $0 + y + 1 } ?? 0
        cell.columnSpan = horizontal[index].1
        cell.rowSpan = vertical[index].1
        cell.columnEnd = 0
        cell.rowEnd = 0
        return cell
    }
    return TWGridResolved(items: items, columnOffset: x, rowOffset: y)
}

struct TWGridPosition: Hashable {
    var row: Int
    var column: Int
}
struct TWGridPlacement {
    var cells: [TWGridPosition]
    var columns: Int
    var rows: Int
}

func twGridPlacement(_ items: [TWGridCell], columns: Int, rows: Int, flow: TW.GridFlow) -> TWGridPlacement {
    if items.isEmpty { return TWGridPlacement(cells: [], columns: columns, rows: rows) }
    let dense = flow == .rowDense || flow == .columnDense
    if flow == .column || flow == .columnDense {
        let swapped = items.map {
            TWGridCell(row: $0.column, column: $0.row, rowSpan: $0.columnSpan, columnSpan: $0.rowSpan)
        }
        let result = twGridPlacement(swapped, columns: max(1, rows), rows: columns, flow: dense ? .rowDense : .row)
        return TWGridPlacement(
            cells: result.cells.map { TWGridPosition(row: $0.column, column: $0.row) },
            columns: result.rows, rows: result.columns)
    }
    var columnCount = max(columns, items.map { max($0.column, 1) + $0.columnSpan - 1 }.max() ?? 0)
    var occupied = Set<TWGridPosition>()
    var result = Array(repeating: TWGridPosition(row: 0, column: 0), count: items.count)
    func free(_ row: Int, _ column: Int, _ item: TWGridCell) -> Bool {
        for r in row..<(row + item.rowSpan) {
            for c in column..<(column + item.columnSpan) {
                if occupied.contains(TWGridPosition(row: r, column: c)) { return false }
            }
        }
        return true
    }
    func reserve(_ index: Int, _ row: Int, _ column: Int) {
        result[index] = TWGridPosition(row: row, column: column)
        let item = items[index]
        columnCount = max(columnCount, column + item.columnSpan)
        for r in row..<(row + item.rowSpan) {
            for c in column..<(column + item.columnSpan) {
                occupied.insert(TWGridPosition(row: r, column: c))
            }
        }
    }
    for (index, item) in items.enumerated() where item.row > 0 && item.column > 0 {
        reserve(index, item.row - 1, item.column - 1)
    }
    var lockedRowCursor: [Int: Int] = [:]
    for (index, item) in items.enumerated() where item.row > 0 && item.column == 0 {
        let row = item.row - 1
        var column = dense ? 0 : lockedRowCursor[row, default: 0]
        while !free(row, column, item) { column += 1 }
        reserve(index, row, column)
        lockedRowCursor[row] = column + item.columnSpan
    }
    var cursor = TWGridPosition(row: 0, column: 0)
    for (index, item) in items.enumerated() where item.row == 0 {
        var row = dense ? 0 : cursor.row
        var column = item.column > 0 ? item.column - 1 : (dense ? 0 : cursor.column)
        if item.column > 0 {
            if !dense && column < cursor.column { row += 1 }
            while !free(row, column, item) { row += 1 }
        } else {
            while true {
                if column + item.columnSpan > columnCount {
                    row += 1
                    column = 0
                }
                if free(row, column, item) { break }
                column += 1
            }
        }
        reserve(index, row, column)
        cursor = TWGridPosition(row: row, column: column)
    }
    let rowCount = max(rows, zip(result, items).map { $0.row + $1.rowSpan }.max() ?? 0)
    return TWGridPlacement(cells: result, columns: columnCount, rows: rowCount)
}

/// A SwiftUI Layout: children keep their native state while only their placement changes.
public struct TWGridLayout: Layout {
    private var transientSubgridMeasurement = false
    private var allocation: TWFlexAllocationContext? = nil
    private var intrinsicRowContext: TWSubgridTracksContext? = nil
    private var reportIntrinsicRows = true
    private var intrinsicColumnContext: TWSubgridTracksContext? = nil
    private var inheritedRowBounds = false
    private var subgridRows: TWSubgridTracksContext? = nil
    private var inheritedColumnBounds = false
    private var subgridColumns: TWSubgridTracksContext? = nil
    private var themedGapX: TW.ThemeLength? = nil
    private var themedGapY: TW.ThemeLength? = nil
    public var columns: Int { columnTracks.count }
    public var rows: Int { rowTracks.count }
    public let flow: TW.GridFlow
    private var columnTracks: [TW.GridTrack]
    private var rowTracks: [TW.GridTrack]
    private var autoRows: [TW.GridTrack]
    private var autoColumns: [TW.GridTrack]
    private let justifyContent: TW.Justify
    private let alignContent: TW.Justify
    private let justifySafe: Bool
    private let alignSafe: Bool
    private var explicitGapX = false
    private var explicitGapY = false
    private var numericGapX: CGFloat
    private var numericGapY: CGFloat
    private var gapX: CGFloat { numericGapX }
    private var gapY: CGFloat { numericGapY }

    public init(
        columns: Int, rows: Int = 0, flow: TW.GridFlow = .row,
        gap: Double? = nil, gapX: Double? = nil, gapY: Double? = nil, autoRows: [TW.GridTrack] = [],
        autoColumns: [TW.GridTrack] = [.auto], justifyContent: TW.Justify = .stretch,
        alignContent: TW.Justify = .stretch, justifySafe: Bool = false, alignSafe: Bool = false
    ) {
        precondition(columns >= 0, "Grid column count must be nonnegative")
        self.init(
            columns: Array(repeating: .fr(1), count: columns), rows: rows, flow: flow, gap: gap, gapX: gapX, gapY: gapY,
            autoRows: autoRows, autoColumns: autoColumns, justifyContent: justifyContent, alignContent: alignContent,
            justifySafe: justifySafe, alignSafe: alignSafe)
    }

    public init(
        columns: [TW.GridTrack], rows: Int = 0, flow: TW.GridFlow = .row,
        gap: Double? = nil, gapX: Double? = nil, gapY: Double? = nil, autoRows: [TW.GridTrack] = [],
        autoColumns: [TW.GridTrack] = [.auto], justifyContent: TW.Justify = .stretch,
        alignContent: TW.Justify = .stretch, justifySafe: Bool = false, alignSafe: Bool = false
    ) {
        precondition(rows >= 0, "Grid row count must be nonnegative")
        self.init(
            columns: columns, rows: Array(repeating: .fr(1), count: rows), flow: flow, gap: gap, gapX: gapX, gapY: gapY,
            autoRows: autoRows, autoColumns: autoColumns, justifyContent: justifyContent, alignContent: alignContent,
            justifySafe: justifySafe, alignSafe: alignSafe)
    }

    public init(
        columns: Int, rows: [TW.GridTrack], flow: TW.GridFlow = .row,
        gap: Double? = nil, gapX: Double? = nil, gapY: Double? = nil, autoRows: [TW.GridTrack] = [],
        autoColumns: [TW.GridTrack] = [.auto], justifyContent: TW.Justify = .stretch,
        alignContent: TW.Justify = .stretch, justifySafe: Bool = false, alignSafe: Bool = false
    ) {
        precondition(columns >= 0, "Grid column count must be nonnegative")
        self.init(
            columns: Array(repeating: .fr(1), count: columns), rows: rows, flow: flow, gap: gap, gapX: gapX, gapY: gapY,
            autoRows: autoRows, autoColumns: autoColumns, justifyContent: justifyContent, alignContent: alignContent,
            justifySafe: justifySafe, alignSafe: alignSafe)
    }

    public init(
        columns: [TW.GridTrack], rows: [TW.GridTrack], flow: TW.GridFlow = .row,
        gap: Double? = nil, gapX: Double? = nil, gapY: Double? = nil, autoRows: [TW.GridTrack] = [],
        autoColumns: [TW.GridTrack] = [.auto], justifyContent: TW.Justify = .stretch,
        alignContent: TW.Justify = .stretch, justifySafe: Bool = false, alignSafe: Bool = false
    ) {
        precondition(!autoColumns.isEmpty, "Implicit column definitions must be nonempty")
        for track in columns + rows + autoRows + autoColumns {
            switch track {
            case .minContent, .maxContent, .auto: break
            case .minmax(let minimum, let maximum):
                switch minimum {
                case .points(let value), .percent(let value):
                    precondition(value.isFinite && value >= 0, "Grid track values must be finite and nonnegative")
                case .auto, .minContent, .maxContent: break
                }
                switch maximum {
                case .points(let value), .percent(let value), .fr(let value):
                    precondition(value.isFinite && value >= 0, "Grid track values must be finite and nonnegative")
                case .auto, .minContent, .maxContent: break
                }
            case .points(let value), .percent(let value), .fr(let value), .fitContent(let value),
                .fitContentPercent(let value):
                precondition(value.isFinite && value >= 0, "Grid track values must be finite and nonnegative")
            }
        }
        self.columnTracks = columns
        self.rowTracks = rows
        self.flow = flow
        self.autoRows = autoRows
        self.autoColumns = autoColumns
        self.justifyContent = justifyContent
        self.alignContent = alignContent
        self.justifySafe = justifySafe
        self.alignSafe = alignSafe
        self.explicitGapX = gapX != nil || gap != nil
        self.explicitGapY = gapY != nil || gap != nil
        self.numericGapX = TW.spacing(gapX ?? gap ?? 0)
        self.numericGapY = TW.spacing(gapY ?? gap ?? 0)
    }

    public func gap(_ token: TW.ThemeLength) -> Self {
        var copy = self
        copy.themedGapX = token
        copy.themedGapY = token
        copy.explicitGapX = true
        copy.explicitGapY = true
        return copy
    }
    public func gapX(_ token: TW.ThemeLength) -> Self {
        var copy = self
        copy.themedGapX = token
        copy.explicitGapX = true
        return copy
    }
    public func gapY(_ token: TW.ThemeLength) -> Self {
        var copy = self
        copy.themedGapY = token
        copy.explicitGapY = true
        return copy
    }

    @MainActor public func callAsFunction<Content: View>(@TWLayoutContentBuilder content: () -> Content) -> some View {
        ThemedGrid(layout: self, content: content())
    }

    private struct ThemedGrid<Content: View>: View {
        @Environment(\.twTheme) private var theme
        @Environment(\.twSubgridRows) private var inheritedRows
        @Environment(\.twSubgridColumns) private var inheritedColumns
        @State private var allocation = TWFlexAllocationContext()
        let layout: TWGridLayout
        let content: Content
        var body: some View {
            var resolved = layout
            resolved.allocation = allocation
            resolved.subgridRows = inheritedRows
            resolved.subgridColumns = inheritedColumns
            if let token = layout.themedGapX { resolved.numericGapX = CGFloat(theme.length(token)) }
            if let token = layout.themedGapY { resolved.numericGapY = CGFloat(theme.length(token)) }
            return AnyLayout(resolved) {
                #if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
                    if let text = content as? Text {
                        TWImmutableTextIntrinsicView(content: text, text: text)
                    } else {
                        TWLayoutSizingContent(content: content)
                    }
                #else
                    TWLayoutSizingContent(content: content)
                #endif
            }
            .environment(\.twSubgridColumns, nil).environment(\.twSubgridRows, nil)
            .layoutValue(key: TWFlexAllocationKey.self, value: allocation)
            .containerValue(\.twFlexAllocation, allocation)
        }
    }

    private struct Geometry {
        var placement: TWGridPlacement
        var columnWidths: [CGFloat]
        var rowHeights: [CGFloat]
        var size: CGSize
        var horizontalStart: CGFloat
        var verticalStart: CGFloat
        var horizontalGap: CGFloat
        var verticalGap: CGFloat
        var indices: [Int]
        var items: [TWGridCell]
        var inlineMaximums: [CGFloat?]
        var columnOffset: Int
        var rowOffset: Int
        var explicitColumns: Int
        var explicitRows: Int
    }
    private func geometry(_ proposal: ProposedViewSize, _ allSubviews: Subviews) -> Geometry {
        if let inherited = subgridRows?.configuration, let sizes = inherited.sizes {
            var resolved = self
            resolved.transientSubgridMeasurement = resolved.transientSubgridMeasurement || subgridRows?.isQuery == true
            let usedGap = explicitGapY ? numericGapY : inherited.gap
            let rowInsets = subgridRows?.trackInsets ?? (start: 0, end: 0)
            let adjusted = twSubgridTrackSizes(
                sizes, parentGap: inherited.gap, gap: usedGap,
                startInset: rowInsets.start, endInset: rowInsets.end)
            resolved.rowTracks = inherited.intrinsic ? sizes.map { _ in .auto } : adjusted.map { .points(Double($0)) }
            if inherited.intrinsic { resolved.intrinsicRowContext = subgridRows }
            resolved.numericGapY = usedGap
            resolved.subgridRows = nil
            resolved.inheritedRowBounds = true
            return resolved.geometry(proposal, allSubviews)
        }
        if let inherited = subgridColumns?.configuration, let widths = inherited.sizes {
            var resolved = self
            let ordered =
                inherited.rtl == (allSubviews.layoutDirection == .rightToLeft) ? widths : widths.reversed().map { $0 }
            resolved.transientSubgridMeasurement =
                resolved.transientSubgridMeasurement || subgridColumns?.isQuery == true
            let usedGap = explicitGapX ? numericGapX : inherited.gap
            let colInsets = subgridColumns?.trackInsets ?? (start: 0, end: 0)
            let adjusted = twSubgridTrackSizes(
                ordered, parentGap: inherited.gap, gap: usedGap,
                startInset: colInsets.start, endInset: colInsets.end)
            resolved.columnTracks =
                inherited.intrinsic ? ordered.map { _ in .auto } : adjusted.map { .points(Double($0)) }
            if inherited.intrinsic { resolved.intrinsicColumnContext = subgridColumns }
            resolved.numericGapX = usedGap
            resolved.subgridColumns = nil
            resolved.inheritedColumnBounds = true
            return resolved.geometry(proposal, allSubviews)
        }

        // Resolve cyclic percentages only after deriving the container's intrinsic size.
        if (columnTracks + autoColumns).contains(where: { $0.hasPercentage }) {
            var intrinsic = self
            intrinsic.reportIntrinsicRows = false
            intrinsic.columnTracks = columnTracks.map { $0.resolvingPercentage(nil) }
            intrinsic.autoColumns = autoColumns.map { $0.resolvingPercentage(nil) }
            intrinsic.rowTracks = rowTracks.map { $0.resolvingPercentage(proposal.height) }
            intrinsic.autoRows = autoRows.map { $0.resolvingPercentage(proposal.height) }
            let reference =
                proposal.width.flatMap { $0.isFinite ? $0 : nil }
                ?? intrinsic.geometry(proposal, allSubviews).size.width
            var resolved = self
            resolved.columnTracks = columnTracks.map { $0.resolvingPercentage(reference) }
            resolved.autoColumns = autoColumns.map { $0.resolvingPercentage(reference) }
            return resolved.geometry(ProposedViewSize(width: reference, height: proposal.height), allSubviews)
        }
        if (rowTracks + autoRows).contains(where: { $0.hasPercentage }) {
            var intrinsic = self
            intrinsic.reportIntrinsicRows = false
            intrinsic.rowTracks = rowTracks.map { $0.resolvingPercentage(nil) }
            intrinsic.autoRows = autoRows.map { $0.resolvingPercentage(nil) }
            let reference =
                proposal.height.flatMap { $0.isFinite ? $0 : nil }
                ?? intrinsic.geometry(proposal, allSubviews).size.height
            var resolved = self
            resolved.rowTracks = rowTracks.map { $0.resolvingPercentage(reference) }
            resolved.autoRows = autoRows.map { $0.resolvingPercentage(reference) }
            return resolved.geometry(ProposedViewSize(width: proposal.width, height: reference), allSubviews)
        }

        for child in allSubviews {
            // Absolute allocation comes from placement, not the normal-flow intrinsic pass.
            // Refresh inherited traits before deciding: the same native child can return to flow.
            let cold = TWSizingTraits(child)
            if cold.absolutePosition != nil {
                if child.twFractionContext != nil { _ = child.sizeThatFits(.unspecified) }
                if TWSizingTraits(child).absolutePosition != nil { continue }
            }
            for context in child.twSizingContexts {
                context.configure([], width: nil, height: nil)
            }
            child.twFlexAllocation?.setExpandsHeightToProposal(false)
            cold.gridCell?.ownedInlineStretchContext?.configure([], width: nil, height: nil)
            // A mounted subgrid's cold role already identifies its query
            // context. Its first intrinsic measurement must come after the
            // parent supplies the inherited track range below; otherwise the
            // native Layout may cache an ordinary .unspecified measurement.
            if child.twFractionContext != nil,
                cold.subgridColumns == nil, cold.subgridRows == nil
            {
                _ = child.sizeThatFits(.unspecified)
            }
        }
        for child in allSubviews {
            let traits = TWSizingTraits(child)
            guard traits.absolutePosition == nil else { continue }
            let axes = twGridStretchAxes(traits)
            let native = traits.gridCell?.stretchContext
            // The original native frame may have its own context. Leave its
            // existing behavior intact, but do not give an owned box a
            // placement allocation before its intrinsic track query.
            if twGridOwnedStretchContext(child) == nil {
                native?.configure(axes, width: nil, height: nil)
            } else {
                native?.configure([], width: nil, height: nil)
            }
        }
        // Order changes grid placement, not the caller's native child identities.
        let indices = allSubviews.indices.filter { TWSizingTraits(allSubviews[$0]).absolutePosition == nil }
            .sorted { first, second in
                let lhs = TWSizingTraits(allSubviews[first]).order ?? 0
                let rhs = TWSizingTraits(allSubviews[second]).order ?? 0
                return lhs == rhs ? first < second : lhs < rhs
            }
        let subviews = indices.map { allSubviews[$0] }
        var resolved = twGridResolve(
            subviews.map { TWSizingTraits($0).gridCell ?? TWGridCell() }, columns: columns, rows: rows,
            boundedColumns: inheritedColumnBounds, boundedRows: inheritedRowBounds)
        var items = resolved.items
        let explicitRows = resolved.rowOffset + rows
        var placement = twGridPlacement(items, columns: columns + resolved.columnOffset, rows: explicitRows, flow: flow)
        if inheritedColumnBounds {
            for index in items.indices {
                let range = twSubgridTrackRange(
                    start: placement.cells[index].column - resolved.columnOffset,
                    span: items[index].columnSpan, count: columns)
                placement.cells[index].column = range.start
                items[index].column = range.start + 1
                items[index].columnSpan = range.span
            }
            resolved.items = items
            resolved.columnOffset = 0
            placement.columns = columns
        }
        if inheritedRowBounds {
            for index in items.indices {
                let range = twSubgridTrackRange(
                    start: placement.cells[index].row - resolved.rowOffset,
                    span: items[index].rowSpan, count: rows)
                placement.cells[index].row = range.start
                items[index].row = range.start + 1
                items[index].rowSpan = range.span
            }
            resolved.items = items
            resolved.rowOffset = 0
            placement.rows = rows
        }
        let rowDefinitions: [TW.GridTrack?] = (0..<placement.rows).map { index in
            if index >= resolved.rowOffset && index < explicitRows { return rowTracks[index - resolved.rowOffset] }
            guard !autoRows.isEmpty else { return nil }
            let position =
                (index < resolved.rowOffset ? index - resolved.rowOffset : index - explicitRows) % autoRows.count
            return autoRows[(position + autoRows.count) % autoRows.count]
        }
        let sizedRows = rows > 0 || !autoRows.isEmpty
        let columnCount = placement.columns
        let horizontalGaps = CGFloat(max(0, columnCount - 1)) * gapX
        let definitions = (0..<columnCount).map { index -> TW.GridTrack in
            let explicitEnd = resolved.columnOffset + columns
            if index >= resolved.columnOffset && index < explicitEnd {
                return columnTracks[index - resolved.columnOffset]
            }
            let position =
                (index < resolved.columnOffset ? index - resolved.columnOffset : index - explicitEnd)
                % autoColumns.count
            return autoColumns[(position + autoColumns.count) % autoColumns.count]
        }
        var fixed = definitions.map { $0.base }
        let factors = definitions.map { $0.factor }
        let intrinsic = definitions.map { $0.isIntrinsic }
        var inlineMaximums = [CGFloat?](repeating: nil, count: items.count)
        let columnValues: [TWSubgridContribution] = subviews.indices.flatMap { index in
            let start = placement.cells[index].column
            let span = items[index].columnSpan
            if let context = TWSizingTraits(subviews[index]).subgridColumns {
                context.configure(
                    sizes: Array(repeating: 0, count: span), gap: gapX,
                    rtl: allSubviews.layoutDirection == .rightToLeft, intrinsic: true)
                _ = subviews[index].sizeThatFits(.unspecified)
                return context.contributions.map { value in
                    TWSubgridContribution(
                        range: (start + value.range.lowerBound)..<(start + value.range.upperBound),
                        minimum: value.minimum, maximum: value.maximum, minimumContribution: value.minimumContribution)
                }
            }
            let range = start..<(start + span)
            guard intrinsicColumnContext != nil || range.contains(where: { intrinsic[$0] }) else { return [] }
            let measuredMinimum = subviews[index].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width
            let maximum = subviews[index].sizeThatFits(.unspecified).width
            let traits = TWSizingTraits(subviews[index])
            // A cyclic percentage's zero-proposal box width is not its
            // mounted native text contribution. Use the source's envelope
            // when its projected guides are unavailable through a carrier.
            let cyclicSource = traits.widthFraction.flatMap { _ in
                traits.intrinsicContentMinimum.map { traits.intrinsicEnvelopeMinimum ?? $0 }
            }
            let recordMaximum: ((CGFloat) -> Void)? =
                traits.maxWidth != nil && traits.gridCell?.ownedInlineStretchContext == nil
                ? { inlineMaximums[index] = $0 } : nil
            let minimum =
                twProjectedTextIntrinsicMinimum(subviews[index]) ?? cyclicSource
                ?? (traits.hasWidth
                    ? measuredMinimum
                    : twTextIntrinsicMinimum(
                        subviews[index], includeAutomatic: true,
                        mountedEnvelope: traits.intrinsicEnvelopeMinimum,
                        recordMaximum: recordMaximum) ?? measuredMinimum)
            let minimumContribution = traits.hasWidth && traits.widthFraction == nil ? minimum : traits.minWidth
            return [
                TWSubgridContribution(
                    range: range, minimum: minimum, maximum: maximum, minimumContribution: minimumContribution)
            ]
        }
        intrinsicColumnContext?.report(columnValues, gap: gapX, rtl: allSubviews.layoutDirection == .rightToLeft)
        let limits = twGridResolveIntrinsic(bases: &fixed, tracks: definitions, values: columnValues, gap: gapX)
        let offered = proposal.width.flatMap { $0.isFinite ? max(0, $0) : nil }
        twGridMaximize(bases: &fixed, limits: limits, space: offered.map { $0 - horizontalGaps })
        let unit: CGFloat
        if let offered {
            unit = twGridFraction(bases: fixed, factors: factors, space: offered - horizontalGaps)
        } else {
            unit =
                subviews.indices.map { index -> CGFloat in
                    let cell = items[index]
                    let position = placement.cells[index]
                    let range = position.column..<(position.column + cell.columnSpan)
                    let factor = range.reduce(CGFloat.zero) { $0 + factors[$1] }
                    guard factor > 0 else { return 0 }
                    return twGridFraction(
                        bases: range.map { fixed[$0] }, factors: range.map { factors[$0] },
                        space: subviews[index].sizeThatFits(.unspecified).width - gapX * CGFloat(cell.columnSpan - 1))
                }.max() ?? 0
        }
        let intrinsicUnit =
            offered == nil
            ? definitions.indices.map { factors[$0] > 0 ? fixed[$0] / max(1, factors[$0]) : 0 }.max() ?? 0 : 0
        var widths = definitions.indices.map { max(fixed[$0], max(unit, intrinsicUnit) * factors[$0]) }
        let width = offered ?? (widths.reduce(0, +) + horizontalGaps)
        if justifyContent == .stretch {
            twGridStretch(bases: &widths, eligible: definitions.map { $0.stretches }, space: width - horizontalGaps)
        }
        let horizontalFree = width - widths.reduce(0, +) - horizontalGaps
        let horizontal = twFlexDistribution(
            justifyContent, free: justifySafe ? max(0, horizontalFree) : horizontalFree, count: widths.count)
        let distributedGapX = gapX + horizontal.gap
        for index in subviews.indices {
            let item = items[index]
            let position = placement.cells[index]
            TWSizingTraits(subviews[index]).subgridColumns?.configure(
                sizes: Array(widths[position.column..<(position.column + item.columnSpan)]),
                gap: distributedGapX, rtl: allSubviews.layoutDirection == .rightToLeft,
                transient: transientSubgridMeasurement)
        }

        var heights = Array(repeating: CGFloat.zero, count: placement.rows)
        var ideals = Array(repeating: CGFloat.zero, count: items.count)
        var minimumIdeals = [CGFloat?](repeating: nil, count: items.count)
        for index in subviews.indices.sorted(by: { items[$0].rowSpan < items[$1].rowSpan }) {
            let item = items[index]
            let position = placement.cells[index]
            if intrinsicRowContext == nil, TWSizingTraits(subviews[index]).subgridRows == nil,
                sizedRows, let height = proposal.height, height.isFinite,
                (position.row..<(position.row + item.rowSpan)).allSatisfy({
                    rowDefinitions[$0].map { !$0.isIntrinsic } ?? false
                })
            {
                continue
            }
            let cellWidth =
                widths[position.column..<(position.column + item.columnSpan)].reduce(0, +) + distributedGapX
                * CGFloat(item.columnSpan - 1)
            let traits = TWSizingTraits(subviews[index])
            let stretch = twGridStretchAxes(traits)
            let measuredWidth =
                stretch.contains(.horizontal) && traits.gridCell?.ownedInlineStretchContext == nil
                ? twGridStretchSize(
                    cellWidth, minimum: traits.minWidth, maximum: inlineMaximums[index] ?? traits.maxWidth) : cellWidth
            traits.subgridRows?.configure(
                sizes: Array(repeating: 0, count: item.rowSpan), gap: gapY, rtl: false, intrinsic: true)
            // Inline tracks are now known; wrap the original foreground at
            // its assigned width while block sizing remains intrinsic.
            twConfigureGridStretch(subviews[index], traits: traits, axes: stretch.intersection(.horizontal))
            let ideal = subviews[index].sizeThatFits(ProposedViewSize(width: measuredWidth, height: nil))
            ideals[index] = ideal.height
            // A zero-height proposal can truncate native Text; block min-content is its fully laid-out height.
            let heightTraits = TWSizingTraits(subviews[index])
            minimumIdeals[index] =
                heightTraits.hasHeight && heightTraits.heightFraction == nil ? ideal.height : heightTraits.minHeight
        }
        let rowValues: [TWSubgridContribution] = subviews.indices.flatMap { index in
            let start = placement.cells[index].row
            if let context = TWSizingTraits(subviews[index]).subgridRows {
                return context.contributions.map { value in
                    TWSubgridContribution(
                        range: (start + value.range.lowerBound)..<(start + value.range.upperBound),
                        minimum: value.minimum, maximum: value.maximum, minimumContribution: value.minimumContribution)
                }
            }
            return [
                TWSubgridContribution(
                    range: start..<(start + items[index].rowSpan), minimum: ideals[index], maximum: ideals[index],
                    minimumContribution: minimumIdeals[index])
            ]
        }
        if reportIntrinsicRows, intrinsicRowContext?.consumePendingIntrinsicReport() == true {
            intrinsicRowContext?.report(rowValues, gap: gapY)
        }
        let rowGroups = Dictionary(grouping: rowValues.indices, by: { rowValues[$0].range.count }).sorted {
            $0.key < $1.key
        }
        func rowContributions(_ indices: [Int], factors: [CGFloat], maximum: Bool = true, automatic: Bool = false) -> [(
            Range<Int>, CGFloat
        )] {
            indices.compactMap { index in
                let value = rowValues[index]
                guard !value.range.contains(where: { factors[$0] > 0 }) else { return nil }
                return (
                    value.range,
                    maximum ? value.maximum : automatic ? value.minimumContribution ?? value.minimum : value.minimum
                )
            }
        }
        if !sizedRows {
            for (_, indices) in rowGroups {
                twGridGrowIntrinsic(
                    bases: &heights, eligible: heights.map { _ in true },
                    contributions: rowContributions(indices, factors: heights.map { _ in 0 }), gap: gapY)
            }
        }
        let verticalGaps = CGFloat(max(0, heights.count - 1)) * gapY
        let offeredHeight =
            sizedRows || alignContent != .start ? proposal.height.flatMap { $0.isFinite ? max(0, $0) : nil } : nil
        if sizedRows {
            var fixed = heights.indices.map { index -> CGFloat in
                return rowDefinitions[index]?.base ?? 0
            }
            let factors = heights.indices.map { index -> CGFloat in
                guard let track = rowDefinitions[index] else { return 0 }
                return track.factor
            }
            let tracks = rowDefinitions.map { $0 ?? .auto }
            let limits = twGridResolveIntrinsic(bases: &fixed, tracks: tracks, values: rowValues, gap: gapY)
            twGridMaximize(bases: &fixed, limits: limits, space: offeredHeight.map { $0 - verticalGaps })
            let unit: CGFloat
            if let offeredHeight {
                unit = twGridFraction(bases: fixed, factors: factors, space: offeredHeight - verticalGaps)
            } else {
                unit =
                    items.indices.map { index -> CGFloat in
                        let cell = items[index]
                        let start = placement.cells[index].row
                        let range = start..<(start + cell.rowSpan)
                        let factor = range.reduce(CGFloat.zero) { $0 + factors[$1] }
                        guard factor > 0 else { return 0 }
                        return twGridFraction(
                            bases: range.map { fixed[$0] }, factors: range.map { factors[$0] },
                            space: ideals[index] - gapY * CGFloat(cell.rowSpan - 1))
                    }.max() ?? 0
            }
            let intrinsicUnit =
                offeredHeight == nil
                ? heights.indices.map { factors[$0] > 0 ? fixed[$0] / max(1, factors[$0]) : 0 }.max() ?? 0 : 0
            heights = heights.indices.map { max(fixed[$0], max(unit, intrinsicUnit) * factors[$0]) }
        }
        let height = offeredHeight ?? (heights.reduce(0, +) + verticalGaps)
        if alignContent == .stretch {
            twGridStretch(
                bases: &heights, eligible: rowDefinitions.map { $0?.stretches ?? true }, space: height - verticalGaps)
        }
        let verticalFree = height - heights.reduce(0, +) - verticalGaps
        let vertical = twFlexDistribution(
            alignContent, free: alignSafe ? max(0, verticalFree) : verticalFree, count: heights.count)
        for index in subviews.indices {
            let item = items[index]
            let position = placement.cells[index]
            TWSizingTraits(subviews[index]).subgridRows?.configure(
                sizes: Array(heights[position.row..<(position.row + item.rowSpan)]),
                gap: gapY + vertical.gap, rtl: false, transient: transientSubgridMeasurement)
        }
        return Geometry(
            placement: placement, columnWidths: widths, rowHeights: heights,
            size: CGSize(width: width, height: height), horizontalStart: horizontal.start,
            verticalStart: vertical.start,
            horizontalGap: distributedGapX, verticalGap: gapY + vertical.gap,
            indices: indices, items: resolved.items, inlineMaximums: inlineMaximums,
            columnOffset: resolved.columnOffset, rowOffset: resolved.rowOffset,
            explicitColumns: columns, explicitRows: rows)
    }

    public struct Cache {
        fileprivate struct SizeKey: Hashable {
            let proposal: TWProposalKey
            let rtl: Bool
            let expandsHeight: Bool
        }
        fileprivate var sizes: [SizeKey: CGSize] = [:]
        fileprivate var sawVerticalFlexibilityProbe = false
    }
    public func makeCache(subviews: Subviews) -> Cache { Cache() }
    public func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache.sizes.removeAll(keepingCapacity: true)
    }

    private func shouldExpandHeight(for proposal: ProposedViewSize, cache: Cache) -> Bool {
        if allocation?.expandsHeightToProposal == true { return true }
        guard !cache.sawVerticalFlexibilityProbe else { return false }
        return proposal.height.map { $0.isFinite && $0 > 0 } == true
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews allSubviews: Subviews, cache: inout Cache) -> CGSize {
        if let height = proposal.height, height == 0 || height == .infinity {
            cache.sawVerticalFlexibilityProbe = true
        }
        let canCache = subgridRows == nil && subgridColumns == nil
        let expandsHeight = shouldExpandHeight(for: proposal, cache: cache)
        let key = Cache.SizeKey(
            proposal: TWProposalKey(proposal), rtl: allSubviews.layoutDirection == .rightToLeft,
            expandsHeight: expandsHeight)
        if canCache, let cached = cache.sizes[key] { return cached }
        let subviews = twDisplayedSubviews(allSubviews)
        var transient = self
        transient.transientSubgridMeasurement = true
        let effectiveProposal = ProposedViewSize(width: proposal.width, height: expandsHeight ? proposal.height : nil)
        let result = transient.geometry(effectiveProposal, subviews).size
        for child in subviews {
            let traits = TWSizingTraits(child)
            traits.subgridColumns?.clearQuery()
            traits.subgridRows?.clearQuery()
        }
        if canCache { cache.sizes[key] = result }
        return result
    }
    public func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews allSubviews: Subviews, cache: inout Cache
    ) {
        let subviews = twDisplayedSubviews(allSubviews)
        // Intrinsic measurement chooses the container; tracks then resolve against its final size.
        let grid = geometry(ProposedViewSize(bounds.size), subviews)
        var horizontal = [grid.horizontalStart]
        for width in grid.columnWidths { horizontal.append(horizontal.last! + width + grid.horizontalGap) }
        var offsets = [grid.verticalStart]
        for height in grid.rowHeights { offsets.append(offsets.last! + height + grid.verticalGap) }
        for (index, sourceIndex) in grid.indices.enumerated() {
            let child = subviews[sourceIndex]
            let cell = grid.items[index]
            let position = grid.placement.cells[index]
            let width =
                grid.columnWidths[position.column..<(position.column + cell.columnSpan)].reduce(0, +) + grid
                .horizontalGap * CGFloat(cell.columnSpan - 1)
            let height =
                grid.rowHeights[position.row..<(position.row + cell.rowSpan)].reduce(0, +) + grid.verticalGap
                * CGFloat(cell.rowSpan - 1)
            let traits = TWSizingTraits(child)
            let axes = twGridStretchAxes(traits)
            // Native wrappers may offer the measured item size again during
            // placement. Its percentages still refer to the selected area,
            // not to that already resolved item size.
            twConfigureGridStretch(
                child, traits: traits, axes: axes,
                width: traits.widthFraction != nil ? width : nil,
                height: traits.heightFraction != nil ? height : nil)
            let cellProposal = ProposedViewSize(
                // The native Grid envelope can itself stretch to the proposal.
                // Cap that proposal before it exceeds the owned item's limits.
                width: axes.contains(.horizontal) && traits.gridCell?.ownedInlineStretchContext == nil
                    ? twGridStretchSize(
                        width, minimum: traits.minWidth, maximum: grid.inlineMaximums[index] ?? traits.maxWidth)
                    : width,
                height: axes.contains(.vertical)
                    ? twGridStretchSize(height, minimum: traits.minHeight, maximum: traits.maxHeight) : height)
            let size = child.sizeThatFits(cellProposal)
            #if DEBUG
                if let inline = traits.gridCell?.ownedInlineStretchContext,
                    ProcessInfo.processInfo.environment["TW_ELEMENT_DIAGNOSTIC"] == "1"
                {
                    print(
                        "GRID_INLINE_ALLOCATION", "owner", ObjectIdentifier(inline),
                        "native", traits.gridCell?.stretchContext.map(ObjectIdentifier.init) as Any,
                        "max", traits.maxWidth as Any, "offer", cellProposal, "measured", size)
                }
            #endif
            let rtl = subviews.layoutDirection == .rightToLeft
            let margins = TWSizingTraits(child).autoMargins ?? cell.autoMargins
            let leading = margins.contains(.start) || margins.contains(rtl ? .right : .left)
            let trailing = margins.contains(.end) || margins.contains(rtl ? .left : .right)
            let top = margins.contains(.top)
            let bottom = margins.contains(.bottom)
            let x =
                (leading || trailing) && width >= size.width
                ? (width - size.width) * (leading ? (trailing ? 0.5 : 1) : 0)
                : (width - size.width) * (cell.justifySafe && size.width > width ? 0 : cell.alignment.x)
            let y =
                (top || bottom) && height >= size.height
                ? (height - size.height) * (top ? (bottom ? 0.5 : 1) : 0)
                : (height - size.height) * (cell.alignSafe && size.height > height ? 0 : cell.alignment.y)
            child.place(
                at: CGPoint(
                    x: bounds.minX + horizontal[position.column] + x,
                    y: bounds.minY + offsets[position.row] + y),
                anchor: .topLeading, proposal: cellProposal)
        }
        for child in subviews {
            let traits = TWSizingTraits(child)
            guard let position = traits.absolutePosition else { continue }
            let cell = traits.gridCell ?? TWGridCell()
            let x = twGridAbsoluteAxis(
                start: cell.column, end: cell.columnEnd, span: cell.columnSpan,
                spanSpecified: cell.columnSpanSpecified, explicit: grid.explicitColumns, offset: grid.columnOffset,
                starts: horizontal, sizes: grid.columnWidths, container: bounds.width)
            let y = twGridAbsoluteAxis(
                start: cell.row, end: cell.rowEnd, span: cell.rowSpan,
                spanSpecified: cell.rowSpanSpecified, explicit: grid.explicitRows, offset: grid.rowOffset,
                starts: offsets, sizes: grid.rowHeights, container: bounds.height)
            twPlaceAbsolute(
                child, position: position,
                bounds: CGRect(x: bounds.minX + x.start, y: bounds.minY + y.start, width: x.length, height: y.length),
                rtl: subviews.layoutDirection == .rightToLeft, autoMargins: cell.autoMargins,
                staticBounds: bounds,
                staticOffset: { used in
                    CGPoint(
                        x: (bounds.width - used.width)
                            * (cell.justifySafe && used.width > bounds.width ? 0 : cell.alignment.x),
                        y: (bounds.height - used.height)
                            * (cell.alignSafe && used.height > bounds.height ? 0 : cell.alignment.y))
                })
        }

    }
}

// CSS Grid: find the size of an fr, freezing tracks that reach their minimum.
func twGridFraction(bases: [CGFloat], factors: [CGFloat], space: CGFloat) -> CGFloat {
    var active = factors.map { $0 > 0 }
    while true {
        let fixed = bases.indices.reduce(CGFloat.zero) { $0 + (active[$1] ? 0 : bases[$1]) }
        let sum = factors.indices.reduce(CGFloat.zero) { $0 + (active[$1] ? factors[$1] : 0) }
        let unit = max(0, space - fixed) / max(1, sum)
        let frozen = bases.indices.filter { active[$0] && unit * factors[$0] < bases[$0] }
        if frozen.isEmpty { return unit }
        for index in frozen { active[index] = false }
    }
}

func twGridGrowIntrinsic(
    bases: inout [CGFloat], eligible: [Bool], contributions: [(Range<Int>, CGFloat)], gap: CGFloat,
    caps: [CGFloat]? = nil
) {
    var increases = Array(repeating: CGFloat.zero, count: bases.count)
    for (range, content) in contributions {
        let targets = range.filter { eligible[$0] }
        guard !targets.isEmpty else { continue }
        let existing = range.reduce(CGFloat.zero) { $0 + bases[$1] } + gap * CGFloat(range.count - 1)
        var remaining = max(0, content - existing)
        guard let caps else {
            let addition = remaining / CGFloat(targets.count)
            for index in targets { increases[index] = max(increases[index], addition) }
            continue
        }
        var item = Array(repeating: CGFloat.zero, count: bases.count)
        var active = targets.filter { max(bases[$0], caps[$0]) > bases[$0] }
        while remaining > 0 && !active.isEmpty {
            let share = remaining / CGFloat(active.count)
            var distributed: CGFloat = 0
            for index in active {
                let addition = min(share, max(0, max(bases[index], caps[index]) - bases[index] - item[index]))
                item[index] += addition
                distributed += addition
            }
            guard distributed > 0 else { break }
            remaining = max(0, remaining - distributed)
            active = active.filter { bases[$0] + item[$0] < max(bases[$0], caps[$0]) }
        }
        for index in targets { increases[index] = max(increases[index], item[index]) }
    }
    for index in bases.indices { bases[index] += increases[index] }
}

func twGridMaximize(bases: inout [CGFloat], limits: [CGFloat], space: CGFloat?) {
    guard let space else {
        bases = limits
        return
    }
    var remaining = max(0, space - bases.reduce(0, +))
    var active = bases.indices.filter { limits[$0] > bases[$0] }
    while remaining > 0 && !active.isEmpty {
        let share = remaining / CGFloat(active.count)
        for index in active {
            let increase = min(share, limits[index] - bases[index])
            bases[index] += increase
            remaining -= increase
        }
        active = active.filter { limits[$0] > bases[$0] }
        if share <= CGFloat.ulpOfOne { break }
    }
}

func twGridAbsoluteAxis(
    start: Int, end: Int, span: Int, spanSpecified: Bool, explicit: Int, offset: Int,
    starts: [CGFloat], sizes: [CGFloat], container: CGFloat
) -> (start: CGFloat, length: CGFloat) {
    func line(_ value: Int) -> Int? {
        guard value != 0 else { return nil }
        let raw = value > 0 ? value - 1 : explicit + 1 + value
        guard raw >= -offset && raw <= sizes.count - offset else { return nil }
        return raw + offset
    }
    var first = line(start)
    var last = line(end)
    if let a = first, let b = last {
        if a > b {
            first = b
            last = a
        } else if a == b {
            last = nil
        }
    }
    if spanSpecified {
        if let a = first, last == nil, span <= sizes.count - a {
            last = a + span
        } else if let b = last, first == nil, span <= b {
            first = b - span
        }
    }
    let leading =
        first.map { $0 < sizes.count ? starts[$0] : (sizes.last.map { starts[sizes.count - 1] + $0 } ?? 0) } ?? 0
    let trailing = last.map { $0 > 0 ? starts[$0 - 1] + sizes[$0 - 1] : starts[0] } ?? container
    return (leading, max(0, trailing - leading))
}

func twGridStretch(bases: inout [CGFloat], eligible: [Bool], space: CGFloat) {
    let targets = bases.indices.filter { eligible[$0] }
    guard !targets.isEmpty else { return }
    let share = max(0, space - bases.reduce(0, +)) / CGFloat(targets.count)
    for index in targets { bases[index] += share }
}

extension TW.GridTrack {
    fileprivate var hasPercentage: Bool {
        switch self {
        case .percent, .fitContentPercent: true
        case .minmax(let minimum, let maximum):
            if case .percent = minimum { true } else if case .percent = maximum { true } else { false }
        default: false
        }
    }
    fileprivate func resolvingPercentage(_ reference: CGFloat?) -> Self {
        func amount(_ value: Double) -> Double? {
            guard let reference, reference.isFinite else { return nil }
            return TW.finite(reference * (value / 100))
        }
        switch self {
        case .percent(let value): return amount(value).map(Self.points) ?? .auto
        case .fitContentPercent(let value): return .fitContent(amount(value) ?? .greatestFiniteMagnitude)
        case .minmax(let minimum, let maximum):
            let resolvedMinimum: TW.GridMinimum
            let resolvedMaximum: TW.GridMaximum
            if case .percent(let value) = minimum {
                resolvedMinimum = amount(value).map(TW.GridMinimum.points) ?? .auto
            } else {
                resolvedMinimum = minimum
            }
            if case .percent(let value) = maximum {
                resolvedMaximum = amount(value).map(TW.GridMaximum.points) ?? .auto
            } else {
                resolvedMaximum = maximum
            }
            return .minmax(minimum: resolvedMinimum, maximum: resolvedMaximum)
        default: return self
        }
    }
}

private func twGridAutomaticMinimum(_ value: TWSubgridContribution, tracks: [TW.GridTrack], gap: CGFloat) -> CGFloat {
    if let explicit = value.minimumContribution { return explicit }
    if value.range.count > 1 && value.range.contains(where: { tracks[$0].isFlexible }) { return 0 }
    if value.range.allSatisfy({ if case .points = tracks[$0].maximum { true } else { false } }) {
        let limit =
            value.range.reduce(CGFloat.zero) { total, index in
                if case .points(let amount) = tracks[index].maximum { return total + CGFloat(amount) }
                return total
            } + gap * CGFloat(value.range.count - 1)
        return min(value.minimum, limit)
    }
    return value.minimum
}

private func twGridResolveIntrinsic(
    bases: inout [CGFloat], tracks: [TW.GridTrack], values: [TWSubgridContribution], gap: CGFloat
) -> [CGFloat] {
    var limits = tracks.indices.map { index -> CGFloat in
        if case .points(let value) = tracks[index].maximum { return max(bases[index], CGFloat(value)) }
        return .infinity
    }
    let nonflex = values.filter { value in !value.range.contains(where: { tracks[$0].isFlexible }) }
    for (span, group) in Dictionary(grouping: nonflex, by: { $0.range.count }).sorted(by: { $0.key < $1.key }) {
        if span == 1 {
            for value in group {
                let index = value.range.lowerBound
                let track = tracks[index]
                let minimum: CGFloat
                switch track.minimum {
                case .points: minimum = bases[index]
                case .percent: preconditionFailure("Grid percentages must resolve before track sizing")
                case .auto: minimum = twGridAutomaticMinimum(value, tracks: tracks, gap: gap)
                case .minContent: minimum = value.minimum
                case .maxContent: minimum = value.maximum
                }
                bases[index] = max(bases[index], minimum)
                if track.hasIntrinsicMaximum {
                    let maximum = track.hasMaxContentLimit ? value.maximum : value.minimum
                    let target = max(bases[index], min(maximum, track.fitContentLimit))
                    limits[index] = limits[index].isFinite ? max(limits[index], target) : target
                }
            }
        } else {
            for phase in 0..<3 {
                let eligible = tracks.map {
                    phase == 0 ? $0.hasIntrinsicMinimum : phase == 1 ? $0.hasContentMinimum : $0.minimum == .maxContent
                }
                let contributions = group.map { value in
                    (
                        value.range,
                        phase == 0
                            ? twGridAutomaticMinimum(value, tracks: tracks, gap: gap)
                            : phase == 1 ? value.minimum : value.maximum
                    )
                }
                let preferred = tracks.map { phase == 2 ? $0.hasMaxContentLimit : $0.hasIntrinsicMaximum }
                _ = twGridDistributeIntrinsic(
                    sizes: &bases, eligible: eligible, contributions: contributions, gap: gap,
                    caps: limits, beyond: preferred, beyondCaps: tracks.map { _ in .infinity }, fallback: true)
            }
            for index in limits.indices { limits[index] = max(limits[index], bases[index]) }
            var infinitelyGrowable = Array(repeating: false, count: tracks.count)
            for maximum in [false, true] {
                let eligible = tracks.map { maximum ? $0.hasMaxContentLimit : $0.hasIntrinsicMaximum }
                let infinite = limits.map { !$0.isFinite }
                var sizes = limits.indices.map { infinite[$0] ? bases[$0] : limits[$0] }
                let fitCaps = tracks.indices.map { max(bases[$0], tracks[$0].fitContentLimit) }
                let caps = limits.indices.map { infinite[$0] || infinitelyGrowable[$0] ? fitCaps[$0] : limits[$0] }
                let covered = twGridDistributeIntrinsic(
                    sizes: &sizes, eligible: eligible,
                    contributions: group.map { ($0.range, maximum ? $0.maximum : $0.minimum) }, gap: gap,
                    caps: caps, beyond: eligible, beyondCaps: fitCaps, fallback: false)
                for index in limits.indices where covered[index] {
                    limits[index] = sizes[index]
                    if !maximum { infinitelyGrowable[index] = infinite[index] }
                }
            }
        }
        for index in limits.indices { limits[index] = max(limits[index], bases[index]) }
    }
    let flexible = values.filter { value in value.range.contains(where: { tracks[$0].isFlexible }) }
    for phase in 0..<3 {
        let eligible = tracks.map {
            $0.isFlexible
                && (phase == 0 ? $0.hasIntrinsicMinimum : phase == 1 ? $0.hasContentMinimum : $0.minimum == .maxContent)
        }
        twGridGrowFlexibleMinimums(
            bases: &bases, eligible: eligible, factors: tracks.map { $0.factor },
            contributions: flexible.map { value in
                (
                    value.range,
                    phase == 0
                        ? twGridAutomaticMinimum(value, tracks: tracks, gap: gap)
                        : phase == 1 ? value.minimum : value.maximum
                )
            }, gap: gap)
    }
    return limits.indices.map { limits[$0].isFinite ? max(bases[$0], limits[$0]) : bases[$0] }
}

/// CSS intrinsic sizing uses planned per-item increases and freezes finite growth limits.
private func twGridDistributeIntrinsic(
    sizes: inout [CGFloat], eligible: [Bool], contributions: [(Range<Int>, CGFloat)], gap: CGFloat,
    caps: [CGFloat], beyond: [Bool], beyondCaps: [CGFloat], fallback: Bool
) -> [Bool] {
    var planned = Array(repeating: CGFloat.zero, count: sizes.count)
    var covered = Array(repeating: false, count: sizes.count)
    for (range, contribution) in contributions {
        let affected = range.filter { eligible[$0] }
        guard !affected.isEmpty else { continue }
        for index in affected { covered[index] = true }
        var remaining = max(
            0, contribution - gap * CGFloat(range.count - 1) - range.reduce(CGFloat.zero) { $0 + sizes[$1] })
        var item = Array(repeating: CGFloat.zero, count: sizes.count)
        func distribute(_ targets: [Int], limits: [CGFloat]) {
            var active = targets.filter { limits[$0] > sizes[$0] + item[$0] }
            while remaining > 0 && !active.isEmpty {
                let share = remaining / CGFloat(active.count)
                var distributed: CGFloat = 0
                for index in active {
                    let addition = min(share, max(0, limits[index] - sizes[index] - item[index]))
                    item[index] += addition
                    distributed += addition
                }
                let next = max(0, remaining - distributed)
                guard next < remaining else { break }
                remaining = next
                active = active.filter { sizes[$0] + item[$0] < limits[$0] }
            }
        }
        distribute(affected, limits: caps)
        distribute(range.filter { !eligible[$0] }, limits: caps)
        let preferred = affected.filter { beyond[$0] }
        distribute(preferred.isEmpty && fallback ? affected : preferred, limits: beyondCaps)
        for index in range { planned[index] = max(planned[index], item[index]) }
    }
    for index in sizes.indices { sizes[index] += planned[index] }
    return covered
}

func twGridGrowFlexibleMinimums(
    bases: inout [CGFloat], eligible: [Bool], factors: [CGFloat], contributions: [(Range<Int>, CGFloat)], gap: CGFloat
) {
    var increases = Array(repeating: CGFloat.zero, count: bases.count)
    for (range, contribution) in contributions {
        let targets = range.filter { eligible[$0] }
        guard !targets.isEmpty else { continue }
        let remaining = max(
            0, contribution - gap * CGFloat(range.count - 1) - range.reduce(CGFloat.zero) { $0 + bases[$1] })
        let sum = targets.reduce(CGFloat.zero) { $0 + factors[$1] }
        for index in targets {
            let weight = sum >= 1 ? factors[index] / sum : factors[index] + (1 - sum) / CGFloat(targets.count)
            increases[index] = max(increases[index], remaining * weight)
        }
    }
    for index in bases.indices { bases[index] += increases[index] }
}

// Forward declarations only through the original foreground value. Native
// ownership, projection tokens and state wrappers remain in this same value.
extension TWGridItemSizingSource: TWPaddingSource where Content: TWPaddingSource {
    var twHasPadding: Bool { content.twHasPadding }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.content = content.twAppendingPadding(values)
        return copy
    }
}
extension TWGridItemSizingSource: TWOpacityDeclarationSource where Content: TWOpacityDeclarationSource {
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingOpacityDeclaration()
        return copy
    }
}
extension TWGridItemSizingSource: TWVisibilityDeclarationSource where Content: TWVisibilityDeclarationSource {
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingVisibilityDeclaration()
        return copy
    }
}
extension TWGridItemSizingSource: TWTextColorDeclarationSource where Content: TWTextColorDeclarationSource {
    func twNeutralizingTextColorDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingTextColorDeclaration()
        return copy
    }
}

extension TWGridItemSizingSource: TWElementDeclarationSource {
    var twHasElementScope: Bool { (content as? any TWElementDeclarationSource)?.twHasElementScope == true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.content = twElementAppending(content, records)
        return copy
    }
}

extension TWGridItemSizingSource: TWElementLeafProjectionSource where Content: TWElementLeafProjectionSource {
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> TWGridItemSizingSource<Content.ElementLeaf> {
        var copy = TWGridItemSizingSource<Content.ElementLeaf>(content: content.twElementLeaf(corners), cell: cell)
        copy.projectionToken = projectionToken
        return copy
    }
}
