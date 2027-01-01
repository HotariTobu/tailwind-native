import SwiftUI
import Synchronization

extension TW {
    public enum TableLayoutMode: Sendable { case auto, fixed }
    public enum TableBorderModel: Sendable { case collapse, separate }
    public enum TableColumn: Sendable, Equatable {
        case auto
        case points(Double)
        case percent(Double)
    }
    public enum TableBorderStyle: Int, Sendable { case none, dotted, dashed, solid, double, hidden }
    public struct TableBorder: Sendable, Equatable {
        public let width: CGFloat
        public let color: Color
        public let style: TableBorderStyle
        public init(_ color: Color = .primary, width: CGFloat = 1, style: TableBorderStyle = .solid) {
            precondition(width.isFinite && width >= 0, "Table border width must be finite and nonnegative")
            self.width = width
            self.color = color
            self.style = style
        }
        public static let none = TableBorder(width: 0, style: .none)
        var visibleWidth: CGFloat { style == .none || style == .hidden ? 0 : width }
    }
    public struct TableCellBorders: Sendable, Equatable {
        public var top: TableBorder
        public var end: TableBorder
        public var bottom: TableBorder
        public var start: TableBorder
        public init(_ border: TableBorder) {
            top = border
            end = border
            bottom = border
            start = border
        }
        public init(
            top: TableBorder = .none, end: TableBorder = .none,
            bottom: TableBorder = .none, start: TableBorder = .none
        ) {
            self.top = top
            self.end = end
            self.bottom = bottom
            self.start = start
        }
        public static let none = TableCellBorders()
    }
}

struct TWTableCell: Equatable, Sendable {
    var row = 0
    var column = 0
    var rowSpan = 1
    var columnSpan = 1
    var width: CGFloat? = nil
    var minWidth: CGFloat? = nil
    var maxWidth: CGFloat? = nil
    var sizingContext: TWPreferredSizeContext? = nil
    var sourceMinimum: TWTableSourceMinimum? = nil
    var borders: TW.TableCellBorders = .none

    var effectiveWidth: CGFloat? {
        let lower = minWidth ?? 0
        return width.map { min(max($0, lower), max(lower, maxWidth ?? .infinity)) }
    }

    func applyingProjectedSizing(_ options: TWResolvedSizeOptions?) -> Self {
        guard let options else { return self }
        var original = TWSizingTraits()
        original.width = width
        original.minWidth = minWidth
        original.maxWidth = maxWidth
        let merged = TWElementSizingMetadata(options).applying(to: original)
        var result = self
        result.width = merged.width
        result.minWidth = merged.minWidth
        result.maxWidth = merged.maxWidth
        return result
    }
}
struct TWTableCellKey: LayoutValueKey { static let defaultValue: TWTableCell? = nil }
private struct TWTableCellContainerKey: ContainerValueKey { static let defaultValue: TWTableCell? = nil }
extension ContainerValues {
    var twTableCell: TWTableCell? {
        get { self[TWTableCellContainerKey.self] }
        set { self[TWTableCellContainerKey.self] = newValue }
    }
}
private struct TWTableAnchor {
    var cell: TWTableCell
    var bounds: Anchor<CGRect>
}
private struct TWTableAnchors: PreferenceKey {
    static var defaultValue: [TWTableAnchor] { [] }
    static func reduce(value: inout [TWTableAnchor], nextValue: () -> [TWTableAnchor]) { value += nextValue() }
}

extension View {
    /// Rows and columns are one-based; zero places the cell in the next unoccupied slot.
    /// Explicit widths include the resolved cell borders, matching Preflight border-box sizing.
    public func tableCell(
        row: Int = 0, column: Int = 0, rowSpan: Int = 1, columnSpan: Int = 1,
        width: CGFloat? = nil, borders: TW.TableCellBorders = .none,
        alignment: Alignment = .topLeading
    ) -> some View {
        precondition(row >= 0 && column >= 0 && rowSpan > 0 && columnSpan > 0, "Invalid table cell")
        precondition(width == nil || width!.isFinite && width! >= 0, "Invalid table cell width")
        let cell = TWTableCell(
            row: row, column: column, rowSpan: rowSpan, columnSpan: columnSpan,
            width: width, borders: borders)
        return TWTableCellView(content: self, cell: cell, alignment: alignment)
    }
}

/// Table sizing consumes the existing sizing declaration, rather than guessing a
/// declared width from a native control's intrinsic measurements.
private struct TWTableCellView<Content: View>: View, TWSizingSource {
    let content: Content
    let cell: TWTableCell
    let alignment: Alignment
    var twSizeOptions: TWSizeOptions {
        let inherited = (content as? any TWSizingSource)?.twSizeOptions ?? TWSizeOptions()
        return inherited.merged(TWSizeOptions(width: cell.width.map(TWSizeLength.points)))
    }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        let traits = metadata.traits()
        var resolved = cell
        resolved.minWidth = traits.minWidth
        resolved.maxWidth = traits.maxWidth
        resolved.sizingContext = metadata.widthFraction == nil ? context : nil
        resolved.width = traits.width
        // The table owns horizontal allocation. Passing the same declaration to
        // the cell again would force a second width inside the resolved border box.
        var native = options
        native.width = nil
        native.minWidth = nil
        native.maxWidth = nil
        let source = content as? any TWSizingSource
        let mounted: AnyView
        if source == nil {
            // The cell layout already proposes the allocated width. An empty
            // sizing carrier would shadow inner element layout values (such as
            // alignment/sizing contexts inside AnyView or wrapper views).
            mounted = AnyView(content)
        } else {
            mounted = source!.twSizedContent(native, metadata: metadata, context: context, theme: theme)
        }
        return AnyView(
            TWTableMeasuredCellContent(content: mounted, cell: resolved, context: context, alignment: alignment))
    }
    var body: some View {
        TWPreferredSize(content: self, options: TWSizeOptions())
    }
}

