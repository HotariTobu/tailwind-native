#if canImport(AppKit)
import AppKit
import SwiftUI

@MainActor
struct TWNativeParagraphPlan {
    var size: CGSize
    var columnWidth: CGFloat
    var geometryCount: Int
    var columnHeights: [CGFloat]
    var usedRects: [CGRect]
    var columnCount: Int { columnHeights.count }
    func columnRegion(_ index: Int) -> CGRect {
        CGRect(x: 0, y: 0, width: max(1, columnWidth), height: columnHeights[index]).union(usedRects[index])
    }
    func columnFrame(_ index: Int, gap: CGFloat, rightToLeft: Bool) -> CGRect {
        // Anchor the final resolved column exactly: repeated fractional spacing
        // must not create a one-ULP overflow outside the logical content box.
        let atLogicalEdge = index == geometryCount - 1 && size.width >= gap * CGFloat(geometryCount - 1)
        let leading = atLogicalEdge ? size.width - columnWidth : CGFloat(index) * (columnWidth + gap)
        let x = rightToLeft ? (atLogicalEdge ? 0 : size.width - columnWidth - leading) : leading
        return columnRegion(index).offsetBy(dx: x, dy: 0)
    }
    static func enclosingPixels(_ raw: CGRect, displayScale: CGFloat) -> CGRect {
        let minX = floor(raw.minX * displayScale) / displayScale
        let minY = floor(raw.minY * displayScale) / displayScale
        let maxX = ceil(raw.maxX * displayScale) / displayScale
        let maxY = ceil(raw.maxY * displayScale) / displayScale
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
    func pixelColumnFrame(_ index: Int, gap: CGFloat, rightToLeft: Bool, displayScale: CGFloat) -> CGRect {
        Self.enclosingPixels(columnFrame(index, gap: gap, rightToLeft: rightToLeft), displayScale: displayScale)
    }
    func physicalBounds(gap: CGFloat, rightToLeft: Bool, displayScale: CGFloat = 1) -> CGRect {
        let raw = columnHeights.indices.reduce(CGRect(origin: .zero, size: size)) {
            $0.union(columnFrame($1, gap: gap, rightToLeft: rightToLeft))
        }
        return Self.enclosingPixels(raw, displayScale: displayScale)
    }
}

@MainActor
func twNativeParagraphPlan(_ source: NSAttributedString, proposal: ProposedViewSize,
    count: Int?, preferredWidth: CGFloat?, gap: CGFloat, fill: TW.ColumnFill) -> TWNativeParagraphPlan {
    var requiresExtraLine = false
    func layout(width: CGFloat, height: CGFloat, limit: Int) -> (fits: Bool, heights: [CGFloat], height: CGFloat, lineHeight: CGFloat, extraLine: Bool, usedRects: [CGRect]) {
        let storage = NSTextStorage(attributedString: source)
        let manager = NSLayoutManager()
        manager.backgroundLayoutEnabled = false
        storage.addLayoutManager(manager)
        var heights: [CGFloat] = []
        var usedRects: [CGRect] = []
        var usedHeight: CGFloat = 0
        var lineHeight: CGFloat = 0
        var end = 0
        for _ in 0..<max(1, min(limit, source.length + 1)) {
            let container = NSTextContainer(size: CGSize(width: max(1, width), height: max(1, height)))
            container.lineFragmentPadding = 0
            manager.addTextContainer(container)
            manager.ensureLayout(for: container)
            func characters() -> NSRange {
                manager.ensureLayout(for: container)
                return manager.characterRange(forGlyphRange: manager.glyphRange(for: container), actualGlyphRange: nil)
            }
            let range = characters()
            let extraHere = manager.extraLineFragmentTextContainer === container
            guard range.length > 0 || extraHere else { break }
            heights.append(container.size.height)
            var usedRect = manager.usedRect(for: container)
            if extraHere { usedRect = usedRect.union(manager.extraLineFragmentRect) }
            usedRects.append(usedRect)
            usedHeight = max(usedHeight, manager.usedRect(for: container).maxY)
            manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { _, used, _, _, _ in
                lineHeight = max(lineHeight, used.height)
            }
            if extraHere {
                usedHeight = max(usedHeight, manager.extraLineFragmentRect.maxY)
                lineHeight = max(lineHeight, manager.extraLineFragmentRect.height)
            }
            end = NSMaxRange(range)
            if end == source.length && (!requiresExtraLine || manager.extraLineFragmentTextContainer != nil) { break }
        }
        let extra = manager.extraLineFragmentTextContainer != nil
        return (end == source.length && (!requiresExtraLine || extra) && usedHeight <= height,
                heights, usedHeight, lineHeight, extra, usedRects)
    }
    let idealCount = count ?? 1
    let proposedWidth = proposal.width.flatMap { $0.isFinite ? $0 : nil }
    let ideal = proposedWidth == nil && preferredWidth == nil
        ? source.boundingRect(with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude), options: [.usesLineFragmentOrigin]).width : 0
    let width = max(0, proposedWidth
        ?? ((preferredWidth ?? ideal) * CGFloat(idealCount) + gap * CGFloat(idealCount - 1)))
    let geometry = twColumnGeometry(width: width, count: count, preferredWidth: preferredWidth, gap: gap)
    guard source.length > 0 else { return .init(size: CGSize(width: width, height: 0), columnWidth: geometry.width, geometryCount: geometry.count, columnHeights: [], usedRects: []) }
    let full = layout(width: geometry.width, height: CGFloat.greatestFiniteMagnitude, limit: 1)
    requiresExtraLine = full.extraLine
    let maximum = proposal.height.flatMap { $0.isFinite ? max(0, $0) : nil }
    var height = max(1, full.height)
    if fill == .balance {
        var low = max(1, full.lineHeight)
        var high = max(height, low)
        for _ in 0..<24 {
            let middle = (low + high) / 2
            if layout(width: geometry.width, height: middle, limit: geometry.count).fits { high = middle }
            else { low = middle }
        }
        height = ceil(high)
    }
    if let maximum { height = min(height, maximum) }
    let flow = layout(width: geometry.width, height: max(1, height), limit: source.length + 1)
    return .init(size: CGSize(width: width, height: height), columnWidth: geometry.width, geometryCount: geometry.count, columnHeights: flow.heights, usedRects: flow.usedRects)
}

