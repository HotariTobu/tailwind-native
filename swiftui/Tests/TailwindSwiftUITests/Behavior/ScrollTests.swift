import SwiftUI
import Testing

@testable import TailwindSwiftUI

@Suite
struct ScrollTests {
    @Test
    func scrollPaddingResolvesSpacingScaleAndPrecedence() {
        let zero = TW.scrollPadding()
        #expect(zero == EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

        let uniform = TW.scrollPadding(4)
        #expect(uniform == EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))

        let axes = TW.scrollPadding(x: 4, y: 2)
        #expect(axes == EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

        let edges = TW.scrollPadding(1, x: 2, y: 3, top: 4, end: 5, bottom: 6, start: 7)
        #expect(edges == EdgeInsets(top: 16, leading: 28, bottom: 24, trailing: 20))
    }

    @Test
    func scrollMarginSupportsSignedAndNegativeValues() {
        let negativeUniform = TW.scrollMargin(-4)
        #expect(negativeUniform == EdgeInsets(top: -16, leading: -16, bottom: -16, trailing: -16))

        let mixedAxes = TW.scrollMargin(x: -2, y: 4)
        #expect(mixedAxes == EdgeInsets(top: 16, leading: -8, bottom: 16, trailing: -8))

        let edges = TW.scrollMargin(top: -1, end: 2, bottom: -3, start: 4)
        #expect(edges == EdgeInsets(top: -4, leading: 16, bottom: -12, trailing: 8))
    }

    @Test
    func proximitySnapOffsetRespectsOneThirdViewportThreshold() {
        // viewport = 300 -> threshold = 100
        #expect(twProximitySnapOffset(proposed: 100, candidate: 150, viewport: 300) == 150)
        #expect(twProximitySnapOffset(proposed: 100, candidate: 200, viewport: 300) == 200)
        #expect(twProximitySnapOffset(proposed: 100, candidate: 201, viewport: 300) == 100)

        // Negative delta
        #expect(twProximitySnapOffset(proposed: 200, candidate: 100, viewport: 300) == 100)
        #expect(twProximitySnapOffset(proposed: 200, candidate: 99, viewport: 300) == 200)

        // Zero or negative viewport clamps threshold to 0
        #expect(twProximitySnapOffset(proposed: 100, candidate: 100, viewport: 0) == 100)
        #expect(twProximitySnapOffset(proposed: 100, candidate: 101, viewport: 0) == 100)
        #expect(twProximitySnapOffset(proposed: 100, candidate: 101, viewport: -60) == 100)
    }

    #if os(macOS)
        @Test
        @MainActor
        func horizontalSnapScrollViewHostsCleanly() {
            let view = ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(0..<5, id: \.self) { index in
                        Text("Card \(index)")
                            .frame(width: 120, height: 80)
                            .bg(Color.blue)
                            .snapTarget(margin: TW.scrollMargin(x: 2))
                    }
                }
                .snapTargetLayout()
            }
            .snap(.start, padding: TW.scrollPadding(x: 4))
            .frame(width: 320, height: 120)

            let hosted = hostAndMeasure(view, size: CGSize(width: 320, height: 120))
            #expect(hosted.bounds.width == 320)
            #expect(hosted.bounds.height == 120)
        }
    #endif
}
