import SwiftUI

protocol TWOpacityDeclarationSource: View {
    func twNeutralizingOpacityDeclaration() -> Self
}
protocol TWVisibilityDeclarationSource: View {
    func twNeutralizingVisibilityDeclaration() -> Self
}
protocol TWTextColorDeclarationSource: View {
    func twNeutralizingTextColorDeclaration() -> Self
}

struct TWOpacityDeclaration<Content: View>: View, TWOpacityDeclarationSource, TWNativeVisualDeclaration {
    var content: Content
    let value: Double
    private var active = true
    init(content: Content, value: Double) {
        self.content = content
        self.value = value
    }
    func twRebindingCornerContent<New: View>(_ content: New) -> TWOpacityDeclaration<New> {
        var copy = TWOpacityDeclaration<New>(content: content, value: value)
        copy.active = active
        return copy
    }
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self
        copy.active = false
        return copy
    }
    var twNativeDeclarationContent: some View {
        let original =
            (content as? any TWOpacityDeclarationSource)?.twNeutralizingOpacityDeclaration() as? Content ?? content
        return original.opacity(active ? value : 1)
    }
    var body: some View { twNativeDeclarationContent }
}
struct TWVisibilityDeclaration<Content: View>: View, TWVisibilityDeclarationSource, TWNativeVisualDeclaration {
    var content: Content
    let hidden: Bool
    private var active = true
    init(content: Content, hidden: Bool) {
        self.content = content
        self.hidden = hidden
    }
    func twRebindingCornerContent<New: View>(_ content: New) -> TWVisibilityDeclaration<New> {
        var copy = TWVisibilityDeclaration<New>(content: content, hidden: hidden)
        copy.active = active
        return copy
    }
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self
        copy.active = false
        return copy
    }
    var twNativeDeclarationContent: some View {
        let original =
            (content as? any TWVisibilityDeclarationSource)?.twNeutralizingVisibilityDeclaration() as? Content
            ?? content
        let hidden = active && self.hidden
        return original.opacity(hidden ? 0 : 1).allowsHitTesting(!hidden).disabled(hidden)
            .accessibilityHidden(true, isEnabled: hidden)
    }
    var body: some View { twNativeDeclarationContent }
}

private struct TWOptionalTextColorModifier: ViewModifier {
    @Environment(\.twTheme) private var theme
    let paint: TWCornerPaint?
    @ViewBuilder func body(content: Content) -> some View {
        if let paint {
            let color = paint.resolve(theme)
            content.foregroundStyle(color).environment(\.twTextColor, color)
        } else {
            content
        }
    }
}

struct TWTextColorDeclaration<Content: View>: View, TWTextColorDeclarationSource, TWNativeVisualDeclaration {
    var content: Content
    let paint: TWCornerPaint
    private var active = true
    init(content: Content, paint: TWCornerPaint) {
        self.content = content
        self.paint = paint
    }
    func twRebindingCornerContent<New: View>(_ content: New) -> TWTextColorDeclaration<New> {
        var copy = TWTextColorDeclaration<New>(content: content, paint: paint)
        copy.active = active
        return copy
    }
    func twNeutralizingTextColorDeclaration() -> Self {
        var copy = self
        copy.active = false
        return copy
    }
    var twNativeDeclarationContent: some View {
        let original =
            (content as? any TWTextColorDeclarationSource)?.twNeutralizingTextColorDeclaration() as? Content ?? content
        return original.modifier(TWOptionalTextColorModifier(paint: active ? paint : nil))
    }
    var body: some View { twNativeDeclarationContent }
}