final class TWTableSourceMinimum: Sendable, Equatable {
    static func == (lhs: TWTableSourceMinimum, rhs: TWTableSourceMinimum) -> Bool { lhs === rhs }
    private let stored = Mutex<CGFloat?>(nil)
    var value: CGFloat? { stored.withLock { $0 } }
    func record(_ value: CGFloat?) { stored.withLock { $0 = value } }
}
private final class TWTableMeasuredCellOwner: ObservableObject {
    let minimum = TWTableSourceMinimum()
}
private struct TWTableMeasuredCellContent: View {
    let content: AnyView
    let cell: TWTableCell
    let context: TWPreferredSizeContext
    let alignment: Alignment
    @StateObject private var owner = TWTableMeasuredCellOwner()
    var body: some View {
        var resolved = cell
        resolved.sourceMinimum = owner.minimum
        return TWTableCellContentLayout(context: context, minimum: owner.minimum, alignment: alignment) { content }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .layoutValue(key: TWTableCellKey.self, value: resolved)
            .containerValue(\.twTableCell, resolved)
    }
}

private struct TWTableCellContentLayout: Layout {
    let context: TWPreferredSizeContext
    let minimum: TWTableSourceMinimum
    let alignment: Alignment

    private func configureChild(_ child: LayoutSubview, axes: Axis.Set, width: CGFloat?, height: CGFloat?) {
        var configuration = TWSizingConfiguration(axes: axes, width: width, height: height)
        switch alignment.horizontal {
        case .center: configuration.contentHorizontalAlignment = .center
        case .trailing: configuration.contentHorizontalAlignment = .end
        default: configuration.contentHorizontalAlignment = .start
        }
        switch alignment.vertical {
        case .center: configuration.contentVerticalAlignment = .center
        case .bottom: configuration.contentVerticalAlignment = .end
        default: configuration.contentVerticalAlignment = .start
        }
        for inner in child.twSizingContexts {
            guard inner !== context else { continue }
            inner.configure(configuration)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let allocation = context.configuration
        let allocatedH = proposal.width.map { $0.isFinite && $0 > 0 } == true
        let allocatedV = allocatedH && proposal.height.map { $0.isFinite && $0 > 0 } == true
        let targetWidth =
            allocatedH
            ? (allocation.axes.contains(.horizontal) ? (allocation.width ?? proposal.width) : proposal.width)
            : proposal.width
        let targetHeight = proposal.height
        if allocatedH {
            configureChild(subviews[0], axes: [.horizontal, .vertical], width: targetWidth, height: nil)
        } else {
            configureChild(subviews[0], axes: [], width: nil, height: nil)
        }
        if proposal.width == 0, let intrinsicMin = TWSizingTraits(subviews[0]).intrinsicMinimum {
            minimum.record(twTextIntrinsicMinimum(subviews[0]))
            return CGSize(width: intrinsicMin, height: 0)
        }
        let measured = subviews[0].sizeThatFits(ProposedViewSize(width: targetWidth, height: targetHeight))
        if proposal.width == 0 { minimum.record(twTextIntrinsicMinimum(subviews[0])) }
        return CGSize(
            width: allocatedH ? (proposal.width ?? measured.width) : measured.width,
            height: allocatedV ? (proposal.height ?? measured.height) : measured.height
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let allocation = context.configuration
        let targetWidth = allocation.axes.contains(.horizontal) ? (allocation.width ?? bounds.width) : bounds.width
        let targetHeight = bounds.height
        configureChild(subviews[0], axes: [.horizontal, .vertical], width: targetWidth, height: nil)
        let offer = ProposedViewSize(width: targetWidth, height: targetHeight)
        let dimensions = subviews[0].dimensions(in: offer)
        let dx: CGFloat
        switch alignment.horizontal {
        case .trailing: dx = bounds.width - dimensions.width
        case .center: dx = (bounds.width - dimensions.width) / 2
        default: dx = 0
        }
        let dy: CGFloat
        switch alignment.vertical {
        case .bottom: dy = bounds.height - dimensions.height
        case .center: dy = (bounds.height - dimensions.height) / 2
        default: dy = 0
        }
        subviews[0].place(
            at: CGPoint(x: bounds.minX + dx, y: bounds.minY + dy),
            anchor: .topLeading,
            proposal: offer
        )
    }
}

final class TWTableAllocationContext: Sendable, Equatable {
    static func == (lhs: TWTableAllocationContext, rhs: TWTableAllocationContext) -> Bool { lhs === rhs }
    private let stored = Mutex<Bool>(false)
    var expandsToProposal: Bool { stored.withLock { $0 } }
    func setExpandsToProposal(_ value: Bool) { stored.withLock { $0 = value } }
}
struct TWTableAllocationKey: LayoutValueKey {
    static let defaultValue: TWTableAllocationContext? = nil
}
private struct TWTableAllocationContainerKey: ContainerValueKey {
    static let defaultValue: TWTableAllocationContext? = nil
}
extension ContainerValues {
    var twTableAllocation: TWTableAllocationContext? {
        get { self[TWTableAllocationContainerKey.self] }
        set { self[TWTableAllocationContainerKey.self] = newValue }
    }
}

private struct TWTableView<Content: View>: View, TWSizingSource {
    let layout: TWTableLayout
    let content: Content
    @State private var allocation = TWTableAllocationContext()

    var twSizeOptions: TWSizeOptions { TWSizeOptions() }

    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        var configured = layout
        configured.configureSizing(
            expandsToProposal: options.width != nil || options.widthFraction != nil,
            allocationContext: nil,
            sizingContext: context
        )
        let rendered = configured.rendered(content)
        return TWPreferredSize(content: rendered, options: TWSizeOptions())
            .twSizedContent(options, metadata: metadata, context: context, theme: theme)
    }

    var body: some View {
        var configured = layout
        configured.configureSizing(expandsToProposal: false, allocationContext: allocation, sizingContext: nil)
        return configured.rendered(content)
            .layoutValue(key: TWTableAllocationKey.self, value: allocation)
            .containerValue(\.twTableAllocation, allocation)
    }
}

struct TWTableEdge: Hashable {
    var horizontal: Bool
    var line: Int
    var slot: Int
}
struct TWTableBorderCandidate {
    var border: TW.TableBorder
    var row: Int
    var column: Int
    var table = false
}
func twTableWinningBorder(_ a: TWTableBorderCandidate?, _ b: TWTableBorderCandidate) -> TWTableBorderCandidate {
    guard let a else { return b }
    if a.border.style == .hidden { return a }
    if b.border.style == .hidden { return b }
    if a.border.style == .none { return b }
    if b.border.style == .none { return a }
    if a.border.width != b.border.width { return a.border.width > b.border.width ? a : b }
    if a.border.style != b.border.style { return a.border.style.rawValue > b.border.style.rawValue ? a : b }
    if a.table != b.table { return a.table ? b : a }
    if a.row != b.row { return a.row < b.row ? a : b }
    return a.column <= b.column ? a : b
}

struct TWTableResolvedCells {
    var cells: [TWTableCell]
    var columns: Int
    var rows: Int
}
func twTableResolve(_ input: [TWTableCell], columns: Int) -> TWTableResolvedCells {
    precondition(
        input.allSatisfy { $0.columnSpan <= columns && ($0.column == 0 || $0.column - 1 + $0.columnSpan <= columns) },
        "Table cell exceeds the declared columns")
    var reserved = Set<TWGridPosition>()
    for cell in input where cell.row > 0 && cell.column > 0 {
        for row in (cell.row - 1)..<(cell.row - 1 + cell.rowSpan) {
            for column in (cell.column - 1)..<(cell.column - 1 + cell.columnSpan) {
                precondition(reserved.insert(TWGridPosition(row: row, column: column)).inserted, "Table cells overlap")
            }
        }
    }
    let placement = twGridPlacement(
        input.map {
            TWGridCell(
                row: $0.row, column: $0.column,
                rowSpan: $0.rowSpan, columnSpan: $0.columnSpan)
        }, columns: columns, rows: 0, flow: .row)
    return TWTableResolvedCells(
        cells: zip(input, placement.cells).map { cell, position in
            var result = cell
            result.row = position.row
            result.column = position.column
            return result
        }, columns: placement.columns, rows: placement.rows)
}
func twTableCollapsedBorders(_ resolved: TWTableResolvedCells, tableBorder: TW.TableBorder) -> [TWTableEdge:
    TWTableBorderCandidate]
{
    var edges: [TWTableEdge: TWTableBorderCandidate] = [:]
    func add(_ edge: TWTableEdge, _ candidate: TWTableBorderCandidate) {
        edges[edge] = twTableWinningBorder(edges[edge], candidate)
    }
    for column in 0..<resolved.columns {
        add(
            TWTableEdge(horizontal: true, line: 0, slot: column),
            TWTableBorderCandidate(border: tableBorder, row: 0, column: column, table: true))
        add(
            TWTableEdge(horizontal: true, line: resolved.rows, slot: column),
            TWTableBorderCandidate(border: tableBorder, row: resolved.rows, column: column, table: true))
    }
    for row in 0..<resolved.rows {
        add(
            TWTableEdge(horizontal: false, line: 0, slot: row),
            TWTableBorderCandidate(border: tableBorder, row: row, column: 0, table: true))
        add(
            TWTableEdge(horizontal: false, line: resolved.columns, slot: row),
            TWTableBorderCandidate(border: tableBorder, row: row, column: resolved.columns, table: true))
    }
    for cell in resolved.cells {
        for column in cell.column..<(cell.column + cell.columnSpan) {
            add(
                TWTableEdge(horizontal: true, line: cell.row, slot: column),
                TWTableBorderCandidate(border: cell.borders.top, row: cell.row, column: cell.column))
            add(
                TWTableEdge(horizontal: true, line: cell.row + cell.rowSpan, slot: column),
                TWTableBorderCandidate(border: cell.borders.bottom, row: cell.row, column: cell.column))
        }
        for row in cell.row..<(cell.row + cell.rowSpan) {
            add(
                TWTableEdge(horizontal: false, line: cell.column, slot: row),
                TWTableBorderCandidate(border: cell.borders.start, row: cell.row, column: cell.column))
            add(
                TWTableEdge(horizontal: false, line: cell.column + cell.columnSpan, slot: row),
                TWTableBorderCandidate(border: cell.borders.end, row: cell.row, column: cell.column))
        }
    }
    return edges
}
func twTableInsets(
    _ cell: TWTableCell, model: TW.TableBorderModel,
    edges: [TWTableEdge: TWTableBorderCandidate]
) -> EdgeInsets {
    if model == .separate {
        return EdgeInsets(
            top: cell.borders.top.visibleWidth, leading: cell.borders.start.visibleWidth,
            bottom: cell.borders.bottom.visibleWidth, trailing: cell.borders.end.visibleWidth)
    }
    func horizontal(_ line: Int) -> CGFloat {
        (cell.column..<(cell.column + cell.columnSpan)).map {
            edges[TWTableEdge(horizontal: true, line: line, slot: $0)]?.border.visibleWidth ?? 0
        }.max() ?? 0
    }
    func vertical(_ line: Int) -> CGFloat {
        (cell.row..<(cell.row + cell.rowSpan)).map {
            edges[TWTableEdge(horizontal: false, line: line, slot: $0)]?.border.visibleWidth ?? 0
        }.max() ?? 0
    }
    return EdgeInsets(
        top: horizontal(cell.row) / 2, leading: vertical(cell.column) / 2,
        bottom: horizontal(cell.row + cell.rowSpan) / 2, trailing: vertical(cell.column + cell.columnSpan) / 2)
}

/// A native SwiftUI layout. Cells remain the caller's views and controls.
public struct TWTableLayout: Layout {
    public private(set) var columns: Int
    public private(set) var mode: TW.TableLayoutMode
    public private(set) var width: CGFloat?
    public private(set) var columnWidths: [TW.TableColumn]
    public private(set) var borderModel: TW.TableBorderModel
    public private(set) var tableBorder: TW.TableBorder
    private var spacingX: CGFloat
    private var spacingY: CGFloat
    private var expandsToProposal = false
    private var allocationContext: TWTableAllocationContext? = nil
    private var sizingContext: TWPreferredSizeContext? = nil

