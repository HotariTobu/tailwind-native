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
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let white = Color(.sRGB, red: 1, green: 1, blue: 1)
    let styles = [AnyShapeStyle(LinearGradient(colors: [red, blue], startPoint: .leading, endPoint: .trailing)),
                  AnyShapeStyle(RadialGradient(colors: [red, blue], center: .center, startRadius: 0, endRadius: 25)),
                  AnyShapeStyle(AngularGradient(colors: [red, blue, red], center: .center))]
    for (styleIndex, style) in styles.enumerated() {
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            func scene<Overlay: View>(_ overlay: Overlay) -> some View {
                Circle().fill(style).frame(width: 40, height: 40).overlay(overlay)
                    .frame(width: 80, height: 80).background(white).environment(\.layoutDirection, direction)
            }
            let native = scene(Circle().stroke(style, style: StrokeStyle(lineWidth: 4, miterLimit: 4)))
            let plain = Circle().fill(style).frame(width: 40, height: 40)
                .frame(width: 80, height: 80).background(white).environment(\.layoutDirection, direction)
            let painted = scene(Circle().stroke(style, width: 4))
            let zero = scene(Circle().stroke(style, width: 0))
            for (width, pair) in [(4, try nativeShapeComparison(painted, native)),
                                  (0, try nativeShapeComparison(zero, plain))] {
                #expect(pair.0.width == pair.1.width && pair.0.height == pair.1.height)
                let actual = try #require(pair.0.dataProvider?.data) as Data
                let expected = try #require(pair.1.dataProvider?.data) as Data
                #expect(actual == expected, shapePixelDifference(actual, expected, style: styleIndex, direction: direction, width: width))
            }
            let identical = try nativeShapeComparison(plain, plain)
            #expect(try #require(identical.0.dataProvider?.data) as Data == #require(identical.1.dataProvider?.data) as Data)
            let visible = try nativeShapeComparison(native, plain)
            #expect(try #require(visible.0.dataProvider?.data) as Data != #require(visible.1.dataProvider?.data) as Data)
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

#if os(macOS)
// Native gradient rasterization can vary across captures and device positions.
// Draw one prepared display list at the same device origin in identical contexts.
@MainActor private func nativeShapeComparison<Actual: View, Expected: View>(_ actual: Actual, _ expected: Expected) throws -> (CGImage, CGImage) {
    let renderer = ImageRenderer(content: HStack(spacing: 0) { actual; expected }.environment(\.layoutDirection, .leftToRight))
    var reportedSize: CGSize?
    var images: (CGImage, CGImage)?
    renderer.render(rasterizationScale: 1) { size, draw in
        reportedSize = size
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let left = CGContext(data: nil, width: 80, height: 80, bitsPerComponent: 8, bytesPerRow: 320,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let right = CGContext(data: nil, width: 80, height: 80, bitsPerComponent: 8, bytesPerRow: 320,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        draw(left)
        right.translateBy(x: -80, y: 0)
        draw(right)
        if let a = left.makeImage(), let b = right.makeImage() { images = (a, b) }
    }
    try #require(reportedSize == CGSize(width: 160, height: 80))
    let pair = try #require(images)
    try #require(pair.0.width == 80 && pair.0.height == 80 && pair.1.width == 80 && pair.1.height == 80)
    try #require(pair.0.bytesPerRow == 320 && pair.1.bytesPerRow == 320)
    return pair
}

private func shapePixelDifference(_ actual: Data, _ expected: Data, style: Int, direction: LayoutDirection, width: Int) -> Comment {
    let index = zip(actual, expected).enumerated().first { $0.element.0 != $0.element.1 }?.offset
    let first = index.map { "pixel(\(($0 / 4) % 80),\(($0 / 4) / 80)) channel\($0 % 4):\(actual[$0])/\(expected[$0])" } ?? "lengths \(actual.count)/\(expected.count)"
    return Comment(rawValue: "style=\(style) direction=\(direction) width=\(width) firstDiff=\(first)")
}
#endif