extension ModifiedContent: TWOpacityDeclarationSource
where Content: TWOpacityDeclarationSource, Modifier: ViewModifier {
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingOpacityDeclaration()
        return copy
    }
}
extension ModifiedContent: TWVisibilityDeclarationSource
where Content: TWVisibilityDeclarationSource, Modifier: ViewModifier {
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingVisibilityDeclaration()
        return copy
    }
}
extension ModifiedContent: TWTextColorDeclarationSource
where Content: TWTextColorDeclarationSource, Modifier: ViewModifier {
    func twNeutralizingTextColorDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingTextColorDeclaration()
        return copy
    }
}
extension TWElementDeclaration: TWOpacityDeclarationSource where Content: TWOpacityDeclarationSource {
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingOpacityDeclaration()
        return copy
    }
}
extension TWElementDeclaration: TWVisibilityDeclarationSource where Content: TWVisibilityDeclarationSource {
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingVisibilityDeclaration()
        return copy
    }
}
extension TWElementDeclaration: TWTextColorDeclarationSource where Content: TWTextColorDeclarationSource {
    func twNeutralizingTextColorDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingTextColorDeclaration()
        return copy
    }
}
extension TWOpacityDeclaration: TWVisibilityDeclarationSource where Content: TWVisibilityDeclarationSource {
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingVisibilityDeclaration()
        return copy
    }
}
extension TWOpacityDeclaration: TWTextColorDeclarationSource where Content: TWTextColorDeclarationSource {
    func twNeutralizingTextColorDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingTextColorDeclaration()
        return copy
    }
}
extension TWVisibilityDeclaration: TWOpacityDeclarationSource where Content: TWOpacityDeclarationSource {
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingOpacityDeclaration()
        return copy
    }
}
extension TWVisibilityDeclaration: TWTextColorDeclarationSource where Content: TWTextColorDeclarationSource {
    func twNeutralizingTextColorDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingTextColorDeclaration()
        return copy
    }
}
extension TWTextColorDeclaration: TWOpacityDeclarationSource where Content: TWOpacityDeclarationSource {
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingOpacityDeclaration()
        return copy
    }
}
extension TWTextColorDeclaration: TWVisibilityDeclarationSource where Content: TWVisibilityDeclarationSource {
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingVisibilityDeclaration()
        return copy
    }
}
extension TWPreferredSize: TWOpacityDeclarationSource where Content: TWOpacityDeclarationSource {
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingOpacityDeclaration()
        return copy
    }
}
extension TWPreferredSize: TWVisibilityDeclarationSource where Content: TWVisibilityDeclarationSource {
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingVisibilityDeclaration()
        return copy
    }
}
extension TWPreferredSize: TWTextColorDeclarationSource where Content: TWTextColorDeclarationSource {
    func twNeutralizingTextColorDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingTextColorDeclaration()
        return copy
    }
}

