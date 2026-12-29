import SwiftUI

extension TW {
    public enum Resize: Sendable, Hashable, CaseIterable {
        case none, both, x, y, inline, block
        var horizontal: Bool { self == .both || self == .x || self == .inline }
        var vertical: Bool { self == .both || self == .y || self == .block }
    }
}

@MainActor private final class TWResizeState: ObservableObject {
    @Published var width: CGFloat?
    @Published var height: CGFloat?
    @Published var measured = CGSize.zero
    private var origin: CGSize?

    func drag(_ translation: CGSize, mode: TW.Resize, rtl: Bool, minimum: CGSize, maximum: CGSize) {
        if origin == nil { origin = measured }
        guard let origin else { return }
        if mode.horizontal {
            width = min(maximum.width, max(minimum.width, origin.width + translation.width * (rtl ? -1 : 1)))
        }
        if mode.vertical {
            height = min(maximum.height, max(minimum.height, origin.height + translation.height))
        }
    }
    func end() { origin = nil }
    func adjust(horizontal: Bool, amount: CGFloat, minimum: CGSize, maximum: CGSize) {
        if horizontal {
            width = min(maximum.width, max(minimum.width, measured.width + amount))
        } else {
            height = min(maximum.height, max(minimum.height, measured.height + amount))
        }
    }
}

private struct TWResizeGrip: Shape {
    let rtl: Bool
    func path(in rect: CGRect) -> Path {
        Path { path in
            for inset: CGFloat in [4, 8, 12] {
                let first = CGPoint(x: rtl ? rect.minX + inset : rect.maxX - inset, y: rect.maxY - 2)
                let last = CGPoint(x: rtl ? rect.minX + 2 : rect.maxX - 2, y: rect.maxY - inset)
                path.move(to: first)
                path.addLine(to: last)
            }
        }
    }
}

private protocol TWResizeSource: TWSizingSource {
    func twUnresizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView
}

// Declaration forwarding removes only resize wrappers. Native modifiers retain
// their existing sizing behavior, and descendant view bodies are never inspected.
private struct TWResizeStripped<Source: TWResizeSource>: View, TWSizingSource {
    var source: Source
    var twSizeOptions: TWSizeOptions { source.twSizeOptions }
    var twNativeSizingInsets: TWNativeSizingInsets { source.twNativeSizingInsets }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        source.twUnresizedContent(options, metadata: metadata, context: context, theme: theme)
    }
    var body: some View { TWNativeSizingRoot(source: self) }
}

extension ModifiedContent: TWResizeSource where Content: TWResizeSource, Modifier: ViewModifier {
    fileprivate func twUnresizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        TWResizeStripped(source: content).modifier(modifier)
            .twSizedContent(options, metadata: metadata, context: context, theme: theme)
    }
}
extension TWPreferredSize: TWResizeSource where Content: TWResizeSource {
    fileprivate func twUnresizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        content.twUnresizedContent(options, metadata: metadata, context: context, theme: theme)
    }
}

private struct TWResizeDeclaration<Base: View>: View, TWSizingSource, TWResizeSource {
    var base: Base
    let mode: TW.Resize
    let minimum: CGSize, maximum: CGSize
    var twSizeOptions: TWSizeOptions { (base as? any TWSizingSource)?.twSizeOptions ?? TWSizeOptions() }
    var twNativeSizingInsets: TWNativeSizingInsets {
        (base as? any TWSizingSource)?.twNativeSizingInsets ?? TWNativeSizingInsets()
    }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        AnyView(
            TWResizeRenderer(
                base: TWResizeStripped(source: self), mode: mode,
                minimum: minimum, maximum: maximum, options: options, metadata: metadata, context: context, theme: theme
            ))
    }
    func twUnresizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        if let source = base as? any TWResizeSource {
            return source.twUnresizedContent(options, metadata: metadata, context: context, theme: theme)
        }
        return TWPreferredSize(content: base, options: TWSizeOptions())
            .twSizedContent(options, metadata: metadata, context: context, theme: theme)
    }
    var body: some View { TWNativeSizingRoot(source: self) }
}

extension TWResizeStripped: TWPaddingSource {
    var twHasPadding: Bool { (source as? any TWPaddingSource)?.twHasPadding == true }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.source = twPaddingAppending(source, values)
        return copy
    }
}
extension TWResizeDeclaration: TWPaddingSource {
    var twHasPadding: Bool { (base as? any TWPaddingSource)?.twHasPadding == true }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.base = twPaddingAppending(base, values)
        return copy
    }
}
extension TWPadding: TWResizeSource where Content: TWResizeSource {
    fileprivate func twUnresizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        var stripped = TWPadding<TWResizeStripped<Content>>(
            content: TWResizeStripped(source: content), edges: edges, length: length)
        stripped.later = later
        stripped.paddingID = paddingID
        stripped.laterElementRecords = laterElementRecords
        stripped.selectsOwnPadding = selectsOwnPadding
        return stripped.twSizedContent(options, metadata: metadata, context: context, theme: theme)
    }
}

