import SwiftUI
import Testing

@testable import TailwindSwiftUI

@Suite
struct BackdropTests {
    #if os(macOS)
        @Test
        @MainActor
        func backdropFiltersWithRoundedXLHostWithoutCrashOrCollapse() {
            let view = ZStack {
                LinearGradient(
                    colors: [TW.Palette.indigo500, TW.Palette.emerald500],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(width: 420, height: 220)

                HStack(spacing: 12) {
                    Text("Invert")
                        .frame(width: 76, height: 56)
                        .backdropInvert()
                        .rounded(.xl)

                    Text("Hue")
                        .frame(width: 76, height: 56)
                        .backdropHueRotate(90)
                        .rounded(.xl)

                    Text("Contrast")
                        .frame(width: 76, height: 56)
                        .backdropContrastPercent(125)
                        .rounded(.xl)

                    Text("Blur")
                        .frame(width: 76, height: 56)
                        .backdropBlur(.md)
                        .rounded(.xl)
                }
            }
            .frame(width: 420, height: 220)

            let host = hostAndMeasure(view, size: CGSize(width: 420, height: 220))
            #expect(host.bounds.width == 420)
            #expect(host.bounds.height == 220)
        }

        @Test
        @MainActor
        func combinedBackdropFilterChainWithRoundedXLHostsCleanly() {
            let view = ZStack {
                Color.blue.frame(width: 240, height: 140)
                Text("Combined")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 160, height: 80)
                    .backdropInvert(100)
                    .backdropHueRotate(90)
                    .backdropContrastPercent(125)
                    .backdropBlur(.md)
                    .rounded(.xl)
            }
            .frame(width: 240, height: 140)

            let host = hostAndMeasure(view, size: CGSize(width: 240, height: 140))
            #expect(host.bounds.width == 240)
            #expect(host.bounds.height == 140)
        }
    #endif
}
