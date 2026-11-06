import SwiftUI

struct TWVariantDeclarations {
    var padding: [TWResolvedPadding] = []
}
protocol TWVariantDeclarationSource: TWPaddingSource {
    var twVariantDeclarations: TWVariantDeclarations { get set }
}
extension TWVariantDeclarationSource {
    var twHasPadding: Bool { true }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.twVariantDeclarations.padding = values + twVariantDeclarations.padding
        return copy
    }
}

/// The caller computes its transform once. Late utilities act on that output,
/// including declarations introduced by the transform, without inspecting bodies.
struct TWVariantContent<Content: View>: View {
    let content: Content
    let declarations: TWVariantDeclarations
    @Environment(\.layoutDirection) private var direction
    var body: some View {
        let receives = (content as? any TWPaddingSource)?.twHasPadding == true
        let rendered = receives ? twPaddingAppending(content, declarations.padding) : content
        let insets = receives ? EdgeInsets() : twPaddingInsets(declarations.padding, direction: direction)
        rendered.padding(insets)
    }
}
