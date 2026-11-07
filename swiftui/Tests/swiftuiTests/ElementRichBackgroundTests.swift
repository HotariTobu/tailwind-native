import SwiftUI
import Testing
@testable import swiftui

@MainActor struct ElementRichBackgroundTests {
    @Test func omittedBackgroundInsetsUseCanonicalBoxesWhileExplicitZeroRemainsAnOverride() {
        let geometry = TWElementGeometry(contentBox: CGRect(x: 25, y: 29, width: 56, height: 36),
            paddingBox: CGRect(x: 17, y: 21, width: 72, height: 52), borderBox: CGRect(x: 13, y: 17, width: 80, height: 60))
        let inherited = twElementBackgroundBoxes(geometry, configuration: TWElementBackgroundGeometry())
        #expect(inherited.padding == geometry.paddingBox && inherited.content == geometry.contentBox)
        let explicit = twElementBackgroundBoxes(geometry, configuration: TWElementBackgroundGeometry(border: EdgeInsets(), padding: EdgeInsets()))
        #expect(explicit.padding == geometry.borderBox && explicit.content == geometry.borderBox)
        let logical = twElementBackgroundBoxes(geometry, configuration: TWElementBackgroundGeometry(
            border: EdgeInsets(top: 1, leading: 6, bottom: 3, trailing: 10), direction: .rightToLeft))
        #expect(logical.padding == CGRect(x: 23, y: 18, width: 64, height: 56))
    }

