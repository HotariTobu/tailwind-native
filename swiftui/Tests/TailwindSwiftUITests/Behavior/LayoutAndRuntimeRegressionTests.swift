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
        func marginBeforeBackgroundDoesNotPaintMarginArea() throws {
            var marginFirstSamples: [TWElementGeometrySample] = []
            var marginFirstOuterSize: CGSize = .zero
            var bgFirstSamples: [TWElementGeometrySample] = []
            var bgFirstOuterSize: CGSize = .zero

            let view = VStack(alignment: .leading, spacing: 8) {
                Color.clear
                    .w(10)
                    .h(10)
                    .m(4)
                    .bg(TW.Palette.blue500)
                    .onPreferenceChange(TWElementGeometryPreference.self) { marginFirstSamples = $0 }
                    .onGeometryChange(for: CGSize.self, of: { $0.size }) { marginFirstOuterSize = $0 }

                Color.clear
                    .w(10)
                    .h(10)
                    .bg(TW.Palette.blue500)
                    .m(4)
                    .onPreferenceChange(TWElementGeometryPreference.self) { bgFirstSamples = $0 }
                    .onGeometryChange(for: CGSize.self, of: { $0.size }) { bgFirstOuterSize = $0 }
            }
            .frame(width: 200, height: 200, alignment: .topLeading)

            _ = hostAndMeasure(view, size: CGSize(width: 200, height: 200))

            let marginFirstBox = try #require(marginFirstSamples.last?.geometry.geometry?.borderBox.size)
            let bgFirstBox = try #require(bgFirstSamples.last?.geometry.geometry?.borderBox.size)

            // Border box (painted by .bg) is 40x40; outer footprint with m(4) (16pt each side) is 72x72.
            #expect(abs(marginFirstBox.width - 40) <= 1)
            #expect(abs(marginFirstBox.height - 40) <= 1)
            #expect(abs(marginFirstOuterSize.width - 72) <= 1)
            #expect(abs(marginFirstOuterSize.height - 72) <= 1)
            #expect(abs(marginFirstBox.width - bgFirstBox.width) <= 1)
            #expect(abs(marginFirstBox.height - bgFirstBox.height) <= 1)
            #expect(abs(marginFirstOuterSize.width - bgFirstOuterSize.width) <= 1)
            #expect(abs(marginFirstOuterSize.height - bgFirstOuterSize.height) <= 1)
        }

        @Test
        @MainActor
        func ancestorLeadingDoesNotOverrideChildExplicitTextSize() throws {
            var childLineHeightSpec: TWLineHeightSpec?
            var chainedLineHeightSpec: TWLineHeightSpec?

            struct SpecReader: View {
                @Environment(\.twLineHeightSpec) private var spec
                let onRead: (TWLineHeightSpec?) -> Void
                var body: some View {
                    Text("Line")
                        .onAppear { onRead(spec) }
                }
            }

            let view = VStack(alignment: .leading, spacing: 8) {
                SpecReader { childLineHeightSpec = $0 }
                    .text(.x4l)

                SpecReader { chainedLineHeightSpec = $0 }
                    .text(.sm)
                    .leading(.relaxed)
            }
            .leading(4)
            .frame(width: 240, height: 160, alignment: .topLeading)

            _ = hostAndMeasure(view, size: CGSize(width: 240, height: 160))

            // Ancestor .leading(4) (16pt) must not override child's .text(.fourXL) (40pt line height).
            #expect(childLineHeightSpec == .exact(40))
            // Direct same-view chaining .text(.sm).leading(.relaxed) still overrides .text(.sm)'s default line height.
            #expect(chainedLineHeightSpec == .multiple(CGFloat(TW.Leading.relaxed.rawValue)))
        }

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

        @Test
        @MainActor
        func queryContainerEnforcesInlineSizeContainment() {
            var containerSize: CGSize = .zero
            var matchedWide = false

            let view = VStack(alignment: .leading, spacing: 0) {
                Color.blue
                    .atContainer(minWidth: 200) { base, wide in
                        let _ = { matchedWide = wide }()
                        base.frame(width: wide ? 80 : 260, height: 24)
                    }
                    .queryContainer()
                    .onGeometryChange(for: CGSize.self, of: { $0.size }) { containerSize = $0 }
            }
            .frame(width: 240, height: 100, alignment: .topLeading)

            _ = hostAndMeasure(view, size: CGSize(width: 240, height: 100), settleTicks: 6)

            // Inline-size containment keeps container width locked to parent's 240pt,
            // preventing oscillation when the child shrinks to 80pt at >= 200pt.
            #expect(abs(containerSize.width - 240) <= 1)
            #expect(matchedWide)
        }

        @Test
        @MainActor
        func queryContainerHonorsExplicitInnerWidthUnderFixedSize() {
            var measured: CGSize = .zero
            let view = VStack(alignment: .leading, spacing: 0) {
                Color.red.frame(width: 16, height: 16)
            }
            .w(100)
            .bg(TW.Palette.slate50)
            .queryContainer()
            .fixedSize()
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { measured = $0 }
            .frame(width: 600, height: 100, alignment: .topLeading)

            _ = hostAndMeasure(view, size: CGSize(width: 600, height: 100))
            #expect(abs(measured.width - 400) <= 1, "Expected 400, got \(measured)")
        }
    #endif
}
