import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
private let gradientBoxRed = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 0.7)
private let gradientBoxBlue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 0.9)

@MainActor @ViewBuilder private func gradientBoxPaint(_ kind: Int, interpolation: TW.GradientInterpolation,
    origin: TW.BackgroundBox, clip: TW.BackgroundBox, border: EdgeInsets, padding: EdgeInsets,
    rounded: Bool = false) -> some View {
    let stops: [Gradient.Stop] = [.init(color: gradientBoxRed, location: 0), .init(color: gradientBoxBlue, location: 1)]
    let shape = RoundedRectangle(cornerRadius: rounded ? 12 : 0, style: .circular)
    switch kind {
    case 0: Color.clear.bgLinear(stops, degrees: 90, interpolation: interpolation, origin: origin, clip: clip,
        border: border, padding: padding, clipShape: shape)
    case 1: Color.clear.bgRadial(stops, center: UnitPoint(x: 0.2, y: 0.7), interpolation: interpolation,
        origin: origin, clip: clip, border: border, padding: padding, clipShape: shape)
    default: Color.clear.bgConic(stops, center: UnitPoint(x: 0.2, y: 0.7), degrees: 37, interpolation: interpolation,
        origin: origin, clip: clip, border: border, padding: padding, clipShape: shape)
    }
}

@MainActor @ViewBuilder private func gradientBoxReference(_ kind: Int, interpolation: TW.GradientInterpolation) -> some View {
    let stops: [Gradient.Stop] = [.init(color: gradientBoxRed, location: 0), .init(color: gradientBoxBlue, location: 1)]
    switch kind {
    case 0: Color.clear.twBgLinear(stops, degrees: 90, interpolation: interpolation, maskMode: .alpha)
    case 1: nativeRadialBoxReference(interpolation)
    default: Color.clear.twBgConic(stops, center: UnitPoint(x: 0.2, y: 0.7), degrees: 37, interpolation: interpolation, maskMode: .alpha)
    }
}

private func nativeRadialBoxReference(_ interpolation: TW.GradientInterpolation) -> some View {
    let stops = (0...64).map { index -> Gradient.Stop in
        let position = Double(index) / 64
        let red = 0.7 * (1 - position), blue = 0.9 * position
        let opacity = red + blue
        let blueWeight = blue / opacity
        let color: Color
        switch interpolation {
        case .sRGB:
            color = Color(.sRGB, red: red / opacity, green: 0, blue: blueWeight, opacity: opacity)
        case .linearRGB:
            color = Color(.sRGBLinear, red: red / opacity, green: 0, blue: blueWeight, opacity: opacity)
        case .oklab:
            // CSS Color 4's OKLab coordinates for the fixture's sRGB red and blue.
            let l = 0.6279553606 - 0.1759416422 * blueWeight
            let a = 0.2248630611 - 0.2573200452 * blueWeight
            let b = 0.1258462985 - 0.4373744462 * blueWeight
            let x = pow(l + 0.3963377774 * a + 0.2158037573 * b, 3)
            let y = pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
            let z = pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)
            color = Color(.sRGBLinear, red: 4.0767416621 * x - 3.3077115913 * y + 0.2309699292 * z,
                green: -1.2684380046 * x + 2.6097574011 * y - 0.3413193965 * z,
                blue: -0.0041960863 * x - 0.7034186147 * y + 1.7076147010 * z, opacity: opacity)
        }
        return Gradient.Stop(color: color, location: position)
    }
    return Canvas { context, size in
        let scale = (0.7 * size.height) / (0.8 * size.width)
        var drawing = context
        drawing.scaleBy(x: 1, y: scale)
        let field = Path(CGRect(x: 0, y: 0, width: size.width, height: size.height / scale))
        let center = CGPoint(x: 0.2 * size.width, y: 0.7 * size.height / scale)
        drawing.fill(field, with: .radialGradient(Gradient(stops: stops), center: center,
            startRadius: 0, endRadius: 0.8 * size.width * sqrt(2)))
    }
}

