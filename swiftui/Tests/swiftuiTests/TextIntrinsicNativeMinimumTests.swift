import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
private final class NativeIntrinsicMinimumCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var width: CGFloat = 0
    private var lineCount = 0
    func measured(_ value: CGFloat) { lock.lock(); defer { lock.unlock() }; width = value }
    func drawn(_ value: Int) { lock.lock(); defer { lock.unlock() }; lineCount = value }
    var result: (CGFloat, Int) { lock.lock(); defer { lock.unlock() }; return (width, lineCount) }
}
private struct NativeIntrinsicMinimumRenderer: TextRenderer {
    let capture: NativeIntrinsicMinimumCapture
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        let native = text.sizeThatFits(proposal)
        // Advertise a native minimum larger than the source's word minimum.
        let width = proposal.width == 0 ? 200 : (proposal.width == nil ? max(200, native.width) : native.width)
        return CGSize(width: width, height: native.height)
    }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        capture.drawn(layout.count)
        for line in layout { context.draw(line) }
    }
}
private struct NativeIntrinsicZeroProposal: Layout {
    let capture: NativeIntrinsicMinimumCapture
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let native = subviews[0].sizeThatFits(ProposedViewSize(width: 0, height: nil))
        capture.measured(native.width)
        return native
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}

@MainActor @Test func sourceIntrinsicKeepsNativeZeroMinimumAndWMinPlacement() throws {
    var source = AttributedString("Alpha beta")
    source.font = .system(size: 20, design: .monospaced)
    let capture = NativeIntrinsicMinimumCapture()
    let native = Text(source).textRenderer(NativeIntrinsicMinimumRenderer(capture: capture))
    _ = try #require(ImageRenderer(content: NativeIntrinsicZeroProposal(capture: capture) { native }).cgImage)
    #expect(capture.result.0 == 200, "independent original native minimum positive")
    _ = try #require(ImageRenderer(content: NativeIntrinsicZeroProposal(capture: capture) {
        native.textIntrinsic(source)
    }).cgImage)
    #expect(capture.result.0 == 200, "source word minimum must not replace the original native minimum")
    let minimum = try #require(ImageRenderer(content: native.wMin(source)).cgImage)
    #expect(minimum.width == 200)
    #expect(capture.result.1 == 1, "placement must use the preserved minimum, not wrap at the smaller source word")
    #expect(String(source.characters) == "Alpha beta")
}
#endif
