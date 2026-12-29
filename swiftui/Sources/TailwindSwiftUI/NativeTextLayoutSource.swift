import SwiftUI

// These SDK types expose the original root and content as public values. The
// stored Layout itself is neither inspected nor rebuilt.
protocol TWNativeSingleTextLayoutRoot: _VariadicView.ViewRoot {}
extension _LayoutRoot: TWNativeSingleTextLayoutRoot {}

extension _VariadicView.Tree: TWSizingSource where Root: TWNativeSingleTextLayoutRoot, Content == Text {
    var twSizeOptions: TWSizeOptions { TWSizeOptions() }

    func twNativeIntrinsicContent(_ source: TWResolvedTextIntrinsicSource?) -> AnyView {
        AnyView(
            _VariadicView.Tree(root) {
                TWPreferredSize(
                    content: TWNativeSizingRoot(source: content, capturesIntrinsicText: true),
                    options: TWSizeOptions(), intrinsicSource: source)
            })
    }

    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        let captures = options.capturesIntrinsicText || options.intrinsicSourceOverride != nil
        let native = captures ? twNativeIntrinsicContent(options.intrinsicSourceOverride) : AnyView(self)
        var resolved = options
        if captures {
            // The source already belongs to the Text below the original Layout,
            // not to a second copy around its native sizing response.
            resolved.intrinsicSourceOverride = nil
            resolved.capturesIntrinsicText = true
        }
        return TWPreferredSize(content: native, options: TWSizeOptions())
            .twSizedContent(resolved, metadata: metadata, context: context, theme: theme)
    }

    func twSizedGridContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell
    ) -> AnyView {
        let native = twNativeIntrinsicContent(cell.intrinsicSource ?? options.intrinsicSourceOverride)
        var outer = cell
        outer.intrinsicSource = nil
        var resolved = options
        resolved.intrinsicSourceOverride = nil
        resolved.capturesIntrinsicText = true
        return TWPreferredSize(
            content: twGridItemNativeContent(native, cell: outer, sourceAware: true), options: TWSizeOptions()
        )
        .twSizedContent(resolved, metadata: metadata, context: context, theme: theme)
    }
}
extension _VariadicView.Tree: TWTextIntrinsicSource where Root: TWNativeSingleTextLayoutRoot, Content == Text {}
