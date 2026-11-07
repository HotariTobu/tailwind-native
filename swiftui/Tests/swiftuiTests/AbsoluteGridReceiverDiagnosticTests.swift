#if os(macOS)
import SwiftUI
import Synchronization
import Testing
@testable import swiftui

private struct AbsoluteGridReceiverSample: Sendable {
    let directAbsolute: Bool
    let effectiveAbsolute: Bool
    let directGridColumn: Int?
    let effectiveGridColumn: Int?
    let hasSizingContext: Bool

    init(_ child: LayoutSubview) {
        let traits = TWSizingTraits(child)
        directAbsolute = child[TWAbsoluteKey.self] != nil
        effectiveAbsolute = traits.absolutePosition != nil
        directGridColumn = child[TWGridCellKey.self]?.column
        effectiveGridColumn = traits.gridCell?.column
        hasSizingContext = child[TWFractionContextKey.self] != nil
    }
}

private final class AbsoluteGridReceiverTrace: Sendable {
    let samples = Mutex<[(cold: AbsoluteGridReceiverSample, warm: AbsoluteGridReceiverSample)]>([])
}

private struct AbsoluteGridReceiverProbe: Layout {
    let trace: AbsoluteGridReceiverTrace

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let child = subviews[0]
        let cold = AbsoluteGridReceiverSample(child)
        _ = child.sizeThatFits(.unspecified)
        let warm = AbsoluteGridReceiverSample(child)
        trace.samples.withLock { $0.append((cold, warm)) }
        return CGSize(width: 100, height: 80)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: 50, height: 40))
    }
}

@MainActor struct AbsoluteGridReceiverDiagnosticTests {
    private func sample<V: View>(_ content: V) throws -> (cold: AbsoluteGridReceiverSample, warm: AbsoluteGridReceiverSample) {
        let trace = AbsoluteGridReceiverTrace()
        let image = try #require(ImageRenderer(content: AbsoluteGridReceiverProbe(trace: trace) { content }).cgImage)
        #expect(image.width == 100 && image.height == 80)
        let first = try #require(trace.samples.withLock { $0.first })
        print("ABSOLUTE_GRID_RECEIVER", "cold", first.cold, "warm", first.warm)
        return first
    }

    @Test func absoluteBeforeAndAfterSizingExposeThePositionToTheFlexReceiver() throws {
        let source = Color.red
        let after = try sample(TWLayoutSizingContent(content: source.wFraction(0.5).hFraction(0.5).absolute(right: 0, bottom: 0)))
        let before = try sample(TWLayoutSizingContent(content: source.absolute(right: 0, bottom: 0).wFraction(0.5).hFraction(0.5)))
        #expect(after.warm.effectiveAbsolute)
        #expect(before.warm.effectiveAbsolute)
        #expect(before.cold.effectiveAbsolute || before.cold.hasSizingContext)
    }

    @Test func positionedGridItemPublishesItsCellWithoutASizingDeclaration() throws {
        let source = Color.red
        let ordinary = try sample(source.gridItem(column: 2))
        let absolute = try sample(source.gridItem(column: 2).absolute(top: 0, right: 0, bottom: 0, left: 0))
        #expect(ordinary.warm.effectiveGridColumn == 2)
        #expect(absolute.cold.effectiveAbsolute)
        #expect(absolute.warm.effectiveGridColumn == 2)
        #expect(absolute.cold.effectiveGridColumn == 2 || absolute.cold.hasSizingContext)
    }
}
#endif
