import SwiftUI
import Testing

@testable import TailwindSwiftUI

@Suite
struct LayoutAndRuntimeRegressionTests {
    @Test
    @MainActor
    func crossPlatformModifiersCompileOnAllPlatforms() {
        _ = Text("Parity")
            .cursor(.pointer)
            .touchAuto()
            .touchNone()
            .overscrollAuto()
            .overscrollContain()
            .overscrollNone()
            .pointerFine { view, _ in view }
            .pointerCoarse { view, _ in view }
            .pointerNone { view, _ in view }
            .anyPointerFine { view, _ in view }
            .anyPointerCoarse { view, _ in view }
            .anyPointerNone { view, _ in view }
            .hover { view, _ in view }

        _ = TW.float(Text("Body")) {
            Color.blue.frame(width: 20, height: 20).floatLeft()
        }
        _ = TW.float(NSAttributedString(string: "Body")) {
            Color.blue.frame(width: 20, height: 20).floatLeft()
        }
    }

    #if os(macOS)
        @Test
        @MainActor
        func flexAndGridHonorNativeFrameHeight() throws {
            var flexItemSamples: [TWElementGeometrySample] = []
            var gridItemSize: CGSize = .zero

            let view = VStack(alignment: .leading, spacing: 8) {
                TWFlex(direction: .row, gap: 2, items: .stretch) {
                    Text("A")
                        .px(2)
                        .bg(TW.Palette.blue500)
                    Text("B")
                        .px(2)
                        .bg(TW.Palette.indigo500)
                }
                .onPreferenceChange(TWElementGeometryPreference.self) { flexItemSamples = $0 }
                .frame(width: 160, height: 120)

                TWGridLayout(columns: 2, rows: 2, gap: 0) {
                    Color.red
                        .onGeometryChange(for: CGSize.self, of: { $0.size }) { gridItemSize = $0 }
                    Color.blue
                    Color.green
                    Color.yellow
                }
                .frame(width: 160, height: 120)
            }
            .frame(width: 200, height: 300, alignment: .topLeading)

            _ = hostAndMeasure(view, size: CGSize(width: 200, height: 300))

            let flexSizes = flexItemSamples.compactMap { $0.geometry.geometry?.borderBox.size }
            #expect(flexSizes.count == 2)
            for size in flexSizes {
                #expect(abs(size.height - 120) <= 1, "Expected flex item height 120, got \(size.height)")
            }
            #expect(
                abs(gridItemSize.height - 60) <= 1, "Expected 2-row grid cell height 60, got \(gridItemSize.height)")
        }
    #endif
}
