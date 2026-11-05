import SwiftUI
import Testing
import Synchronization
@testable import swiftui

#if os(macOS)
private final class AutomaticIntrinsicSizeCapture: Sendable {
    let value = Mutex<(CGSize, Int, TWTextIntrinsicMetrics?)>((.zero, 0, nil))
}
private struct AutomaticIntrinsicZeroQuery: Layout {
    let capture: AutomaticIntrinsicSizeCapture
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews[0].sizeThatFits(ProposedViewSize(width: 0, height: nil))
        capture.value.withLock { $0 = (size, $0.1 + 1, subviews[0][TWAutomaticTextIntrinsicMetricsKey.self]) }
        return size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
private struct AutomaticIntrinsicFixedRenderer: TextRenderer {
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize { CGSize(width: 200, height: 80) }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout { context.draw(line) }
    }
}
@MainActor private func automaticIntrinsicZero<V: View>(_ view: V) throws -> CGSize {
    let capture = AutomaticIntrinsicSizeCapture()
    _ = ImageRenderer(content: AutomaticIntrinsicZeroQuery(capture: capture) { view }).cgImage
    let result = capture.value.withLock { $0 }
    try #require(result.1 > 0)
    return result.0
}
@MainActor @Test func inferredSourcePreservesTheWholeNativePositiveZeroDeclaration() throws {
    for value in ["Alpha beta", String(repeating: "W", count: 40)] {
        var source = AttributedString(value)
        source.font = .system(size: 20, design: .monospaced)
        let metrics = try #require(twTextIntrinsicMetrics(twTextIntrinsicAttributedString(source, environment: EnvironmentValues()),
            locale: Locale(identifier: "en_US"), wrapping: .normal, hyphens: .manual))
        let native = Text(source).textRenderer(AutomaticIntrinsicFixedRenderer())
        let original = try automaticIntrinsicZero(native)
        try #require(original == CGSize(width: 200, height: 80))
        if value.count == 40 { try #require(metrics.minimum > original.width) }
        let inferred = twTextIntrinsicContent(Text(source), metrics: metrics, context: TWPreferredSizeContext(), automatic: true)
            .textRenderer(AutomaticIntrinsicFixedRenderer())
        #expect(try automaticIntrinsicZero(inferred) == original)
    }
}
@MainActor @Test func inferredSourcePublishesTheMissingWordMinimumWithoutChangingNativeZero() throws {
    var source = AttributedString("Alpha beta")
    source.font = .system(size: 20, design: .monospaced)
    let metrics = try #require(twTextIntrinsicMetrics(twTextIntrinsicAttributedString(source, environment: EnvironmentValues()),
        locale: Locale(identifier: "en_US"), wrapping: .normal, hyphens: .manual))
    try #require(automaticIntrinsicZero(Text(source)).width == 0)
    let inferred = twTextIntrinsicContent(Text(source), metrics: metrics, context: TWPreferredSizeContext(), automatic: true)
    let capture = AutomaticIntrinsicSizeCapture()
    _ = ImageRenderer(content: AutomaticIntrinsicZeroQuery(capture: capture) { inferred }).cgImage
    let result = capture.value.withLock { $0 }
    #expect(result.1 > 0)
    #expect(result.0.width == 0)
    #expect(result.2 == metrics)
}
#endif
