import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor @Test func nativeSizeBoundsClampFixedAndFractionalSizesInEitherOrder() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let widths: [AnyView] = [
        AnyView(red.w(20).maxW(16)), AnyView(red.maxW(16).w(20)),
        AnyView(red.w(4).minW(8)), AnyView(red.minW(8).w(4)),
        AnyView(red.maxW(5).minW(10)), AnyView(red.minW(10).maxW(5)),
        AnyView(red.wFraction(0.5).maxW(16)), AnyView(red.maxW(16).wFraction(0.5))
    ]
    let heights: [AnyView] = [
        AnyView(red.h(20).maxH(16)), AnyView(red.maxH(16).h(20)),
        AnyView(red.h(4).minH(8)), AnyView(red.minH(8).h(4)),
        AnyView(red.maxH(5).minH(10)), AnyView(red.minH(10).maxH(5)),
        AnyView(red.hFraction(0.5).maxH(16)), AnyView(red.maxH(16).hFraction(0.5))
    ]
    let expected = [64, 64, 32, 32, 40, 40, 64, 64]
    for index in expected.indices {
        let width = widths[index].h(2).frame(width: 200, height: 200, alignment: .topLeading).background(.white)
        #expect(try pixel(width, x: expected[index] - 1, y: 2) == [255, 0, 0, 255], "Width case \(index)")
        #expect(try pixel(width, x: expected[index], y: 2) == [255, 255, 255, 255], "Width case \(index)")
        let height = heights[index].w(2).frame(width: 200, height: 200, alignment: .topLeading).background(.white)
        #expect(try pixel(height, x: 2, y: expected[index] - 1) == [255, 0, 0, 255], "Height case \(index)")
        #expect(try pixel(height, x: 2, y: expected[index]) == [255, 255, 255, 255], "Height case \(index)")
    }
}

@MainActor @Test func sizeBoundsWrapNativeTextAndDoNotConstrainDescendantBoxes() throws {
    let text = Text("alpha beta gamma delta").font(.system(size: 20))
    let bounded = try #require(ImageRenderer(content: text.w(20).maxW(16)).cgImage)
    let native = try #require(ImageRenderer(content: text.frame(width: 64)).cgImage)
    #expect(bounded.width == native.width && bounded.height == native.height)
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let view = HStack(spacing: 0) { red.w(4); blue.w(4) }.h(2).w(20).maxW(16).background(.white)
    let image = try #require(ImageRenderer(content: view).cgImage)
    var redCount = 0
    var blueCount = 0
    for x in 0..<image.width {
        let color = try pixel(image: image, x: x, y: 2)
        if color == [255, 0, 0, 255] { redCount += 1 }
        if color == [0, 0, 255, 255] { blueCount += 1 }
    }
    #expect(image.width == 64 && redCount == 16 && blueCount == 16)
}
@MainActor @Test func automaticSizeBoundsRemeasureContentAtTheirResolvedSize() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let minimum = try #require(ImageRenderer(content: red.minW(8).h(2)).cgImage)
    #expect(minimum.width == 32)
    #expect(try pixel(image: minimum, x: 31, y: 2) == [255, 0, 0, 255])
    let text = Text("alpha beta gamma delta").font(.system(size: 20))
    let bounded = try #require(ImageRenderer(content: text.maxW(16)).cgImage)
    let native = try #require(ImageRenderer(content: text.frame(width: 64)).cgImage)
    #expect(bounded.width <= 64 && bounded.height == native.height)
}
@MainActor @Test func sizeBoundsKeepDecorationsAndScopedThemeLengths() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let styled = red.w(20).background(.blue).padding(0).maxW(16).h(2)
        .frame(width: 120, height: 20, alignment: .topLeading).background(.white)
    #expect(try pixel(styled, x: 63, y: 2) == [255, 0, 0, 255])
    #expect(try pixel(styled, x: 64, y: 2) == [255, 255, 255, 255])
    let token = TW.ThemeLength("width", fallback: 20)
    let scoped = red.w(token).theme(lengths: ["width": 48]).h(6)
    let image = try #require(ImageRenderer(content: scoped).cgImage)
    #expect(image.width == 48 && image.height == 24)
    let replaced = red.w(token).theme(replace: true).h(6).theme(lengths: ["width": 100])
    let reset = try #require(ImageRenderer(content: replaced).cgImage)
    #expect(reset.width == 20 && reset.height == 24)
}
@MainActor @Test func sizeBoundsKeepTextBackgroundsAndIncludeNumericAndThemedPadding() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let label = Text("A").font(.system(size: 20)).w(20).background(red).maxW(16).h(6)
        .frame(width: 120, height: 30, alignment: .topLeading).background(.white)
    #expect(try pixel(label, x: 63, y: 12) == [255, 0, 0, 255])
    #expect(try pixel(label, x: 64, y: 12) == [255, 255, 255, 255])
    let token = TW.ThemeLength("inset", fallback: 0)
    let padded = [
        AnyView(red.w(20).p(2).background(blue).maxW(16).h(6)),
        AnyView(red.w(20).p(token).theme(lengths: ["inset": 8]).background(blue).maxW(16).h(6))
    ]
    for content in padded {
        let view = content.frame(width: 120, height: 40, alignment: .topLeading).background(.white)
        #expect(try pixel(view, x: 8, y: 10) == [255, 0, 0, 255])
        #expect(try pixel(view, x: 0, y: 10) == [0, 0, 255, 255])
        #expect(try pixel(view, x: 63, y: 10) == [0, 0, 255, 255])
        #expect(try pixel(view, x: 64, y: 10) == [255, 255, 255, 255])
    }
}
@MainActor @Test func percentageSizeIncludesPaddingInItsBoundingBox() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let horizontal = red.wFraction(0.5).p(2).background(blue).h(6)
        .frame(width: 200, height: 40, alignment: .topLeading).background(.white)
    #expect(try pixel(horizontal, x: 91, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(horizontal, x: 99, y: 10) == [0, 0, 255, 255])
    #expect(try pixel(horizontal, x: 100, y: 10) == [255, 255, 255, 255])
    let vertical = red.hFraction(0.5).p(2).background(blue).w(6)
        .frame(width: 40, height: 200, alignment: .topLeading).background(.white)
    #expect(try pixel(vertical, x: 10, y: 91) == [255, 0, 0, 255])
    #expect(try pixel(vertical, x: 10, y: 99) == [0, 0, 255, 255])
    #expect(try pixel(vertical, x: 10, y: 100) == [255, 255, 255, 255])
}
#endif
