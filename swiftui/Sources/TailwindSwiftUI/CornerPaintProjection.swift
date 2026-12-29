import SwiftUI

// This capability changes only an admitted primitive paint leaf. Native modifier
// values (including overlays and their controls) are copied without body evaluation.
@MainActor protocol TWNativeCornerProjectionSource: View {
    associatedtype ProjectedCornerContent: View
    func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> ProjectedCornerContent
}
private struct TWCornerColorPaint: View {
    @Environment(\.layoutDirection) private var direction
    let color: Color
    let declarations: [TWCornerDeclaration]
    init(color: Color, declarations: [TWCornerDeclaration]) {
        self.color = color
        self.declarations = declarations
    }
    var body: some View {
        let shape = TWCornerShape(declarations, direction: direction)
        shape.fill(color).contentShape(.interaction, shape)
    }
}
extension Color: TWNativeCornerProjectionSource {
    @MainActor func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> some View {
        TWCornerColorPaint(color: self, declarations: declarations)
    }
}
extension Image: TWNativeCornerProjectionSource {
    @MainActor func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> some View {
        TWCornerReplacedContent(content: self, declarations: declarations)
    }
}
extension TWObjectFitImage: TWNativeCornerProjectionSource {
    @MainActor func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> Self {
        var copy = self
        copy.cornerDeclarations = declarations
        return copy
    }
}
#if os(macOS) || os(iOS) || os(visionOS)
    extension TextField: TWNativeCornerProjectionSource {
        @MainActor func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> some View {
            TWCornerReplacedContent(content: self, declarations: declarations)
        }
    }
    extension SecureField: TWNativeCornerProjectionSource {
        @MainActor func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> some View {
            TWCornerReplacedContent(content: self, declarations: declarations)
        }
    }
    extension TextEditor: TWNativeCornerProjectionSource {
        @MainActor func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> some View {
            TWCornerReplacedContent(content: self, declarations: declarations)
        }
    }
#endif
struct TWCornerReplacedContent<Content: View>: View {
    @Environment(\.layoutDirection) private var direction
    let content: Content
    let declarations: [TWCornerDeclaration]
    init(content: Content, declarations: [TWCornerDeclaration]) {
        self.content = content
        self.declarations = declarations
    }
    var body: some View {
        let shape = TWCornerShape(declarations, direction: direction)
        content.clipShape(shape).contentShape(.interaction, shape)
    }
}
extension ModifiedContent: TWNativeCornerProjectionSource
where Content: TWNativeCornerProjectionSource, Modifier: ViewModifier {
    @MainActor func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> ModifiedContent<
        Content.ProjectedCornerContent, Modifier
    > {
        let original =
            (modifier as? any TWCornerConsumerModifier)?.twApplyingCornerDeclarations(declarations) as? Modifier
            ?? modifier
        return ModifiedContent<Content.ProjectedCornerContent, Modifier>(
            content: content.twProjectNativeCorners(declarations), modifier: original)
    }
}
extension TWPreferredSize: TWNativeCornerProjectionSource where Content: TWNativeCornerProjectionSource {
    func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> TWPreferredSize<
        Content.ProjectedCornerContent
    > {
        twRebindingCornerContent(content.twProjectNativeCorners(declarations))
    }
}