private struct TWResizeRenderer<Base: View>: View {
    let base: Base
    let mode: TW.Resize
    let minimum: CGSize, maximum: CGSize
    let options: TWResolvedSizeOptions
    let metadata: TWResolvedSizeOptions
    let context: TWPreferredSizeContext
    let theme: TW.Theme
    @Environment(\.layoutDirection) private var direction
    @StateObject private var state = TWResizeState()
    @GestureState private var dragging = false

    private var low: CGSize {
        let pending = options.pendingPaddingFields
        guard !pending.intersection([.minWidth, .minHeight]).isEmpty else {
            return CGSize(
                width: max(minimum.width, options.minWidth ?? 0), height: max(minimum.height, options.minHeight ?? 0))
        }
        let traits = context.bounds
        return CGSize(
            width: max(
                minimum.width,
                pending.contains(.minWidth) ? traits.minWidth ?? options.minWidth ?? 0 : options.minWidth ?? 0),
            height: max(
                minimum.height,
                pending.contains(.minHeight) ? traits.minHeight ?? options.minHeight ?? 0 : options.minHeight ?? 0))
    }
    private var high: CGSize {
        let pending = options.pendingPaddingFields
        guard !pending.intersection([.maxWidth, .maxHeight]).isEmpty else {
            return CGSize(
                width: max(low.width, min(maximum.width, options.maxWidth ?? .infinity)),
                height: max(low.height, min(maximum.height, options.maxHeight ?? .infinity)))
        }
        let traits = context.bounds
        return CGSize(
            width: max(
                low.width,
                min(
                    maximum.width,
                    pending.contains(.maxWidth)
                        ? traits.maxWidth ?? options.maxWidth ?? .infinity : options.maxWidth ?? .infinity)),
            height: max(
                low.height,
                min(
                    maximum.height,
                    pending.contains(.maxHeight)
                        ? traits.maxHeight ?? options.maxHeight ?? .infinity : options.maxHeight ?? .infinity)))
    }
    private var resolved: TWResolvedSizeOptions {
        var value = options
        var axes: Axis.Set = []
        if let width = state.width {
            axes.insert(.horizontal)
            value.deferredPadding = twClearingPaddingInsets(value.deferredPadding, fields: .width)
            value.width = min(high.width, max(low.width, width))
            value.widthFraction = nil
            value.widthMaxContent = false
            value.widthInset += value.widthFractionInset
            value.widthFractionInset = 0
        }
        if let height = state.height {
            axes.insert(.vertical)
            value.deferredPadding = twClearingPaddingInsets(value.deferredPadding, fields: .height)
            value.height = min(high.height, max(low.height, height))
            value.heightFraction = nil
            value.heightMaxContent = false
            value.heightInset += value.heightFractionInset
            value.heightFractionInset = 0
        }
        value.resizeAxes = axes
        return value
    }
    private var resolvedMetadata: TWResolvedSizeOptions {
        var value = metadata
        if state.width != nil {
            value.deferredPadding = twClearingPaddingInsets(value.deferredPadding, fields: .width)
            value.width = resolved.width.map { $0 + resolved.widthInset }
            value.widthFraction = nil
            value.widthMaxContent = false
        }
        if state.height != nil {
            value.deferredPadding = twClearingPaddingInsets(value.deferredPadding, fields: .height)
            value.height = resolved.height.map { $0 + resolved.heightInset }
            value.heightFraction = nil
            value.heightMaxContent = false
        }
        return value
    }
    var body: some View {
        let value = resolved
        TWPreferredSize(content: base, options: TWSizeOptions())
            .twSizedContent(value, metadata: resolvedMetadata, context: context, theme: theme)
            .background {
                GeometryReader { proxy in
                    Color.clear.onAppear { state.measured = proxy.size }
                        .onChange(of: proxy.size) { _, size in if state.measured != size { state.measured = size } }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
            .overlay(alignment: .bottomTrailing) {
                if mode != .none { handle.id(mode) }
            }
            .onChange(of: mode) { _, _ in state.end() }
            .onChange(of: dragging) { _, active in if !active { state.end() } }
    }
    @ViewBuilder
    private var handleTarget: some View {
        let base = grip.frame(width: 16, height: 16).contentShape(Rectangle())
        #if os(tvOS)
            base
        #else
            base.gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .updating($dragging) { _, active, _ in active = true }
                    .onChanged {
                        state.drag(
                            $0.translation, mode: mode, rtl: direction == .rightToLeft, minimum: low, maximum: high)
                    }
                    .onEnded { _ in state.end() })
        #endif
    }
    private var handle: some View {
        handleTarget
            .accessibilityElement()
            .accessibilityLabel("Resize")
            .accessibilityValue("\(Int(state.measured.width)) by \(Int(state.measured.height))")
            .accessibilityActions {
                if mode.horizontal {
                    Button("Increase width") { state.adjust(horizontal: true, amount: 10, minimum: low, maximum: high) }
                    Button("Decrease width") {
                        state.adjust(horizontal: true, amount: -10, minimum: low, maximum: high)
                    }
                }
                if mode.vertical {
                    Button("Increase height") {
                        state.adjust(horizontal: false, amount: 10, minimum: low, maximum: high)
                    }
                    Button("Decrease height") {
                        state.adjust(horizontal: false, amount: -10, minimum: low, maximum: high)
                    }
                }
            }
    }
    private var grip: some View {
        TWResizeGrip(rtl: direction == .rightToLeft).stroke(.secondary, lineWidth: 1)
    }
}

extension View {
    /// Adds a corner resize grip, retaining user sizes when the mode changes.
    /// Inline and block follow native horizontal text flow. Dimensions are in points;
    /// native fixed frames retain their own layout constraints. Bounds limit user
    /// resizing; an untouched axis keeps its native authored layout.
    public func resize(
        _ mode: TW.Resize = .both, minSize: CGSize = .zero,
        maxSize: CGSize = CGSize(width: CGFloat.infinity, height: CGFloat.infinity)
    ) -> some View {
        precondition(
            minSize.width.isFinite && minSize.height.isFinite && minSize.width >= 0 && minSize.height >= 0
                && maxSize.width >= 0 && maxSize.height >= 0,
            "Resize limits must be nonnegative; minimum dimensions must be finite")
        return TWResizeDeclaration(base: self, mode: mode, minimum: minSize, maximum: maxSize)
    }
}

extension TWResizeDeclaration: TWCornerDeclarationSource {
    var twCornerDeclarations: [TWCornerDeclaration] {
        (base as? any TWCornerDeclarationSource)?.twCornerDeclarations ?? []
    }
    var twHasCornerOwner: Bool { (base as? any TWCornerDeclarationSource)?.twHasCornerOwner == true }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self {
        var copy = self
        if let source = base as? any TWCornerDeclarationSource,
            let original = source.twApplyingCornerDeclarations(declarations) as? Base
        {
            copy.base = original
        }
        return copy
    }
}
extension TWResizeDeclaration: TWNativeCornerProjectionSource where Base: TWNativeCornerProjectionSource {
    func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> TWResizeDeclaration<
        Base.ProjectedCornerContent
    > {
        TWResizeDeclaration<Base.ProjectedCornerContent>(
            base: base.twProjectNativeCorners(declarations), mode: mode,
            minimum: minimum, maximum: maximum)
    }
}
private struct TWCornerUnresizedProjection<Content: TWResizeSource>: View {
    @Environment(\.layoutDirection) private var direction
    let source: TWCornerProjection<Content>
    let options: TWResolvedSizeOptions
    let metadata: TWResolvedSizeOptions
    let context: TWPreferredSizeContext
    let theme: TW.Theme
    init(
        source: TWCornerProjection<Content>, options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) {
        self.source = source
        self.options = options
        self.metadata = metadata
        self.context = context
        self.theme = theme
    }
    var body: some View {
        let projected = source.twResolvedNativeSource(direction)
        guard let native = projected as? any TWResizeSource else {
            preconditionFailure("A corner projection must retain its native resize source")
        }
        return native.twUnresizedContent(options, metadata: metadata, context: context, theme: theme)
            .modifier(source.twNativeCornerModifier(source.twResolvedCornerDeclarations(direction)))
    }

}
extension TWCornerProjection: TWResizeSource where Content: TWResizeSource {
    fileprivate func twUnresizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        AnyView(
            TWCornerUnresizedProjection(
                source: self, options: options, metadata: metadata, context: context, theme: theme))
    }
}

