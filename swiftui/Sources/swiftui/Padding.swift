import SwiftUI

enum TWPaddingSide { case top, bottom, left, right }
struct TWResolvedPadding {
    let side: TWPaddingSide
    let value: CGFloat
}

enum TWPaddingLength {
    case points(CGFloat), theme(TW.ThemeLength)
    func resolved(_ theme: TW.Theme) -> CGFloat {
        switch self {
        case let .points(value): value
        case let .theme(token): CGFloat(theme.length(token))
        }
    }
}
enum TWPaddingEdges {
    case logical(Edge.Set), physical(left: Bool)
    fileprivate func resolved(_ value: CGFloat, direction: LayoutDirection) -> [TWResolvedPadding] {
        switch self {
        case let .physical(left): return [TWResolvedPadding(side: left ? .left : .right, value: value)]
        case let .logical(edges):
            var result: [TWResolvedPadding] = []
            if edges.contains(.top) { result.append(TWResolvedPadding(side: .top, value: value)) }
            if edges.contains(.bottom) { result.append(TWResolvedPadding(side: .bottom, value: value)) }
            if edges.contains(.leading) { result.append(TWResolvedPadding(side: direction == .leftToRight ? .left : .right, value: value)) }
            if edges.contains(.trailing) { result.append(TWResolvedPadding(side: direction == .leftToRight ? .right : .left, value: value)) }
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

struct TWPadding<Content: View>: View, TWPaddingSource, TWSizingSource {
    var content: Content
    let edges: TWPaddingEdges
    let length: TWPaddingLength
    var later: [TWResolvedPadding] = []
    private var first: Bool { (content as? any TWPaddingSource)?.twHasPadding != true }
    init(content: Content, edges: Edge.Set, value: CGFloat) {
        self.content = content; self.edges = .logical(edges); length = .points(value)
    }
    init(content: Content, edges: TWPaddingEdges, length: TWPaddingLength) {
        self.content = content; self.edges = edges; self.length = length
    }
    var twHasPadding: Bool { true }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        // A transform can introduce a declaration around an already-updated base.
        // Its new inner declarations still precede the stored outer overrides.
        copy.later = values + later
        return copy
    }
    var body: some View { TWPaddingRender(content: content, edges: edges, length: length, first: first, later: later) }
    var twNativeSizingInsets: TWNativeSizingInsets {
        (content as? any TWSizingSource)?.twNativeSizingInsets ?? TWNativeSizingInsets()
    }
    var twSizeOptions: TWSizeOptions { (content as? any TWSizingSource)?.twSizeOptions ?? TWSizeOptions() }
    func twNativeIntrinsicContent(_ source: TWResolvedTextIntrinsicSource?) -> AnyView {
        AnyView(TWPaddingRender(content: content, edges: edges, length: length, first: first, later: later,
            intrinsic: TWPaddingIntrinsic(source: source)))
    }
    func twSizedContent(_ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme) -> AnyView {
        AnyView(TWPaddingRender(content: content, edges: edges, length: length, first: first, later: later,
            sizing: TWPaddingSizing(options: options, metadata: metadata, context: context, theme: theme)))
    }
    func twSizedGridContent(_ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell) -> AnyView {
        AnyView(TWPaddingRender(content: content, edges: edges, length: length, first: first, later: later,
            sizing: TWPaddingSizing(options: options, metadata: metadata, context: context, theme: theme, cell: cell)))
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
        var top: CGFloat = 0, bottom: CGFloat = 0, left: CGFloat = 0, right: CGFloat = 0
        for declaration in declarations {
            switch declaration.side {
            case .top: top = declaration.value
            case .bottom: bottom = declaration.value
            case .left: left = declaration.value
            case .right: right = declaration.value
            }
        }
        return EdgeInsets(top: top, leading: direction == .leftToRight ? left : right,
            bottom: bottom, trailing: direction == .leftToRight ? right : left)
}

private struct TWPaddingRender<Content: View>: View {
    let content: Content
    let edges: TWPaddingEdges
    let length: TWPaddingLength
    let first: Bool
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
            let child = (forwarded as? any TWSizingSource)?.twNativeIntrinsicContent(intrinsic.source)
                ?? twNativeTextIntrinsicContent(forwarded, source: intrinsic.source)
            child.padding(insets)
        } else if let sizing {
            if first {
                let native = forwarded.padding(insets)
                if let cell = sizing.cell {
                    TWPreferredSize(content: native, options: TWSizeOptions()).twSizedGridContent(sizing.options,
                        metadata: sizing.metadata, context: sizing.context, theme: sizing.theme, cell: cell)
                } else {
                    TWPreferredSize(content: native, options: TWSizeOptions()).twSizedContent(sizing.options,
                        metadata: sizing.metadata, context: sizing.context, theme: sizing.theme)
                }
            } else {
                let source = TWPreferredSize(content: forwarded, options: TWSizeOptions())
                if let cell = sizing.cell {
                    source.twSizedGridContent(sizing.options, metadata: sizing.metadata, context: sizing.context,
                        theme: sizing.theme, cell: cell).padding(insets)
                } else {
                    source.twSizedContent(sizing.options, metadata: sizing.metadata, context: sizing.context,
                        theme: sizing.theme).padding(insets)
                }
            }
        } else {
            forwarded.padding(insets)
        }
    }
}