struct TWCornerProjection<Content: View>: View, TWCornerDeclarationSource {
    @Environment(\.layoutDirection) private var direction
    var content: Content
    let declaration: TWCornerDeclaration
    var declarations: [TWCornerDeclaration]
    let ownsHitShape: Bool
    init(content: Content, declaration: TWCornerDeclaration, declarations: [TWCornerDeclaration], ownsHitShape: Bool) {
        self.content = content
        self.declaration = declaration
        self.declarations = declarations
        self.ownsHitShape = ownsHitShape
    }
    var twCornerDeclarations: [TWCornerDeclaration] {
        let own = declarations.first { $0.id == declaration.id } ?? declaration
        return twMergingCornerDeclarations(
            (content as? any TWCornerDeclarationSource)?.twCornerDeclarations ?? [], [own])
    }
    var twHasCornerOwner: Bool { ownsHitShape || (content as? any TWCornerDeclarationSource)?.twHasCornerOwner == true }
    func twApplyingCornerDeclarations(_ declarations: [TWCornerDeclaration]) -> Self {
        var copy = self
        copy.declarations = declarations
        if let source = content as? any TWCornerDeclarationSource,
            let original = source.twApplyingCornerDeclarations(declarations) as? Content
        {
            copy.content = original
        }
        return copy
    }
    func twResolvedCornerDeclarations(_ direction: LayoutDirection) -> [TWCornerDeclaration] {
        var records = declarations
        for offset in records.indices where records[offset].id == declaration.id {
            records[offset].direction = direction
        }
        return records
    }
    func twNativeCornerModifier(_ records: [TWCornerDeclaration]) -> TWRoundedDeclarationModifier {
        TWRoundedDeclarationModifier(declaration: declaration, declarations: records, ownsHitShape: ownsHitShape)
    }
    func twResolvedNativeSource(_ direction: LayoutDirection) -> any View {
        let records = twResolvedCornerDeclarations(direction)
        let original =
            (content as? any TWCornerDeclarationSource)?.twApplyingCornerDeclarations(records) as? Content ?? content
        if let source = original as? any TWNativeCornerProjectionSource {
            return source.twProjectNativeCorners(records)
        }
        return original
    }
    var body: some View {
        // Each retained wrapper reads its own installed native environment. Native
        // environment modifiers and descendant bodies are never flattened/evaluated.
        let records = twResolvedCornerDeclarations(direction)
        let own = records.first { $0.id == declaration.id }
        let reports = Dictionary(
            uniqueKeysWithValues: (own?.reportingScopes ?? []).map { ($0, [declaration.id: direction]) })
        AnyView(twResolvedNativeSource(direction)).modifier(twNativeCornerModifier(records))
            .transformPreference(TWCornerDirectionPreference.self) { values in
                for (scope, directions) in reports { values[scope, default: [:]].merge(directions) { _, next in next } }
            }
    }
}
extension TWCornerProjection: TWNativeCornerProjectionSource where Content: TWNativeCornerProjectionSource {
    func twProjectNativeCorners(_ declarations: [TWCornerDeclaration]) -> Self {
        twApplyingCornerDeclarations(declarations)
    }
}
private enum TWCornerSizingRequest {
    case intrinsic(TWResolvedTextIntrinsicSource?)
    case sized(TWResolvedSizeOptions, TWResolvedSizeOptions, TWPreferredSizeContext, TW.Theme)
    case grid(TWResolvedSizeOptions, TWResolvedSizeOptions, TWPreferredSizeContext, TW.Theme, TWGridCell)
}
private struct TWCornerSizingProjection<Content: TWSizingSource>: View {
    @Environment(\.layoutDirection) private var direction
    let source: TWCornerProjection<Content>
    let request: TWCornerSizingRequest
    init(source: TWCornerProjection<Content>, request: TWCornerSizingRequest) {
        self.source = source
        self.request = request
    }
    var body: some View {
        let projected = source.twResolvedNativeSource(direction)
        guard let native = projected as? any TWSizingSource else {
            preconditionFailure("A corner paint projection must retain its native sizing source")
        }
        let records = source.twResolvedCornerDeclarations(direction)
        let own = records.first { $0.id == source.declaration.id }
        let reports = Dictionary(
            uniqueKeysWithValues: (own?.reportingScopes ?? []).map { ($0, [source.declaration.id: direction]) })
        return rendered(native).modifier(source.twNativeCornerModifier(records))
            .transformPreference(TWCornerDirectionPreference.self) { values in
                for (scope, directions) in reports { values[scope, default: [:]].merge(directions) { _, next in next } }
            }
    }
    private func rendered(_ native: any TWSizingSource) -> AnyView {
        switch request {
        case .intrinsic(let value): return native.twNativeIntrinsicContent(value)
        case .sized(let options, let metadata, let context, let theme):
            return native.twSizedContent(options, metadata: metadata, context: context, theme: theme)
        case .grid(let options, let metadata, let context, let theme, let cell):
            return native.twSizedGridContent(options, metadata: metadata, context: context, theme: theme, cell: cell)
        }
    }
}
extension TWCornerProjection: TWSizingSource where Content: TWSizingSource {
    var twNativeSizingInsets: TWNativeSizingInsets { content.twNativeSizingInsets }
    var twSizeOptions: TWSizeOptions { content.twSizeOptions }
    func twNativeIntrinsicContent(_ source: TWResolvedTextIntrinsicSource?) -> AnyView {
        AnyView(TWCornerSizingProjection(source: self, request: .intrinsic(source)))
    }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        AnyView(TWCornerSizingProjection(source: self, request: .sized(options, metadata, context, theme)))
    }
    func twSizedGridContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell
    ) -> AnyView {
        AnyView(TWCornerSizingProjection(source: self, request: .grid(options, metadata, context, theme, cell)))
    }
}

extension TWCornerProjection: TWTextIntrinsicSource where Content: TWTextIntrinsicSource {}
extension TWCornerProjection: TWNativeSpacerSource where Content: TWNativeSpacerSource {}
extension TWCornerProjection: TWForEachSizingRoot where Content: TWForEachSizingRoot {
    static var twCanProjectForEachSizing: Bool { Content.twCanProjectForEachSizing }
    func twProjectForEachSizing(_ token: UUID) -> Self {
        var copy = self
        copy.content = content.twProjectForEachSizing(token)
        return copy
    }
}

extension TWCornerReplacedContent: TWSizingSource where Content: TWSizingSource {
    var twNativeSizingInsets: TWNativeSizingInsets { content.twNativeSizingInsets }
    var twSizeOptions: TWSizeOptions { content.twSizeOptions }
    func twNativeIntrinsicContent(_ source: TWResolvedTextIntrinsicSource?) -> AnyView {
        AnyView(
            TWCornerReplacedContent<AnyView>(
                content: content.twNativeIntrinsicContent(source), declarations: declarations))
    }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        AnyView(
            TWCornerReplacedContent<AnyView>(
                content: content.twSizedContent(options, metadata: metadata, context: context, theme: theme),
                declarations: declarations))
    }
    func twSizedGridContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell
    ) -> AnyView {
        AnyView(
            TWCornerReplacedContent<AnyView>(
                content: content.twSizedGridContent(
                    options, metadata: metadata, context: context, theme: theme, cell: cell), declarations: declarations
            ))
    }
}
extension TWCornerReplacedContent: TWTextIntrinsicSource where Content: TWTextIntrinsicSource {}
