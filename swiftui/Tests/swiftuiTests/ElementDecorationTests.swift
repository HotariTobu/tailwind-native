import SwiftUI
import Testing
@testable import swiftui

@MainActor struct ElementDecorationTests {
    @Test func finitePartialCornersUseOneCommonScaleRatherThanIndividualHalfEdgeCaps() {
        #expect(twElementCornerRadii([TW.Radius(80), .none, .none, .none], size: CGSize(width: 100, height: 100)) == [80, 0, 0, 0])
        #expect(twElementCornerRadii([TW.Radius(80), TW.Radius(80), .none, .none], size: CGSize(width: 100, height: 100)) == [50, 50, 0, 0])
        #expect(twElementCornerRadii([.full, .none, .none, .none], size: CGSize(width: 100, height: 100)) == [100, 0, 0, 0])
        #expect(twElementCornerRadii([.full, .full, .full, .full], size: CGSize(width: 100, height: 40)) == [20, 20, 20, 20])
        #expect(twElementCornerRadii([TW.Radius(1e308), TW.Radius(1e308), .none, .none], size: CGSize(width: 100, height: 100)) == [50, 50, 0, 0])
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        let actual = twElementDecorationContour(rect, corners: [TW.Radius(80), .none, .none, .none])
        let native = UnevenRoundedRectangle(topLeadingRadius: 80, bottomLeadingRadius: 0,
            bottomTrailingRadius: 0, topTrailingRadius: 0, style: .circular).path(in: rect)
        for x in stride(from: 1.0, to: 100.0, by: 3) {
            for y in stride(from: 1.0, to: 100.0, by: 3) {
                let point = CGPoint(x: x, y: y)
                #expect(actual.contains(point) == native.contains(point))
            }
        }
        // These interior samples distinguish a genuine 80-point corner from a
        // 50-point cap, independently of antialiasing along the boundary.
        #expect(!actual.contains(CGPoint(x: 15, y: 30)))
        #expect(actual.contains(CGPoint(x: 15, y: 45)))
    }

