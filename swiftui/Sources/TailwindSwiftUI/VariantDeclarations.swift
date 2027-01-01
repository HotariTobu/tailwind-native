import SwiftUI

struct TWVariantDeclarations {
    var elementRecords: [TWResolvedElementRecord] = []
    var padding: [TWResolvedPadding] = []
    var corners: [TWCornerDeclaration] = []
    var neutralizesOpacity = false
    var neutralizesVisibility = false
    var neutralizesTextColor = false
}
protocol TWVariantDeclarationSource: TWPaddingSource, TWOpacityDeclarationSource, TWVisibilityDeclarationSource,
    TWTextColorDeclarationSource, TWCornerDeclarationSource, TWNativeCornerProjectionSource, TWElementDeclarationSource,
    TWStaticElementDeclarationSource
where ProjectedCornerContent == Self {
    var twVariantDeclarations: TWVariantDeclarations { get set }
}
extension TWVariantDeclarationSource {
    static var twStaticallyHasElementScope: Bool { true }
    var twHasElementScope: Bool { true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.twVariantDeclarations.elementRecords += records
        return copy
    }
    var twCornerDeclarations: [TWCornerDeclaration] { twVariantDeclarations.corners }
    var twHasCornerOwner: Bool { false }
    func twApplyingCornerDeclarations(_ values: [TWCornerDeclaration]) -> Self {
        var copy = self
        copy.twVariantDeclarations.corners = values
        return copy
    }
    func twProjectNativeCorners(_ values: [TWCornerDeclaration]) -> Self { twApplyingCornerDeclarations(values) }
    var twHasPadding: Bool { true }
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self
        copy.twVariantDeclarations.neutralizesOpacity = true
        return copy
    }
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self
        copy.twVariantDeclarations.neutralizesVisibility = true
        return copy
    }
    func twNeutralizingTextColorDeclaration() -> Self {
        var copy = self
        copy.twVariantDeclarations.neutralizesTextColor = true
        return copy
    }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.twVariantDeclarations.padding = values + twVariantDeclarations.padding
        return copy
    }
}

@MainActor private func twNeutralizingVariantVisuals<Content: View>(
    _ content: Content, declarations: TWVariantDeclarations
) -> Content {
    var resolved = content
    if declarations.neutralizesOpacity, let source = resolved as? any TWOpacityDeclarationSource {
        resolved = source.twNeutralizingOpacityDeclaration() as! Content
    }
    if declarations.neutralizesVisibility, let source = resolved as? any TWVisibilityDeclarationSource {
        resolved = source.twNeutralizingVisibilityDeclaration() as! Content
    }
    if declarations.neutralizesTextColor, let source = resolved as? any TWTextColorDeclarationSource {
        resolved = source.twNeutralizingTextColorDeclaration() as! Content
    }
    return resolved
}

/// The caller computes its transform once. Late utilities act on that output,
/// including declarations introduced by the transform, without inspecting bodies.
struct TWVariantContent<Content: View>: View {
    let content: Content
    let declarations: TWVariantDeclarations
    @Environment(\.layoutDirection) private var direction
    var body: some View {
        let resolved = twNeutralizingVariantVisuals(content, declarations: declarations)
        let receives = (resolved as? any TWPaddingSource)?.twHasPadding == true
        let rendered = receives ? twPaddingAppending(resolved, declarations.padding) : resolved
        let insets = receives ? EdgeInsets() : twPaddingInsets(declarations.padding, direction: direction)
        TWElementDeclaration(
            content: TWVariantCornerContent(content: rendered, later: declarations.corners)
                .modifier(TWExplicitPaddingModifier(insets: insets)),
            own: [], later: declarations.elementRecords)
    }
}

private struct TWVariantCornerContent<Content: View>: View, TWElementDeclarationSource,
    TWStaticElementDeclarationSource, TWElementConditionalRelaySource
{
    var content: Content
    let later: [TWCornerDeclaration]
    static var twStaticallyHasElementScope: Bool {
        (Content.self as? any TWStaticElementDeclarationSource.Type)?.twStaticallyHasElementScope == true
    }
    var twHasConditionalElementScope: Bool {
        (content as? any TWElementConditionalRelaySource)?.twHasConditionalElementScope == true
    }
    var twHasElementScope: Bool { (content as? any TWElementDeclarationSource)?.twHasElementScope == true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.content = twElementAppending(content, records)
        return copy
    }
    @ViewBuilder var body: some View {
        if later.isEmpty {
            content
        } else {
            let source = content as? any TWCornerDeclarationSource
            let records = twMergingCornerDeclarations(source?.twCornerDeclarations ?? [], later)
            let original = source?.twApplyingCornerDeclarations(records) as? Content ?? content
            if let projection = original as? any TWNativeCornerProjectionSource {
                AnyView(projection.twProjectNativeCorners(records))
            } else {
                original.modifier(
                    TWRoundedDeclarationModifier(
                        declaration: records[records.count - 1], declarations: records,
                        ownsHitShape: source?.twHasCornerOwner != true))
            }
        }
    }
}