extension TWOpacityDeclaration: TWResizeSource where Content: TWResizeSource {
    fileprivate func twUnresizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        guard let native = twNativeDeclarationContent as? any TWResizeSource else {
            preconditionFailure("A visual declaration must retain its admitted native resize source")
        }
        return native.twUnresizedContent(options, metadata: metadata, context: context, theme: theme)
    }
}
extension TWVisibilityDeclaration: TWResizeSource where Content: TWResizeSource {
    fileprivate func twUnresizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        guard let native = twNativeDeclarationContent as? any TWResizeSource else {
            preconditionFailure("A visual declaration must retain its admitted native resize source")
        }
        return native.twUnresizedContent(options, metadata: metadata, context: context, theme: theme)
    }
}
extension TWTextColorDeclaration: TWResizeSource where Content: TWResizeSource {
    fileprivate func twUnresizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        guard let native = twNativeDeclarationContent as? any TWResizeSource else {
            preconditionFailure("A visual declaration must retain its admitted native resize source")
        }
        return native.twUnresizedContent(options, metadata: metadata, context: context, theme: theme)
    }
}

extension TWResizeStripped: TWElementDeclarationSource {
    var twHasElementScope: Bool { (source as? any TWElementDeclarationSource)?.twHasElementScope == true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.source = twElementAppending(source, records)
        return copy
    }
}

extension TWResizeDeclaration: TWElementDeclarationSource {
    var twHasElementScope: Bool { (base as? any TWElementDeclarationSource)?.twHasElementScope == true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.base = twElementAppending(base, records)
        return copy
    }
}