    @Test func imageDeclarationsAndSolidColorsRemainIndependentProperties() {
        var state = TWElementDecorationState()
        state.apply(.background(.red))
        state.apply(.backgroundImage(TWElementBackgroundPaint(source: .gradient(TWElementBackgroundGradient(
            stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 1)],
            kind: .linear(90, 0, 1), interpolation: .sRGB)))))
        state.apply(.background(.blue))
        #expect(state.background == .blue)
        if case .some(.gradient(_)) = state.backgroundImage?.source {} else { Issue.record("A color declaration must not erase the background image") }
        state.apply(.backgroundImage(TWElementBackgroundPaint(source: .none)))
        #expect(state.background == .blue)
    }

    @Test func linearBackgroundUsesPaddingOriginAndContentClipAtEitherAuthoredUtilityPosition() throws {
        let stops = [Gradient.Stop(color: .red, location: 0), .init(color: .red, location: 0.5),
            .init(color: .blue, location: 0.5), .init(color: .blue, location: 1)]
        let first = Color.clear.bgLinear(stops, degrees: 90, interpolation: .sRGB, clip: .content)
            .w(20).h(15).p(2).border(.black, width: 4, style: .solid)
        let last = Color.clear.w(20).h(15).p(2).border(.black, width: 4, style: .solid)
            .bgLinear(stops, degrees: 90, interpolation: .sRGB, clip: .content)
        let native = HStack(spacing: 0) { Color.red.frame(width: 28); Color.blue.frame(width: 28) }
            .frame(height: 36).padding(12).overlay(Rectangle().strokeBorder(.black, lineWidth: 4))
            .background(.white)
        let expected = try renderedImage(native)
        for view in [AnyView(first), AnyView(last)] {
            let actual = try renderedImage(view.background(.white))
            #expect(actual.width == 80 && actual.height == 60)
            for point in [(2, 30), (8, 30), (20, 30), (60, 30), (40, 8), (40, 52)] {
                let actualColor = try pixel(image: actual, x: point.0, y: point.1)
                let expectedColor = try pixel(image: expected, x: point.0, y: point.1)
                #expect(actualColor == expectedColor)
            }
        }
    }

    @Test func clippedColorDistinguishesOmittedAndExplicitZeroInsetsWithoutMovingForeground() throws {
        let inherited = try renderedImage(Color.clear.w(20).h(15).p(2).border(.black, width: 4, style: .solid)
            .bg(.red, clip: .content).background(.white))
        let explicit = try renderedImage(Color.clear.w(20).h(15).p(2).border(.black, width: 4, style: .solid)
            .bg(.red, clip: .content, border: EdgeInsets(), padding: EdgeInsets()).background(.white))
        let white = try pixel(Color.white.frame(width: 1, height: 1), x: 0, y: 0)
        let red = try pixel(Color.red.frame(width: 1, height: 1), x: 0, y: 0)
        #expect(try pixel(image: inherited, x: 8, y: 30) == white)
        #expect(try pixel(image: explicit, x: 8, y: 30) == red)
        #expect(inherited.width == explicit.width && inherited.height == explicit.height)
    }

    @Test func imageTilingKeepsTheActualNativeImageAndCanonicalPaddingOrigin() throws {
        let pixels = try renderedImage(HStack(spacing: 0) { Color.red; Color.blue }.frame(width: 16, height: 8))
        let image = Image(decorative: pixels, scale: 1).interpolation(.none)
        let red = try pixel(Color.red.frame(width: 1, height: 1), x: 0, y: 0)
        let blue = try pixel(Color.blue.frame(width: 1, height: 1), x: 0, y: 0)
        for source in [image, image.resizable().interpolation(.none)] {
            for size in [TW.BackgroundSize.auto, .points(width: 16, height: 8)] {
                let actual = try renderedImage(Color.clear.bgImage(source, size: size)
                    .w(20).h(15).p(2).border(.black, width: 4, style: .solid).background(.white))
                #expect(actual.width == 80 && actual.height == 60)
                #expect(try pixel(image: actual, x: 5, y: 30) == red)
                #expect(try pixel(image: actual, x: 13, y: 30) == blue)
                #expect(try pixel(image: actual, x: 21, y: 30) == red)
            }
        }
    }

    @Test func explicitZeroImageInsetsAreAnActualPaintOverrideRatherThanAnOmittedDefault() throws {
        let pixels = try renderedImage(HStack(spacing: 0) { Color.red; Color.blue }.frame(width: 16, height: 8))
        let source = Image(decorative: pixels, scale: 1).interpolation(.none)
        let inherited = try renderedImage(Color.clear.w(20).h(15).p(2).border(.black, width: 4, style: .solid)
            .bgImage(source, clip: .content).background(.white))
        let explicit = try renderedImage(Color.clear.w(20).h(15).p(2).border(.black, width: 4, style: .solid)
            .bgImage(source, clip: .content, border: EdgeInsets(), padding: EdgeInsets()).background(.white))
        let white = try pixel(Color.white.frame(width: 1, height: 1), x: 0, y: 0)
        let blue = try pixel(Color.blue.frame(width: 1, height: 1), x: 0, y: 0)
        #expect(try pixel(image: inherited, x: 9, y: 30) == white)
        #expect(try pixel(image: explicit, x: 9, y: 30) == blue)
    }

    @Test func radialAndConicBackgroundsUseTheirActualNativeCenterAndAngle() throws {
        let stops = [Gradient.Stop(color: .red, location: 0), .init(color: .red, location: 0.5),
            .init(color: .blue, location: 0.5), .init(color: .blue, location: 1)]
        let radial = try renderedImage(Color.clear.w(20).h(15)
            .bgRadial(stops, center: UnitPoint(x: 0.25, y: 0.5), interpolation: .sRGB))
        let conic = try renderedImage(Color.clear.w(20).h(15)
            .bgConic(stops, center: UnitPoint(x: 0.25, y: 0.5), degrees: 0, interpolation: .sRGB))
        let nativeConic = try renderedImage(AngularGradient(stops: stops, center: UnitPoint(x: 0.25, y: 0.5), angle: .degrees(-90))
            .frame(width: 80, height: 60))
        let red = try pixel(Color.red.frame(width: 1, height: 1), x: 0, y: 0)
        let blue = try pixel(Color.blue.frame(width: 1, height: 1), x: 0, y: 0)
        #expect(try pixel(image: radial, x: 20, y: 30) == red)
        #expect(try pixel(image: radial, x: 75, y: 2) == blue)
        for point in [(60, 30), (5, 30)] {
            let actual = try pixel(image: conic, x: point.0, y: point.1)
            let native = try pixel(image: nativeConic, x: point.0, y: point.1)
            #expect(actual == native)
            #expect(native[3] > 0 && (point.0 == 60 ? native[0] > native[2] : native[2] > native[0]))
        }
    }

    @Test func conicDirectionDiagnosticKeepsIndependentNativeCanvasAndAngularGradientControls() throws {
        let stops = [Gradient.Stop(color: .red, location: 0), .init(color: .red, location: 0.5),
            .init(color: .blue, location: 0.5), .init(color: .blue, location: 1)]
        let points = [(60, 31), (21, 55), (5, 31), (21, 5)]
        let red = try pixel(Color.red.frame(width: 1, height: 1), x: 0, y: 0)
        let blue = try pixel(Color.blue.frame(width: 1, height: 1), x: 0, y: 0)
        print("ELEMENT_CONIC_COLORS red=\(red) blue=\(blue)")
        // Independent Chrome CSS samples: right, bottom, left, top, avoiding stop rays.
        let cssRed = [[true, true, false, true], [true, true, true, false],
            [false, false, true, false], [false, false, false, true]]
        var nativePixels: [Double: [[UInt8]]] = [:]
        for angle in [-90.0, 0, 90, 180, 270] {
            let canvas = try renderedImage(Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .conicGradient(Gradient(stops: stops),
                    center: CGPoint(x: 20, y: 30), angle: .degrees(angle)))
            }.frame(width: 80, height: 60))
            let angular = try renderedImage(AngularGradient(stops: stops, center: UnitPoint(x: 0.25, y: 0.5), angle: .degrees(angle))
                .frame(width: 80, height: 60))
            let canvasPixels = try points.map { try pixel(image: canvas, x: $0.0, y: $0.1) }
            let angularPixels = try points.map { try pixel(image: angular, x: $0.0, y: $0.1) }
            print("ELEMENT_CONIC_NATIVE angle=\(angle) canvas=\(canvasPixels) angular=\(angularPixels)")
            #expect(canvasPixels == angularPixels)
            nativePixels[angle] = angularPixels
            let cssDegrees = (Int(angle) + 90) % 360
            let pattern = cssRed[cssDegrees / 90]
            for (index, color) in angularPixels.enumerated() {
                #expect(color[3] > 0 && (pattern[index] ? color[0] > color[2] : color[2] > color[0]))
            }
        }
        for degrees in [0.0, 90, 180, 270] {
            let image = try renderedImage(Color.clear.w(20).h(15)
                .bgConic(stops, center: UnitPoint(x: 0.25, y: 0.5), degrees: degrees, interpolation: .sRGB))
            let pixels = try points.map { try pixel(image: image, x: $0.0, y: $0.1) }
            print("ELEMENT_CONIC_PRODUCT degrees=\(degrees) pixels=\(pixels)")
            let native = try #require(nativePixels[degrees - 90])
            #expect(pixels == native)
        }
    }

    @Test func fixedBackgroundPositionIsMeasuredInTheNativeOwnerCoordinateSpace() throws {
        let pixels = try renderedImage(HStack(spacing: 0) { Color.red; Color.blue }.frame(width: 16, height: 8))
        let image = Image(decorative: pixels, scale: 1).interpolation(.none)
        let fixed = Color.clear.w(10).h(10).bgImage(image, attachment: .fixed)
            .padding(.leading, 8).frame(width: 64, height: 40, alignment: .leading).queryViewport()
        let scrolling = Color.clear.w(10).h(10).bgImage(image, attachment: .scroll)
            .padding(.leading, 8).frame(width: 64, height: 40, alignment: .leading).queryViewport()
        let actual = try renderedImage(fixed), relative = try renderedImage(scrolling)
        let red = try pixel(Color.red.frame(width: 1, height: 1), x: 0, y: 0)
        let blue = try pixel(Color.blue.frame(width: 1, height: 1), x: 0, y: 0)
        #expect(try pixel(image: actual, x: 9, y: 20) == blue)
        #expect(try pixel(image: relative, x: 9, y: 20) == red)
    }
}
