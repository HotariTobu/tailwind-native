import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit
import Combine

@MainActor private final class OutlineTransitionState: ObservableObject {
    @Published var amount: CGFloat = 0
}

final class ShapeAnimationGate: Hashable, @unchecked Sendable {
    private let lock = NSLock()
    private var released = false
    var isReleased: Bool { lock.withLock { released } }
    func release() { lock.withLock { released = true } }
    static func == (lhs: ShapeAnimationGate, rhs: ShapeAnimationGate) -> Bool { lhs === rhs }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

struct HalfwayShapeAnimation: CustomAnimation {
    let gate: ShapeAnimationGate
    func animate<V>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? where V: VectorArithmetic {
        guard !gate.isReleased else { return nil }
        var result = value
        result.scale(by: 0.5)
        return result
    }
}

private enum OutlineTransitionKind: CaseIterable { case outline, ring, insetRing }

private struct OutlineTransitionScene: View {
    @ObservedObject var state: OutlineTransitionState
    let kind: OutlineTransitionKind
    let gate: ShapeAnimationGate
    var body: some View {
        let base = Color.clear.frame(width: 40, height: 20).bg(.white)
        Group {
            switch kind {
            case .outline: base.outline(.black, width: state.amount, offset: state.amount)
            case .ring: base.ring(.black, width: state.amount)
            case .insetRing: base.ring(.black, width: state.amount, inset: true)
            }
        }.padding(40).background(.white)
            .overlay { Color.black.frame(width: 4, height: 4) }
            .animation(Animation(HalfwayShapeAnimation(gate: gate)), value: state.amount)
    }
}

@MainActor struct OutlineOffsetTests {
    private func expectRaster<Actual: View, Reference: View>(_ actual: Actual, _ reference: Reference) throws {
        let result = try renderedImage(actual.padding(12).background(.white))
        let expected = try renderedImage(reference.padding(12).background(.white))
        #expect(result.width == expected.width && result.height == expected.height)
        #expect(try #require(result.dataProvider?.data) as Data == #require(expected.dataProvider?.data) as Data)
    }

    @Test func latestOutlineReplacesOrClearsEarlierColorAndThemeDeclarations() throws {
        let red = Color(.sRGB, red: 1, green: 0, blue: 0)
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
        let token = TW.ThemeColor("outline", fallback: red)
        let base = Color.white.frame(width: 40, height: 20)
        let native = base.overlay { Rectangle().stroke(blue, lineWidth: 2).padding(-3) }
        try expectRaster(base.outline(red, width: 8, offset: 1).outline(token, width: 2, offset: 2)
            .theme(colors: ["outline": blue]), native)
        try expectRaster(base.outline(token, width: 8, offset: 1).outline(blue, width: 2, offset: 2), native)
        try expectRaster(base.outline(red, width: 8).outline(token, style: .none), base)
        try expectRaster(base.outline(token, width: 8).outline(blue, style: .none), base)
    }

    @Test func outlineKeepsNativeFrameOverlayAndClipOutsideTheCanonicalOwner() throws {
        let red = Color(.sRGB, red: 1, green: 0, blue: 0)
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
        let marker = Color(.sRGB, red: 0, green: 1, blue: 0).frame(width: 4, height: 8).offset(x: -4)
        let base = Color.white.frame(width: 40, height: 20)
        let native = base.overlay { Rectangle().stroke(blue, lineWidth: 2).padding(-3) }
        let expected = native.overlay(alignment: .leading) { marker }.frame(width: 60, height: 30)
        let actual = base.outline(red, width: 8).overlay(alignment: .leading) { marker }
            .frame(width: 60, height: 30).outline(blue, width: 2, offset: 2)
        try expectRaster(actual, expected)
        try expectRaster(base.outline(blue, width: 2, offset: 2).overflowHidden(), native)
        try expectRaster(base.outline(blue, width: 2, offset: 2).overflowHidden().clipped(), base)
    }

