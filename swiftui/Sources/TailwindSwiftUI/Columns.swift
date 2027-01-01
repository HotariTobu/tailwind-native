import SwiftUI

extension TW {
    public enum ColumnFill: Sendable { case auto, balance }
}

struct TWColumnFragment: Sendable, Equatable {
    var before = false
    var after = false
    var spansAll = false
}

extension View {
    /// Force a column break before this block without replacing its native content.
    public func breakBeforeColumn(_ active: Bool = true) -> some View {
        TWElementDeclaration(content: self, own: [.layoutTrait(.columnBreakBefore(active))])
    }
    public func breakAfterColumn(_ active: Bool = true) -> some View {
        TWElementDeclaration(content: self, own: [.layoutTrait(.columnBreakAfter(active))])
    }
    public func columnSpanAll(_ active: Bool = true) -> some View {
        TWElementDeclaration(content: self, own: [.layoutTrait(.columnSpanAll(active))])
    }
}

private struct TWColumnContent<Content: View>: View {
    @Environment(\.font) private var font
    @Environment(\.fontResolutionContext) private var fontContext
    let count: Int?
    let columnWidth: CGFloat?
    let columnGap: CGFloat?
    let fill: TW.ColumnFill
    let content: Content

    var body: some View {
        TWColumnsLayout(
            count: count, columnWidth: columnWidth,
            columnGap: columnGap ?? (font ?? .body).resolve(in: fontContext).pointSize, fill: fill
        ) {
            content
        }
    }
}

extension TW {
    /// Flow atomic native blocks into columns. The default gap is one em of the container's inherited font.
    /// Use TWColumnsLayout with an explicit gap when a native Layout value is needed, for example in AnyLayout.
    @MainActor public static func columns<Content: View>(
        count: Int? = nil, columnWidth: CGFloat? = nil,
        columnGap: CGFloat? = nil, fill: ColumnFill = .balance, @ViewBuilder content: () -> Content
    ) -> some View {
        TWColumnContent(count: count, columnWidth: columnWidth, columnGap: columnGap, fill: fill, content: content())
    }
}

struct TWColumnGeometry: Equatable {
    var count: Int
    var width: CGFloat
}
func twColumnGeometry(width: CGFloat, count: Int?, preferredWidth: CGFloat?, gap: CGFloat) -> TWColumnGeometry {
    let fit: Int
    if let preferredWidth {
        fit = max(1, Int(min(CGFloat(Int.max / 2), floor((width + gap) / (max(1, preferredWidth) + gap)))))
    } else {
        fit = count ?? 1
    }
    let used = max(1, count.map { min($0, fit) } ?? fit)
    return TWColumnGeometry(count: used, width: max(0, (width - gap * CGFloat(used - 1)) / CGFloat(used)))
}

struct TWColumnBlock {
    var height: CGFloat
    var fragment: TWColumnFragment
}
struct TWColumnPlacement {
    var column: Int
    var y: CGFloat
}
struct TWColumnRun {
    var placements: [TWColumnPlacement]
    var height: CGFloat
    var columns: Int
}

/// Only whole native subviews are fragmented here. Text inside a subview remains native and atomic.
func twColumnRun(_ blocks: [TWColumnBlock], count: Int, fill: TW.ColumnFill, height: CGFloat?) -> TWColumnRun {
    guard !blocks.isEmpty else { return TWColumnRun(placements: [], height: 0, columns: 0) }
    func distribute(_ limit: CGFloat) -> TWColumnRun {
        var placements: [TWColumnPlacement] = []
        var column = 0
        var y: CGFloat = 0
        var maximum: CGFloat = 0
        for (index, block) in blocks.enumerated() {
            let forced = index > 0 && (block.fragment.before || blocks[index - 1].fragment.after)
            if forced || (y > 0 && y + block.height > limit) {
                maximum = max(maximum, y)
                column += 1
                y = 0
            }
            placements.append(TWColumnPlacement(column: column, y: y))
            y += block.height
        }
        return TWColumnRun(placements: placements, height: max(maximum, y), columns: column + 1)
    }
    var limit: CGFloat = .infinity
    if fill == .balance {
        // Forced breaks establish a lower bound on the number of required columns.
        let forced =
            blocks.indices.dropFirst().filter {
                blocks[$0].fragment.before || blocks[$0 - 1].fragment.after
            }.count + 1
        let available = max(count, forced)
        var low = blocks.map(\.height).max() ?? 0
        var high = blocks.reduce(0) { $0 + $1.height }
        for _ in 0..<48 {
            let middle = (low + high) / 2
            if distribute(middle).columns <= available { high = middle } else { low = middle }
        }
        limit = high
    }
    if let height { limit = min(limit, max(0, height)) }
    return distribute(limit)
}

/// Multicolumn flow for atomic native blocks. Paragraphs within a child are not split.
/// Supply the desired column gap in points; use the current font size for CSS `normal`.
/// Native child identity, focus and accessibility remain in the original view hierarchy.
public struct TWColumnsLayout: Layout {
    public var count: Int?
    public var columnWidth: CGFloat?
    public var columnGap: CGFloat
    public var fill: TW.ColumnFill

