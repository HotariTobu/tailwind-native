#if os(macOS)
import AppKit
import SwiftUI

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
    private let lineGeometry = TWNativeParagraphLineGeometry()
    private(set) var textViews: [TWNativeParagraphTextView] = []
    private var containers: [NSTextContainer] = []
    var count: Int?
    var preferredWidth: CGFloat?
    var gap: CGFloat = 0
    var fill: TW.ColumnFill = .balance
    var rightToLeft = false
    var committedPlan: TWNativeParagraphPlan?
    var displayScale: CGFloat = 1
    var floatExclusionRects: [CGRect]?
    private var floatPaths: [ObjectIdentifier: [NSBezierPath]] = [:]
    var selectable = true
    weak var textDelegate: (any NSTextViewDelegate)? {
        didSet { for view in textViews { view.delegate = textDelegate } }
    }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        storage.addLayoutManager(manager)
        manager.typesetter = TWNativeParagraphTypesetter(geometry: lineGeometry)
        manager.delegate = lineGeometry
    }
    required init?(coder: NSCoder) { return nil }

    private struct SelectionState {
        let owner: TWNativeParagraphTextView
        let ranges: [NSValue]
        let affinity: NSSelectionAffinity
    }
    private var pendingSelection: SelectionState?
    private func selectionState() -> SelectionState? {
        guard let owner = textViews.first(where: { $0 === window?.firstResponder }) ?? textViews.first else { return nil }
        return SelectionState(owner: owner, ranges: owner.selectedRanges, affinity: owner.selectionAffinity)
    }
    private func restoreSelection(_ selection: SelectionState?) {
        guard let selection,
            let owner = textViews.first(where: { $0 === selection.owner }) ?? textViews.first
        else { return }
        let clamped = selection.ranges.map { value in
            let range = value.rangeValue
            let location = min(range.location, storage.length)
            return NSRange(location: location, length: min(range.length, storage.length - location))
        }
        let nonempty = clamped.filter { $0.length > 0 }
        let ranges = nonempty.isEmpty ? [clamped.first ?? NSRange(location: 0, length: 0)] : nonempty
        owner.setSelectedRanges(ranges.map { NSValue(range: $0) }, affinity: selection.affinity, stillSelecting: false)
    }

    func update(source: NSAttributedString, font: NSFont, foreground: NSColor = .labelColor) {
        let attributed = twNativeParagraphSource(source, font: font, foreground: foreground)
        if !storage.isEqual(to: attributed) {
            if pendingSelection == nil { pendingSelection = selectionState() }
            storage.setAttributedString(attributed)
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
        let selection = pendingSelection ?? selectionState()
        while textViews.count > result.columnCount {
            let focused = textViews.firstIndex { $0 === window?.firstResponder }
            let index = textViews.indices.reversed().first { $0 != focused } ?? textViews.count - 1
            let removed = textViews.remove(at: index)
            if removed === window?.firstResponder { window?.makeFirstResponder(nil) }
            removed.removeFromSuperview()
            floatPaths.removeValue(forKey: ObjectIdentifier(containers[index]))
            manager.removeTextContainer(at: index)
            containers.remove(at: index)
        }
        // Size existing containers before registering new ones. A native text-view
        // initializer or selection update can synchronously request linked layout.
        for index in containers.indices {
            containers[index].widthTracksTextView = false
            containers[index].heightTracksTextView = false
            containers[index].size = CGSize(width: max(1, result.columnWidth), height: result.columnHeights[index])
        }
        while textViews.count < result.columnCount {
            let index = textViews.count
            let size = CGSize(width: max(1, result.columnWidth), height: result.columnHeights[index])
            let frame = result.pixelColumnFrame(index, gap: gap, rightToLeft: rightToLeft, displayScale: displayScale)
                .offsetBy(dx: -physical.minX, dy: -physical.minY)
            let container = NSTextContainer(size: size)
            container.lineFragmentPadding = 0
            container.widthTracksTextView = false
            container.heightTracksTextView = false
            manager.addTextContainer(container)
            let view = TWNativeParagraphTextView(frame: frame, textContainer: container)
            view.drawsBackground = false
            view.delegate = textDelegate
            view.isEditable = false
            view.isSelectable = selectable
            view.textContainerInset = .zero
            view.isHorizontallyResizable = false
            view.isVerticallyResizable = false
            container.widthTracksTextView = false
            container.heightTracksTextView = false
            container.size = size
            addSubview(view)
            textViews.append(view)
            containers.append(container)
        }
        for index in textViews.indices {
            containers[index].size = CGSize(width: max(1, result.columnWidth), height: result.columnHeights[index])
            if let floatExclusionRects {
                let container = containers[index]
                let key = ObjectIdentifier(container)
                let previous = floatPaths[key] ?? []
                let foreign = container.exclusionPaths.filter { path in !previous.contains { $0 === path } }
                let logical = CGRect(origin: .zero, size: container.size)
                let paths: [NSBezierPath] = index == 0 ? floatExclusionRects.compactMap { rect in
                    let clipped = rect.intersection(logical)
                    return clipped.isEmpty ? nil : NSBezierPath(rect: clipped)
                } : []
                container.exclusionPaths = foreign + paths
                floatPaths[key] = Array(container.exclusionPaths.suffix(paths.count))
            }
            textViews[index].isSelectable = selectable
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
        restoreSelection(selection)
        pendingSelection = nil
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
    @Environment(\.multilineTextAlignment) private var alignment
    @Environment(\.lineHeight) private var lineHeight
    @StateObject private var defaults = TWNativeParagraphDefaults()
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
        let paragraph = defaults.resolve(font: nativeFont, height: lineHeight, alignment: alignment, direction: direction)
        let attributed = twNativeParagraphSource(source, font: nativeFont, foreground: foreground,
            paragraph: paragraph, modernLineHeight: lineHeight != nil)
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
