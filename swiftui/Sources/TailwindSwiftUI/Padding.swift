import SwiftUI

struct TWPaddingInsetFields: OptionSet, Sendable {
    let rawValue: UInt8
    static let width = Self(rawValue: 1), height = Self(rawValue: 2)
    static let minWidth = Self(rawValue: 4), maxWidth = Self(rawValue: 8)
    static let minHeight = Self(rawValue: 16), maxHeight = Self(rawValue: 32)
    static let all: Self = [.width, .height, .minWidth, .maxWidth, .minHeight, .maxHeight]
    static func declared(_ options: TWSizeOptions) -> Self {
        var fields: Self = []
        if options.width != nil || options.widthFraction != nil { fields.insert(.width) }
        if options.height != nil || options.heightFraction != nil { fields.insert(.height) }
        if options.minWidth != nil { fields.insert(.minWidth) }
        if options.maxWidth != nil { fields.insert(.maxWidth) }
        if options.minHeight != nil { fields.insert(.minHeight) }
        if options.maxHeight != nil { fields.insert(.maxHeight) }
        return fields
    }
}
struct TWDeferredPaddingInset: Sendable {
    let id: UUID
    var fields: TWPaddingInsetFields
}
func twMergingPaddingInsets(_ first: [TWDeferredPaddingInset], _ second: [TWDeferredPaddingInset])
    -> [TWDeferredPaddingInset]
{
    var result = first
    for entry in second where !entry.fields.isEmpty {
        if let index = result.firstIndex(where: { $0.id == entry.id }) {
            result[index].fields.formUnion(entry.fields)
        } else {
            result.append(entry)
        }
    }
    return result
}
func twClearingPaddingInsets(_ entries: [TWDeferredPaddingInset], fields: TWPaddingInsetFields)
    -> [TWDeferredPaddingInset]
{
    entries.compactMap { entry in
        let remaining = entry.fields.subtracting(fields)
        return remaining.isEmpty ? nil : TWDeferredPaddingInset(id: entry.id, fields: remaining)
    }
}
extension TWResolvedSizeOptions {
    var pendingPaddingFields: TWPaddingInsetFields { deferredPadding.reduce([]) { $0.union($1.fields) } }
    func resolvingPadding(_ id: UUID, insets: EdgeInsets) -> Self {
        guard let pending = deferredPadding.first(where: { $0.id == id }) else { return self }
        let horizontal = insets.leading + insets.trailing
        let vertical = insets.top + insets.bottom
        var value = self
        value.deferredPadding.removeAll { $0.id == id }
        if pending.fields.contains(.width) {
            value.width = width.map { $0 + horizontal }
            value.widthMinContentMinimum = widthMinContentMinimum.map { $0 + horizontal }
            if widthFraction != nil {
                value.widthFractionInset += horizontal
                value.widthInset -= horizontal
            }
        }
        if pending.fields.contains(.height) {
            value.height = height.map { $0 + vertical }
            if heightFraction != nil {
                value.heightFractionInset += vertical
                value.heightInset -= vertical
            }
        }
        if pending.fields.contains(.minWidth) { value.minWidth = minWidth.map { $0 + horizontal } }
        if pending.fields.contains(.maxWidth) { value.maxWidth = maxWidth.map { $0 + horizontal } }
        if pending.fields.contains(.minHeight) { value.minHeight = minHeight.map { $0 + vertical } }
        if pending.fields.contains(.maxHeight) { value.maxHeight = maxHeight.map { $0 + vertical } }
        return value
    }
}

enum TWPaddingSide: Hashable, Sendable { case top, bottom, left, right }
struct TWResolvedPadding {
    let side: TWPaddingSide
    let value: CGFloat
    var selectedByTransition = false
}

enum TWPaddingLength {
    case points(CGFloat)
    case theme(TW.ThemeLength)
    func resolved(_ theme: TW.Theme) -> CGFloat {
        switch self {
        case .points(let value): value
        case .theme(let token): CGFloat(theme.length(token))
        }
    }
}
enum TWPaddingEdges {
    case logical(Edge.Set)
    case physical(left: Bool)
    fileprivate func resolved(_ value: CGFloat, direction: LayoutDirection) -> [TWResolvedPadding] {
        switch self {
        case .physical(let left): return [TWResolvedPadding(side: left ? .left : .right, value: value)]
        case .logical(let edges):
            var result: [TWResolvedPadding] = []
            if edges.contains(.top) { result.append(TWResolvedPadding(side: .top, value: value)) }
            if edges.contains(.bottom) { result.append(TWResolvedPadding(side: .bottom, value: value)) }
            if edges.contains(.leading) {
                result.append(TWResolvedPadding(side: direction == .leftToRight ? .left : .right, value: value))
            }
            if edges.contains(.trailing) {
                result.append(TWResolvedPadding(side: direction == .leftToRight ? .right : .left, value: value))
            }
            return result
        }
    }
}

