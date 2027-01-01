import SwiftUI
import Testing

@testable import TailwindSwiftUI

#if os(macOS)
    import AppKit
#elseif os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
#endif

@MainActor
private final class RuntimeSafetyRecorder {
    var flags: [String: Bool] = [:]
    var counts: [String: Int] = [:]
    func record(_ key: String, _ value: Bool) {
        flags[key] = value
    }
    func increment(_ key: String) {
        counts[key, default: 0] += 1
    }
}

private struct SingleInstanceProbe: View {
    let key: String
    let recorder: RuntimeSafetyRecorder
    var body: some View {
        Color.red
            .frame(width: 16, height: 16)
            .onAppear {
                recorder.increment(key)
            }
    }
}

@Suite("Runtime Safety")
struct RuntimeSafetyTests {
    @Test @MainActor
    func subgridAndDecoratedElementsRenderCleanlyWithoutLayoutCycle() {
        let view = TWGridLayout(columns: 2, gap: 2) {
            TWGridLayout(columns: 0) {
                Text("Subgrid A").p(2).bg(TW.Palette.blue500).rounded(.md)
                Text("Subgrid B").p(2).bg(TW.Palette.slate200).border(TW.Palette.slate400, width: 1)
            }
            .subgridColumns()
            .subgridRows()
            .gridItem(columnSpan: 2)
            .p(2)
            .bg(TW.Palette.white)
            .shadow(.sm)
        }
        .w(80)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = renderer.cgImage
        #expect(image != nil)
        #expect((image?.width ?? 0) > 0)
        #expect((image?.height ?? 0) > 0)
    }

    @Test @MainActor
    func zeroSizedFilteredElementDoesNotCrash() {
        let view = Color.clear
            .w(0)
            .h(0)
            .bg(TW.Palette.blue500)
            .blur(.md)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        _ = renderer.cgImage
    }

    @Test @MainActor
    func zeroSizedAndClippedBackdropRendersSafely() {
        let zeroSized = Color.clear
            .w(0)
            .h(0)
            .backdropBlur(.md)
            .backdropSaturate(150)

        let zeroRenderer = ImageRenderer(content: zeroSized)
        zeroRenderer.scale = 1
        _ = zeroRenderer.cgImage

        let clipped = ZStack(alignment: .topLeading) {
            Color.blue.w(20).h(20)
            Color.white.opacity(0.2)
                .w(12)
                .h(12)
                .backdropBlur(.lg)
                .backdropBrightnessPercent(110)
        }
        .w(20)
        .h(20)
        .clipped()

        let clippedRenderer = ImageRenderer(content: clipped)
        clippedRenderer.scale = 1
        let image = clippedRenderer.cgImage
        #expect(image != nil)
        #expect((image?.width ?? 0) > 0)
        #expect((image?.height ?? 0) > 0)
    }

    @Test @MainActor
    func keyedEnvironmentVariantsEvaluateAccurately() {
        let recorder = RuntimeSafetyRecorder()

        let view = VStack(spacing: 4) {
            Text("RTL")
                .rtl { view, active in
                    recorder.record("rtlActive", active)
                    return view
                }
                .ltr { view, active in
                    recorder.record("ltrWhenRTL", active)
                    return view
                }
                .environment(\.layoutDirection, .rightToLeft)

            Text("LTR")
                .rtl { view, active in
                    recorder.record("rtlWhenLTR", active)
                    return view
                }
                .ltr { view, active in
                    recorder.record("ltrActive", active)
                    return view
                }
                .environment(\.layoutDirection, .leftToRight)

            Text("Disabled")
                .enabled { view, active in
                    recorder.record("enabledWhenDisabled", active)
                    return view
                }
                .disabled { view, active in
                    recorder.record("disabledActive", active)
                    return view
                }
                .disabled(true)

            Text("Print")
                .print { view, active in
                    recorder.record("printActive", active)
                    return view
                }
                .printMode(true)

            Text("PrintDefault")
                .print { view, active in
                    recorder.record("printDefault", active)
                    return view
                }

            Text("ContrastLess")
                .contrastLess { view, active in
                    recorder.record("contrastLessActive", active)
                    return view
                }
                .reducedContrastPreference(true)
        }
        .p(2)
        .bg(TW.Palette.white)
        .border(TW.Palette.slate300, width: 1)
        .shadow(.sm)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = renderer.cgImage
        #expect(image != nil)
        #expect((image?.width ?? 0) > 0)
        #expect(recorder.flags["rtlActive"] == true)
        #expect(recorder.flags["ltrWhenRTL"] == false)
        #expect(recorder.flags["rtlWhenLTR"] == false)
        #expect(recorder.flags["ltrActive"] == true)
        #expect(recorder.flags["enabledWhenDisabled"] == false)
        #expect(recorder.flags["disabledActive"] == true)
        #expect(recorder.flags["printActive"] == true)
        #expect(recorder.flags["printDefault"] == false)
        #expect(recorder.flags["contrastLessActive"] == true)
    }

