import SwiftUI
import Testing

@testable import TailwindSwiftUI

@Suite
struct StickyTests {
    @Test
    func stickyAxisSticksAtTopWhenScrolledPastStart() {
        let beforeScroll = twStickyAxis(
            size: 40,
            viewportStart: -100,
            viewportEnd: 300,
            containerStart: 0,
            containerEnd: 400,
            before: 0,
            after: nil
        )
        #expect(beforeScroll == 0)

        let stuckAtZero = twStickyAxis(
            size: 40,
            viewportStart: 120,
            viewportEnd: 520,
            containerStart: 0,
            containerEnd: 400,
            before: 0,
            after: nil
        )
        #expect(stuckAtZero == 120)

        let stuckWithInset = twStickyAxis(
            size: 40,
            viewportStart: 120,
            viewportEnd: 520,
            containerStart: 0,
            containerEnd: 400,
            before: 16,
            after: nil
        )
        #expect(stuckWithInset == 136)

        let noInsets = twStickyAxis(
            size: 40,
            viewportStart: 120,
            viewportEnd: 520,
            containerStart: 0,
            containerEnd: 400,
            before: nil,
            after: nil
        )
        #expect(noInsets == 0)
    }

    @Test
    func stickyAxisClampsAtContainerEndWhenSectionEnds() {
        let clamped = twStickyAxis(
            size: 40,
            viewportStart: 280,
            viewportEnd: 680,
            containerStart: 0,
            containerEnd: 300,
            before: 0,
            after: nil
        )
        #expect(clamped == 260)

        let pushedOut = twStickyAxis(
            size: 40,
            viewportStart: 100,
            viewportEnd: 500,
            containerStart: -40,
            containerEnd: 20,
            before: 0,
            after: nil
        )
        #expect(pushedOut == 0)
    }

    @Test
    func stickyAxisSticksAtBottomAndClampsAtContainerStart() {
        let inFlow = twStickyAxis(
            size: 40,
            viewportStart: -200,
            viewportEnd: 200,
            containerStart: -300,
            containerEnd: 40,
            before: nil,
            after: 12
        )
        #expect(inFlow == 0)

        let stuckBottom = twStickyAxis(
            size: 40,
            viewportStart: -500,
            viewportEnd: -100,
            containerStart: -200,
            containerEnd: 40,
            before: nil,
            after: 12
        )
        #expect(stuckBottom == -152)

        let clampedBottom = twStickyAxis(
            size: 40,
            viewportStart: -500,
            viewportEnd: -100,
            containerStart: -100,
            containerEnd: 40,
            before: nil,
            after: 12
        )
        #expect(clampedBottom == -100)
    }

    @Test
    func stickyAxisReversedResolvesOverconstrainedInsetsForRTL() {
        let ltr = twStickyAxis(
            size: 80,
            viewportStart: 50,
            viewportEnd: 140,
            containerStart: nil,
            containerEnd: nil,
            before: 20,
            after: 20,
            reversed: false
        )
        let rtl = twStickyAxis(
            size: 80,
            viewportStart: 50,
            viewportEnd: 140,
            containerStart: nil,
            containerEnd: nil,
            before: 20,
            after: 20,
            reversed: true
        )
        #expect(ltr == 70)
        #expect(rtl == 40)
    }

    #if os(macOS)
        @Test
        @MainActor
        func stickyScrollViewRendersCleanly() {
            let view = ScrollView {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Sticky Header")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .frame(height: 36)
                            .bg(Color.blue)
                            .sticky(top: 0)
                        ForEach(0..<10, id: \.self) { index in
                            Text("Row \(index)")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .frame(height: 32)
                        }
                    }
                    .positionContainer()
                }
            }
            .scrollViewport()
            .frame(width: 320, height: 240)

            let hosted = hostAndMeasure(view, size: CGSize(width: 320, height: 240))
            #expect(hosted.bounds.width == 320)
            #expect(hosted.bounds.height == 240)
        }
    #endif
}