    fileprivate mutating func configureSizing(
        expandsToProposal: Bool,
        allocationContext: TWTableAllocationContext?,
        sizingContext: TWPreferredSizeContext?
    ) {
        self.expandsToProposal = expandsToProposal
        self.allocationContext = allocationContext
        self.sizingContext = sizingContext
    }

    public init(
        columns: Int, mode: TW.TableLayoutMode = .auto, width: CGFloat? = nil,
        columnWidths: [TW.TableColumn] = [], borderModel: TW.TableBorderModel = .collapse,
        borderSpacing: Double = 0, borderSpacingX: Double? = nil, borderSpacingY: Double? = nil,
        tableBorder: TW.TableBorder = .none
    ) {
        precondition(columns > 0 && columnWidths.count <= columns, "Invalid table columns")
        precondition(width == nil || width!.isFinite && width! >= 0, "Invalid table width")
        for column in columnWidths {
            switch column {
            case .auto: break
            case .points(let value), .percent(let value):
                precondition(value.isFinite && value >= 0, "Invalid table column width")
            }
        }
        precondition(
            [borderSpacing, borderSpacingX ?? 0, borderSpacingY ?? 0].allSatisfy { $0.isFinite && $0 >= 0 },
            "Invalid border spacing")
        self.columns = columns
        self.mode = mode
        self.width = width
        self.columnWidths = columnWidths
        self.borderModel = borderModel
        self.tableBorder = tableBorder
        spacingX = TW.spacing(borderSpacingX ?? borderSpacing)
        spacingY = TW.spacing(borderSpacingY ?? borderSpacing)
    }

