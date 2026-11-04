import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor @Test func textShadowPreservesGlyphStyleAndDoesNotShadowBackgroundOrShapes() throws {
    for rtl in [false, true] {
        let view = HStack(spacing: 0) {
            Text("H").font(.system(size: 30, design: .monospaced)).foregroundStyle(Color.black)
            Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 10, height: 10)
        }.frame(width: 140, height: 60, alignment: rtl ? .topTrailing : .topLeading)
            .background(Color(.sRGB, red: 0, green: 1, blue: 0))
            .textShadow(color: Color(.sRGB, red: 0, green: 0, blue: 1), x: rtl ? -60 : 60)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: view).cgImage)
        var blue = 0
        for y in 0..<60 { for x in 60..<100 {
            let color = try pixel(image: image, x: x, y: y)
            if color[2] > 200 && color[0] < 20 && color[1] < 20 { blue += 1 }
        } }
        #expect(blue > 50)
        #expect(try pixel(view, x: 130, y: 40) == [0, 255, 0, 255])
        #expect(try pixel(view, x: rtl ? 65 : 85, y: 18) == [0, 255, 0, 255])
    }
}

@MainActor @Test func textShadowDoesNotChangeNativeTextMeasurement() throws {
    let text = Text("Alpha beta gamma delta").font(.system(size: 20)).frame(width: 80)
    let original = try #require(ImageRenderer(content: text).cgImage)
    let shadowed = try #require(ImageRenderer(content: text.textShadow(color: .blue, blur: 8, x: 30, y: 10)).cgImage)
    #expect(original.width == shadowed.width && original.height == shadowed.height)
}
@MainActor @Test func multipleTextShadowsUseIndependentGlyphMasksAndCSSLayerOrder() throws {
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let text = Text("H").font(.system(size: 30, design: .monospaced)).foregroundStyle(.black)
        .frame(width: 140, height: 60, alignment: .topLeading)
        .background(Color.white)
    let image = try #require(ImageRenderer(content: text.textShadow([
        TW.TextShadow(color: blue, x: 40),
        TW.TextShadow(color: red, x: 40),
        TW.TextShadow(color: red, x: 80)
    ])).cgImage)
    var blueCount = 0
    var redCount = 0
    for y in 0..<60 { for x in 40..<110 {
        let color = try pixel(image: image, x: x, y: y)
        if color[2] > 200 && color[0] < 20 && color[1] < 20 {
            #expect(x < 70)
            blueCount += 1
        }
        if color[0] > 200 && color[1] < 20 && color[2] < 20 {
            #expect(x >= 80)
            redCount += 1
        }
    } }
    #expect(blueCount > 50 && redCount > 50)
    let none = try #require(ImageRenderer(content: text.textShadow([])).cgImage)
    #expect(try pixel(image: none, x: 45, y: 20) == [255, 255, 255, 255])
}
@MainActor @Test func nativeTimelineInterpolatesEveryTextShadowLayer() throws {
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    var renderer = TWTextShadowRenderer(color: blue, blur: 0, x: 40, y: 0,
        additional: [TW.TextShadow(color: red, x: 80)])
    #expect(renderer.animatableData - renderer.animatableData == .zero)
    #expect(renderer.animatableData + .zero == renderer.animatableData)
    let timeline = KeyframeTimeline(initialValue: renderer.animatableData) {
        LinearKeyframe(TWTextShadowGeometry(values: [0, 60, 0, 0, 100, 0]), duration: 1)
    }
    renderer.animatableData = timeline.value(time: 0.5)
    let view = Text("H").font(.system(size: 30, design: .monospaced)).foregroundStyle(.black)
        .frame(width: 140, height: 60, alignment: .topLeading)
        .background(Color.white).textRenderer(renderer)
    let image = try #require(ImageRenderer(content: view).cgImage)
    var blueX: [Int] = []
    var redX: [Int] = []
    for y in 0..<60 { for x in 40..<120 {
        let color = try pixel(image: image, x: x, y: y)
        if color[2] > 200 && color[0] < 20 && color[1] < 20 { blueX.append(x) }
        if color[0] > 200 && color[1] < 20 && color[2] < 20 { redX.append(x) }
    } }
    let firstBlue = try #require(blueX.min())
    let firstRed = try #require(redX.min())
    #expect(firstBlue >= 50 && firstBlue < 60)
    #expect(firstRed - firstBlue == 40)
    #expect(blueX.count > 50 && redX.count > 50)
    renderer.animatableData = .zero
    #expect(renderer.x == 0 && renderer.additional[0].x == 0)
}
@MainActor @Test func textShadowOffsetsStayPhysicalInBothLayoutDirections() throws {
    for rtl in [false, true] {
        let view = Text("H").font(.system(size: 30, design: .monospaced)).foregroundStyle(Color.black)
            .textShadow(color: Color(.sRGB, red: 0, green: 0, blue: 1), x: 40, y: 12)
            .offset(x: rtl ? 60 : -60).padding(80).background(Color.white)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: view).cgImage)
        var glyphX: [Int] = []; var glyphY: [Int] = []
        var shadowX: [Int] = []; var shadowY: [Int] = []
        for y in 0..<image.height { for x in 0..<image.width {
            let color = try pixel(image: image, x: x, y: y)
            if color[0] < 20 && color[1] < 20 {
                if color[2] < 20 { glyphX.append(x); glyphY.append(y) }
                else if color[2] > 200 { shadowX.append(x); shadowY.append(y) }
            }
        } }
        let glyphLeft = try #require(glyphX.min())
        let glyphTop = try #require(glyphY.min())
        let shadowLeft = try #require(shadowX.min())
        let shadowTop = try #require(shadowY.min())
        #expect(glyphX.count > 50 && shadowX.count == glyphX.count)
        #expect(shadowLeft - glyphLeft == 40)
        #expect(shadowTop - glyphTop == 12)
    }
}

#endif
