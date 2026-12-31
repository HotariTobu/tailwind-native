import SwiftUI
import Testing

@testable import TailwindSwiftUI

#if os(macOS)
    import AppKit
#endif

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
