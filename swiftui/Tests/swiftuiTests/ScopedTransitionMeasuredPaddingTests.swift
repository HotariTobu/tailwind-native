#if os(macOS)
import AppKit
import Combine
import SwiftUI
import Testing
@testable import swiftui

private struct MeasuredTransitionPadding: Layout {
    var inset: CGFloat
    var animatableData: CGFloat {
        get { inset }
        set { inset = newValue }
    }

    private func innerOffer(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: proposal.width.map { max(0, $0 - inset) }, height: proposal.height)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews[0].sizeThatFits(innerOffer(proposal))
        return CGSize(width: size.width + inset, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: CGPoint(x: bounds.minX + inset, y: bounds.minY), anchor: .topLeading,
            proposal: innerOffer(ProposedViewSize(bounds.size)))
    }
}

@MainActor private final class MeasuredTransitionPhase: ObservableObject {
    @Published var expanded = false
    var markers: [String: NSView] = [:]
}

private struct MeasuredTransitionMarker: NSViewRepresentable {
    let phase: MeasuredTransitionPhase
    let name: String

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        phase.markers[name] = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }
}

private struct MeasuredTransitionLane: View {
    @ObservedObject var phase: MeasuredTransitionPhase
    let native: Bool
    var body: some View {
        let name = native ? "native" : "candidate"
        let original = MeasuredTransitionMarker(phase: phase, name: name + " content")
        Group {
            if native {
                original.animation(.linear(duration: 2)) { placeholder in
                    MeasuredTransitionPadding(inset: phase.expanded ? 32 : 0) { placeholder }
                }.frame(width: phase.expanded ? 200 : 160, height: 40)
            } else {
                original.w(phase.expanded ? 50 : 40).h(10).transition(duration: 2_000, ease: .linear) {
                    $0.ps(phase.expanded ? 8 : 0)
                }
            }
        }.background { MeasuredTransitionMarker(phase: phase, name: name + " shell") }
            .frame(width: 256, height: 40, alignment: .topLeading)
    }
}

private struct MeasuredTransitionGeometry {
    let width: CGFloat
    let start: CGFloat
    let end: CGFloat
}

extension NativeControlTests {
    @Test func scopedTransitionMeasuresNativePaddingAndUnselectedWidthOnEachFrame() async throws {
        try await withNativeApplication(testName: "scopedTransitionMeasuresNativePaddingAndUnselectedWidthOnEachFrame") {
            let phase = MeasuredTransitionPhase()
            let host = NSHostingView(rootView: HStack(spacing: 0) {
                MeasuredTransitionLane(phase: phase, native: true)
                MeasuredTransitionLane(phase: phase, native: false)
            })
            let window = NSWindow(contentRect: CGRect(x: 90, y: 90, width: 512, height: 40),
                styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            defer { window.close() }
            host.layoutSubtreeIfNeeded()
            for _ in 0..<20 {
                if NSApp.isActive && window.isKeyWindow { break }
                try await Task.sleep(for: .milliseconds(40))
            }
            try #require(NSApp.isActive && window.isKeyWindow)
            try await Task.sleep(for: .milliseconds(80))
            let originals = phase.markers
            try #require(originals.count == 4)

            @MainActor func geometry(_ name: String) throws -> MeasuredTransitionGeometry {
                let shell = try #require(originals[name + " shell"])
                let content = try #require(originals[name + " content"])
                try #require(phase.markers[name + " shell"] === shell && phase.markers[name + " content"] === content)
                try #require(shell.window === window && content.window === window)
                let exterior = shell.convert(shell.bounds, to: nil)
                let interior = content.convert(content.bounds, to: nil)
                return MeasuredTransitionGeometry(width: exterior.width, start: interior.minX - exterior.minX,
                    end: interior.maxX - exterior.minX)
            }

            for name in ["native", "candidate"] {
                let initial = try geometry(name)
                try #require(initial.width == 160 && initial.start == 0 && initial.end == 160)
            }
            let start = ContinuousClock.now
            phase.expanded = true
            var frames: [(Duration, MeasuredTransitionGeometry, MeasuredTransitionGeometry)] = []
            while start.duration(to: .now) < .milliseconds(1_500) {
                try await Task.sleep(for: .milliseconds(16))
                frames.append((start.duration(to: .now), try geometry("native"), try geometry("candidate")))
            }
            try await Task.sleep(until: start.advanced(by: .milliseconds(2_200)), clock: .continuous)
            let native = try geometry("native"), candidate = try geometry("candidate")
            print("TRANSITION_MEASURED_GEOMETRY", "frames", frames.count, "first", frames.first as Any,
                "middle", frames.dropFirst(frames.count / 2).first as Any, "last", frames.last as Any,
                "settled native", native, "settled candidate", candidate)
            try #require(native.width == 200 && native.start == 32 && native.end == 200)
            try #require(candidate.width == 200 && candidate.start == 32 && candidate.end == 200)
            let nativeMotion = frames.filter { $0.1.width == 200 && $0.1.start > 0 && $0.1.start < 32 }
            try #require(nativeMotion.count > 1, "The independent animatable padding must deliver actual intermediate NSView geometry")
            // AppKit can round the two independently placed edges to backing pixels.
            let pixel = 1 / window.backingScaleFactor
            for (elapsed, nativeFrame, candidateFrame) in nativeMotion {
                try #require(abs(nativeFrame.end - 200) <= pixel)
                try #require(candidateFrame.width == 200 && candidateFrame.start > 0 && candidateFrame.start < 32
                    && abs(candidateFrame.end - 200) <= pixel, "elapsed \(elapsed), candidate \(candidateFrame)")
            }
        }
    }
}
#endif
