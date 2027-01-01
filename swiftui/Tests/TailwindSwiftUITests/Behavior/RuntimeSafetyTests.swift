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
    var counts: [String: Int] = [:]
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
