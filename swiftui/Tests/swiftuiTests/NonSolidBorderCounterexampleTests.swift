import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor struct NonSolidBorderCounterexampleTests {
    private let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    private let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    private let redPixel: [UInt8] = [255, 0, 0, 255]
    private let whitePixel: [UInt8] = [255, 255, 255, 255]

    @Test func nativeStrokeAndUtilityBothLeaveRealDashGaps() throws {
        let bounds = CGRect(x: 0, y: 0, width: 80, height: 40)
        let centerline = Path(bounds.insetBy(dx: 3, dy: 3))
        let ink = red
        for style in [TW.LineStyle.dashed, .dotted] {
            let stroke = StrokeStyle(lineWidth: 6, lineCap: style == .dotted ? .round : .butt,
                dash: style == .dotted ? [0, 12] : [18, 18])
            let native = try renderedImage(Canvas { context, _ in
                context.stroke(centerline, with: .color(ink), style: stroke)
            }.frame(width: bounds.width, height: bounds.height).background(.white))
            let filledOutline = try renderedImage(Canvas { context, _ in
                context.fill(centerline.strokedPath(stroke), with: .color(ink))
            }.frame(width: bounds.width, height: bounds.height).background(.white))
            let actual = try renderedImage(Color.clear.w(20).h(10).bg(.white)
                .border(red, width: 6, style: style))
            #expect(actual.width == 80 && actual.height == 40)
            let points = (9..<71).map { ($0, 3) }
            let expected = try pixels(native, at: points)
            let outline = try pixels(filledOutline, at: points)
            let observed = try pixels(actual, at: points)
            #expect(expected.contains(redPixel) && expected.contains(whitePixel))
            #expect(observed.contains(redPixel) && observed.contains(whitePixel),
                "style=\(style), native gaps=\(expected.filter { $0 == whitePixel }.count), filled stroke-path gaps=\(outline.filter { $0 == whitePixel }.count), utility gaps=\(observed.filter { $0 == whitePixel }.count)")
        }
    }

    @Test func physicalAndLogicalEdgesKeepGapsInsideTheActualBorderBox() throws {
        let styles: [TW.LineStyle] = [.dashed, .dotted, .double, .none]
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            for edge in [TW.Edge.top, .right, .bottom, .left, .start, .end] {
                let horizontal = edge == .top || edge == .bottom
                let leading = edge == .top || edge == .left
                    || edge == .start && direction == .leftToRight
                    || edge == .end && direction == .rightToLeft
                let last = horizontal ? 39 : 79
                let along = horizontal ? (9..<71) : (8..<32)
                func scan(depth: Int, opposite: Bool = false) -> [(Int, Int)] {
                    let across = (leading != opposite) ? depth : last - depth
                    return along.map { horizontal ? ($0, across) : (across, $0) }
                }
                for style in styles {
                    let actual = try renderedImage(Color.clear.w(20).h(10).bg(.white)
                        .borderEdges([edge], red, width: 6, style: style)
                        .environment(\.layoutDirection, direction))
                    #expect(actual.width == 80 && actual.height == 40)
                    let center = try pixels(actual, at: scan(depth: 3))
                    let opposite = try pixels(actual, at: scan(depth: 3, opposite: true))
                    #expect(opposite.allSatisfy { $0 == whitePixel })
                    switch style {
                    case .dashed, .dotted:
                        // CSS requires gaps but leaves dash phase and spacing to the renderer.
                        #expect(center.contains(redPixel) && center.contains(whitePixel),
                            "\(direction) \(edge) \(style) at depth 3")
                    case .double:
                        #expect(center.allSatisfy { $0 == whitePixel })
                        #expect(try pixels(actual, at: scan(depth: 1)).allSatisfy { $0 == redPixel })
                        #expect(try pixels(actual, at: scan(depth: 5)).allSatisfy { $0 == redPixel })
                    case .none: #expect(center.allSatisfy { $0 == whitePixel })
                    case .solid: break
                    }
                }
            }
        }
    }

    @Test func curvedMixedBorderPaintsBeyondTheNominalInnerRectangle() throws {
        let vertical = Path { path in
            path.addLines([.zero, CGPoint(x: 20, y: 20), CGPoint(x: 0, y: 40)])
            path.closeSubpath()
            path.addLines([CGPoint(x: 40, y: 0), CGPoint(x: 40, y: 40), CGPoint(x: 20, y: 20)])
            path.closeSubpath()
        }
        let horizontal = Path { path in
            path.addLines([.zero, CGPoint(x: 40, y: 0), CGPoint(x: 20, y: 20)])
            path.closeSubpath()
            path.addLines([CGPoint(x: 0, y: 40), CGPoint(x: 20, y: 20), CGPoint(x: 40, y: 40)])
            path.closeSubpath()
        }
        let native = try renderedImage(ZStack {
            Circle().strokeBorder(red, lineWidth: 6).clipShape(vertical)
            ZStack {
                Circle().strokeBorder(green, lineWidth: 2)
                Circle().inset(by: 4).strokeBorder(green, lineWidth: 2)
            }.clipShape(horizontal)
        }.frame(width: 40, height: 40).background(.white))
        let actual = try renderedImage(Color.clear.size(10).bg(.white)
            .borderEdges([.left, .right], red, width: 6, style: .solid)
            .borderEdges([.top, .bottom], green, width: 6, style: .double)
            .rounded(.full).background(.white))
        // Each pixel lies in the curved band, inside the inner rectangle and
        // clear of the color seam. The top point lies in the inner double band.
        let positions = [(8, 10), (10, 8), (1, 1), (20, 20)]
        let expected = try pixels(native, at: positions)
        #expect(expected == [redPixel, [0, 255, 0, 255], whitePixel, whitePixel])
        let observed = try pixels(actual, at: positions)
        #expect(observed == expected)
    }

    @Test func thinDoubleBorderUsesOneSolidBandAtDeviceScale() throws {
        for width in [CGFloat(1), 2] {
            let native = try renderedImage(Rectangle().strokeBorder(red, lineWidth: width)
                .frame(width: 40, height: 40).background(.white))
            let actual = try renderedImage(Color.clear.size(10).bg(.white)
                .border(red, width: width, style: .double).environment(\.displayScale, 1))
            let points = (0..<4).map { (20, $0) }
            let expected = try pixels(native, at: points)
            #expect(expected == points.map { $0.1 < Int(width) ? redPixel : whitePixel })
            #expect(try pixels(actual, at: points) == expected)
        }
    }

    @Test func translucentBorderInkDoesNotAccumulateAtTheJoin() throws {
        let ink = red.opacity(0.5)
        let native = try renderedImage(ink.frame(width: 12, height: 12).background(.white))
        let once = try pixel(image: native, x: 6, y: 6)
        let corner = (0..<12).flatMap { y in (0..<12).map { ($0, y) } }
        for style in [TW.LineStyle.solid, .dashed, .dotted, .double] {
            let actual = try renderedImage(Color.clear.size(10).bg(.white)
                .borderEdges([.top, .left], ink, width: 6, style: style))
            let observed = try pixels(actual, at: corner)
            // An antialiased pixel may have less coverage than the native
            // solid ink. It must not show more than a single contribution.
            #expect(observed.contains(once), "\(style) must paint native-strength ink in the corner region")
            #expect(observed.allSatisfy { $0[0] == once[0] && $0[1] >= once[1]
                && $0[2] >= once[2] && $0[3] == once[3] }, "\(style) must not double-composite ink")
        }
    }

    private func pixels(_ image: CGImage, at points: [(Int, Int)]) throws -> [[UInt8]] {
        try points.map { try pixel(image: image, x: $0.0, y: $0.1) }
    }
}
#endif
