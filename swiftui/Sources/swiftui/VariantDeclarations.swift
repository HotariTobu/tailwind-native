import SwiftUI

struct TWVariantDeclarations {
    var padding: [TWResolvedPadding] = []
    var neutralizesOpacity = false
    var neutralizesVisibility = false
}
protocol TWVariantDeclarationSource: TWPaddingSource, TWOpacityDeclarationSource, TWVisibilityDeclarationSource {
    var twVariantDeclarations: TWVariantDeclarations { get set }
}
extension TWVariantDeclarationSource {
    var twHasPadding: Bool { true }
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self; copy.twVariantDeclarations.neutralizesOpacity = true; return copy
    }
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self; copy.twVariantDeclarations.neutralizesVisibility = true; return copy
    }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.twVariantDeclarations.padding = values + twVariantDeclarations.padding
        return copy
    }
}

@MainActor private func twNeutralizingVariantVisuals<Content: View>(_ content: Content, declarations: TWVariantDeclarations) -> Content {
    var resolved = content
    if declarations.neutralizesOpacity, let source = resolved as? any TWOpacityDeclarationSource {
        resolved = source.twNeutralizingOpacityDeclaration() as! Content
    }
    if declarations.neutralizesVisibility, let source = resolved as? any TWVisibilityDeclarationSource {
        resolved = source.twNeutralizingVisibilityDeclaration() as! Content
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
        rendered.padding(insets)
    }
}