/// Only authored wrappers participate. An opaque child body starts a different element.
protocol TWPaddingSource: View {
    var twHasPadding: Bool { get }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self
}
@MainActor func twPaddingAppending<V: View>(_ view: V, _ values: [TWResolvedPadding]) -> V {
    guard let source = view as? any TWPaddingSource, source.twHasPadding else { return view }
    // The Self-returning witness retains the original concrete view type.
    return source.twAppendingPadding(values) as! V
}
extension ModifiedContent: TWPaddingSource where Content: View, Modifier: ViewModifier {
    var twHasPadding: Bool { (content as? any TWPaddingSource)?.twHasPadding == true }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.content = twPaddingAppending(content, values)
        return copy
    }
}
extension TWPreferredSize: TWPaddingSource {
    var twHasPadding: Bool { (content as? any TWPaddingSource)?.twHasPadding == true }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.content = twPaddingAppending(content, values)
        return copy
    }
}

/// A caller's hard frame can sit beneath several owned padding declarations.
/// Find it through known modifiers while leaving the original value intact.
private protocol TWPaddingResizeBoundary: View {
    var twPaddingWrapsNativeFixedFrame: Bool { get }
}
extension ModifiedContent: TWPaddingResizeBoundary where Content: View, Modifier: ViewModifier {
    fileprivate var twPaddingWrapsNativeFixedFrame: Bool {
        twIsNativeFixedFrameModifier(Modifier.self)
            || (content as? any TWPaddingResizeBoundary)?.twPaddingWrapsNativeFixedFrame == true
    }
}
extension TWPadding: TWPaddingResizeBoundary {
    fileprivate var twPaddingWrapsNativeFixedFrame: Bool {
        (content as? any TWPaddingResizeBoundary)?.twPaddingWrapsNativeFixedFrame == true
    }
}

struct TWPadding<Content: View>: View, TWPaddingSource, TWSizingSource {
    var content: Content
    var laterElementRecords: [TWResolvedElementRecord] = []
    var selectsOwnPadding = false
    @Environment(\.twTheme) private var elementTheme
    @Environment(\.layoutDirection) private var elementDirection
    var paddingID = UUID()
    let edges: TWPaddingEdges
    let length: TWPaddingLength
    var later: [TWResolvedPadding] = []
    private var first: Bool { (content as? any TWPaddingSource)?.twHasPadding != true }
    init(content: Content, edges: Edge.Set, value: CGFloat) {
        self.content = content
        self.edges = .logical(edges)
        length = .points(value)
    }
    init(content: Content, edges: TWPaddingEdges, length: TWPaddingLength) {
        self.content = content
        self.edges = edges
        self.length = length
    }
    var twHasPadding: Bool { true }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        // A transform can introduce a declaration around an already-updated base.
        // Its new inner declarations still precede the stored outer overrides.
        copy.later = values + later
        return copy
    }
    var body: some View {
        let own = edges.resolved(length.resolved(elementTheme), direction: elementDirection).map { value in
            var value = value
            value.selectedByTransition = selectsOwnPadding
            return value
        }
        TWElementDeclaration(
            content: content,
            own: [.padding(own + later)], later: laterElementRecords)
    }
    var twNativeSizingInsets: TWNativeSizingInsets {
        (content as? any TWSizingSource)?.twNativeSizingInsets ?? TWNativeSizingInsets()
    }
    var twSizeOptions: TWSizeOptions {
        (content as? any TWSizingSource)?.twSizeOptions ?? TWSizeOptions()
    }
    func twNativeIntrinsicContent(_ source: TWResolvedTextIntrinsicSource?) -> AnyView {
        twNativeTextIntrinsicContent(self, source: source)
    }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        if options.resizeAxes != nil && twPaddingWrapsNativeFixedFrame {
            // Keep Resize outside the fixed frame. The owned padding still
            // resolves through its original canonical element inside it.
            return twNativeSizeBoundaryContent(self, options: options, metadata: metadata, context: context)
        }
        return AnyView(
            twElementAppending(
                self,
                [
                    .sizingTransport(
                        TWElementSizingTransport(
                            context: context,
                            capturesIntrinsicText: options.capturesIntrinsicText,
                            intrinsicSource: options.intrinsicSourceOverride,
                            runtimeResize: options.runtimeResize))
                ]))
    }
    func twSizedGridContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell
    ) -> AnyView {
        var cell = cell
        if cell.stretchWidth, metadata.maxWidth != nil, content is any TWTextIntrinsicSource {
            cell.ownedInlineStretchContext = context
        }
        return twGridItemNativeContent(
            twElementAppending(
                self,
                [
                    .sizingTransport(
                        TWElementSizingTransport(
                            context: context,
                            capturesIntrinsicText: options.capturesIntrinsicText,
                            intrinsicSource: cell.intrinsicSource ?? options.intrinsicSourceOverride))
                ]), cell: cell)
    }
}
extension TWPadding: TWTextIntrinsicSource where Content: TWTextIntrinsicSource {}
extension TWPadding: TWNativeSpacerSource where Content: TWNativeSpacerSource {}
extension TWPadding: TWForEachSizingRoot where Content: TWForEachSizingRoot {
    // Match native padding: it is a layout boundary, not a per-row projection.
    static var twCanProjectForEachSizing: Bool { false }
    func twProjectForEachSizing(_ token: UUID) -> Self {
        var copy = self
        copy.content = content.twProjectForEachSizing(token)
        return copy
    }
}

