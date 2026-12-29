import SwiftUI
@testable import TailwindSwiftUI
import Testing

@Suite
struct FlexTests {
    #if os(macOS)
    @Test
    @MainActor
    func flexRowSingleLineTextItemsHaveIntrinsicHeight() throws {
        var hstackSamples: [TWElementGeometrySample] = []
        var flexRowSamples: [TWElementGeometrySample] = []
        var flexRowContainerSize: CGSize = .zero
        var flexRowReverseSamples: [TWElementGeometrySample] = []
        var flexRowReverseContainerSize: CGSize = .zero

        let hstackView = HStack(spacing: 8) {
            ForEach(1...3, id: \.self) { n in
                Text("Item \(n)")
                    .font(.system(size: 11, weight: .bold))
                    .px(2.5).py(1.5).bg(TW.Palette.indigo600).text(TW.Palette.white).rounded(.md)
            }
        }
        .onPreferenceChange(TWElementGeometryPreference.self) { hstackSamples = $0 }

        let flexRowView = TWFlex(direction: .row, gap: 2) {
            ForEach(1...3, id: \.self) { n in
                Text("Item \(n)")
                    .font(.system(size: 11, weight: .bold))
                    .px(2.5).py(1.5).bg(TW.Palette.indigo600).text(TW.Palette.white).rounded(.md)
            }
        }
        .onPreferenceChange(TWElementGeometryPreference.self) { flexRowSamples = $0 }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { flexRowContainerSize = $0 }

        let flexRowReverseView = TWFlex(direction: .rowReverse, wrap: .wrapReverse, gap: 2) {
            ForEach(1...3, id: \.self) { n in
                Text("Item \(n)")
                    .font(.system(size: 11, weight: .bold))
                    .px(2.5).py(1.5).bg(TW.Palette.indigo600).text(TW.Palette.white).rounded(.md)
            }
        }
        .onPreferenceChange(TWElementGeometryPreference.self) { flexRowReverseSamples = $0 }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { flexRowReverseContainerSize = $0 }

        _ = hostAndMeasure(
            VStack(alignment: .leading, spacing: 12) {
                hstackView
                flexRowView
                flexRowReverseView
                Spacer(minLength: 0)
            }
            .frame(width: 320, height: 400, alignment: .topLeading),
            size: CGSize(width: 320, height: 400)
        )

        let hstackSizes = hstackSamples.compactMap { $0.geometry.geometry?.borderBox.size }
        let flexRowSizes = flexRowSamples.compactMap { $0.geometry.geometry?.borderBox.size }
        let flexRowReverseSizes = flexRowReverseSamples.compactMap { $0.geometry.geometry?.borderBox.size }

        #expect(hstackSizes.count == 3)
        #expect(flexRowSizes.count == 3)
        #expect(flexRowReverseSizes.count == 3)

        let expectedHeight = try #require(hstackSizes.first?.height)
        #expect(expectedHeight > 0 && expectedHeight < 35)

        for size in flexRowSizes {
            #expect(abs(size.height - expectedHeight) <= 1)
        }
        for size in flexRowReverseSizes {
            #expect(abs(size.height - expectedHeight) <= 1)
        }
        #expect(abs(flexRowContainerSize.height - expectedHeight) <= 1)
        #expect(abs(flexRowReverseContainerSize.height - expectedHeight) <= 1)
    }

    @Test
    @MainActor
    func flexRowWithExplicitHeightStillStretchesItems() throws {
        var samples: [TWElementGeometrySample] = []

        let view = TWFlex(direction: .row, gap: 2, items: .stretch) {
            ForEach(1...3, id: \.self) { n in
                Text("Item \(n)")
                    .font(.system(size: 11, weight: .bold))
                    .px(2.5).py(1.5).bg(TW.Palette.indigo600).text(TW.Palette.white).rounded(.md)
            }
        }
        .h(20)
        .onPreferenceChange(TWElementGeometryPreference.self) { samples = $0 }

        _ = hostAndMeasure(
            VStack(alignment: .leading, spacing: 0) {
                view
                Spacer(minLength: 0)
            }
            .frame(width: 320, height: 400, alignment: .topLeading),
            size: CGSize(width: 320, height: 400)
        )

        let itemSizes = samples.compactMap { $0.geometry.geometry?.borderBox.size }.filter { $0.width < 100 }
        #expect(itemSizes.count == 3)
        for size in itemSizes {
            #expect(abs(size.height - 80) <= 1)
        }
    }
    #endif
}