    public func tableAuto(_ active: Bool = true) -> Self {
        var result = self
        if active { result.mode = .auto }
        return result
    }
    public func tableFixed(_ active: Bool = true) -> Self {
        var result = self
        if active { result.mode = .fixed }
        return result
    }
    public func borderCollapse(_ active: Bool = true) -> Self {
        var result = self
        if active { result.borderModel = .collapse }
        return result
    }
    public func borderSeparate(_ active: Bool = true) -> Self {
        var result = self
        if active { result.borderModel = .separate }
        return result
    }
    public func borderSpacing(_ value: Double, x: Double? = nil, y: Double? = nil) -> Self {
        precondition([value, x ?? 0, y ?? 0].allSatisfy { $0.isFinite && $0 >= 0 }, "Invalid border spacing")
        var result = self
        result.spacingX = TW.spacing(x ?? value)
        result.spacingY = TW.spacing(y ?? value)
        return result
    }

    @MainActor public func callAsFunction<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        TWTableView(layout: self, content: content())
    }

    @MainActor fileprivate func rendered<Content: View>(_ content: Content) -> some View {
        Group(subviews: content) { subviews in
            AnyLayout(self) {
                ForEach(subviews) { subview in
                    let values = subview.containerValues
                    let cell =
                        values.twTableCell?.applyingProjectedSizing(values.twElementSizingPublication?.options)
                        ?? TWTableCell()
                    subview.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .layoutValue(key: TWTableCellKey.self, value: cell)
                        .anchorPreference(key: TWTableAnchors.self, value: .bounds) {
                            [TWTableAnchor(cell: cell, bounds: $0)]
                        }
                }
            }
        }
        .overlayPreferenceValue(TWTableAnchors.self) { anchors in
            GeometryReader { proxy in
                TWTableBorderDrawing(layout: self, anchors: anchors, proxy: proxy).allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .transformPreference(TWTableAnchors.self) { $0 = [] }
    }

    private struct Geometry {
        var resolved: TWTableResolvedCells
        var widths: [CGFloat]
        var heights: [CGFloat]
        var insets: [EdgeInsets]
        var horizontalGap: CGFloat
        var verticalGap: CGFloat
        var outside: EdgeInsets
        var size: CGSize
    }
    private func configureCellContexts(_ subview: LayoutSubview, cell: TWTableCell, axes: Axis.Set, width: CGFloat?) {
        let configuration = TWSizingConfiguration(axes: axes, width: width, height: nil)
        cell.sizingContext?.configure(configuration)
        for inner in subview.twSizingContexts {
            guard inner !== cell.sizingContext else { continue }
            inner.configure(configuration)
        }
    }

    private func geometry(_ proposal: ProposedViewSize, _ subviews: Subviews) -> Geometry {
        let resolved = twTableResolve(subviews.map { $0[TWTableCellKey.self] ?? TWTableCell() }, columns: columns)
        let edges = twTableCollapsedBorders(resolved, tableBorder: tableBorder)
        let insets = resolved.cells.map { twTableInsets($0, model: borderModel, edges: edges) }
        let gapX = borderModel == .separate ? spacingX : 0
        let gapY = borderModel == .separate ? spacingY : 0
        let outside: EdgeInsets
        if borderModel == .separate {
            let border = tableBorder.visibleWidth
            outside = EdgeInsets(top: border, leading: border, bottom: border, trailing: border)
        } else {
            func boundary(_ horizontal: Bool, _ line: Int) -> CGFloat {
                edges.filter { $0.key.horizontal == horizontal && $0.key.line == line }.map {
                    $0.value.border.visibleWidth
                }.max().map { $0 / 2 } ?? 0
            }
            outside = EdgeInsets(
                top: boundary(true, 0), leading: boundary(false, 0),
                bottom: boundary(true, resolved.rows), trailing: boundary(false, resolved.columns))
        }
        let extras = CGFloat(resolved.columns + 1) * gapX + outside.leading + outside.trailing
        let finiteProposal = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        let hasExternalExplicitWidth =
            expandsToProposal
            || (allocationContext?.expandsToProposal == true)
            || (sizingContext?.configuration.axes.contains(.horizontal) == true)
        let explicitWidth = width ?? (hasExternalExplicitWidth ? finiteProposal : nil)
        let available = explicitWidth.map { max(0, $0 - extras) } ?? finiteProposal.map { max(0, $0 - extras) }
        let fixed = mode == .fixed && explicitWidth != nil
        var minima = Array(repeating: CGFloat(0), count: resolved.columns)
        var maxima = minima
        var specified: [CGFloat?] = Array(repeating: nil, count: resolved.columns)
        for index in columnWidths.indices {
            switch columnWidths[index] {
            case .auto: break
            case .points(let value): specified[index] = value
            case .percent(let value): specified[index] = explicitWidth.map { max(0, $0 - extras) * value / 100 }
            }
        }
        for index in subviews.indices.sorted(by: {
            let a = resolved.cells[$0]
            let b = resolved.cells[$1]
            if a.columnSpan != b.columnSpan { return a.columnSpan < b.columnSpan }
            if a.column != b.column { return a.column < b.column }
            return a.row < b.row
        }) {
            let cell = resolved.cells[index]
            let inset = insets[index]
            let horizontal = inset.leading + inset.trailing
            if fixed {
                if cell.row == 0, let explicit = cell.effectiveWidth {
                    let missing = (cell.column..<(cell.column + cell.columnSpan)).filter { specified[$0] == nil }
                    let known = (cell.column..<(cell.column + cell.columnSpan)).compactMap { specified[$0] }.reduce(
                        0, +)
                    let share =
                        max(0, max(explicit, horizontal) - CGFloat(cell.columnSpan - 1) * gapX - known)
                        / CGFloat(max(1, missing.count))
                    for column in missing { specified[column] = share }
                }
            } else {
                configureCellContexts(subviews[index], cell: cell, axes: [], width: nil)
                let lower = max(0, cell.minWidth ?? 0)
                let upper = max(lower, cell.maxWidth ?? .infinity)
                let nativeZero = subviews[index].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width
                let nativeMinimum = max(nativeZero, cell.sourceMinimum?.value ?? nativeZero) + horizontal
                let nativeMaximum = subviews[index].sizeThatFits(.unspecified).width + horizontal
                let explicit = cell.effectiveWidth ?? 0
                let minimum = max(min(max(nativeMinimum, lower), upper), explicit, horizontal)
                let maximum = max(minimum, min(max(nativeMaximum, lower), upper), explicit)
                twTableGrow(&minima, cell.column, cell.columnSpan, minimum - CGFloat(cell.columnSpan - 1) * gapX)
                twTableGrow(&maxima, cell.column, cell.columnSpan, maximum - CGFloat(cell.columnSpan - 1) * gapX)
            }
        }
        let widths: [CGFloat]
        if fixed {
            let percentColumns = specified.indices.filter { index in
                guard index < columnWidths.count else { return false }
                if case .percent = columnWidths[index] { return true }
                return false
            }
            let pixelTotal = specified.indices.filter { !percentColumns.contains($0) }.compactMap { specified[$0] }
                .reduce(0, +)
            let percentTotal = percentColumns.compactMap { specified[$0] }.reduce(0, +)
            let remaining = max(0, (available ?? 0) - pixelTotal)
            if percentTotal > remaining && percentTotal > 0 {
                for index in percentColumns { specified[index] = (specified[index] ?? 0) * remaining / percentTotal }
            }
            if specified.allSatisfy({ $0 != nil }) && percentTotal > 0 {
                let extra = max(0, (available ?? 0) - specified.compactMap { $0 }.reduce(0, +))
                for index in percentColumns {
                    let original: CGFloat
                    if case .percent(let value) = columnWidths[index] {
                        original = max(0, (explicitWidth ?? 0) - extras) * value / 100
                    } else {
                        original = 0
                    }
                    specified[index] = (specified[index] ?? 0) + extra * original / percentTotal
                }
            }
            var values = specified.map { $0 ?? 0 }
            let free = specified.indices.filter { specified[$0] == nil }
            let remainder = max(0, (available ?? 0) - values.reduce(0, +))
            if !free.isEmpty {
                for index in free { values[index] = remainder / CGFloat(free.count) }
            } else if !values.isEmpty {
                for index in values.indices { values[index] += remainder / CGFloat(values.count) }
            }
            widths = values
        } else {
            for index in minima.indices {
                let percentage: Bool
                if index < columnWidths.count, case .percent = columnWidths[index] {
                    percentage = true
                } else {
                    percentage = false
                }
                if !percentage { minima[index] = max(minima[index], specified[index] ?? 0) }
                maxima[index] = max(maxima[index], minima[index])
            }
            let percentages: [CGFloat?] = minima.indices.map { index in
                if index < columnWidths.count, case .percent = columnWidths[index] { return specified[index] }
                return nil
            }
            let constrained = minima.indices.map { index in
                if index < columnWidths.count, case .points = columnWidths[index] { return true }
                return resolved.cells.contains {
                    $0.width != nil && index >= $0.column && index < $0.column + $0.columnSpan
                }
            }
            widths = twTableAutoWidths(
                minima: minima, maxima: maxima, available: available, explicit: explicitWidth != nil,
                percentages: percentages, constrained: constrained)
        }
        let isIntrinsicProbe = proposal.width == 0 || (proposal.width == nil && width == nil)
        var heights = Array(repeating: CGFloat(0), count: resolved.rows)
        for index in subviews.indices.sorted(by: {
            let a = resolved.cells[$0]
            let b = resolved.cells[$1]
            if a.rowSpan != b.rowSpan { return a.rowSpan < b.rowSpan }
            if a.row != b.row { return a.row < b.row }
            return a.column < b.column
        }) {
            let cell = resolved.cells[index]
            let inset = insets[index]
            let area =
                widths[cell.column..<(cell.column + cell.columnSpan)].reduce(0, +) + CGFloat(cell.columnSpan - 1) * gapX
            let contentWidth = max(0, area - inset.leading - inset.trailing)
            let low = max(0, (cell.minWidth ?? 0) - inset.leading - inset.trailing)
            let high = max(low, (cell.maxWidth ?? .infinity) - inset.leading - inset.trailing)
            if !isIntrinsicProbe {
                configureCellContexts(
                    subviews[index], cell: cell, axes: [.horizontal, .vertical],
                    width: min(max(contentWidth, low), high))
            }
            let size = subviews[index].sizeThatFits(ProposedViewSize(width: contentWidth, height: nil))
            twTableGrow(
                &heights, cell.row, cell.rowSpan,
                size.height + inset.top + inset.bottom - CGFloat(cell.rowSpan - 1) * gapY)
        }
        return Geometry(
            resolved: resolved, widths: widths, heights: heights, insets: insets,
            horizontalGap: gapX, verticalGap: gapY, outside: outside,
            size: CGSize(
                width: widths.reduce(0, +) + extras,
                height: heights.reduce(0, +) + CGFloat(resolved.rows + 1) * gapY + outside.top + outside.bottom))
    }
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        geometry(proposal, subviews).size
    }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let geometry = geometry(proposal, subviews)
        for index in subviews.indices {
            let cell = geometry.resolved.cells[index]
            let inset = geometry.insets[index]
            let logicalX =
                geometry.outside.leading + geometry.horizontalGap + geometry.widths.prefix(cell.column).reduce(0, +)
                + CGFloat(cell.column) * geometry.horizontalGap
            let y =
                geometry.outside.top + geometry.verticalGap + geometry.heights.prefix(cell.row).reduce(0, +) + CGFloat(
                    cell.row) * geometry.verticalGap
            let width =
                geometry.widths[cell.column..<(cell.column + cell.columnSpan)].reduce(0, +) + CGFloat(
                    cell.columnSpan - 1) * geometry.horizontalGap
            let height =
                geometry.heights[cell.row..<(cell.row + cell.rowSpan)].reduce(0, +) + CGFloat(cell.rowSpan - 1)
                * geometry.verticalGap
            let contentWidth = max(0, width - inset.leading - inset.trailing)
            let contentHeight = max(0, height - inset.top - inset.bottom)
            let low = max(0, (cell.minWidth ?? 0) - inset.leading - inset.trailing)
            let high = max(low, (cell.maxWidth ?? .infinity) - inset.leading - inset.trailing)
            configureCellContexts(
                subviews[index], cell: cell, axes: [.horizontal, .vertical], width: min(max(contentWidth, low), high))
            // SwiftUI mirrors native Layout placement in RTL.
            subviews[index].place(
                at: CGPoint(x: bounds.minX + logicalX + inset.leading, y: bounds.minY + y + inset.top),
                anchor: .topLeading, proposal: ProposedViewSize(width: contentWidth, height: contentHeight))
        }
    }
}

