import SwiftUI
import Testing
import Combine
@testable import swiftui

struct CompoundTestShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        path.addRect(rect.insetBy(dx: rect.width / 4, dy: rect.height / 4))
        return path
    }
}

@MainActor private final class ShapeThemeTestState: ObservableObject {
    @Published var colors: [String: Color] = [:]
    @Published var replace = false
}
private struct ShapeThemeTestScene: View {
    @ObservedObject var state: ShapeThemeTestState
    var body: some View {
        let red = Color(.sRGB, red: 1, green: 0, blue: 0)
        let green = Color(.sRGB, red: 0, green: 1, blue: 0)
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
        Rectangle().fill(TW.ThemeColor("fill", fallback: green, opacityPercent: 50)).frame(width: 40, height: 40)
            .overlay(Rectangle().stroke(TW.ThemeColor("stroke", fallback: blue), width: 4))
            .frame(width: 80, height: 80).background(Color.white)
            .theme(colors: state.colors, replace: state.replace).theme(colors: ["fill": red, "stroke": red])
    }
}

#if os(macOS)
@MainActor @Test func nativeShapeStrokeIsCenteredAndZeroRemovesThePaint() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let white = Color(.sRGB, red: 1, green: 1, blue: 1)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for width: CGFloat in [0, 4] {
            let view = Rectangle().fill(red).frame(width: 40, height: 40)
                .overlay(Rectangle().stroke(blue, width: width))
                .frame(width: 80, height: 80).background(white).environment(\.layoutDirection, direction)
            let image = try #require(ImageRenderer(content: view).cgImage)
            #expect(try pixel(image: image, x: 40, y: 40) == [255, 0, 0, 255])
            #expect(try pixel(image: image, x: 17, y: 40) == [255, 255, 255, 255])
            #expect(try pixel(image: image, x: 19, y: 40) == (width == 0 ? [255, 255, 255, 255] : [0, 0, 255, 255]))
            #expect(try pixel(image: image, x: 20, y: 40) == (width == 0 ? [255, 0, 0, 255] : [0, 0, 255, 255]))
            #expect(try pixel(image: image, x: 23, y: 40) == [255, 0, 0, 255])
        }
    }
}

