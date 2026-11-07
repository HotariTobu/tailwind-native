import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
private struct SourceReuseHiddenKey: EnvironmentKey { static let defaultValue = false }
private struct SourceReuseOrderKey: EnvironmentKey { static let defaultValue = 0 }
private extension EnvironmentValues {
    var sourceReuseHidden: Bool {
        get { self[SourceReuseHiddenKey.self] }
        set { self[SourceReuseHiddenKey.self] = newValue }
    }
    var sourceReuseOrder: Int {
        get { self[SourceReuseOrderKey.self] }
        set { self[SourceReuseOrderKey.self] = newValue }
    }
}
private struct SourceReuseTraitCarrier: View {
    let source: AttributedString
    @Environment(\.sourceReuseHidden) private var hidden
    @Environment(\.sourceReuseOrder) private var order
    var body: some View {
        Text(source)
            .w(TW.ThemeLength("reuse-width", fallback: 40))
            .minW(TW.ThemeLength("reuse-min", fallback: 0))
            .maxW(TW.ThemeLength("reuse-max", fallback: 200))
            .order(order).displayNone(hidden)
    }
}
private struct SourceReuseTraitScene<First: View, Second: View>: View {
    let first: First
    let second: Second
    let phase: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TWGridLayout(columns: [.auto, .points(10)], rows: [.points(30)], gap: 2) {
                first
                Color.red.frame(width: 10, height: 10)
            }
            .theme(lengths: phase == 1
                ? ["reuse-width": 20, "reuse-min": 60, "reuse-max": 90]
                : ["reuse-width": 90, "reuse-min": 20, "reuse-max": 40])
            .environment(\.sourceReuseHidden, phase == 1)
            .environment(\.sourceReuseOrder, phase == 2 ? 2 : -2)
            .frame(width: phase == 2 ? 70 : 120, height: 30)
            TWGridLayout(columns: [.auto, .points(10)], rows: [.points(30)], gap: 2) {
                second
                Color.blue.frame(width: 10, height: 10)
            }
            .theme(lengths: phase == 1
                ? ["reuse-width": 100, "reuse-min": 20, "reuse-max": 50]
                : ["reuse-width": 20, "reuse-min": 90, "reuse-max": 120])
            .environment(\.sourceReuseHidden, phase != 1 && phase != 2)
            .environment(\.sourceReuseOrder, phase == 2 ? -2 : 2)
            .frame(width: phase == 2 ? 110 : 180, height: 30)
        }
    }
}
@MainActor private func sourceReuseAdapter(_ source: AttributedString) -> some View {
    SourceReuseTraitCarrier(source: source).textIntrinsic(source).gridItem(stretchWidth: true)
}
@MainActor private func sourceReuseNativeCarrier(_ source: AttributedString) -> some View {
    SourceReuseTraitCarrier(source: source).gridItem(stretchWidth: true)
}
@MainActor private func sourceReuseBytes(_ image: CGImage) throws -> (Int, Int, Data) {
    (image.width, image.height, try #require(image.dataProvider?.data as Data?))
}
private struct SourceReuseIndependentNativeScene: View {
    let source: AttributedString
    let phase: Int

    private func row(marker: Color, width: CGFloat, textWidth: CGFloat, hidden: Bool) -> some View {
        // A hidden first item leaves the sibling in the first auto track.
        // With both items visible, the sibling occupies the fixed end track.
        Color.clear.frame(width: width, height: 30)
            .overlay(alignment: .topLeading) {
                if !hidden { Text(source).frame(width: textWidth) }
            }
            .overlay(alignment: hidden ? .topLeading : .topTrailing) { marker.frame(width: 10, height: 10) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            row(marker: .red, width: phase == 2 ? 70 : 120, textWidth: 40,
                hidden: phase == 1)
            row(marker: .blue, width: phase == 2 ? 110 : 180, textWidth: phase == 1 ? 50 : 90,
                hidden: phase != 1 && phase != 2)
        }
    }
}
@MainActor @Test func reusedSourceHelperKeepsEachLocationsThemeBoundsDisplayAndOrder() throws {
    var source = AttributedString("Kept")
    source.font = .system(size: 10, design: .monospaced)
    let shared = sourceReuseAdapter(source)
    let first = sourceReuseAdapter(source), second = sourceReuseAdapter(source)
    let nativeShared = sourceReuseNativeCarrier(source)
    let nativeFirst = sourceReuseNativeCarrier(source), nativeSecond = sourceReuseNativeCarrier(source)
    let reused = ImageRenderer(content: SourceReuseTraitScene(first: shared, second: shared, phase: 0))
    let independent = ImageRenderer(content: SourceReuseTraitScene(first: first, second: second, phase: 0))
    let baseline = ImageRenderer(content: SourceReuseTraitScene(first: nativeShared, second: nativeShared, phase: 0))
    let reference = ImageRenderer(content: SourceReuseTraitScene(first: nativeFirst, second: nativeSecond, phase: 0))
    for phase in [0, 1, 2, 0, 2, 1, 0] {
        reused.content = SourceReuseTraitScene(first: shared, second: shared, phase: phase)
        independent.content = SourceReuseTraitScene(first: first, second: second, phase: phase)
        baseline.content = SourceReuseTraitScene(first: nativeShared, second: nativeShared, phase: phase)
        reference.content = SourceReuseTraitScene(first: nativeFirst, second: nativeSecond, phase: phase)
        let actualImage = try #require(reused.cgImage)
        let actual = try sourceReuseBytes(actualImage)
        let distinct = try sourceReuseBytes(#require(independent.cgImage))
        let native = try sourceReuseBytes(#require(baseline.cgImage))
        let nativeReferenceImage = try #require(reference.cgImage)
        let nativeReference = try sourceReuseBytes(nativeReferenceImage)
        let standalone = try #require(ImageRenderer(content: SourceReuseIndependentNativeScene(source: source, phase: phase)).cgImage)
        print("SOURCE_TRAIT_REUSE phase=\(phase) actual=\(actual.0)x\(actual.1) distinct=\(distinct.0)x\(distinct.1) native=\(native.0)x\(native.1)")
        print("SOURCE_REUSE_PAINT phase=\(phase)", try sourceIntrinsicPaintBounds(actualImage),
              "carrier", try sourceIntrinsicPaintBounds(nativeReferenceImage), "native", try sourceIntrinsicPaintBounds(standalone))
        #expect(native == nativeReference, "Native carrier baseline must retain its per-location traits")
        #expect(actual == distinct, "A reused adapter must match independently constructed adapters")
        #expect(actual == nativeReference, "The source adapter must preserve native sizing and display")
        #expect(try nativeReference == sourceReuseBytes(standalone), "Independent native control, phase=\(phase)")
        #expect(try actual == sourceReuseBytes(standalone), "Independent native source comparison, phase=\(phase)")
        #expect(String(source.characters) == "Kept")
    }
}

@MainActor @Test func intrinsicSourceKeepsNativeGridStretchPlacementInBothDirections() throws {
    var source = AttributedString("Kept")
    source.font = .system(size: 10, design: .monospaced)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for stretch in [false, true] {
            let grid = TWGridLayout(columns: [.points(102)], rows: [.points(40)]) {
                SourceReuseTraitCarrier(source: source).textIntrinsic(source)
                    .gridItem(alignment: .bottomTrailing, stretchWidth: stretch, stretchHeight: stretch)
            }.environment(\.layoutDirection, direction)
            let native = Text(source).frame(width: 40)
                .frame(width: 102, height: 40, alignment: stretch ? .topLeading : .bottomTrailing)
                .environment(\.layoutDirection, direction)
            let actual = try renderedImage(grid)
            let expected = try renderedImage(native)
            #expect(try sourceReuseBytes(actual) == sourceReuseBytes(expected),
                    Comment(rawValue: "direction=\(direction), stretch=\(stretch)"))
        }
    }
}
#endif