@MainActor @Test func gradientBackgroundBoxesPreservePhysicalCoordinatesInterpolationAndForeground() throws {
    let border = EdgeInsets(top: 4, leading: 10, bottom: 8, trailing: 20)
    let padding = EdgeInsets(top: 6, leading: 5, bottom: 12, trailing: 8)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for kind in 0..<3 { for interpolation in [TW.GradientInterpolation.oklab, .sRGB, .linearRGB] {
            for origin in [TW.BackgroundBox.border, .padding, .content] {
                let positioning = twBackgroundRect(size: CGSize(width: 100, height: 80), box: origin,
                    border: border, padding: padding, direction: direction)
                let reference = try renderedImage(gradientBoxReference(kind, interpolation: interpolation)
                    .frame(width: positioning.width, height: positioning.height).background(.white))
                for clip in [TW.BackgroundBox.border, .padding, .content] {
                    let painting = twBackgroundRect(size: CGSize(width: 100, height: 80), box: clip,
                        border: border, padding: padding, direction: direction)
                    let scene = Color.clear.frame(width: 100, height: 80)
                        .overlay(alignment: .topLeading) { Color(.sRGB, red: 1, green: 0, blue: 1).frame(width: 8, height: 8) }
                        .background { gradientBoxPaint(kind, interpolation: interpolation, origin: origin, clip: clip, border: border, padding: padding) }
                        .background(.white).environment(\.layoutDirection, direction)
                    let rendered = try renderedImage(scene)
                    // Avoid the conic discontinuity's antialiased pixel: symbol and direct native gradient
                    // layers can assign different coverage there. Physical angles have a separate regression.
                    for y in [2, 12, 40, 65, 75] { for x in [2, 12, 22, 45, 75, 90, 98] {
                        let point = CGPoint(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5)
                        let foreground = y < 8 && (direction == .leftToRight ? x < 8 : x >= 92)
                        let expected: [UInt8]
                        if foreground { expected = [255, 0, 255, 255] }
                        else if !painting.contains(point) { expected = [255, 255, 255, 255] }
                        else {
                            func wrapped(_ value: Int, _ length: Int) -> Int { (value % length + length) % length }
                            expected = try pixel(image: reference, x: wrapped(x - Int(positioning.minX), reference.width),
                                y: wrapped(y - Int(positioning.minY), reference.height))
                        }
                        let actual = try pixel(image: rendered, x: x, y: y)
                        #expect(zip(actual, expected).allSatisfy { abs(Int($0) - Int($1)) <= 2 },
                            "kind=\(kind), interpolation=\(interpolation), origin=\(origin), clip=\(clip), direction=\(direction), point=\(point), actual=\(actual), expected=\(expected)")
                    } }
                }
            }
        } }
    }
}

@MainActor @Test func nativeRoundedShapesClipOnlyBackgroundPaint() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] { for solid in [false, true] {
        let base = Color.clear.frame(width: 60, height: 40)
            .overlay(alignment: .topLeading) { Color(.sRGB, red: 0, green: 0, blue: 1).frame(width: 5, height: 5) }
        let paint = Group {
            if solid { base.bg(red, clip: .border, clipShape: TW.logicalRoundedShape(topStart: .xl)) }
            else { base.bgLinear([.init(color: red, location: 0), .init(color: red, location: 1)],
                clipShape: TW.logicalRoundedShape(topStart: .xl)) }
        }.background(.white).environment(\.layoutDirection, direction)
        let image = try renderedImage(paint)
        let x = direction == .leftToRight ? 0 : 59
        #expect(try pixel(image: image, x: x, y: 0) == [0, 0, 255, 255], "foreground is not clipped")
        #expect(try pixel(image: image, x: x, y: 6) == [255, 255, 255, 255], "rounded background corner")
        #expect(try pixel(image: image, x: direction == .leftToRight ? 59 : 0, y: 6) == [255, 0, 0, 255], "physical opposite corner remains square")
        #expect(try pixel(image: image, x: 30, y: 20) == [255, 0, 0, 255])
    } }
}

@MainActor @Test func radialBackgroundSamplesAgainstThePhysicalEllipse() throws {
    let stops: [Gradient.Stop] = [.init(color: .black, location: 0), .init(color: .white, location: 1)]
    let center = UnitPoint(x: 0.2, y: 0.7)
    let actual = try renderedImage(Color.clear.frame(width: 57, height: 50)
        .bgRadial(stops, center: center, interpolation: .sRGB, origin: .border))
    // CSS farthest-corner ellipse at (11.4, 35), through the top-right corner.
    for (x, y) in [(12, 2), (5, 6), (26, 2), (37, 22), (50, 40), (48, 10)] {
        let dx = (Double(x) + 0.5 - 11.4) / 45.6
        let dy = (Double(y) + 0.5 - 35) / 35
        let ideal = Int((min(1, hypot(dx, dy) / sqrt(2)) * 255).rounded())
        let measured = try pixel(image: actual, x: x, y: y)
        #expect(measured[3] == 255 && measured.prefix(3).allSatisfy { abs(Int($0) - ideal) <= 2 },
            "point=\(x),\(y), CSS=\(ideal), actual=\(measured)")
    }
}
#endif