    @Test @MainActor
    func decoratedSpacerInFlexRendersCleanly() {
        let view = TWFlex(direction: .row) {
            Text("Start")
            Spacer().w(4).bg(TW.Palette.slate200)
            Text("End")
        }
        .w(60)
        .p(2)
        .bg(TW.Palette.white)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = renderer.cgImage
        #expect(image != nil)
        #expect((image?.width ?? 0) > 0)
    }

    @Test @MainActor
    func saturateAndSepiaDoNotDoubleInstantiateContent() async throws {
        let recorder = RuntimeSafetyRecorder()
        let content = HStack(spacing: 4) {
            SingleInstanceProbe(key: "saturate0", recorder: recorder).saturate(0)
            SingleInstanceProbe(key: "saturate175", recorder: recorder).saturate(175)
            SingleInstanceProbe(key: "sepia", recorder: recorder).sepia()
            SingleInstanceProbe(key: "sepia50", recorder: recorder).sepia(50)
        }
        .frame(width: 80, height: 24)

        #if os(macOS)
            let hostingView = NSHostingView(rootView: content)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 80, height: 24),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = hostingView
            defer {
                window.contentView = nil
                window.close()
            }
            hostingView.frame = NSRect(x: 0, y: 0, width: 80, height: 24)
            hostingView.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
        #elseif os(iOS) || os(tvOS) || os(visionOS)
            let controller = UIHostingController(rootView: content)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 80, height: 24))
            window.rootViewController = controller
            window.isHidden = false
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }
            controller.view.frame = window.bounds
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
        #endif

        #expect(recorder.counts["saturate0"] == 1)
        #expect(recorder.counts["saturate175"] == 1)
        #expect(recorder.counts["sepia"] == 1)
        #expect(recorder.counts["sepia50"] == 1)
    }

    #if os(iOS) || os(tvOS) || os(visionOS)
        @Test @MainActor
        func hostedUIKitZeroSizedEdgeClippedAndDetachedBackdropDoesNotCrash() async throws {
            let content = ZStack(alignment: .topLeading) {
                Color.blue.frame(width: 80, height: 80)
                Color.clear
                    .frame(width: 0, height: 0)
                    .backdropBlur(.md)
                Color.white.opacity(0.2)
                    .frame(width: 24, height: 24)
                    .backdropBlur(.lg)
                    .backdropSaturate(150)
                Color.white.opacity(0.2)
                    .frame(width: 20, height: 20)
                    .backdropBlur(.sm)
                    .offset(x: 400, y: 400)
            }
            .frame(width: 80, height: 80)

            let controller = UIHostingController(rootView: content)
            controller.view.backgroundColor = .clear
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 80, height: 80))
            window.rootViewController = controller
            window.isHidden = false
            controller.view.frame = window.bounds
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()

            try await Task.sleep(for: .milliseconds(30))
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()

            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let rendered = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { ctx in
                controller.view.layer.render(in: ctx.cgContext)
            }
            #expect(rendered.cgImage != nil)

            // Detach from window to verify clean teardown.
            window.isHidden = true
            window.rootViewController = nil
            await Task.yield()
        }
    #endif

    #if os(macOS)
        @Test @MainActor
        func hostedSubgridAndFloatResizeSettleQuickly() async {
            let source = NSAttributedString(
                string: "Float body copy that wraps cleanly around floated badges during dynamic resize."
            )
            let view = VStack(alignment: .leading, spacing: 8) {
                TWGridLayout(columns: 2, gap: 2) {
                    TWGridLayout(columns: 0) {
                        Text("Left").p(2).bg(TW.Palette.blue500)
                        Text("Right").p(2).bg(TW.Palette.slate200)
                    }
                    .subgridColumns()
                    .gridItem(columnSpan: 2)
                }
                TW.float(source, selectable: false) {
                    Color.blue.w(8).h(8).floatLeft()
                }
            }
            .p(2)
            .bg(TW.Palette.white)

            let hostingView = NSHostingView(rootView: view)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 320, height: 240),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = hostingView
            defer {
                window.contentView = nil
                window.close()
            }

            hostingView.frame = NSRect(x: 0, y: 0, width: 320, height: 240)
            hostingView.layoutSubtreeIfNeeded()

            let start = ContinuousClock.now
            for width in [200.0, 420.0, 260.0] {
                window.setContentSize(NSSize(width: width, height: 240))
                hostingView.frame = NSRect(x: 0, y: 0, width: width, height: 240)
                hostingView.layoutSubtreeIfNeeded()
                await Task.yield()
            }
            let elapsed = ContinuousClock.now - start
            #expect(elapsed < .seconds(5), "Subgrid/float resize took \(elapsed)")
            #expect(hostingView.fittingSize.height > 0)
        }
    #endif
}