    public init(
        count: Int? = nil, columnWidth: CGFloat? = nil, columnGap: CGFloat,
        fill: TW.ColumnFill = .balance
    ) {
        precondition(count == nil || count! > 0, "Column count must be positive")
        precondition(
            columnWidth == nil || (columnWidth!.isFinite && columnWidth! >= 0),
            "Column width must be finite and nonnegative")
        precondition(columnGap.isFinite && columnGap >= 0, "Column gap must be finite and nonnegative")
        self.count = count
        self.columnWidth = columnWidth
        self.columnGap = columnGap
        self.fill = fill
    }

    private struct Plan {
        var size: CGSize
        var origins: [CGPoint]
        var widths: [CGFloat]
    }
    private func plan(_ proposal: ProposedViewSize, subviews: Subviews) -> Plan {
        let idealCount = count ?? 1
        let proposedWidth = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        let ideal =
            proposedWidth == nil && columnWidth == nil
            ? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0 : 0
        let width = max(
            0, proposedWidth ?? ((columnWidth ?? ideal) * CGFloat(idealCount) + columnGap * CGFloat(idealCount - 1)))
        let geometry = twColumnGeometry(width: width, count: count, preferredWidth: columnWidth, gap: columnGap)
        var origins = Array(repeating: CGPoint.zero, count: subviews.count)
        var widths = Array(repeating: geometry.width, count: subviews.count)
        var y: CGFloat = 0
        var start = 0
        let maximumHeight = proposal.height.flatMap { $0.isFinite ? max(0, $0) : nil }
        func flush(_ end: Int) {
            guard start < end else { return }
            let blocks = (start..<end).map { index in
                TWColumnBlock(
                    height: max(
                        0, subviews[index].sizeThatFits(ProposedViewSize(width: geometry.width, height: nil)).height),
                    fragment: subviews[index].twElementParentLayoutTraits?.columnFragment ?? TWColumnFragment()
                )
            }
            let remaining = maximumHeight.map { max(0, $0 - y) }
            let run = twColumnRun(
                blocks, count: geometry.count, fill: end < subviews.count ? .balance : fill, height: remaining)
            for (offset, position) in run.placements.enumerated() {
                let x = CGFloat(position.column) * (geometry.width + columnGap)
                origins[start + offset] = CGPoint(x: x, y: y + position.y)
            }
            y += run.height
        }
        for index in subviews.indices
        where subviews[index].twElementParentLayoutTraits?.columnFragment.spansAll == true {
            flush(index)
            origins[index] = CGPoint(x: 0, y: y)
            widths[index] = width
            y += max(0, subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
            start = index + 1
        }
        flush(subviews.count)
        return Plan(
            size: CGSize(width: width, height: maximumHeight.map { min(y, $0) } ?? y), origins: origins, widths: widths)
    }
    public func sizeThatFits(proposal: ProposedViewSize, subviews allSubviews: Subviews, cache: inout ()) -> CGSize {
        let subviews = twDisplayedSubviews(allSubviews)
        return plan(proposal, subviews: subviews).size
    }
    public func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews allSubviews: Subviews, cache: inout ()
    ) {
        let subviews = twDisplayedSubviews(allSubviews)
        let result = plan(ProposedViewSize(width: bounds.width, height: proposal.height), subviews: subviews)
        for index in subviews.indices {
            let origin = result.origins[index]
            subviews[index].place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                anchor: .topLeading, proposal: ProposedViewSize(width: result.widths[index], height: nil))
        }
    }
}

#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    extension TW {
        /// Flow an explicit native attributed paragraph through linked, selectable text views.
        /// `tabSize` sets preserved tab stops in `.pre`; omitted values keep native tab settings.
        @MainActor public static func columns(
            _ source: NSAttributedString, count: Int? = nil, columnWidth: CGFloat? = nil,
            columnGap: CGFloat? = nil, fill: ColumnFill = .balance, whitespace: ParagraphWhitespace? = nil,
            fragmentation: ParagraphFragmentation = .init(), fragmentationRanges: [ParagraphFragmentationRange] = [],
            tabSize: TabSize? = nil
        ) -> TWParagraphColumns {
            precondition(count == nil || count! > 0, "Column count must be positive")
            precondition(
                columnWidth == nil || (columnWidth!.isFinite && columnWidth! >= 0),
                "Column width must be finite and nonnegative")
            precondition(
                columnGap == nil || (columnGap!.isFinite && columnGap! >= 0),
                "Column gap must be finite and nonnegative")
            tabSize?.validate()
            let attributed = twParagraphFragmentationSource(source, policy: fragmentation, ranges: fragmentationRanges)
            return TWParagraphColumns(
                source: attributed, count: count, preferredWidth: columnWidth, gap: columnGap,
                fill: fill, whitespace: whitespace, tabSize: tabSize)
        }
    }
#endif