@MainActor
private func twNativeParagraphSource(_ source: NSAttributedString, font: NSFont, foreground: NSColor) -> NSAttributedString {
    let attributed = NSMutableAttributedString(attributedString: source)
    let full = NSRange(location: 0, length: source.length)
    source.enumerateAttribute(.font, in: full) { value, range, _ in
        if value == nil { attributed.addAttribute(.font, value: font, range: range) }
    }
    source.enumerateAttribute(.foregroundColor, in: full) { value, range, _ in
        if value == nil { attributed.addAttribute(.foregroundColor, value: foreground, range: range) }
    }
    return NSAttributedString(attributedString: attributed)
}

@MainActor
final class TWNativeParagraphTextView: NSTextView {
    var columnOrigin: NSPoint? {
        didSet {
            if oldValue != columnOrigin { invalidateTextContainerOrigin(); needsDisplay = true }
        }
    }
    override var textContainerOrigin: NSPoint {
        let native = super.textContainerOrigin
        return columnOrigin ?? native
    }
}

@MainActor
final class TWNativeParagraphColumnsView: NSView {
    let storage = NSTextStorage()
    let manager = NSLayoutManager()
    private(set) var textViews: [TWNativeParagraphTextView] = []
    private var containers: [NSTextContainer] = []
    var count: Int?
    var preferredWidth: CGFloat?
    var gap: CGFloat = 0
    var fill: TW.ColumnFill = .balance
    var rightToLeft = false
    var committedPlan: TWNativeParagraphPlan?
    var displayScale: CGFloat = 1
    weak var textDelegate: (any NSTextViewDelegate)? {
        didSet { for view in textViews { view.delegate = textDelegate } }
    }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        storage.addLayoutManager(manager)
    }
    required init?(coder: NSCoder) { return nil }

    func update(source: NSAttributedString, font: NSFont, foreground: NSColor = .labelColor) {
        let attributed = twNativeParagraphSource(source, font: font, foreground: foreground)
        let full = NSRange(location: 0, length: source.length)
        if !storage.isEqual(to: attributed) {
            let selection = textViews.first?.selectedRange()
            storage.setAttributedString(attributed)
            if let selection, let first = textViews.first {
                let location = min(selection.location, source.length)
                first.setSelectedRange(NSRange(location: location, length: min(selection.length, source.length - location)))
            }
        }
        needsLayout = true
    }
    func plan(_ proposal: ProposedViewSize) -> TWNativeParagraphPlan {
        twNativeParagraphPlan(storage, proposal: proposal, count: count, preferredWidth: preferredWidth, gap: gap, fill: fill)
    }
    override func layout() {
        super.layout()
        let result = committedPlan ?? plan(ProposedViewSize(width: bounds.width, height: bounds.height))
        let physical = committedPlan.map { $0.physicalBounds(gap: gap, rightToLeft: rightToLeft, displayScale: displayScale) } ?? .zero
        let selection = textViews.first?.selectedRange()
        while textViews.count < result.columnCount {
            let container = NSTextContainer(size: .zero)
            container.lineFragmentPadding = 0
            manager.addTextContainer(container)
            let view = TWNativeParagraphTextView(frame: .zero, textContainer: container)
            view.drawsBackground = false
            view.delegate = textDelegate
            view.isEditable = false
            view.isSelectable = true
            view.textContainerInset = .zero
            view.isHorizontallyResizable = false
            view.isVerticallyResizable = false
            container.widthTracksTextView = false
            container.heightTracksTextView = false
            addSubview(view)
            textViews.append(view)
            containers.append(container)
        }
        while textViews.count > result.columnCount {
            let focused = textViews.firstIndex { $0 === window?.firstResponder }
            let index = textViews.indices.reversed().first { $0 != focused } ?? textViews.count - 1
            let removed = textViews.remove(at: index)
            if removed === window?.firstResponder { window?.makeFirstResponder(nil) }
            removed.removeFromSuperview()
            manager.removeTextContainer(at: index)
            containers.remove(at: index)
        }
        for index in textViews.indices {
            containers[index].size = CGSize(width: max(1, result.columnWidth), height: result.columnHeights[index])
            let region = result.columnRegion(index)
            let raw = result.columnFrame(index, gap: gap, rightToLeft: rightToLeft)
            let projected = result.pixelColumnFrame(index, gap: gap, rightToLeft: rightToLeft, displayScale: displayScale)
            let inset = CGSize(width: raw.minX - projected.minX - region.minX,
                               height: raw.minY - projected.minY - region.minY)
            if textViews[index].textContainerInset != inset { textViews[index].textContainerInset = inset }
            textViews[index].columnOrigin = NSPoint(x: inset.width, y: inset.height)
        }
        if let last = containers.last { manager.ensureLayout(for: last) }
        // Place after native layout, which can initialize a newly linked text
        // view's fitting size. Insets retain the unrounded glyph origin.
        for index in textViews.indices {
            textViews[index].frame = result.pixelColumnFrame(index, gap: gap, rightToLeft: rightToLeft, displayScale: displayScale)
                .offsetBy(dx: -physical.minX, dy: -physical.minY)
        }
        if let selection, let first = textViews.first { first.setSelectedRange(selection) }
    }
}