    @Test func outerAndInsetRingReplaceAndResetIndependentlyOfEachOtherAndOutline() throws {
        let red = Color(.sRGB, red: 1, green: 0, blue: 0)
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 0.5)
        let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 0.5)
        let token = TW.ThemeColor("ring", fallback: red)
        let base = Color.white.frame(width: 40, height: 20)
        let owned = Color.clear.frame(width: 40, height: 20).bg(.white)
        let nativeOuter = Rectangle().stroke(blue, lineWidth: 2).padding(-1)
        let nativeInset = Rectangle().strokeBorder(green, lineWidth: 2)
        let nativeOutline = Rectangle().stroke(red, lineWidth: 2).padding(-5)
        let native = base.overlay { nativeOuter }.overlay { nativeInset }.overlay { nativeOutline }
        let rings = owned.ring(red, width: 8).ring(red, width: 8, inset: true)
            .ring(token, width: 2).ring(green, width: 2, inset: true).outline(red, width: 2, offset: 4)
        try expectRaster(rings.theme(colors: ["ring": blue]), native)
        try expectRaster(rings.ring(red, width: 0).theme(colors: ["ring": blue]),
                         base.overlay { nativeInset }.overlay { nativeOutline })
        try expectRaster(rings.ring(token, width: 0, inset: true).theme(colors: ["ring": blue]),
                         base.overlay { nativeOuter }.overlay { nativeOutline })
        try expectRaster(rings.ring(red, width: 0).ring(red, width: 0, inset: true).outline(red, style: .none), base)
    }

    @Test func oversizedThemedInsetRingFillsOnlyItsNativeBox() throws {
        let color = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 0.5)
        let token = TW.ThemeColor("ring", fallback: .blue)
        let base = Color.white.frame(width: 20, height: 10)
        let marker = Color.black.frame(width: 4, height: 4)
        let native = base.overlay { Rectangle().fill(color) }.overlay { marker }.frame(width: 30, height: 20)
        let ring = Color.clear.frame(width: 20, height: 10).bg(.white).ring(.red, width: 2, inset: true).overlay { marker }
            .frame(width: 30, height: 20).ring(token, width: 20, inset: true).theme(colors: ["ring": color])
        try expectRaster(ring, native)
    }

    @Test func outerRingFollowsTheFinalAsymmetricCornersUnlessRadiusIsExplicit() throws {
        let red = Color(.sRGB, red: 1, green: 0, blue: 0)
        let base = Color.clear.w(10).h(6)
        for enabled in [true, false, true] {
            let view = base.roundedTL(3).ring(red, width: 4)
                .roundedTL(enabled ? 12.0 : 0).roundedBR(8.0)
            let image = try renderedImage(view.padding(12))
            #expect(image.width == 64 && image.height == 48)
            let samples = [(-3, -3, !enabled), (1, 2, enabled), (-2, 9, true), (41, -2, true), (42, 26, false)]
            for (x, y, painted) in samples {
                // TL spreads a radius-12 quarter circle to radius 16, BR a
                // radius-8 quarter circle to radius 12. Other corners are sharp.
                let rgba = try pixel(image: image, x: x + 12, y: y + 12)
                #expect(rgba == (painted ? [255, 0, 0, 255] : [0, 0, 0, 0]),
                        Comment(rawValue: "enabled=\(enabled), pixel=\(x),\(y)"))
            }
        }
        let overridden = try renderedImage(base.roundedTL(12.0).ring(red, width: 4, radius: .none).padding(12))
        #expect(try pixel(image: overridden, x: 9, y: 9) == [255, 0, 0, 255])
        #expect(try pixel(image: overridden, x: 13, y: 14) == [0, 0, 0, 0])
    }

    @Test func insetRingStartsAtTheAsymmetricPaddingEdge() throws {
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
        let view = Color.clear.w(10).h(6).ring(blue, width: 4, inset: true)
            .borderL(.clear, width: 6).borderT(.clear, width: 4).roundedTL(12.0).roundedBR(8.0)
        let image = try renderedImage(view.padding(12))
        #expect(image.width == 64 && image.height == 48)
        // The left/top border moves the padding edge to (6, 4). Its TL
        // ellipse has radii (6, 8); the contracted hole starts at (10, 8).
        for (x, y, painted) in [(2, 12, false), (20, 2, false), (6, 4, false),
                               (9, 6, true), (6, 12, true), (20, 4, true), (12, 9, false)] {
            let rgba = try pixel(image: image, x: x + 12, y: y + 12)
            #expect(rgba == (painted ? [0, 0, 255, 255] : [0, 0, 0, 0]),
                    Comment(rawValue: "pixel=\(x),\(y)"))
        }
    }

    @Test func roundedRingsMatchChromeBorderAndDirectionSamples() throws {
        let red = Color(.sRGB, red: 1, green: 0, blue: 0)
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
        let green = Color(.sRGB, red: 0, green: 1, blue: 0)
        let box = Color.clear.w(18).h(14).bg(green).roundedSS(24.0).roundedBR(9.0)
            .ring(red, width: 6).ring(blue, width: 6, inset: true)
        // Flat interior samples from Chrome's zero-blur box-shadow raster.
        let ltr = try renderedImage(box.padding(12).background(.white))
        let rtl = try renderedImage(box.environment(\.layoutDirection, .rightToLeft).padding(12).background(.white))
        let bordered = try renderedImage(box.borderT(.black, width: 3).borderR(.black, width: 8)
            .borderB(.black, width: 7).borderL(.black, width: 5).padding(12).background(.white))
        #expect(try pixel(image: ltr, x: 9, y: 9) == [255, 255, 255, 255])
        #expect(try pixel(image: rtl, x: 9, y: 9) == [255, 0, 0, 255])
        #expect(try pixel(image: ltr, x: 22, y: 22) == [0, 0, 255, 255])
        #expect(try pixel(image: rtl, x: 22, y: 22) == [0, 255, 0, 255])
        for (x, y, rgba) in [(30, 1, [0, 0, 0, 255]), (30, 4, [0, 0, 255, 255]),
                             (30, 7, [0, 0, 255, 255]), (30, 10, [0, 255, 0, 255]),
                             (1, 32, [0, 0, 0, 255]), (5, 32, [0, 0, 255, 255]),
                             (8, 32, [0, 0, 255, 255]), (12, 32, [0, 255, 0, 255])] {
            #expect(try pixel(image: bordered, x: x + 12, y: y + 12) == rgba.map(UInt8.init),
                    Comment(rawValue: "bordered pixel=\(x),\(y)"))
        }
    }

    @Test func ringsAndShadowsMatchChromeLayeringBelowOriginalForeground() throws {
        let red = Color(.sRGB, red: 1, green: 0, blue: 0)
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
        let yellow = Color(.sRGB, red: 1, green: 1, blue: 0)
        let green = Color(.sRGB, red: 0, green: 1, blue: 0)
        let magenta = Color(.sRGB, red: 1, green: 0, blue: 1)
        let original = Color.clear.frame(width: 72, height: 56).overlay(alignment: .topLeading) {
            Color.black.frame(width: 20, height: 16).offset(x: 18, y: 2)
        }
        let view = original.bg(green)
            .insetShadow(layers: [.init(x: 0, y: 0, blur: 0, spread: 6, opacity: 1)], color: blue)
            .ring(yellow, width: 10, inset: true)
            .ring(red, width: 6)
            .shadow(layers: [.init(x: 0, y: 0, blur: 0, spread: 10, opacity: 1)], color: magenta)
        let image = try renderedImage(view.padding(12).background(.white))
        // Flat samples from the equivalent Chrome box-shadow stack and opaque child.
        let samples: [(Int, Int, [UInt8])] = [
            (20, 3, [0, 0, 0, 255]), (18, 10, [0, 0, 0, 255]), (16, 3, [0, 0, 255, 255]),
            (17, 8, [255, 255, 0, 255]), (30, 20, [0, 255, 0, 255]),
            (40, -3, [255, 0, 0, 255]), (40, -8, [255, 0, 255, 255]), (40, -11, [255, 255, 255, 255]),
        ]
        for (x, y, expected) in samples {
            #expect(try pixel(image: image, x: x + 12, y: y + 12) == expected,
                    Comment(rawValue: "paint stack pixel=\(x),\(y)"))
        }
    }

    @Test func outlinesAndRingsInterpolateFromZeroOnTheNativeView() async throws {
        _ = NSApplication.shared
        for kind in OutlineTransitionKind.allCases {
            let points: (CGFloat, CGFloat)
            switch kind {
            case .outline: points = (33.5, 25.5)
            case .ring: points = (37.5, 33.5)
            case .insetRing: points = (41.5, 45.5)
            }
            let state = OutlineTransitionState()
            let gate = ShapeAnimationGate()
            let host = NSHostingView(rootView: OutlineTransitionScene(state: state, kind: kind, gate: gate))
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 100),
                styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            defer { gate.release(); window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
            func samples() throws -> (CGFloat, CGFloat) {
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let center = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2))
                #expect(center.greenComponent < 0.01, "The native snapshot must include the black center marker")
                let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
                let y = Int(50.5 * CGFloat(bitmap.pixelsHigh) / host.bounds.height)
                return (try #require(bitmap.colorAt(x: Int(points.0 * scale), y: y)?.usingColorSpace(.sRGB)).greenComponent,
                    try #require(bitmap.colorAt(x: Int(points.1 * scale), y: y)?.usingColorSpace(.sRGB)).greenComponent)
            }
            let initial = try samples()
            #expect(initial.0 > 0.99 && initial.1 > 0.99)
            state.amount = 8
            var halfway = false
            for _ in 0..<30 {
                try await Task.sleep(for: .milliseconds(20))
                let pixels = try samples()
                if pixels.0 < 0.01 && pixels.1 > 0.99 { halfway = true; break }
            }
            #expect(halfway, "The native \(kind) must paint its intermediate width before reaching 8")
            gate.release()
            var reachedFinal = false
            for _ in 0..<30 {
                try await Task.sleep(for: .milliseconds(20))
                let final = try samples()
                let firstMatches = kind == .outline ? final.0 > 0.99 : final.0 < 0.01
                if firstMatches && final.1 < 0.01 { reachedFinal = true; break }
            }
            #expect(reachedFinal, "The native \(kind) must finish after releasing its intermediate frame")
        }
    }

    @Test func oversizedRingsKeepTheirInnerOrOuterPlacementAndPaintAlphaOnce() throws {
        for inset in [false, true] {
            for width: CGFloat in [0, 2, 5, 8, 20] {
                let renderer = ImageRenderer(content: Color.clear.frame(width: 20, height: 10).bg(.white)
                    .ring(Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 0.5), width: width, inset: inset)
                    .padding(8).background(.white))
                renderer.scale = 1
                let image = try #require(renderer.cgImage)
                #expect(image.width == 36 && image.height == 26)
                let bitmap = NSBitmapImageRep(cgImage: image)
                let body = CGRect(x: 8, y: 8, width: 20, height: 10)
                let outer = inset ? body : body.insetBy(dx: -width, dy: -width)
                let inner = inset ? body.insetBy(dx: width, dy: width) : body
                let hasInner = !inset || (20 > 2 * width && 10 > 2 * width)
                for y in 0..<26 { for x in 0..<36 {
                    let point = CGPoint(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5)
                    let painted = width > 0 && outer.contains(point) && !(hasInner && inner.contains(point))
                    let color = try #require(bitmap.colorAt(x: x, y: y))
                    #expect(abs(color.greenComponent - (painted ? 0.5 : 1)) < 0.01,
                        "inset \(inset), width \(width), pixel \(point)")
                } }
            }
        }
    }

    @Test func negativeOutlineOffsetsKeepTheMinimumOuterSizeOnBothAxes() throws {
        for width: CGFloat in [2, 4] {
            for offset: CGFloat in [-100, -12, -4, 0, 3] {
                let renderer = ImageRenderer(content: Color.white.frame(width: 40, height: 20)
                    .outline(Color(.sRGB, red: 1, green: 0, blue: 0), width: width, offset: offset).padding(12).background(.white))
                renderer.scale = 1
                let image = try #require(renderer.cgImage)
                #expect(image.width == 64 && image.height == 44)
                let bitmap = NSBitmapImageRep(cgImage: image)
                let x = max(offset, -20), y = max(offset, -10)
                let outer = CGRect(x: 12 - x - width, y: 12 - y - width,
                    width: 40 + 2 * (x + width), height: 20 + 2 * (y + width))
                let inner = CGRect(x: 12 - x, y: 12 - y, width: 40 + 2 * x, height: 20 + 2 * y)
                let samples = (0..<64).map { CGPoint(x: CGFloat($0) + 0.5, y: 22.5) }
                    + (0..<44).map { CGPoint(x: 32.5, y: CGFloat($0) + 0.5) }
                    + [CGPoint(x: outer.minX + 0.5, y: outer.minY + 0.5),
                       CGPoint(x: outer.maxX - 0.5, y: outer.minY + 0.5),
                       CGPoint(x: outer.minX + 0.5, y: outer.maxY - 0.5),
                       CGPoint(x: outer.maxX - 0.5, y: outer.maxY - 0.5)]
                for point in samples {
                    let color = try #require(bitmap.colorAt(x: Int(point.x), y: Int(point.y)))
                    let red = outer.contains(point) && !inner.contains(point)
                    #expect(abs(color.greenComponent - (red ? 0 : 1)) < 0.01,
                        "width \(width), offset \(offset), pixel \(point)")
                    #expect(abs(color.redComponent - 1) < 0.01)
                }
            }
        }
    }
}
#endif
