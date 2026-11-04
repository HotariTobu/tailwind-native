import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor @Test func preflightButtonRemovesChromeWithoutAddingPaddingOrMinimumSize() throws {
    for disabled in [false, true] {
        for size in [CGSize(width: 1, height: 1), CGSize(width: 12, height: 8), CGSize(width: 80, height: 30)] {
            let label = Color.red.frame(width: size.width, height: size.height)
            let reset = ImageRenderer(content: Button(action: {}) { label }.preflight().disabled(disabled))
            let native = ImageRenderer(content: Button(action: {}) { label }.buttonStyle(.plain).disabled(disabled))
            reset.scale = 1
            native.scale = 1
            let actual = try #require(reset.cgImage)
            let expected = try #require(native.cgImage)
            #expect(actual.width == Int(size.width) && actual.height == Int(size.height))
            #expect(actual.width == expected.width && actual.height == expected.height)
            let actualPixels = try #require(actual.dataProvider?.data) as Data
            let expectedPixels = try #require(expected.dataProvider?.data) as Data
            #expect(actualPixels == expectedPixels)
        }
    }
}

@MainActor @Test func preflightInheritsNativeForegroundStyles() throws {
    for scheme in [ColorScheme.light, .dark] {
        let actual = Rectangle().fill(.foreground).size(5).preflight()
            .foregroundStyle(Color.red).environment(\.colorScheme, scheme)
        let expected = Rectangle().fill(.foreground).size(5)
            .foregroundStyle(Color.red).environment(\.colorScheme, scheme)
        #expect(try pixel(actual, x: 10, y: 10) == pixel(expected, x: 10, y: 10))
        let nested = VStack {
            Rectangle().fill(.foreground).frame(width: 20, height: 20).preflight()
        }.foregroundStyle(Color.blue).environment(\.colorScheme, scheme)
        let nativeNested = VStack {
            Rectangle().fill(.foreground).frame(width: 20, height: 20)
        }.foregroundStyle(Color.blue).environment(\.colorScheme, scheme)
        let expectedPixel = try pixel(nativeNested, x: 10, y: 10)
        #expect(expectedPixel[3] == 255)
        #expect(try pixel(nested, x: 10, y: 10) == expectedPixel)
    }
}

@MainActor @Test func preflightKeepsExplicitTextUtilitiesAndNativeFonts() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    #expect(try pixel(Rectangle().fill(.foreground).size(5).preflight().text(red), x: 10, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(Rectangle().fill(.tint).size(5).preflight().tint(red), x: 10, y: 10) == [255, 0, 0, 255])
    let brand = TW.ThemeColor("brand", fallback: red)
    #expect(try pixel(Rectangle().fill(.foreground).size(5).preflight().text(brand).theme(colors: ["brand": blue]), x: 10, y: 10) == [0, 0, 255, 255])
    let reference = try #require(ImageRenderer(content: Text("Native\nNative").text(.xxl)).cgImage)
    let styled = try #require(ImageRenderer(content: Text("Native\nNative").preflight().text(.xxl)).cgImage)
    #expect(styled.width == reference.width && styled.height == reference.height)
    let native = try #require(ImageRenderer(content: Text("Native").font(.system(size: 32))).cgImage)
    let reset = try #require(ImageRenderer(content: Text("Native").preflight().font(.system(size: 32))).cgImage)
    #expect(reset.width == native.width)
}
#endif
