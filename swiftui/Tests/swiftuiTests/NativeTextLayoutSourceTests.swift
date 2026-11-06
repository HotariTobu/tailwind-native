import Testing
#if os(macOS)
import AppKit
import SwiftUI
import Synchronization
@testable import swiftui

private enum RendererKind: String, Equatable { case native, pure, fixed }
private struct Phase {
    let text: String
    let font: CGFloat
    let proposal: ProposedViewSize
}
private struct Record: Sendable {
    var bodies: [Int: Int] = [:]
    var producers: [Int: Int] = [:]
    var makes = 0
    var cacheIDs: Set<UUID> = []
    var draws: [Int: Int] = [:]
    var sizes: [Int: Int] = [:]
    var proposals: [String] = []
    var minima: [Int: CGFloat] = [:]
    var measured: [Int: CGSize] = [:]
    var zeros: [Int: CGFloat] = [:]
}
private final class Events: Sendable {
    let state = Mutex(Record())
    func body(_ phase: Int) { state.withLock { $0.bodies[phase, default: 0] += 1 } }
    func producer(_ phase: Int) { state.withLock { $0.producers[phase, default: 0] += 1 } }
    var snapshot: Record { state.withLock { $0 } }
}
private final class Cache { let id = UUID() }
private struct OriginalLayout: Layout {
    let token: String
    let phase: Int
    let events: Events
    func makeCache(subviews: Subviews) -> Cache {
        events.state.withLock { $0.makes += 1 }; return Cache()
    }
    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        events.state.withLock { $0.cacheIDs.insert(cache.id) }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        #expect(token == "same-original-root")
        events.state.withLock {
            $0.cacheIDs.insert(cache.id)
            $0.proposals.append("\(phase):\(String(describing: proposal.width)):\(String(describing: proposal.height))")
        }
        return subviews[0].sizeThatFits(proposal)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        #expect(token == "same-original-root")
        events.state.withLock { $0.cacheIDs.insert(cache.id) }
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
    }
    func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing {
        events.state.withLock { $0.cacheIDs.insert(cache.id) }; return subviews[0].spacing
    }
}
private struct PureCallerRenderer: TextRenderer {
    let phase: Int
    let events: Events
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        events.state.withLock { $0.sizes[phase, default: 0] += 1 }
        return text.sizeThatFits(proposal)
    }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        events.state.withLock { $0.draws[phase, default: 0] += 1 }
        context.opacity = 0.4
        for line in layout { context.draw(line) }
    }
}
private struct FixedCallerRenderer: TextRenderer {
    let phase: Int
    let events: Events
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        events.state.withLock { $0.sizes[phase, default: 0] += 1 }
        return CGSize(width: 37, height: 80)
    }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        events.state.withLock { $0.draws[phase, default: 0] += 1 }
        context.opacity = 0.4
        for line in layout { context.draw(line) }
    }
}
private struct Query: Layout {
    let proposal: ProposedViewSize
    let phase: Int
    let events: Events
    func sizeThatFits(proposal _: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let zero = subviews[0].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width
        let minimum = twTextIntrinsicMinimum(subviews[0], includeAutomatic: true)
        let measured = subviews[0].sizeThatFits(proposal)
        events.state.withLock { $0.minima[phase] = minimum; $0.measured[phase] = measured; $0.zeros[phase] = zero }
        return measured
    }
    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
    }
}
private struct OriginalScene: View {
    let phase: Int
    let value: Phase
    let events: Events
    let captured: Bool
    let renderer: RendererKind
    let authored: Bool
    var body: some View {
        events.body(phase)
        let original = OriginalLayout(token: "same-original-root", phase: phase, events: events) {
            let _ = events.producer(phase)
            Text(value.text).font(.system(size: value.font, design: .monospaced)).foregroundStyle(.blue)
        }
        let tree = captured ? AnyView(TWLayoutSourceRoot(content: original)) : AnyView(original)
        let styled: AnyView
        switch renderer {
        case .native: styled = tree
        case .pure: styled = AnyView(tree.textRenderer(PureCallerRenderer(phase: phase, events: events)))
        case .fixed: styled = AnyView(tree.textRenderer(FixedCallerRenderer(phase: phase, events: events)))
        }
        let content: AnyView
        if authored {
            var source = AttributedString(value.text)
            source.font = .system(size: value.font, design: .monospaced)
            content = AnyView(styled.textIntrinsic(source))
        } else { content = styled }
        return Query(proposal: value.proposal, phase: phase, events: events) { content }
            .frame(width: 400, height: 180, alignment: .topLeading)
    }
}
@MainActor private func nativeWord(_ phase: Phase, renderer: RendererKind) -> CGFloat {
    let values: [CGFloat] = phase.text.split(separator: " ").map { word in
        let text = Text(String(word)).font(.system(size: phase.font, design: .monospaced))
        let reference: AnyView
        let independentEvents = Events()
        switch renderer {
        case .native: reference = AnyView(text)
        case .pure: reference = AnyView(text.textRenderer(PureCallerRenderer(phase: 0, events: independentEvents)))
        case .fixed: reference = AnyView(text.textRenderer(FixedCallerRenderer(phase: 0, events: independentEvents)))
        }
        return CGFloat(ImageRenderer(content: reference).cgImage!.width)
    }
    return values.max()!
}
@MainActor private func hostProof(_ phases: [Phase], captured: Bool, renderer: RendererKind, authored: Bool) -> Record {
    let events = Events()
    let host = NSHostingView(rootView: OriginalScene(phase: 0, value: phases[0], events: events, captured: captured, renderer: renderer, authored: authored))
    for (index, phase) in phases.enumerated() {
        if index > 0 { host.rootView = OriginalScene(phase: index, value: phase, events: events, captured: captured, renderer: renderer, authored: authored) }
        host.setFrameSize(CGSize(width: 400, height: 180))
        host.needsLayout = true; host.layoutSubtreeIfNeeded()
        _ = host.fittingSize
        host.layoutSubtreeIfNeeded()
        #expect(host.window == nil)
        let snapshot = events.snapshot
        #expect(snapshot.bodies[index] != nil && snapshot.producers[index] == snapshot.bodies[index])
        let word = nativeWord(phase, renderer: renderer)
        if captured {
            if !authored && renderer == .native {
                #expect(snapshot.minima[index] == word, "Automatic default-renderer source must match the independent native word")
            } else if !authored {
                #expect(snapshot.zeros[index].map { $0 > 0 } == true)
                #expect(snapshot.minima[index] == nil, "Automatic metadata must not replace a positive native sizing domain")
            }
        }
    }
    return events.snapshot
}
@MainActor private func rasterProof(_ phases: [Phase], captured: Bool, renderer: RendererKind, authored: Bool) -> (Record, [Data]) {
    let events = Events()
    let rasterizer = ImageRenderer(content: OriginalScene(phase: 0, value: phases[0], events: events, captured: captured, renderer: renderer, authored: authored))
    var pixels: [Data] = []
    for (index, phase) in phases.enumerated() {
        if index > 0 { rasterizer.content = OriginalScene(phase: index, value: phase, events: events, captured: captured, renderer: renderer, authored: authored) }
        guard let image = rasterizer.cgImage else { fatalError("No pure native Text raster") }
        pixels.append(image.dataProvider!.data! as Data)
        let snapshot = events.snapshot
        #expect(snapshot.producers[index] == snapshot.bodies[index])
    }
    return (events.snapshot, pixels)
}
@MainActor @Test func nativeSingleTextLayoutSourcePreservesOriginalCacheRendererAndProducer() {
        let phases = [
            Phase(text: "Alpha beta", font: 20, proposal: .unspecified),
            Phase(text: "Gamma delta", font: 30, proposal: ProposedViewSize(width: 30, height: nil)),
            Phase(text: "Longestword tiny", font: 16, proposal: ProposedViewSize(width: 160, height: 50)),
            Phase(text: "Alpha beta", font: 24, proposal: ProposedViewSize(width: 0, height: nil)),
            Phase(text: "Final value", font: 22, proposal: .unspecified)
        ]
        for renderer in [RendererKind.native, .pure, .fixed] {
            for authored in [false, true] {
                let native = hostProof(phases, captured: false, renderer: renderer, authored: authored)
                let captured = hostProof(phases, captured: true, renderer: renderer, authored: authored)
                #expect(native.makes == 1 && captured.makes == 1 && native.cacheIDs.count == 1 && captured.cacheIDs.count == 1)
                #expect(native.bodies == captured.bodies && native.producers == captured.producers && native.measured == captured.measured && native.zeros == captured.zeros)
                if authored || renderer != .native { #expect(native.minima == captured.minima, "Tree capture must preserve the original native domain and authored metadata exactly") }
                let (nativeRaster, nativePixels) = rasterProof(phases, captured: false, renderer: renderer, authored: authored)
                let (capturedRaster, capturedPixels) = rasterProof(phases, captured: true, renderer: renderer, authored: authored)
                #expect(nativeRaster.bodies == capturedRaster.bodies && nativeRaster.producers == capturedRaster.producers)
                #expect(nativeRaster.draws == capturedRaster.draws && nativePixels == capturedPixels)
                #expect(nativePixels[0] != nativePixels[1])
                if renderer != .native { #expect((nativeRaster.draws[0] ?? 0) > 0) }
            }
        }
    }
#endif
