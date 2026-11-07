import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor struct RoundedDeclarationCounterexampleTests {
    @Test func laterNoneMustReplaceOnlyTheEarlierUtilityClip() throws {
        let base = ZStack { Color.clear }.frame(width: 40, height: 40).bg(.black)
        let nativeRectangle = try renderedImage(base.clipShape(Rectangle()).background(.white))
        let nativeCircle = try renderedImage(base.clipShape(Circle()).background(.white))
        let actual = try renderedImage(base.rounded(.full).rounded(.none).background(.white))
        let rectangle = try #require(nativeRectangle.dataProvider?.data) as Data
        let circle = try #require(nativeCircle.dataProvider?.data) as Data
        #expect(rectangle != circle, "Independent native shape controls must paint different corners")
        #expect(try #require(actual.dataProvider?.data) as Data == rectangle)
    }

    @Test func replacingAnEarlierClipWithARectangleIsNotNeutralForOverflow() throws {
        // Native frame changes the proposed box; it does not clip the 60-point content.
        let overflowing = ZStack { Color.black.frame(width: 60, height: 60) }
            .frame(width: 20, height: 20).bg(.red)
        let expected = try renderedImage(overflowing.frame(width: 60, height: 60)
            .background(.white))
        let earlierRectangle = try renderedImage(overflowing.clipShape(Rectangle())
            .frame(width: 60, height: 60).clipShape(Rectangle()).background(.white))
        let actual = try renderedImage(overflowing.rounded(.full)
            .frame(width: 60, height: 60).rounded(.none).background(.white))
        let singleNativeClip = try #require(expected.dataProvider?.data) as Data
        #expect(try #require(earlierRectangle.dataProvider?.data) as Data != singleNativeClip,
            "A rectangular earlier clip still removes native overflowing content")
        #expect(try #require(actual.dataProvider?.data) as Data == singleNativeClip)
    }

    @Test func callerNativeClipMustRemainAfterUtilityReset() throws {
        let base = Color.black.frame(width: 40, height: 40).clipShape(Circle())
        let reference = try renderedImage(base.clipShape(Rectangle()).background(.white))
        let actual = try renderedImage(base.rounded(.full).rounded(.none).background(.white))
        #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data)
    }

    @Test func normalContainerRoundsDecorationsWithoutClippingVisibleChildren() throws {
        let content = overflowingCorner()
        let native = content.background(Circle().fill(red))
        let visible = try renderedImage(native.padding(20).background(.white))
        let hidden = try renderedImage(native.clipShape(Circle()).padding(20).background(.white))
        let actual = try renderedImage(content.bg(red).rounded(.full).padding(20).background(.white))

        // These points are away from the antialiased edge. The first is
        // inside the rectangular box and outside its rounded curve.
        for (x, y) in [(58, 58), (70, 70)] {
            #expect(try pixel(image: visible, x: x, y: y) == [0, 0, 255, 255])
            #expect(try pixel(image: hidden, x: x, y: y) == [255, 255, 255, 255])
        }
        try expectPixels(actual, matching: visible, at: [(21, 21), (40, 40), (58, 58), (70, 70)])
    }

    @Test func explicitOverflowHiddenUsesTheRoundedCurve() throws {
        let content = overflowingCorner()
        let native = content.background(Circle().fill(red))
        let rounded = try renderedImage(native.clipShape(Circle()).padding(20).background(.white))
        let rectangular = try renderedImage(native.clipped().padding(20).background(.white))
        #expect(try pixel(image: rounded, x: 58, y: 58) == [255, 255, 255, 255])
        #expect(try pixel(image: rectangular, x: 58, y: 58) == [0, 0, 255, 255])

        let declaredAfterRadius = try renderedImage(content.bg(red).rounded(.full).overflowHidden()
            .padding(20).background(.white))
        let declaredBeforeRadius = try renderedImage(content.overflowHidden().rounded(.full).bg(red)
            .padding(20).background(.white))
        for actual in [declaredAfterRadius, declaredBeforeRadius] {
            try expectPixels(actual, matching: rounded, at: [(21, 21), (40, 40), (58, 58), (70, 70)])
        }
    }

    @Test func overflowClipsOriginalForegroundAtThePaddingEdge() throws {
        let content = ZStack { blue.frame(width: 40, height: 40) }
            .frame(width: 40, height: 40)
        let reference = try renderedImage(content.clipShape(Circle().inset(by: 6))
            .background(Circle().fill(red)).padding(10).background(.white))
        let borderBoxClip = try renderedImage(content.clipShape(Circle())
            .background(Circle().fill(red)).padding(10).background(.white))
        let actual = try renderedImage(content.size(10).border(red, width: 6, style: .solid).rounded(.full)
            .overflowHidden().padding(10).background(.white))

        #expect(try pixel(image: reference, x: 13, y: 30) == [255, 0, 0, 255])
        #expect(try pixel(image: borderBoxClip, x: 13, y: 30) == [0, 0, 255, 255])
        try expectPixels(actual, matching: reference, at: [(11, 11), (13, 30), (19, 19), (30, 30)])
    }

    @Test func overflowDoesNotMirrorResolvedPhysicalPaddingEdgesInRTL() throws {
        let original = ZStack { blue.frame(width: 80, height: 60) }.frame(width: 40, height: 24)
        let box = original.w(10).h(6).borderT(.clear, width: 4).borderR(.clear, width: 2)
            .borderB(.clear, width: 1).borderL(.clear, width: 6).roundedSS(12.0)
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let clipped = try renderedImage(box.overflowHidden().environment(\.layoutDirection, direction)
                .padding(12).background(.white))
            let unclipped = try renderedImage(box.environment(\.layoutDirection, direction)
                .padding(12).background(.white))
            let rtl = direction == .rightToLeft
            // Padding edge [6,38) × [4,23). The logical top corner is
            // rounded at the left in LTR and at the right in RTL.
            for (x, y, paintsBlue) in [(2, 12, false), (39, 12, false), (6, 12, true), (37, 12, true),
                                       (6, 4, rtl), (37, 4, !rtl), (20, 2, false), (20, 22, true)] {
                let candidate = try pixel(image: clipped, x: x + 12, y: y + 12)
                let positive = try pixel(image: unclipped, x: x + 12, y: y + 12)
                let expected: [UInt8] = paintsBlue ? [0, 0, 255, 255] : [255, 255, 255, 255]
                #expect(positive == [0, 0, 255, 255])
                #expect(candidate == expected, Comment(rawValue: "direction=\(direction), pixel=\(x),\(y)"))
            }
        }
    }

    @Test func asymmetricOverflowMatchesTheChromeRoundedPaddingClip() throws {
        let green = Color(.sRGB, red: 0, green: 1, blue: 0)
        let original = ZStack { green.frame(width: 96, height: 80) }.frame(width: 72, height: 56)
        let box = original.w(18).h(14).borderT(.black, width: 3).borderR(.black, width: 8)
            .borderB(.black, width: 7).borderL(.black, width: 5)
            .roundedSS(24.0).roundedBR(9.0).overflowHidden()
        let ltr = try renderedImage(box.padding(12).background(.white))
        let rtl = try renderedImage(box.environment(\.layoutDirection, .rightToLeft).padding(12).background(.white))
        let samples: [(Int, Int, [UInt8])] = [(5, 32, [0, 255, 0, 255]), (63, 32, [0, 255, 0, 255]),
            (1, 32, [0, 0, 0, 255]), (64, 32, [0, 0, 0, 255]), (61, 10, [0, 0, 0, 255]), (68, 5, [255, 255, 255, 255])]
        for (x, y, expected) in samples {
            let actual = try pixel(image: rtl, x: x + 12, y: y + 12)
            #expect(actual == expected, Comment(rawValue: "RTL Chrome sample=\(x),\(y)"))
        }
        #expect(try pixel(image: ltr, x: 80, y: 17) == [0, 0, 0, 255])
        #expect(try pixel(image: ltr, x: 14, y: 14) == [255, 255, 255, 255])
    }

    @Test func unequalSolidBorderColorsKeepTheirPhysicalEdges() throws {
        let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
        let content = ZStack { blue.frame(width: 40, height: 40) }
            .frame(width: 40, height: 40)
        let sideColors = Path { path in
            path.addLines([.zero, CGPoint(x: 6, y: 3), CGPoint(x: 20, y: 20),
                CGPoint(x: 6, y: 37), CGPoint(x: 0, y: 40)])
            path.closeSubpath()
            path.addLines([CGPoint(x: 40, y: 0), CGPoint(x: 40, y: 40), CGPoint(x: 34, y: 37),
                CGPoint(x: 20, y: 20), CGPoint(x: 34, y: 3)])
            path.closeSubpath()
        }
        let reference = try renderedImage(ZStack {
            Circle().fill(green)
            sideColors.fill(red).clipShape(Circle())
            content.clipShape(Ellipse().size(width: 28, height: 34).offset(x: 6, y: 3))
        }.frame(width: 40, height: 40).padding(10).background(.white))
        let actual = try renderedImage(content.size(10)
            .borderEdges([.left, .right], red, width: 6, style: .solid)
            .borderEdges([.top, .bottom], green, width: 3, style: .solid)
            .rounded(.full).overflowHidden().padding(10).background(.white))

        #expect(try pixel(image: reference, x: 13, y: 30) == [255, 0, 0, 255])
        #expect(try pixel(image: reference, x: 30, y: 11) == [0, 255, 0, 255])
        #expect(try pixel(image: reference, x: 30, y: 30) == [0, 0, 255, 255])
        // Both corner samples are inside the nominal inner rectangle but
        // outside its ellipse, on opposite sides of the color separator.
        #expect(try pixel(image: reference, x: 18, y: 18) == [255, 0, 0, 255])
        #expect(try pixel(image: reference, x: 20, y: 14) == [0, 255, 0, 255])
        try expectPixels(actual, matching: reference,
            at: [(11, 11), (13, 30), (46, 30), (30, 11), (30, 48), (30, 30), (18, 18), (20, 14)])
    }

    @Test func translucentSolidCornerCompositesOnlyOneSide() throws {
        let red = self.red.opacity(0.5)
        let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 0.5)
        let nativeRed = try renderedImage(red.frame(width: 40, height: 40).background(.white))
        let nativeGreen = try renderedImage(green.frame(width: 40, height: 40).background(.white))
        let actual = try renderedImage(Color.clear.size(10)
            .borderEdges([.left, .right], red, width: 6, style: .solid)
            .borderEdges([.top, .bottom], green, width: 6, style: .solid)
            .rounded(.full).background(.white))

        let join = try pixel(image: actual, x: 9, y: 9)
        let redOnce = try pixel(image: nativeRed, x: 9, y: 9)
        let greenOnce = try pixel(image: nativeGreen, x: 9, y: 9)
        #expect(join == redOnce || join == greenOnce)
    }

    @Test func coloredSolidBorderCoversCollapsedPaddingAxes() throws {
        let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
        let ends = Path { path in
            path.addLines([.zero, CGPoint(x: 40, y: 0), CGPoint(x: 20, y: 6)])
            path.closeSubpath()
            path.addLines([CGPoint(x: 0, y: 40), CGPoint(x: 20, y: 34), CGPoint(x: 40, y: 40)])
            path.closeSubpath()
        }
        let reference = ZStack { Circle().fill(red); ends.fill(green).clipShape(Circle()) }
            .frame(width: 40, height: 40)
        for collapseWidth in [true, false] {
            let thick: Set<TW.Edge> = collapseWidth ? [.left, .right] : [.top, .bottom]
            let thin: Set<TW.Edge> = collapseWidth ? [.top, .bottom] : [.left, .right]
            let native = try renderedImage(reference.rotationEffect(.degrees(collapseWidth ? 0 : 90))
                .background(.white))
            let actual = try renderedImage(Color.clear.size(10)
                .borderEdges(thick, red, width: 20, style: .solid)
                .borderEdges(thin, green, width: 6, style: .solid)
                .rounded(.full).background(.white))
            let points = [(1, 1), (18, 20), (20, 2), (20, 37)].map {
                collapseWidth ? $0 : ($0.1, $0.0)
            }
            try expectPixels(actual, matching: native, at: points)
        }
    }

    @Test func zeroWidthSideLeavesItsCenterAndPaintsAdjacentCorners() throws {
        let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
        let actual = try renderedImage(Color.clear.size(10)
            .borderEdges([.top, .bottom], green, width: 12, style: .solid)
            .borderEdges([.right], red, width: 6, style: .solid)
            .borderEdges([.left], red, width: 0, style: .solid)
            .rounded(.full).background(.white))
        #expect(try pixel(image: actual, x: 2, y: 20) == [255, 255, 255, 255])
        #expect(try pixel(image: actual, x: 2, y: 14) == [0, 255, 0, 255])
        #expect(try pixel(image: actual, x: 37, y: 20) == [255, 0, 0, 255])
    }

    private var red: Color { Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1) }
    private var blue: Color { Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1) }

    private func overflowingCorner() -> some View {
        ZStack { blue.frame(width: 20, height: 20).offset(x: 25, y: 25) }
            .frame(width: 40, height: 40)
    }

    private func expectPixels(_ actual: CGImage, matching reference: CGImage, at points: [(Int, Int)]) throws {
        #expect(actual.width == reference.width && actual.height == reference.height)
        for (x, y) in points {
            let actualPixel = try pixel(image: actual, x: x, y: y)
            let referencePixel = try pixel(image: reference, x: x, y: y)
            #expect(actualPixel == referencePixel, "Rendered pixel at (\(x), \(y))")
        }
    }

    @Test func replacedImageContentRetainsItsNativeRoundedClip() throws {
        let pixels = try renderedImage(Color.red.frame(width: 40, height: 40))
        let image = Image(decorative: pixels, scale: 1)
        let reference = try renderedImage(image.clipShape(RoundedRectangle(cornerRadius: 20, style: .circular))
            .background(.white))
        let actual = try renderedImage(image.rounded(.full).background(.white))
        #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data)
    }
}
#endif