func twTableGrow(_ tracks: inout [CGFloat], _ start: Int, _ span: Int, _ required: CGFloat) {
    let current = tracks[start..<(start + span)].reduce(0, +)
    let extra = max(0, required - current) / CGFloat(span)
    for index in start..<(start + span) { tracks[index] += extra }
}
func twTableAutoWidths(
    minima: [CGFloat], maxima: [CGFloat], available: CGFloat?, explicit: Bool,
    percentages: [CGFloat?] = [], constrained: [Bool] = []
) -> [CGFloat] {
    let minimum = minima.reduce(0, +)
    let maximum = maxima.reduce(0, +)
    let target = available.map { explicit ? max(minimum, $0) : max(minimum, min(maximum, $0)) } ?? maximum
    let percent = minima.indices.map { index in
        max(minima[index], percentages.isEmpty ? minima[index] : percentages[index] ?? minima[index])
    }
    let specified = minima.indices.map { index in
        if !percentages.isEmpty && percentages[index] != nil { return percent[index] }
        return !constrained.isEmpty && constrained[index] ? maxima[index] : minima[index]
    }
    let preferred = minima.indices.map { index in
        !percentages.isEmpty && percentages[index] != nil ? percent[index] : maxima[index]
    }
    if target <= minimum { return minima }
    let guesses = [minima, percent, specified, preferred]
    for index in 1..<guesses.count {
        let lower = guesses[index - 1]
        let upper = guesses[index]
        let low = lower.reduce(0, +)
        let high = upper.reduce(0, +)
        if target <= high && high > low {
            let factor = (target - low) / (high - low)
            return minima.indices.map { lower[$0] + factor * (upper[$0] - lower[$0]) }
        }
    }
    var result = preferred
    let extra = max(0, target - result.reduce(0, +))
    let automatic = minima.indices.filter {
        (percentages.isEmpty || percentages[$0] == nil) && (constrained.isEmpty || !constrained[$0]) && maxima[$0] > 0
    }
    let pixels = minima.indices.filter { (percentages.isEmpty || percentages[$0] == nil) && maxima[$0] > 0 }
    let percentageColumns = minima.indices.filter { !percentages.isEmpty && (percentages[$0] ?? 0) > 0 }
    let recipients =
        !automatic.isEmpty
        ? automatic : !pixels.isEmpty ? pixels : !percentageColumns.isEmpty ? percentageColumns : Array(minima.indices)
    let weights = recipients.map { index in
        !percentages.isEmpty && percentages[index] != nil ? percentages[index]! : maxima[index]
    }
    let total = weights.reduce(0, +)
    for (index, column) in recipients.enumerated() {
        result[column] += total > 0 ? extra * weights[index] / total : extra / CGFloat(max(1, recipients.count))
    }
    return result
}