// Forward through the exact native declaration chain, preserving its native
// sizing/source boundaries instead of publishing a second context.
protocol TWNativeVisualDeclaration: View {
    associatedtype NativeDeclarationContent: View
    var twNativeDeclarationContent: NativeDeclarationContent { get }
}
extension TWNativeVisualDeclaration where Self: TWSizingSource {
    private var nativeSizingSource: any TWSizingSource {
        guard let source = twNativeDeclarationContent as? any TWSizingSource else {
            preconditionFailure("A native visual declaration must retain its admitted sizing source")
        }
        return source
    }
    var twNativeSizingInsets: TWNativeSizingInsets { nativeSizingSource.twNativeSizingInsets }
    var twSizeOptions: TWSizeOptions { nativeSizingSource.twSizeOptions }
    func twNativeIntrinsicContent(_ source: TWResolvedTextIntrinsicSource?) -> AnyView {
        nativeSizingSource.twNativeIntrinsicContent(source)
    }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        nativeSizingSource.twSizedContent(options, metadata: metadata, context: context, theme: theme)
    }
    func twSizedGridContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell
    ) -> AnyView {
        nativeSizingSource.twSizedGridContent(options, metadata: metadata, context: context, theme: theme, cell: cell)
    }
}
extension TWOpacityDeclaration: TWSizingSource where Content: TWSizingSource {}
extension TWVisibilityDeclaration: TWSizingSource where Content: TWSizingSource {}
extension TWTextColorDeclaration: TWSizingSource where Content: TWSizingSource {}
extension TWOpacityDeclaration: TWTextIntrinsicSource where Content: TWTextIntrinsicSource {}
extension TWVisibilityDeclaration: TWTextIntrinsicSource where Content: TWTextIntrinsicSource {}
extension TWTextColorDeclaration: TWTextIntrinsicSource where Content: TWTextIntrinsicSource {}
extension TWOpacityDeclaration: TWNativeSpacerSource where Content: TWNativeSpacerSource {}
extension TWVisibilityDeclaration: TWNativeSpacerSource where Content: TWNativeSpacerSource {}
extension TWTextColorDeclaration: TWNativeSpacerSource where Content: TWNativeSpacerSource {}
extension TWOpacityDeclaration: TWForEachSizingRoot where Content: TWForEachSizingRoot {
    static var twCanProjectForEachSizing: Bool { Content.twCanProjectForEachSizing }
    func twProjectForEachSizing(_ token: UUID) -> Self {
        var copy = self
        copy.content = content.twProjectForEachSizing(token)
        return copy
    }
}
extension TWVisibilityDeclaration: TWForEachSizingRoot where Content: TWForEachSizingRoot {
    static var twCanProjectForEachSizing: Bool { Content.twCanProjectForEachSizing }
    func twProjectForEachSizing(_ token: UUID) -> Self {
        var copy = self
        copy.content = content.twProjectForEachSizing(token)
        return copy
    }
}
extension TWTextColorDeclaration: TWForEachSizingRoot where Content: TWForEachSizingRoot {
    static var twCanProjectForEachSizing: Bool { Content.twCanProjectForEachSizing }
    func twProjectForEachSizing(_ token: UUID) -> Self {
        var copy = self
        copy.content = content.twProjectForEachSizing(token)
        return copy
    }
}

// Each carrier keeps its original concrete value and native declaration scope.
extension TWPadding: TWOpacityDeclarationSource where Content: TWOpacityDeclarationSource {
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingOpacityDeclaration()
        return copy
    }
}
extension TWPadding: TWVisibilityDeclarationSource where Content: TWVisibilityDeclarationSource {
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingVisibilityDeclaration()
        return copy
    }
}
extension TWPadding: TWTextColorDeclarationSource where Content: TWTextColorDeclarationSource {
    func twNeutralizingTextColorDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingTextColorDeclaration()
        return copy
    }
}
extension TWOpacityDeclaration: TWPaddingSource where Content: TWPaddingSource {
    var twHasPadding: Bool { content.twHasPadding }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.content = content.twAppendingPadding(values)
        return copy
    }
}
extension TWVisibilityDeclaration: TWPaddingSource where Content: TWPaddingSource {
    var twHasPadding: Bool { content.twHasPadding }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.content = content.twAppendingPadding(values)
        return copy
    }
}
extension TWTextColorDeclaration: TWPaddingSource where Content: TWPaddingSource {
    var twHasPadding: Bool { content.twHasPadding }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.content = content.twAppendingPadding(values)
        return copy
    }
}

extension TWOpacityDeclaration: TWElementDeclarationSource {
    var twHasElementScope: Bool { (content as? any TWElementDeclarationSource)?.twHasElementScope == true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.content = twElementAppending(content, records)
        return copy
    }
}

extension TWVisibilityDeclaration: TWElementDeclarationSource {
    var twHasElementScope: Bool { (content as? any TWElementDeclarationSource)?.twHasElementScope == true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.content = twElementAppending(content, records)
        return copy
    }
}

extension TWTextColorDeclaration: TWElementDeclarationSource {
    var twHasElementScope: Bool { (content as? any TWElementDeclarationSource)?.twHasElementScope == true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.content = twElementAppending(content, records)
        return copy
    }
}