private struct TWPaddingIntrinsic { let source: TWResolvedTextIntrinsicSource? }

private struct TWPaddingSizing {
    let options: TWResolvedSizeOptions
    let metadata: TWResolvedSizeOptions
    let context: TWPreferredSizeContext
    let theme: TW.Theme
    var cell: TWGridCell? = nil
}

func twPaddingInsets(_ declarations: [TWResolvedPadding], direction: LayoutDirection) -> EdgeInsets {
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    var left: CGFloat = 0
    var right: CGFloat = 0
    for declaration in declarations {
        switch declaration.side {
        case .top: top = declaration.value
        case .bottom: bottom = declaration.value
        case .left: left = declaration.value
        case .right: right = declaration.value
        }
    }
    return EdgeInsets(
        top: top, leading: direction == .leftToRight ? left : right,
        bottom: bottom, trailing: direction == .leftToRight ? right : left)
}

private struct TWPaddingRender<Content: View>: View {
    let content: Content
    let edges: TWPaddingEdges
    let length: TWPaddingLength
    let first: Bool
    let paddingID: UUID
    let later: [TWResolvedPadding]
    var intrinsic: TWPaddingIntrinsic? = nil
    var sizing: TWPaddingSizing? = nil
    @Environment(\.twTheme) private var theme
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        // Resolve at this mounted node, then update only the concrete foreground
        // source chain. Native background/overlay branches are never traversed.
        let declarations = edges.resolved(length.resolved(theme), direction: direction) + later
        let insets = first ? twPaddingInsets(declarations, direction: direction) : EdgeInsets()
        let forwarded = first ? content : twPaddingAppending(content, declarations)
        if let intrinsic {
            let child =
                (forwarded as? any TWSizingSource)?.twNativeIntrinsicContent(intrinsic.source)
                ?? twNativeTextIntrinsicContent(forwarded, source: intrinsic.source)
            child.padding(insets)
        } else if let sizing {
            if first {
                let native = forwarded.padding(insets)
                let options = sizing.options.resolvingPadding(paddingID, insets: insets)
                let metadata = sizing.metadata.resolvingPadding(paddingID, insets: insets)
                if let cell = sizing.cell {
                    TWPreferredSize(content: native, options: TWSizeOptions()).twSizedGridContent(
                        options,
                        metadata: metadata, context: sizing.context, theme: sizing.theme, cell: cell)
                } else {
                    TWPreferredSize(content: native, options: TWSizeOptions()).twSizedContent(
                        options,
                        metadata: metadata, context: sizing.context, theme: sizing.theme)
                }
            } else {
                let source = TWPreferredSize(content: forwarded, options: TWSizeOptions())
                if let cell = sizing.cell {
                    source.twSizedGridContent(
                        sizing.options, metadata: sizing.metadata, context: sizing.context,
                        theme: sizing.theme, cell: cell
                    ).padding(insets)
                } else {
                    source.twSizedContent(
                        sizing.options, metadata: sizing.metadata, context: sizing.context,
                        theme: sizing.theme
                    ).padding(insets)
                }
            }
        } else {
            forwarded.padding(insets)
        }
    }
}