    @Test func asymmetricBorderInsetsSubtractTheMatchingAxesAfterCommonOuterResolution() {
        let axes = twElementCornerAxes([TW.Radius(80), TW.Radius(10), TW.Radius(12), TW.Radius(7)],
            size: CGSize(width: 100, height: 100), insets: TWBoxInsets(top: 9, right: 17, bottom: 23, left: 5))
        #expect(axes == [CGSize(width: 75, height: 71), CGSize(width: 0, height: 1),
            CGSize(width: 0, height: 0), CGSize(width: 2, height: 0)])
        let zero = twElementShadowContour(CGRect(x: 0, y: 0, width: 100, height: 100),
            cornerRadii: Array(repeating: .zero, count: 4), spread: 10)
        #expect(zero.contains(CGPoint(x: -9, y: -9)))
    }

    @Test func canonicalContoursMatchIndependentChromeCssInteriorSamples() {
        // Owned Headless Chrome 157.0.8103.38, DPR 1, actual 100x100 border box.
        // Evidence: /tmp/tailwind-native-element-radius-oracle-evidence.json.
        // DOM hit tests use exact CSS points; screenshot samples use pixel centers.
        let box = CGRect(x: 0, y: 0, width: 100, height: 100)
        let corners = [TW.Radius(80), TW.Radius.none, .none, .none]
        let outer = twElementDecorationContour(box, corners: corners)
        let cssHits: [(CGPoint, Bool)] = [(CGPoint(x: 15, y: 30), false), (CGPoint(x: 30, y: 15), false),
            (CGPoint(x: 15, y: 45), true), (CGPoint(x: 40, y: 40), true),
            (CGPoint(x: 50, y: 10), true), (CGPoint(x: 90, y: 10), true), (CGPoint(x: 1, y: 99), true)]
        for (point, expected) in cssHits { #expect(outer.contains(point) == expected) }
        let padding = twElementDecorationContour(box, corners: corners,
            insets: TWBoxInsets(top: 9, right: 17, bottom: 23, left: 5))
        let cssPadding: [(CGPoint, Bool)] = [(CGPoint(x: 6.5, y: 60.5), false),
            (CGPoint(x: 10.5, y: 55.5), true), (CGPoint(x: 15.5, y: 35.5), false),
            (CGPoint(x: 20.5, y: 45.5), true), (CGPoint(x: 50.5, y: 20.5), true),
            (CGPoint(x: 90.5, y: 20.5), false), (CGPoint(x: 90.5, y: 80.5), false),
            (CGPoint(x: 60.5, y: 75.5), true), (CGPoint(x: 20.5, y: 75.5), true),
            (CGPoint(x: 6.5, y: 78.5), false), (CGPoint(x: 20.5, y: 78.5), false)]
        for (point, expected) in cssPadding { #expect(padding.contains(point) == expected) }
        let sharpShadow = twElementShadowContour(box, cornerRadii: Array(repeating: .zero, count: 4), spread: 10)
        for point in [CGPoint(x: -8.5, y: -8.5), CGPoint(x: -4.5, y: -4.5), CGPoint(x: 109.5, y: 109.5)] {
            #expect(sharpShadow.contains(point) && !outer.contains(point))
        }
    }

    @Test func fullAndSideDeclarationsShareTheGeometryReducerAndNoneRemovesItsWidth() {
        var state = TWElementDecorationState()
        state.apply(.border(TWElementBorderDeclaration(sides: [.top, .right, .bottom, .left],
            color: .red, width: 4, style: .solid, radiusOverride: nil)))
        state.apply(.border(TWElementBorderDeclaration(sides: [.left], color: .blue,
            width: 7, style: .solid, radiusOverride: nil)))
        #expect(state.effectiveBorderWidths == TWBoxInsets(top: 4, right: 4, bottom: 4, left: 7))
        #expect(state.borders[3].color == .blue && state.borders[1].color == .red)
        state.apply(.border(TWElementBorderDeclaration(sides: [.top], color: .clear,
            width: 9, style: .solid, radiusOverride: nil)))
        #expect(state.effectiveBorderWidths.top == 9)
        state.apply(.border(TWElementBorderDeclaration(sides: [.top], color: .red,
            width: 9, style: .none, radiusOverride: nil)))
        #expect(state.effectiveBorderWidths.top == 0 && state.effectiveBorderWidths.left == 7)
        state.apply(.border(TWElementBorderDeclaration(sides: [.top, .right, .bottom, .left],
            color: .green, width: 1, style: .solid, radiusOverride: nil)))
        #expect(state.effectiveBorderWidths == TWBoxInsets(top: 1, right: 1, bottom: 1, left: 1))
    }

    @Test func resolvedLogicalCornersRetainEachDeclarationsOwnDirection() {
        var state = TWElementDecorationState()
        var earlier = TWCornerDeclaration(target: .s, radius: TW.Radius(12))
        earlier.direction = .rightToLeft
        state.apply(.corner(earlier))
        var later = TWCornerDeclaration(target: .e, radius: TW.Radius(8))
        later.direction = .leftToRight
        state.apply(.corner(later))
        #expect(state.corners == [.none, TW.Radius(8), TW.Radius(8), .none])
    }

    @Test func genericPaintDeclarationsBootstrapTheSameBorderBoxBeforeOrAfterSizingAndPadding() throws {
        let expected = try renderedImage(Rectangle().fill(.black).frame(width: 80, height: 40)
            .overlay(Rectangle().strokeBorder(.red, lineWidth: 2)))
        let variants = [
            AnyView(Color.clear.bg(.black).border(.red, width: 2, style: .solid).w(20).h(10).p(2)),
            AnyView(Color.clear.w(20).h(10).p(2).bg(.black).border(.red, width: 2, style: .solid)),
            AnyView(Color.clear.p(2).border(.red, width: 2, style: .solid).bg(.black).w(20).h(10))
        ]
        let expectedData = try #require(expected.dataProvider?.data) as Data
        for view in variants {
            let image = try renderedImage(view)
            #expect(image.width == 80 && image.height == 40)
            let data = try #require(image.dataProvider?.data) as Data
            #expect(data == expectedData)
        }
    }
}