private struct TWNativeParagraphAdapter: NSViewRepresentable {
    let source: NSAttributedString
    let font: NSFont
    let foreground: NSColor
    let openURL: OpenURLAction
    let count: Int?
    let preferredWidth: CGFloat?
    let gap: CGFloat
    let fill: TW.ColumnFill
    let rightToLeft: Bool
    let plan: TWNativeParagraphPlan
    let displayScale: CGFloat

    final class Coordinator: NSObject, NSTextViewDelegate {
        var openURL: OpenURLAction
        init(openURL: OpenURLAction) { self.openURL = openURL }
        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            guard let url = link as? URL ?? (link as? String).flatMap(URL.init(string:)) else { return false }
            openURL(url)
            return true
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(openURL: openURL) }
    func makeNSView(context: Context) -> TWNativeParagraphColumnsView { .init(frame: .zero) }
    func updateNSView(_ view: TWNativeParagraphColumnsView, context: Context) {
        context.coordinator.openURL = openURL
        view.textDelegate = context.coordinator
        view.count = count; view.preferredWidth = preferredWidth; view.gap = gap
        view.fill = fill; view.rightToLeft = rightToLeft; view.committedPlan = plan; view.displayScale = displayScale
        view.update(source: source, font: font, foreground: foreground)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: TWNativeParagraphColumnsView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
    }
}