private struct TWTablePhysicalEdge {
    var horizontal: Bool
    var coordinate: CGFloat
    var start: CGFloat
    var end: CGFloat
    var candidate: TWTableBorderCandidate
}
private struct TWTableBorderDrawing: View {
    @Environment(\.layoutDirection) private var direction
    let layout: TWTableLayout
    let anchors: [TWTableAnchor]
    let proxy: GeometryProxy

    var body: some View {
        let resolved = twTableResolve(anchors.map(\.cell), columns: layout.columns)
        let winners = twTableCollapsedBorders(resolved, tableBorder: layout.tableBorder)
        let rtl = direction == .rightToLeft
        let boxes = anchors.indices.map { index -> CGRect in
            let bounds = proxy[anchors[index].bounds]
            let inset = twTableInsets(resolved.cells[index], model: layout.borderModel, edges: winners)
            return CGRect(
                x: bounds.minX - (rtl ? inset.trailing : inset.leading), y: bounds.minY - inset.top,
                width: bounds.width + inset.leading + inset.trailing, height: bounds.height + inset.top + inset.bottom)
        }
        Canvas { context, _ in
            context.drawLayer { layer in
                layer.blendMode = .copy
                if layout.borderModel == .separate {
                    for index in boxes.indices {
                        let cell = resolved.cells[index]
                        let box = boxes[index]
                        twDrawTableBox(&layer, box: box, borders: cell.borders, rtl: rtl)
                    }
                    twDrawTableBox(
                        &layer, box: CGRect(origin: .zero, size: proxy.size),
                        borders: TW.TableCellBorders(layout.tableBorder), rtl: rtl)
                } else {
                    var candidates: [TWTablePhysicalEdge] = []
                    func add(_ box: CGRect, _ borders: TW.TableCellBorders, row: Int, column: Int, table: Bool = false)
                    {
                        let left = rtl ? borders.end : borders.start
                        let right = rtl ? borders.start : borders.end
                        candidates += [
                            TWTablePhysicalEdge(
                                horizontal: true, coordinate: box.minY, start: box.minX, end: box.maxX,
                                candidate: TWTableBorderCandidate(
                                    border: borders.top, row: row, column: column, table: table)),
                            TWTablePhysicalEdge(
                                horizontal: true, coordinate: box.maxY, start: box.minX, end: box.maxX,
                                candidate: TWTableBorderCandidate(
                                    border: borders.bottom, row: row, column: column, table: table)),
                            TWTablePhysicalEdge(
                                horizontal: false, coordinate: box.minX, start: box.minY, end: box.maxY,
                                candidate: TWTableBorderCandidate(border: left, row: row, column: column, table: table)),
                            TWTablePhysicalEdge(
                                horizontal: false, coordinate: box.maxX, start: box.minY, end: box.maxY,
                                candidate: TWTableBorderCandidate(border: right, row: row, column: column, table: table)
                            ),
                        ]
                    }
                    for index in boxes.indices {
                        let cell = resolved.cells[index]
                        add(boxes[index], cell.borders, row: cell.row, column: cell.column)
                    }
                    if let first = boxes.first {
                        let outer = boxes.dropFirst().reduce(first) { $0.union($1) }
                        add(outer, TW.TableCellBorders(layout.tableBorder), row: 0, column: 0, table: true)
                    }
                    while let first = candidates.first {
                        let group = candidates.filter {
                            $0.horizontal == first.horizontal && abs($0.coordinate - first.coordinate) < 0.001
                        }
                        candidates.removeAll {
                            $0.horizontal == first.horizontal && abs($0.coordinate - first.coordinate) < 0.001
                        }
                        let points = Array(Set(group.flatMap { [$0.start, $0.end] })).sorted()
                        guard points.count >= 2 else { continue }
                        for index in 0..<(points.count - 1) {
                            let lower = points[index]
                            let upper = points[index + 1]
                            let middle = (lower + upper) / 2
                            let winner = group.filter { $0.start <= middle && $0.end >= middle }.reduce(
                                nil as TWTableBorderCandidate?
                            ) {
                                twTableWinningBorder($0, $1.candidate)
                            }
                            guard let border = winner?.border else { continue }
                            twDrawTableLine(
                                &layer, horizontal: first.horizontal, coordinate: first.coordinate,
                                start: lower, end: upper, border: border, extendEnds: true)
                        }
                    }
                }
            }
        }.environment(\.layoutDirection, .leftToRight)
    }
}
private func twDrawTableBox(_ context: inout GraphicsContext, box: CGRect, borders: TW.TableCellBorders, rtl: Bool) {
    let left = rtl ? borders.end : borders.start
    let right = rtl ? borders.start : borders.end
    twDrawTableLine(
        &context, horizontal: true, coordinate: box.minY + borders.top.visibleWidth / 2, start: box.minX, end: box.maxX,
        border: borders.top)
    twDrawTableLine(
        &context, horizontal: true, coordinate: box.maxY - borders.bottom.visibleWidth / 2, start: box.minX,
        end: box.maxX, border: borders.bottom)
    twDrawTableLine(
        &context, horizontal: false, coordinate: box.minX + left.visibleWidth / 2, start: box.minY, end: box.maxY,
        border: left)
    twDrawTableLine(
        &context, horizontal: false, coordinate: box.maxX - right.visibleWidth / 2, start: box.minY, end: box.maxY,
        border: right)
}
private func twDrawTableLine(
    _ context: inout GraphicsContext, horizontal: Bool, coordinate: CGFloat,
    start: CGFloat, end: CGFloat, border: TW.TableBorder, extendEnds: Bool = false
) {
    let width = border.visibleWidth
    guard width > 0 && end > start else { return }
    func line(_ coordinate: CGFloat) -> Path {
        var path = Path()
        path.move(to: horizontal ? CGPoint(x: start, y: coordinate) : CGPoint(x: coordinate, y: start))
        path.addLine(to: horizontal ? CGPoint(x: end, y: coordinate) : CGPoint(x: coordinate, y: end))
        return path
    }
    switch border.style {
    case .none, .hidden: break
    case .solid:
        context.stroke(
            line(coordinate), with: .color(border.color),
            style: StrokeStyle(lineWidth: width, lineCap: extendEnds ? .square : .butt))
    case .double:
        context.stroke(line(coordinate - width / 3), with: .color(border.color), lineWidth: width / 3)
        context.stroke(line(coordinate + width / 3), with: .color(border.color), lineWidth: width / 3)
    case .dotted, .dashed:
        context.stroke(
            line(coordinate), with: .color(border.color),
            style: StrokeStyle(
                lineWidth: width,
                lineCap: border.style == .dotted ? .round : .butt,
                dash: border.style == .dotted ? [0, width * 2] : [width * 3, width * 3]))
    }
}