@MainActor @Test func nativeNonrectangularShapesKeepTheirFillAndStrokeGeometry() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let white = Color(.sRGB, red: 1, green: 1, blue: 1)
    let view = Circle().fill(red).frame(width: 40, height: 40)
        .overlay(Circle().stroke(blue, width: 4)).frame(width: 80, height: 80).background(white)
    let image = try #require(ImageRenderer(content: view).cgImage)
    #expect(try pixel(image: image, x: 20, y: 20) == [255, 255, 255, 255])
    #expect(try pixel(image: image, x: 40, y: 40) == [255, 0, 0, 255])
    #expect(try pixel(image: image, x: 19, y: 40) == [0, 0, 255, 255])
}
@MainActor @Test func nativeGradientShapeStylesReachTheStrokeWithoutChangingGeometry() throws {
    // CGImage storage may use different row strides; compare the displayed sRGB pixels.
    func rgbaPixels(_ image: CGImage) throws -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        try bytes.withUnsafeMutableBytes { storage in
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            let context = try #require(CGContext(data: storage.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return bytes
    }
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let white = Color(.sRGB, red: 1, green: 1, blue: 1)
    let styles = [AnyShapeStyle(LinearGradient(colors: [red, blue], startPoint: .leading, endPoint: .trailing)),
                  AnyShapeStyle(RadialGradient(colors: [red, blue], center: .center, startRadius: 0, endRadius: 25)),
                  AnyShapeStyle(AngularGradient(colors: [red, blue, red], center: .center))]
    for style in styles {
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let painted = Circle().fill(style).frame(width: 40, height: 40)
                .overlay(Circle().stroke(style, width: 4)).frame(width: 80, height: 80).background(white)
                .environment(\.layoutDirection, direction)
            let native = Circle().fill(style).frame(width: 40, height: 40)
                .overlay(Circle().stroke(style, style: StrokeStyle(lineWidth: 4, miterLimit: 4)))
                .frame(width: 80, height: 80).background(white).environment(\.layoutDirection, direction)
            let actual = try #require(ImageRenderer(content: painted).cgImage)
            let expected = try #require(ImageRenderer(content: native).cgImage)
            #expect(actual.width == expected.width && actual.height == expected.height)
            #expect(Array(try #require(actual.dataProvider?.data) as Data) == Array(try #require(expected.dataProvider?.data) as Data))
            let zero = Circle().fill(style).frame(width: 40, height: 40)
                .overlay(Circle().stroke(style, width: 0)).frame(width: 80, height: 80).background(white)
                .environment(\.layoutDirection, direction)
            let noStroke = Circle().fill(style).frame(width: 40, height: 40)
                .frame(width: 80, height: 80).background(white).environment(\.layoutDirection, direction)
            let empty = try #require(ImageRenderer(content: zero).cgImage)
            let filled = try #require(ImageRenderer(content: noStroke).cgImage)
            #expect(empty.width == filled.width && empty.height == filled.height)
            #expect(try rgbaPixels(empty) == rgbaPixels(filled))
        }
    }
}
@MainActor @Test func nativeCompoundShapeFillRulesPreserveHolesWithColorsAndGradients() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let white = Color(.sRGB, red: 1, green: 1, blue: 1)
    let styles = [AnyShapeStyle(red), AnyShapeStyle(LinearGradient(colors: [red, blue], startPoint: .leading, endPoint: .trailing))]
    for style in styles {
        for evenOdd in [false, true, false] {
            let view = CompoundTestShape().fill(style, evenOdd: evenOdd).frame(width: 40, height: 40)
                .frame(width: 80, height: 80).background(white)
            let image = try #require(ImageRenderer(content: view).cgImage)
            let middle = try pixel(image: image, x: 40, y: 40)
            #expect((middle == [255, 255, 255, 255]) == evenOdd)
            #expect(try pixel(image: image, x: 25, y: 40) != [255, 255, 255, 255])
            #expect(try pixel(image: image, x: 15, y: 40) == [255, 255, 255, 255])
        }
    }
}
@MainActor @Test func nativeCompoundShapeStrokeKeepsEveryContour() throws {
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let white = Color(.sRGB, red: 1, green: 1, blue: 1)
    let view = CompoundTestShape().stroke(blue, width: 4).frame(width: 40, height: 40)
        .frame(width: 80, height: 80).background(white)
    let image = try #require(ImageRenderer(content: view).cgImage)
    #expect(try pixel(image: image, x: 20, y: 40) == [0, 0, 255, 255])
    #expect(try pixel(image: image, x: 30, y: 40) == [0, 0, 255, 255])
    #expect(try pixel(image: image, x: 40, y: 40) == [255, 255, 255, 255])
}
@MainActor @Test func nativeThemeShapeStylesUpdateInPlaceAndHonorFallbackReplacementAndOpacity() async throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let state = ShapeThemeTestState()
    let renderer = ImageRenderer(content: ShapeThemeTestScene(state: state))
    let cases: [([String: Color], Bool, Color, Color)] = [
        ([:], false, red, red), (["fill": blue], false, blue, red),
        ([:], true, green, blue), (["stroke": green], false, red, green), ([:], false, red, red)
    ]
    for (colors, replace, fill, stroke) in cases {
        state.colors = colors; state.replace = replace
        try await Task.sleep(for: .milliseconds(20))
        let actual = try #require(renderer.cgImage)
        let reference = Rectangle().fill(fill.opacity(0.5)).frame(width: 40, height: 40)
            .overlay(Rectangle().stroke(stroke, style: StrokeStyle(lineWidth: 4, miterLimit: 4)))
            .frame(width: 80, height: 80).background(Color.white)
        let expected = try #require(ImageRenderer(content: reference).cgImage)
        #expect(Array(try #require(actual.dataProvider?.data) as Data) == Array(try #require(expected.dataProvider?.data) as Data))
    }
}
#endif