final class TWNativeParagraphMeasuringView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private struct TWNativeParagraphMeasurer: NSViewRepresentable {
    let source: NSAttributedString
    let count: Int?
    let preferredWidth: CGFloat?
    let gap: CGFloat
    let fill: TW.ColumnFill

    func makeNSView(context: Context) -> NSView {
        let view = TWNativeParagraphMeasuringView(frame: .zero)
        view.setAccessibilityElement(false)
        view.setAccessibilityChildren([])
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        twNativeParagraphPlan(source, proposal: proposal, count: count, preferredWidth: preferredWidth, gap: gap, fill: fill).size
    }
}

struct TWNativeParagraphContent: View {
    @Environment(\.font) private var font
    @Environment(\.fontResolutionContext) private var fontContext
    @Environment(\.layoutDirection) private var direction
    @Environment(\.self) private var environment
    @Environment(\.openURL) private var openURL
    @Environment(\.twTextColor) private var textColor
    @Environment(\.displayScale) private var displayScale
    @State private var logicalSize: CGSize?
    let source: NSAttributedString
    let count: Int?
    let preferredWidth: CGFloat?
    let gap: CGFloat?
    let fill: TW.ColumnFill

    var body: some View {
        let resolved = (font ?? .body).resolve(in: fontContext)
        let nativeFont = resolved.ctFont as NSFont
        let foreground = NSColor(cgColor: (textColor ?? Color.primary).resolve(in: environment).cgColor)!
        let attributed = twNativeParagraphSource(source, font: nativeFont, foreground: foreground)
        let columnGap = gap ?? resolved.pointSize
        let rightToLeft = direction == .rightToLeft
        let plan = logicalSize.map {
            twNativeParagraphPlan(attributed, proposal: ProposedViewSize($0), count: count,
                                  preferredWidth: preferredWidth, gap: columnGap, fill: fill)
        } ?? TWNativeParagraphPlan(size: .zero, columnWidth: 0, geometryCount: 0, columnHeights: [], usedRects: [])
        let physical = plan.physicalBounds(gap: columnGap, rightToLeft: rightToLeft, displayScale: displayScale)
        TWNativeParagraphMeasurer(source: attributed, count: count, preferredWidth: preferredWidth, gap: columnGap, fill: fill)
            .allowsHitTesting(false)
            .overlay(alignment: rightToLeft ? .topTrailing : .topLeading) {
                TWNativeParagraphAdapter(source: attributed, font: nativeFont, foreground: foreground,
                    openURL: openURL, count: count, preferredWidth: preferredWidth, gap: columnGap,
                    fill: fill, rightToLeft: rightToLeft, plan: plan, displayScale: displayScale)
                    .frame(width: physical.width, height: physical.height)
                    .offset(x: rightToLeft ? -physical.minX : physical.minX, y: physical.minY)
            }
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in
                if logicalSize != size { logicalSize = size }
            }
    }
}
#endif
