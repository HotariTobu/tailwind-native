import SwiftUI
import Testing
import swiftui

#if os(macOS)
private struct BaselineRaster: Equatable {
    let width: Int
    let height: Int
    let pixels: Data
}

@MainActor private func baselineRaster(_ run: Text) throws -> BaselineRaster {
    let font = Font.custom("Menlo-Regular", fixedSize: 24)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let anchor = Text(verbatim: "H").foregroundColor(blue)
    let renderer = ImageRenderer(content: Text("\(anchor)\(run)").font(font).fixedSize())
    renderer.scale = 4
    let image = try #require(renderer.cgImage)
    let pixels = try #require(image.dataProvider?.data)
    return BaselineRaster(width: image.width, height: image.height, pixels: pixels as Data)
}

@MainActor @Test func attributedVerticalAlignMatchesNativeFractionalBaselines() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    var source = AttributedString("H")
    source.swiftUI.foregroundColor = red
    let native = Text(verbatim: "H").foregroundColor(red)
    let baseline = try baselineRaster(native)
    let raised = try baselineRaster(native.baselineOffset(2.25))
    let lowered = try baselineRaster(native.baselineOffset(-2.25))
    #expect(raised.width == baseline.width && lowered.width == baseline.width)
    #expect(raised.height == baseline.height + 9 && lowered.height == baseline.height + 9)
    #expect(raised != lowered)

    #expect(try baselineRaster(Text(source.verticalAlign(2.25))) == raised)
    #expect(try baselineRaster(Text(source.verticalAlign(2.25).verticalAlign(-2.25))) == lowered)
    #expect(try baselineRaster(Text(source.verticalAlign(percent: 7.5, lineHeight: 30))) == raised)
    #expect(try baselineRaster(Text(source.verticalAlign(percent: -7.5, lineHeight: 30))) == lowered)
    #expect(try baselineRaster(Text(source.verticalAlign(2.25).alignBaseline())) == baseline)
    #expect(try baselineRaster(Text(source.verticalAlign(2.25).alignBaseline(false))) == raised)
}

@MainActor @Test func attributedVerticalAlignSubAndSuperUseParentSizeDefaults() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    var source = AttributedString("H")
    source.swiftUI.foregroundColor = red
    let native = Text(verbatim: "H").foregroundColor(red)
    let baseline = try baselineRaster(native)
    let lowered = try baselineRaster(native.baselineOffset(-6.75))
    let raised = try baselineRaster(native.baselineOffset(11.25))
    #expect(lowered.height == baseline.height + 27)
    #expect(raised.height == baseline.height + 45)

    // The run is 24pt. The caller supplies its parent's used size independently.
    let sub = source.alignSub(parentFontSize: 33.75)
    let sup = sub.alignSuper(parentFontSize: 33.75)
    #expect(try baselineRaster(Text(sub)) == lowered)
    #expect(try baselineRaster(Text(sup)) == raised)
    #expect(try baselineRaster(Text(sup.alignBaseline())) == baseline)
    #expect(try baselineRaster(Text(sup.alignSub(parentFontSize: 0))) == baseline)
}
#endif

@Test func attributedVerticalAlignRetainsRichSourceAndInactiveDeclarations() throws {
    var source = AttributedString("Café 你好 👩‍💻 link")
    source.swiftUI.font = .system(size: 17, weight: .medium)
    let link = try #require(source.range(of: "link"))
    source[link].link = URL(string: "https://example.com/")!
    source[link].swiftUI.underlineStyle = .single
    source[link].swiftUI.baselineOffset = 3

    var expected = source
    expected.swiftUI.baselineOffset = -2.25
    let updated = source.verticalAlign(-2.25)
    #expect(updated == expected)
    #expect(source.verticalAlign(5, active: false) == source)
    #expect(source.verticalAlign(percent: 75, lineHeight: 40, active: false) == source)
    #expect(source.alignBaseline(false) == source)
    #expect(source.alignSub(parentFontSize: 40, active: false) == source)
    #expect(updated.alignSuper(parentFontSize: 40, active: false) == updated)
    #expect(updated.variant(false) { text, active in text.verticalAlign(7, active: active) } == updated)

    expected.swiftUI.baselineOffset = 11.25
    #expect(source.alignSub(parentFontSize: 33.75).alignSuper(parentFontSize: 33.75) == expected)
}
