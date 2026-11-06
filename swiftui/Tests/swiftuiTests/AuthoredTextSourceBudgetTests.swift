import Testing
#if os(macOS)
import AppKit
import SwiftUI
import Synchronization
@testable import swiftui

private final class Result: Sendable { let value = Mutex<CGFloat?>(nil) }
private struct Query: Layout {
    let result: Result
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let minimum = twTextIntrinsicMinimum(subviews[0], includeAutomatic: true)
        result.value.withLock { $0 = minimum }
        return subviews[0].sizeThatFits(.unspecified)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { subviews[0].place(at: bounds.origin, proposal: proposal) }
}
private struct Pure: TextRenderer {
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize { text.sizeThatFits(proposal) }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) { for line in layout { context.draw(line) } }
}
private struct Fixed: TextRenderer {
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize { CGSize(width: 37, height: 80) }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) { for line in layout { context.draw(line) } }
}
@MainActor private func outer(_ view: AnyView, style: String) -> AnyView {
    switch style {
    case "padding": AnyView(view.padding(.horizontal, 7))
    case "min": AnyView(view.frame(minWidth: 100))
    case "max": AnyView(view.frame(maxWidth: 10))
    case "fixed": AnyView(view.frame(width: 20))
    default: view
    }
}
@MainActor private func read(_ view: AnyView) throws -> CGFloat? {
    let result = Result()
    _ = try #require(ImageRenderer(content: Query(result: result) { view }).cgImage)
    return result.value.withLock { $0 }
}
@MainActor @Test func authoredSourceBudgetUsesActualNativeResponseWithRenderersPaddingAndCaps() throws {
        let font = Font.system(size: 20, design: .monospaced)
        var source = AttributedString("Alpha beta"); source.font = font
        for renderer in ["native", "pure", "fixed"] {
            let text = Text("Alpha beta").font(font), word = Text("Alpha").font(font)
            let primitive: AnyView, wordReference: AnyView
            switch renderer {
            case "pure": primitive = AnyView(text.textRenderer(Pure())); wordReference = AnyView(word.textRenderer(Pure()))
            case "fixed": primitive = AnyView(text.textRenderer(Fixed())); wordReference = AnyView(word.textRenderer(Fixed()))
            default: primitive = AnyView(text); wordReference = AnyView(word)
            }
            for style in ["none", "padding", "min", "max", "fixed"] {
                let nativeWord = try #require(ImageRenderer(content: outer(wordReference, style: style)).cgImage).width
                let library = try read(outer(AnyView(primitive.textIntrinsic(source)), style: style))
                #expect(library == CGFloat(nativeWord))
            }
        }
    }
#endif
