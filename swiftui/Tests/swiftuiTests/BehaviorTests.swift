import SwiftUI
import CoreText
import Combine
import Testing
@testable import swiftui

@Test func completeNumericScalesMatchReference() {
    #expect(TW.Radius.presets.map(\.rawValue) == [0, 2, 4, 6, 8, 12, 16, 24, 32, .infinity])
    #expect(TW.TextSize.allCases.map(\.lineHeight) == [16, 20, 24, 28, 28, 32, 36, 40, 48, 60, 72, 96, 128])
    #expect(TW.Weight.allCases.map(\.rawValue) == Array(stride(from: 100.0, through: 900.0, by: 100)))
    #expect(TW.Tracking.wide.rawValue == 0.025)
    #expect(TW.Container.xs.rawValue == 320)
}

@Test func fullRadiusScalesBeyondFixedRadiusSentinel() {
    let path = TWRoundedShape(radius: .full).path(in: CGRect(x: 0, y: 0, width: 50_000, height: 50_000))
    #expect(path.contains(CGPoint(x: 25_000, y: 25_000)))
    #expect(!path.contains(CGPoint(x: 4_000, y: 4_000)))
}

@MainActor @Test func layoutContainersCompile() {
    _ = ZStack(alignment: .topLeading) {
        ScrollView { VStack(alignment: .leading, spacing: TW.spacing(2)) { Text("One"); Text("Two") } }
        LazyVGrid(columns: TW.columns(2, gap: 2), spacing: TW.spacing(2)) { ForEach(0..<4) { Text("\($0)") } }
    }.pl(2).pr(4).maxW(TW.Container.sm).blur(TW.Blur.none)
}

#if os(macOS)
@MainActor @Test func flexDirectionsRespectNativeRTLPlacement() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for reversed in [false, true] {
            let view = TWFlex(direction: reversed ? .rowReverse : .row) {
                red.size(5).flexNone()
                blue.size(5).flexNone()
            }.frame(width: 40, height: 20).environment(\.layoutDirection, direction)
            let redOnLeft = (direction == .leftToRight) != reversed
            #expect(try pixel(view, x: 5, y: 10) == (redOnLeft ? [255, 0, 0, 255] : [0, 0, 255, 255]))
            #expect(try pixel(view, x: 35, y: 10) == (redOnLeft ? [0, 0, 255, 255] : [255, 0, 0, 255]))
        }
        let column = TWFlex(direction: .column, items: .start) {
            red.size(5).flexNone()
        }.frame(width: 40, height: 20).environment(\.layoutDirection, direction)
        #expect(try pixel(column, x: direction == .leftToRight ? 5 : 35, y: 10) == [255, 0, 0, 255])
        #expect(try pixel(column, x: direction == .leftToRight ? 35 : 5, y: 10)[3] == 0)
    }
}

@MainActor @Test func flexWrapDirectionsRespectBothAxesAndRTL() throws {
    let colors: [Color] = [Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1),
        Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1),
        Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1),
        Color(.sRGB, red: 1, green: 1, blue: 0, opacity: 1)]
    let rgba: [[UInt8]] = [[255, 0, 0, 255], [0, 255, 0, 255], [0, 0, 255, 255], [255, 255, 0, 255]]
    for rtl in [false, true] {
        for horizontal in [false, true] {
            for reverse in [false, true] {
                for wrapReverse in [false, true] {
                    let direction: TW.FlexDirection = horizontal ? (reverse ? .rowReverse : .row) : (reverse ? .columnReverse : .column)
                    let view = TWFlex(direction: direction, wrap: wrapReverse ? .wrapReverse : .wrap) {
                        ForEach(0..<4) { colors[$0].size(5).flexNone() }
                    }.frame(width: 40, height: 40).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                    for index in 0..<4 {
                        let main = reverse ? 1 - index % 2 : index % 2
                        let cross = wrapReverse ? 1 - index / 2 : index / 2
                        let x = horizontal ? main : cross
                        let y = horizontal ? cross : main
                        #expect(try pixel(view, x: (rtl ? 1 - x : x) * 20 + 10, y: y * 20 + 10) == rgba[index])
                    }
                }
            }
        }
    }
}

@MainActor @Test func insetShadowTokensUseReferenceValuesInRenderedOutput() throws {
    for (token, expected) in [(TW.InsetShadow.xxs, 242), (.xs, 244), (.sm, 245)] {
        let view = Color.clear.size(10).insetShadow(token).bg(.white)
        let top = try pixel(view, x: 20, y: 0)[0]
        let bottom = try pixel(view, x: 20, y: 39)[0]
        #expect(abs(Int(min(top, bottom)) - expected) <= 2)
        #expect(try pixel(view, x: 20, y: 20) == [255, 255, 255, 255])
    }
}

@MainActor @Test func insetShadowsRespectSpreadPhysicalOffsetAndContent() throws {
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let layer = TW.ShadowLayer(x: 4, y: 0, blur: 0, spread: 0, opacity: 1)
    let offset = Color.clear.size(10).insetShadow(layers: [layer], color: blue)
        .bg(.white).padding(8).environment(\.layoutDirection, .rightToLeft)
    #expect(try pixel(offset, x: 9, y: 20) == [0, 0, 255, 255])
    #expect(try pixel(offset, x: 13, y: 20) == [255, 255, 255, 255])
    #expect(try pixel(offset, x: 49, y: 20)[3] == 0)
    let rounded = Color.clear.size(10).insetShadow(layers: [
        .init(x: 0, y: 0, blur: 0, spread: 4, opacity: 1)
    ], color: blue, radius: .full).bg(.white)
    #expect(try pixel(rounded, x: 0, y: 0) == [255, 255, 255, 255])
    #expect(try pixel(rounded, x: 1, y: 20) == [0, 0, 255, 255])
    #expect(try pixel(rounded, x: 20, y: 20) == [255, 255, 255, 255])
    let content = ZStack {
        Color.clear
        blue.size(2)
    }.size(10).insetShadow(layers: [
        .init(x: 0, y: 0, blur: 0, spread: 100, opacity: 1)
    ]).bg(.white)
    #expect(try pixel(content, x: 20, y: 20) == [0, 0, 255, 255])
    #expect(try pixel(content, x: 5, y: 20) == [0, 0, 0, 255])
}

@MainActor @Test func insetShadowsBlurAndCompositeOpacity() throws {
    let blurred = Color.clear.size(20).insetShadow(layers: [
        .init(x: 0, y: 0, blur: 8, spread: 0, opacity: 1)
    ]).bg(.white)
    #expect(abs(Int(try pixel(blurred, x: 2, y: 40)[0]) - 187) <= 13)
    #expect(abs(Int(try pixel(blurred, x: 6, y: 40)[0]) - 242) <= 13)
    let half = TW.ShadowLayer(x: 0, y: 0, blur: 0, spread: 100, opacity: 0.5)
    let layered = Color.clear.size(10).insetShadow(layers: [half, half]).bg(.white)
    #expect(abs(Int(try pixel(layered, x: 20, y: 20)[0]) - 64) <= 2)
    let transparentColor = Color.clear.size(10).insetShadow(layers: [half], color: .black.opacity(0.5)).bg(.white)
    #expect(abs(Int(try pixel(transparentColor, x: 20, y: 20)[0]) - 191) <= 2)
    let negative = Color.clear.size(10).insetShadow(layers: [
        .init(x: 0, y: 0, blur: 0, spread: -4, opacity: 1)
    ]).bg(.white)
    #expect(try pixel(negative, x: 1, y: 20) == [255, 255, 255, 255])
    let smallCorner = Color.clear.size(10).insetShadow(layers: [
        .init(x: 40, y: 40, blur: 0, spread: -20, opacity: 1)
    ], radius: .xs).bg(.white)
    #expect(try pixel(smallCorner, x: 24, y: 24) == [255, 255, 255, 255])
    #expect(try pixel(smallCorner, x: 21, y: 21) == [0, 0, 0, 255])
    #expect(try pixel(Color.clear.size(10).insetShadow(.none).bg(.white), x: 1, y: 20) == [255, 255, 255, 255])
}

@MainActor @Test func nativeBlendModesAndIsolationUseTheCorrectBackdrop() throws {
    let backdrop = Color(.sRGB, red: 0.2, green: 0.4, blue: 0.8, opacity: 1)
    let source = Color(.sRGB, red: 0.8, green: 0.3, blue: 0.1, opacity: 1)
    let modes: [(BlendMode, [Int])] = [
        (.normal, [204, 77, 26]), (.multiply, [41, 31, 20]),
        (.screen, [214, 148, 209]), (.difference, [153, 26, 179]),
        (.darken, [51, 77, 26]), (.lighten, [204, 102, 204]),
        (.overlay, [82, 61, 163]), (.hardLight, [173, 61, 41]),
        (.colorDodge, [255, 146, 227]),
        (.colorBurn, [0, 0, 0]), (.exclusion, [173, 117, 189]),
        (.hue, [179, 70, 26]), (.saturation, [43, 103, 222]),
        (.color, [193, 65, 14]), (.luminosity, [62, 113, 215])
    ]
    for (mode, expected) in modes {
        let actual = try pixel(ZStack { backdrop; source.blendMode(mode) }.size(5), x: 10, y: 10)
        for channel in 0..<3 {
            #expect(abs(Int(actual[channel]) - expected[channel]) <= 2, "\(mode), channel \(channel): \(actual), expected \(expected)")
        }
        #expect(actual[3] == 255)
    }
    let isolated = ZStack {
        backdrop
        ZStack { source.blendMode(.multiply) }.isolate()
    }.size(5)
    let actual = try pixel(isolated, x: 10, y: 10)
    for (channel, expected) in [204, 77, 26].enumerated() {
        #expect(abs(Int(actual[channel]) - expected) <= 2)
    }
}

@MainActor @Test func nativeSoftLightHasAnUnresolvedCSSDifference() throws {
    let actual = try pixel(ZStack {
        Color(.sRGB, red: 0.2, green: 0.4, blue: 0.8, opacity: 1)
        Color(.sRGB, red: 0.8, green: 0.3, blue: 0.1, opacity: 1).blendMode(.softLight)
    }.size(5), x: 10, y: 10)
    // CSS Compositing 10.1.10 requires the polynomial D(Cb) for Cb <= 0.25.
    // SwiftUI currently returns 75 here, whereas the CSS result is 89.
    withKnownIssue("Unresolved: native SwiftUI soft-light differs from CSS for a dark backdrop") {
        #expect(abs(Int(actual[0]) - 89) <= 2)
    }
    #expect(abs(Int(actual[1]) - 78) <= 2)
    #expect(abs(Int(actual[2]) - 171) <= 2)
    #expect(actual[3] == 255)
}

@MainActor @Test func blendAndIsolationDoNotClipOverflow() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
        .size(10).frame(width: 20, height: 20, alignment: .topLeading)
    let isolated = ZStack(alignment: .topLeading) {
        Color.white.size(15)
        red.isolate()
    }
    let blended = ZStack(alignment: .topLeading) {
        Color.white.size(15)
        red.blendMode(.multiply)
    }
    #expect(try pixel(isolated, x: 30, y: 30) == [255, 0, 0, 255])
    #expect(try pixel(blended, x: 30, y: 30) == [255, 0, 0, 255])
}

@MainActor @Test func flexRedistributesSpaceAfterExplicitMinMaxConstraints() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let growing = TWFlex {
        red.basis(20).maxW(5).grow()
        blue.basis(10).grow().shrink(0)
    }.frame(width: 100, height: 20)
    #expect(try pixel(growing, x: 19, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(growing, x: 21, y: 10) == [0, 0, 255, 255])
    #expect(try pixel(growing, x: 98, y: 10) == [0, 0, 255, 255])
    let shrinking = TWFlex {
        red.basis(20).minW(17.5)
        blue.basis(10)
    }.frame(width: 90, height: 20)
    #expect(try pixel(shrinking, x: 69, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(shrinking, x: 71, y: 10) == [0, 0, 255, 255])
}

@MainActor func pixel<V: View>(_ view: V, x: Int, y: Int) throws -> [UInt8] {
    try pixel(image: renderedImage(view), x: x, y: y)
}

@MainActor func renderedImage<V: View>(_ view: V) throws -> CGImage {
    let renderer = ImageRenderer(content: view)
    var rendered: CGImage?
    renderer.render { size, draw in
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(data: nil, width: Int(ceil(size.width)), height: Int(ceil(size.height)),
                bitsPerComponent: 8, bytesPerRow: Int(ceil(size.width)) * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        context.clear(CGRect(origin: .zero, size: size))
        draw(context)
        rendered = context.makeImage()
    }
    return try #require(rendered)
}

func pixel(image: CGImage, x: Int, y: Int) throws -> [UInt8] {
    try #require(x >= 0 && x < image.width && y >= 0 && y < image.height)
    let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try #require(CGContext(data: nil, width: image.width, height: image.height,
        bitsPerComponent: 8, bytesPerRow: image.width * 4, space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.clear(CGRect(x: 0, y: 0, width: image.width, height: image.height))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let data = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
    let index = y * context.bytesPerRow + x * 4
    return withExtendedLifetime(context) {
        Array(UnsafeBufferPointer(start: data + index, count: 4))
    }
}

@MainActor private final class MaskState: ObservableObject {
    @Published var alpha = 1.0
    @Published var operation = TW.MaskComposite.add
}

@MainActor private final class BlendState: ObservableObject {
    @Published var mode = BlendMode.multiply
}

@MainActor private final class InsetShadowState: ObservableObject {
    @Published var x = 4.0
}

private struct ReactiveInsetShadowScene: View {
    @ObservedObject var state: InsetShadowState
    var body: some View {
        Color.clear.size(10).insetShadow(layers: [
            .init(x: state.x, y: 0, blur: 0, spread: -4, opacity: 1)
        ], color: Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1), radius: .xs).bg(.white)
    }
}

@MainActor @Test func insetShadowsUpdateWithNativeStateWithoutChangingSize() async throws {
    let state = InsetShadowState()
    state.x = 8
    let renderer = ImageRenderer(content: ReactiveInsetShadowScene(state: state))
    let initial = try #require(renderer.cgImage)
    #expect(initial.width == 40 && initial.height == 40)
    #expect(try pixel(image: initial, x: 1, y: 20) == [0, 0, 255, 255])
    #expect(try pixel(image: initial, x: 38, y: 20) == [255, 255, 255, 255])
    state.x = -8
    try await Task.sleep(for: .milliseconds(20))
    let updated = try #require(renderer.cgImage)
    #expect(updated.width == 40 && updated.height == 40)
    #expect(try pixel(image: updated, x: 1, y: 20) == [255, 255, 255, 255])
    #expect(try pixel(image: updated, x: 38, y: 20) == [0, 0, 255, 255])
}

private struct ReactiveBlendScene: View {
    @ObservedObject var state: BlendState
    var body: some View {
        ZStack {
            Color(.sRGB, red: 0.2, green: 0.4, blue: 0.8, opacity: 1)
            Color(.sRGB, red: 0.8, green: 0.3, blue: 0.1, opacity: 0.5).blendMode(state.mode)
        }.size(5).isolate()
    }
}

@MainActor @Test func translucentBlendsUpdateWithNativeState() async throws {
    let state = BlendState()
    let renderer = ImageRenderer(content: ReactiveBlendScene(state: state))
    let initial = try pixel(image: #require(renderer.cgImage), x: 10, y: 10)
    for (channel, expected) in [46, 66, 112, 255].enumerated() {
        #expect(abs(Int(initial[channel]) - expected) <= 2)
    }
    state.mode = .screen
    try await Task.sleep(for: .milliseconds(20))
    let updated = try pixel(image: #require(renderer.cgImage), x: 10, y: 10)
    for (channel, expected) in [133, 125, 207, 255].enumerated() {
        #expect(abs(Int(updated[channel]) - expected) <= 2)
    }
}

private struct ReactiveMaskScene: View {
    @ObservedObject var state: MaskState
    var body: some View {
        Color.red.size(10).maskLayers([
            TW.MaskLayer(GraphicsContext.Shading.color(.white.opacity(state.alpha)), composite: state.operation),
            TW.MaskLayer(GraphicsContext.Shading.color(.white.opacity(0.5)))
        ])
    }
}

@MainActor @Test func compositeMasksUpdateFromNativeState() async throws {
    let state = MaskState()
    let renderer = ImageRenderer(content: ReactiveMaskScene(state: state))
    let initial = try #require(renderer.cgImage)
    #expect(try pixel(image: initial, x: 20, y: 20)[3] == 255)
    state.alpha = 0.5
    state.operation = .intersect
    try await Task.sleep(for: .milliseconds(20))
    let updated = try #require(renderer.cgImage)
    #expect(abs(Int(try pixel(image: updated, x: 20, y: 20)[3]) - 64) <= 2)
}

@MainActor @Test func physicalLeftPaddingStaysLeftInRTL() throws {
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let native = Color.red.frame(width: 8, height: 20)
            .padding(direction == .leftToRight ? .leading : .trailing, 12)
            .environment(\.layoutDirection, direction)
        let reference = try renderedImage(native)
        #expect(try pixel(image: reference, x: 2, y: 10)[3] == 0)
        #expect(try pixel(image: reference, x: 17, y: 10)[3] == 255)
        try expectNativeRaster(Color.red.size(5).pl(3).environment(\.layoutDirection, direction), reference)
        try expectNativeRaster(Color.red.pl(3).size(5).environment(\.layoutDirection, direction), reference)
    }
}

@MainActor @Test func axisScalingUsesPercentAndExplicitOrigin() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let x = red.size(10).scaleX(50, origin: .topLeading).background(.white)
    let y = red.size(10).scaleY(50, origin: .topLeading).background(.white)
    let native = red.frame(width: 40, height: 40)
    let nativeX = native.scaleEffect(x: 0.5, y: 1, anchor: .topLeading).background(.white)
    let nativeY = native.scaleEffect(x: 1, y: 0.5, anchor: .topLeading).background(.white)
    #expect(try renderedImage(x).dataProvider?.data == renderedImage(nativeX).dataProvider?.data)
    #expect(try renderedImage(y).dataProvider?.data == renderedImage(nativeY).dataProvider?.data)
    #expect(try pixel(x, x: 5, y: 35) == [255, 0, 0, 255])
    #expect(try pixel(x, x: 30, y: 5) == [255, 255, 255, 255])
    #expect(try pixel(y, x: 35, y: 5) == [255, 0, 0, 255])
    #expect(try pixel(y, x: 35, y: 35) == [255, 255, 255, 255])

    let elementBackground = Color.clear.size(10).scaleX(50, origin: .topLeading).bg(red)
    #expect(try pixel(elementBackground, x: 5, y: 5) == [255, 0, 0, 255])
    #expect(try pixel(elementBackground, x: 30, y: 5)[3] == 0)
}

@MainActor @Test func skewChangesDrawingWithoutChangingLayoutSize() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let view = red.size(10).skewX(45).background(.white)
    let native = red.frame(width: 40, height: 40)
        .transformEffect(CGAffineTransform(a: 1, b: 0, c: 1, d: 1, tx: -20, ty: 0))
        .background(.white)
    let image = try renderedImage(view)
    #expect(image.width == 40 && image.height == 40)
    #expect(image.dataProvider?.data == (try renderedImage(native)).dataProvider?.data)
    #expect(try pixel(image: image, x: 5, y: 5) == [255, 0, 0, 255])
    #expect(try pixel(image: image, x: 5, y: 35) == [255, 255, 255, 255])
    #expect(try pixel(image: image, x: 20, y: 20) == [255, 0, 0, 255])
}

@MainActor @Test func transparentSizingMatchesNativeFramesAndFilters() throws {
    let native = try pixel(Color.clear.frame(width: 20, height: 20), x: 10, y: 10)
    let sized = try pixel(Color.clear.size(5), x: 10, y: 10)
    let nativeInverted = try pixel(Color.clear.frame(width: 20, height: 20).invert(), x: 10, y: 10)
    let sizedInverted = try pixel(Color.clear.size(5).invert(), x: 10, y: 10)
    #expect(native == [0, 0, 0, 0])
    #expect(sized == native)
    #expect(nativeInverted == native)
    #expect(sizedInverted == native)
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let nativeRed = try pixel(red.frame(width: 20, height: 20).invert(), x: 10, y: 10)
    let nativeAfterRed = try pixel(Color.clear.frame(width: 20, height: 20).invert(), x: 10, y: 10)
    let sizedRed = try pixel(red.size(5).invert(), x: 10, y: 10)
    let sizedAfterRed = try pixel(Color.clear.size(5).invert(), x: 10, y: 10)
    #expect(nativeRed == [0, 255, 255, 255])
    #expect(sizedRed == nativeRed)
    #expect(nativeAfterRed == native)
    #expect(sizedAfterRed == native)
}

@MainActor @Test func colorFiltersChangePixelsAndPreserveAlpha() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).size(5)
    #expect(try pixel(red.invert(), x: 10, y: 10) == [0, 255, 255, 255])
    #expect(try pixel(red.invert(0), x: 10, y: 10) == [255, 0, 0, 255])
    let halfInvert = try pixel(red.invert(50), x: 10, y: 10)
    #expect(abs(Int(halfInvert[0]) - 128) <= 1 && halfInvert[0] == halfInvert[1] && halfInvert[1] == halfInvert[2])
    let gray = try pixel(red.grayscalePercent(), x: 10, y: 10)
    #expect(abs(Int(gray[0]) - 54) <= 2)
    #expect(gray[0] == gray[1] && gray[1] == gray[2] && gray[3] == 255)
    let neutral = try pixel(red.contrastPercent(0), x: 10, y: 10)
    #expect(abs(Int(neutral[0]) - 128) <= 1)
    #expect(neutral[0] == neutral[1] && neutral[1] == neutral[2])
    let halfContrast = try pixel(red.contrastPercent(50), x: 10, y: 10)
    #expect(abs(Int(halfContrast[0]) - 191) <= 1 && abs(Int(halfContrast[1]) - 64) <= 1)
    let hue = try pixel(red.hueRotate(180), x: 10, y: 10)
    #expect(hue[0] == 0 && abs(Int(hue[1]) - 109) <= 2 && abs(Int(hue[2]) - 109) <= 2)
    #expect(try pixel(red.saturate(100).hueRotate(360), x: 10, y: 10) == [255, 0, 0, 255])
    let clearInvert = try pixel(Color.clear.size(5).invert(), x: 10, y: 10)
    #expect(clearInvert[3] == 0, "RGBA: \(clearInvert)")
    let clearContrast = try pixel(Color.clear.size(5).contrastPercent(0), x: 10, y: 10)
    #expect(clearContrast[3] == 0, "RGBA: \(clearContrast)")
}

@MainActor @Test func brightnessMultipliesChannelsIncludingAboveOneHundredPercent() throws {
    let source = Color(.sRGB, red: 0.2, green: 0.4, blue: 0.6, opacity: 1).size(5)
    let half = try pixel(source.brightnessPercent(50), x: 10, y: 10)
    #expect(abs(Int(half[0]) - 26) <= 1 && abs(Int(half[1]) - 51) <= 1 && abs(Int(half[2]) - 77) <= 1)
    let double = try pixel(source.brightnessPercent(200), x: 10, y: 10)
    #expect(abs(Int(double[0]) - 102) <= 1 && abs(Int(double[1]) - 204) <= 1 && double[2] == 255)
    #expect(try pixel(source.brightnessPercent(0), x: 10, y: 10) == [0, 0, 0, 255])
    let clearBrightness = try pixel(Color.clear.size(5).brightnessPercent(200), x: 10, y: 10)
    #expect(clearBrightness[3] == 0, "RGBA: \(clearBrightness)")
}

@MainActor @Test func nativeGridCombinesColumnSpansAndTailwindAxisGaps() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let view = Grid(alignment: .topLeading, horizontalSpacing: TW.spacing(2), verticalSpacing: TW.spacing(3)) {
        GridRow {
            red.frame(height: 40).gridCellColumns(2)
            Color.blue.frame(height: 40)
        }
        GridRow {
            Color.green.frame(height: 40)
            Color.green.frame(height: 40)
            Color.green.frame(height: 40)
        }
    }.frame(width: 136)
    let image = try #require(ImageRenderer(content: view).cgImage)
    #expect(image.width == 136 && image.height == 92)
    let ends = try [pixel(view, x: 80, y: 10), pixel(view, x: 80, y: 80)]
    #expect(ends.contains([255, 0, 0, 255]))
    #expect(try pixel(view, x: 92, y: 10)[3] == 0)
    #expect(try pixel(view, x: 92, y: 80)[3] == 0)
}

@MainActor @Test func logicalBordersFollowRTLAndPhysicalBordersStayFixed() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let logical = Color.white.size(10).borderS(red, width: 4).environment(\.layoutDirection, .rightToLeft)
    #expect(try pixel(logical, x: 38, y: 20) == [255, 0, 0, 255])
    #expect(try pixel(logical, x: 2, y: 20) == [255, 255, 255, 255])
    let physical = Color.white.size(10).borderL(red, width: 4).environment(\.layoutDirection, .rightToLeft)
    #expect(try pixel(physical, x: 2, y: 20) == [255, 0, 0, 255])
    #expect(try pixel(physical, x: 38, y: 20) == [255, 255, 255, 255])
}

@MainActor @Test func outlineDrawsOutsideWithGapAndDoesNotChangeLayout() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let view = Color.white.size(10).outline(red, width: 4, offset: 2).padding(12)
    let image = try #require(ImageRenderer(content: view).cgImage)
    #expect(image.width == 64 && image.height == 64)
    #expect(try pixel(view, x: 8, y: 32) == [255, 0, 0, 255])
    #expect(try pixel(view, x: 11, y: 32)[3] == 0)
    #expect(try pixel(view, x: 15, y: 32) == [255, 255, 255, 255])
}

@MainActor @Test func insetRingAndDoubleBorderPaintSeparateBands() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let ring = Color.white.size(10).ring(red, width: 4, inset: true)
    #expect(try pixel(ring, x: 2, y: 20) == [255, 0, 0, 255])
    #expect(try pixel(ring, x: 6, y: 20) == [255, 255, 255, 255])
    let double = Color.clear.size(10).bg(.white).border(red, width: 6, style: .double)
    #expect(try pixel(double, x: 1, y: 20) == [255, 0, 0, 255])
    #expect(try pixel(double, x: 3, y: 20) == [255, 255, 255, 255])
    #expect(try pixel(double, x: 5, y: 20) == [255, 0, 0, 255])
    let outer = Color.white.size(10).ring(red, width: 4).padding(12)
    #expect(try pixel(outer, x: 10, y: 32) == [255, 0, 0, 255])
    #expect(try pixel(outer, x: 14, y: 32) == [255, 255, 255, 255])
}

@MainActor @Test func edgeBorderStylesRespectEveryEdgeAndRTL() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let ink: [UInt8] = [255, 0, 0, 255]
    let background: [UInt8] = [255, 255, 255, 255]
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for edge in [TW.Edge.top, .bottom, .left, .right, .start, .end] {
            let horizontal = edge == .top || edge == .bottom
            let leading = edge == .top || edge == .left
                || edge == .start && direction == .leftToRight
                || edge == .end && direction == .rightToLeft
            let last = horizontal ? 39 : 79
            let along = 1..<(horizontal ? 79 : 39)
            for style in [TW.LineStyle.solid, .dashed, .dotted, .double, .none] {
                let image = try #require(ImageRenderer(content: Color.clear.w(20).h(10).bg(.white)
                    .borderEdges([edge], red, width: 6, style: style)
                    .environment(\.layoutDirection, direction)).cgImage)
                #expect(image.width == 80 && image.height == 40)
                func scan(depth: Int, opposite: Bool = false) throws -> [[UInt8]] {
                    let across = leading != opposite ? depth : last - depth
                    return try along.map {
                        try pixel(image: image, x: horizontal ? $0 : across, y: horizontal ? across : $0)
                    }
                }
                let samples = try scan(depth: 3)
                #expect(try scan(depth: 3, opposite: true).allSatisfy { $0 == background })
                switch style {
                case .solid:
                    #expect(samples.allSatisfy { $0 == ink })
                case .none:
                    #expect(samples.allSatisfy { $0 == background })
                case .double:
                    #expect(samples.allSatisfy { $0 == background })
                    #expect(try scan(depth: 1).allSatisfy { $0 == ink })
                    #expect(try scan(depth: 5).allSatisfy { $0 == ink })
                case .dashed, .dotted:
                    #expect(samples.contains(ink))
                    #expect(samples.contains(background))
                }
                #expect(try pixel(image: image, x: 40, y: 20) == background)
            }
        }
    }
}

@MainActor @Test func zeroWidthEdgeBordersKeepContentAndLayout() throws {
    for style in [TW.LineStyle.solid, .dashed, .dotted, .double, .none] {
        let image = try #require(ImageRenderer(content: Color.white.w(20).h(10)
            .borderEdges([.top, .bottom, .left, .right], .red, width: 0, style: style)).cgImage)
        #expect(image.width == 80 && image.height == 40)
        #expect(try pixel(image: image, x: 0, y: 0) == [255, 255, 255, 255])
        #expect(try pixel(image: image, x: 40, y: 20) == [255, 255, 255, 255])
    }
}

@MainActor @Test func edgeBorderJoinsPreserveTransparencyForAllLineStyles() throws {
    let ink = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 0.5)
    let once = try pixel(ink.frame(width: 12, height: 12).background(.white), x: 6, y: 6)
    #expect(once[0] == 255 && once[1] < 255 && once[2] < 255 && once[3] == 255)
    let corner = (0..<12).flatMap { y in (0..<12).map { ($0, y) } }
    for style in [TW.LineStyle.solid, .dashed, .dotted, .double] {
        let image = try renderedImage(Color.clear.size(10).bg(.white)
            .borderEdges([.top, .left], ink, width: 6, style: style))
        let samples = try corner.map { try pixel(image: image, x: $0.0, y: $0.1) }
        // Dashes and dots can leave a gap at a particular corner pixel.
        #expect(samples.contains(once))
        #expect(samples.allSatisfy {
            $0[0] == once[0] && $0[1] >= once[1] && $0[2] >= once[2] && $0[3] == once[3]
        })
        if style == .solid || style == .double {
            #expect(try pixel(image: image, x: 1, y: 1) == once)
        }
    }
}

@MainActor @Test func dashedAndDottedBordersContainGaps() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let background: [UInt8] = [255, 255, 255, 255]
    let centerline = Path { path in
        path.move(to: CGPoint(x: 1, y: 1))
        path.addLine(to: CGPoint(x: 79, y: 1))
    }
    for style in [TW.LineStyle.dashed, .dotted] {
        let dotted = style == .dotted
        let reference = Canvas { context, _ in
            context.stroke(centerline, with: .color(red),
                style: StrokeStyle(lineWidth: 2, lineCap: dotted ? .round : .butt,
                    dash: dotted ? [0, 4] : [6, 6]))
        }.frame(width: 80, height: 40).background(.white)
        let native = try #require(ImageRenderer(content: reference).cgImage)
        let image = try #require(ImageRenderer(content: Color.clear.w(20).h(10).bg(.white)
            .border(red, width: 2, style: style)).cgImage)
        #expect(image.width == native.width && image.height == native.height)
        let expected = try (4..<76).map { try pixel(image: native, x: $0, y: 1) }
        let samples = try (4..<76).map { try pixel(image: image, x: $0, y: 1) }
        let nativePeak = try #require(expected.min(by: { $0[1] < $1[1] }))
        // A two-pixel round dot is antialiased even at its peak coverage.
        #expect(nativePeak[0] == 255 && nativePeak[1] < 255 && nativePeak[3] == 255)
        #expect(expected.contains(background))
        #expect(samples.contains(background))
        #expect(samples.min(by: { $0[1] < $1[1] }) == nativePeak)
        #expect(samples.allSatisfy { $0[0] == 255 && $0[1] == $0[2] && $0[3] == 255 })
    }
}

@MainActor @Test func cornerShapesKeepPhysicalCornersAndMirrorLogicalCorners() throws {
    let physical = Color.red.size(10).clipShape(TW.roundedShape(topLeft: .full))
        .environment(\.layoutDirection, .rightToLeft)
    let logical = Color.red.size(10).clipShape(TW.logicalRoundedShape(topStart: .full))
        .environment(\.layoutDirection, .rightToLeft)
    let physicalLeft = try [pixel(physical, x: 2, y: 2)[3], pixel(physical, x: 2, y: 37)[3]]
    let physicalRight = try [pixel(physical, x: 37, y: 2)[3], pixel(physical, x: 37, y: 37)[3]]
    #expect(physicalLeft.contains(0) && physicalLeft.contains(255))
    #expect(physicalRight == [255, 255])
    let logicalLeft = try [pixel(logical, x: 2, y: 2)[3], pixel(logical, x: 2, y: 37)[3]]
    let logicalRight = try [pixel(logical, x: 37, y: 2)[3], pixel(logical, x: 37, y: 37)[3]]
    #expect(logicalLeft == [255, 255])
    #expect(logicalRight.contains(0) && logicalRight.contains(255))
}

@Test func fullCornerRadiusUsesAvailableEdgesRatherThanAHalfSizeLimit() {
    let path = TW.roundedShape(topLeft: .full).path(in: CGRect(x: 0, y: 0, width: 40, height: 40))
    #expect(!path.contains(CGPoint(x: 4, y: 4)))
    #expect(!path.contains(CGPoint(x: 12, y: 4)))
    #expect(path.contains(CGPoint(x: 20, y: 20)))
    #expect(path.contains(CGPoint(x: 38, y: 38)))
}

@MainActor @Test func gradientsUsePhysicalAnglesAndPreserveAspectRatio() throws {
    let stops = [Gradient.Stop(color: .black, location: 0), .init(color: .white, location: 1)]
    let horizontal = Color.clear.w(20).h(10).bgLinear(stops, degrees: 90)
        .environment(\.layoutDirection, .rightToLeft)
    #expect(try pixel(horizontal, x: 5, y: 20)[0] < 30)
    #expect(try pixel(horizontal, x: 74, y: 20)[0] > 225)
    let diagonal = Color.clear.w(20).h(10).bgLinear(stops, degrees: 45)
    let a = try Int(pixel(diagonal, x: 20, y: 10)[0])
    let b = try Int(pixel(diagonal, x: 40, y: 30)[0])
    let c = try Int(pixel(diagonal, x: 20, y: 30)[0])
    let d = try Int(pixel(diagonal, x: 40, y: 10)[0])
    #expect(min(abs(a - b), abs(c - d)) <= 2)
    let radial = Color.clear.w(20).h(10).bgRadial(stops)
    let x = try Int(pixel(radial, x: 60, y: 20)[0])
    let y = try Int(pixel(radial, x: 40, y: 30)[0])
    #expect(abs(x - y) <= 6)
    #expect(try pixel(radial, x: 40, y: 20)[0] < 20)
    let circle = Color.clear.w(20).h(10).bgRadial(stops, shape: .circle)
    let circleX = try Int(pixel(circle, x: 50, y: 20)[0])
    let circleY = try Int(pixel(circle, x: 40, y: 30)[0])
    #expect(abs(circleX - circleY) <= 6)
}

@MainActor @Test func conicGradientStartsAtTopAndTurnsClockwise() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let view = Color.clear.size(10).bgConic([
        .init(color: red, location: 0), .init(color: red, location: 0.5),
        .init(color: blue, location: 0.5), .init(color: blue, location: 1)])
    let right = try pixel(view, x: 30, y: 20)
    let left = try pixel(view, x: 10, y: 20)
    #expect(right[0] >= 253 && right[1] <= 2 && right[2] <= 2 && right[3] >= 253)
    #expect(left[0] <= 2 && left[1] <= 2 && left[2] >= 253 && left[3] >= 253)
}

@MainActor @Test func marginsChangeOuterSizeAndAllowNegativeOverlap() throws {
    let positive = try #require(ImageRenderer(content: Color.red.size(10).m(2)).cgImage)
    #expect(positive.width == 56 && positive.height == 56)
    let negative = try #require(ImageRenderer(content: Color.red.size(10).m(-2)).cgImage)
    #expect(negative.width == 24 && negative.height == 24)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let row = HStack(spacing: 0) {
        Color.red.size(10).mr(-2)
        blue.size(10)
    }
    let image = try #require(ImageRenderer(content: row).cgImage)
    #expect(image.width == 72 && image.height == 40)
    #expect(try pixel(row, x: 36, y: 20) == [0, 0, 255, 255])
}

@MainActor @Test func marginsResolvePhysicalAndLogicalDirectionsInRTL() throws {
    let physical = Color.red.size(10).ml(2).environment(\.layoutDirection, .rightToLeft)
    let logical = Color.red.size(10).ms(2).environment(\.layoutDirection, .rightToLeft)
    #expect(try pixel(physical, x: 2, y: 20)[3] == 0)
    #expect(try pixel(physical, x: 10, y: 20)[3] == 255)
    #expect(try pixel(logical, x: 2, y: 20)[3] == 255)
    #expect(try pixel(logical, x: 46, y: 20)[3] == 0)
}

@MainActor @Test func numeralFeaturesChangeNativeTextAdvances() throws {
    let oneTabular = try #require(ImageRenderer(content: Text("1111").tabularNums().font(.system(size: 24))).cgImage)
    let eightTabular = try #require(ImageRenderer(content: Text("8888").tabularNums().font(.system(size: 24))).cgImage)
    let oneProportional = try #require(ImageRenderer(content: Text("1111").proportionalNums().font(.system(size: 24))).cgImage)
    let eightProportional = try #require(ImageRenderer(content: Text("8888").proportionalNums().font(.system(size: 24))).cgImage)
    #expect(oneTabular.width == eightTabular.width)
    #expect(oneProportional.width < eightProportional.width)
    #expect(oneTabular.height == oneProportional.height)
}

@Test func fontFeaturesKeepNativeFontSizeAndExistingSettings() throws {
    let base = try #require(CTFontCreateUIFontForLanguage(.system, 24, nil))
    let first = twFontWithFeatures(base, ["tnum": 1])
    let second = twFontWithFeatures(first, ["liga": 0])
    #expect(CTFontGetSize(second) == CTFontGetSize(base))
    #expect(CTFontCopyFamilyName(second) == CTFontCopyFamilyName(base))
    let settings = try #require(CTFontCopyAttribute(second, kCTFontFeatureSettingsAttribute) as? [[String: Any]])
    #expect(settings.contains { $0[kCTFontOpenTypeFeatureTag as String] as? String == "tnum" })
    #expect(settings.contains { $0[kCTFontOpenTypeFeatureTag as String] as? String == "liga" })
}

@MainActor @Test func textSizeAndLeadingControlActualLineBoxes() throws {
    let base = try #require(ImageRenderer(content: Text("A\nA\nA").text(.base)).cgImage)
    let spacing = try #require(ImageRenderer(content: Text("A\nA\nA").text(.base).leading(8)).cgImage)
    let multiplier = try #require(ImageRenderer(content: Text("A\nA\nA").text(.base).leadingEm(2)).cgImage)
    let none = try #require(ImageRenderer(content: Text("A\nA\nA").text(.base).leading(.none)).cgImage)
    #expect(base.height == 72)
    #expect(spacing.height == 96)
    #expect(multiplier.height == 96)
    #expect(none.height == 48)
    let one = try #require(ImageRenderer(content: Text("1111").text(.xxl).tabularNums()).cgImage)
    let eight = try #require(ImageRenderer(content: Text("8888").text(.xxl).tabularNums()).cgImage)
    #expect(one.width == eight.width)
}

@MainActor @Test func perspectiveRotationChangesTheRenderedNearEdge() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let perspective = red.size(10).rotateX(60, perspective: 100).padding(20).background(.white)
    let ortho = red.size(10).rotateX(60).padding(20).background(.white)
    let edges = try [pixel(perspective, x: 18, y: 30), pixel(perspective, x: 18, y: 50)]
    #expect(edges.contains([255, 0, 0, 255]))
    #expect(edges.contains([255, 255, 255, 255]))
    #expect(try pixel(ortho, x: 18, y: 30) == [255, 255, 255, 255])
    #expect(try pixel(ortho, x: 18, y: 50) == [255, 255, 255, 255])
    let y = red.size(10).rotateY(60, perspective: 100).padding(20).background(.white)
    #expect(try pixel(y, x: 30, y: 18) == [255, 0, 0, 255])
    let farY = try pixel(y, x: 47, y: 21)
    #expect(farY[0] == 255 && farY[1] >= 254 && farY[2] >= 254 && farY[3] == 255)
}

@MainActor @Test func invisibleKeepsLayoutAndRemovesDrawing() throws {
    let native = Color.red.frame(width: 24, height: 24).padding(8)
    let visible = try renderedImage(native)
    let hidden = try renderedImage(native.hidden())
    #expect(visible.width == 40 && visible.height == 40)
    #expect(try pixel(image: visible, x: 20, y: 20)[3] == 255)
    #expect(try pixel(image: visible, x: 2, y: 20)[3] == 0)
    #expect(try pixel(image: hidden, x: 20, y: 20)[3] == 0)
    try expectNativeRaster(Color.red.size(10).p(2).invisible(), hidden)
    try expectNativeRaster(Color.red.p(2).size(10).invisible(), hidden)
    try expectNativeRaster(Color.red.size(10).p(2).invisible(false), visible)
    try expectNativeRaster(Color.red.p(2).size(10).invisible(false), visible)
}

@MainActor private func expectNativeRaster<V: View>(_ view: V, _ reference: CGImage,
    sourceLocation: SourceLocation = #_sourceLocation) throws {
    let actual = try renderedImage(view)
    #expect(actual.width == reference.width && actual.height == reference.height, sourceLocation: sourceLocation)
    let actualPixels = try #require(actual.dataProvider?.data) as Data
    let expectedPixels = try #require(reference.dataProvider?.data) as Data
    #expect(actualPixels == expectedPixels, sourceLocation: sourceLocation)
}

@MainActor @Test func gradientMasksUseAlphaAndPhysicalAngles() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let stops = [Gradient.Stop(color: .black, location: 0), .init(color: .clear, location: 1)]
    let linear = red.size(10).maskLinear(stops, degrees: 90).environment(\.layoutDirection, .rightToLeft)
    #expect(try pixel(linear, x: 5, y: 20)[3] > 210)
    #expect(try pixel(linear, x: 35, y: 20)[3] < 40)
    let middle = try pixel(linear, x: 20, y: 20)
    #expect(abs(Int(middle[3]) - 128) <= 5)
    #expect(abs(Int(middle[0]) - Int(middle[3])) <= 1)
    let radial = red.w(20).h(10).maskRadial(stops)
    let x = try Int(pixel(radial, x: 60, y: 20)[3])
    let y = try Int(pixel(radial, x: 40, y: 30)[3])
    #expect(abs(x - y) <= 6)
    let conic = red.size(10).maskConic([
        .init(color: .white, location: 0), .init(color: .white, location: 0.5),
        .init(color: .clear, location: 0.5), .init(color: .clear, location: 1)])
    #expect(try pixel(conic, x: 30, y: 20)[3] >= 253)
    #expect(try pixel(conic, x: 10, y: 20)[3] <= 2)
}

@MainActor @Test func nativeShapeAndImageCanMaskContent() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let shape = red.size(10).mask(Circle())
    #expect(try pixel(shape, x: 2, y: 2)[3] == 0)
    #expect(try pixel(shape, x: 20, y: 20)[3] == 255)
    // Keep the source and output resolutions equal when testing image alpha.
    var bytes = [UInt8](repeating: 0, count: 40 * 40 * 4)
    for y in 0..<40 { for x in 0..<20 { bytes[(y * 40 + x) * 4 + 3] = 255 } }
    let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
    let image = try #require(CGImage(width: 40, height: 40, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: 160, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    let maskImage = Image(decorative: image, scale: 1).resizable().interpolation(.none)
    let masked = red.size(10).mask(maskImage)
    #expect(try pixel(masked, x: 5, y: 20)[3] == 255)
    let rightAlpha = try pixel(masked, x: 35, y: 20)[3]
    #expect(rightAlpha == 0)
    let tinyProvider = try #require(CGDataProvider(data: Data([0, 0, 0, 255, 0, 0, 0, 0]) as CFData))
    let tiny = try #require(CGImage(width: 2, height: 1, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: 8, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: tinyProvider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    let resizedMask = red.size(10).maskImage(Image(decorative: tiny, scale: 1))
    #expect(try pixel(resizedMask, x: 5, y: 20)[3] >= 250)
    #expect(try pixel(resizedMask, x: 35, y: 20)[3] <= 5)
    let blackLuminance = red.size(10).maskImage(Image(decorative: tiny, scale: 1), mode: .luminance)
    #expect(try pixel(blackLuminance, x: 5, y: 20)[3] == 0)
    #expect(try pixel(blackLuminance, x: 35, y: 20)[3] == 0)
    let composedImage = red.size(10).maskLayers([TW.MaskLayer(Image(decorative: tiny, scale: 1))])
    #expect(try pixel(composedImage, x: 5, y: 20)[3] >= 250)
    #expect(try pixel(composedImage, x: 35, y: 20)[3] <= 5)
}

@MainActor @Test func maskCompositesFollowTopToBottomLayerOrder() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    for mode in [TW.MaskComposite.add, .subtract, .intersect, .exclude] {
        for alpha in [1.0, 0.5] {
            let layers = [
                TW.MaskLayer(composite: mode) { context, size in
                    context.fill(Path(CGRect(x: 0, y: 0, width: size.width * 0.75, height: size.height)),
                                 with: .color(.white.opacity(alpha)))
                },
                TW.MaskLayer(composite: .intersect) { context, size in
                    context.fill(Path(CGRect(x: size.width * 0.25, y: 0, width: size.width * 0.75, height: size.height)),
                                 with: .color(.white.opacity(alpha)))
                }
            ]
            let view = red.size(10).maskLayers(layers)
            let samples = try [5, 20, 35].map { Double(try pixel(view, x: $0, y: 20)[3]) / 255 }
            let expected: [Double]
            switch mode {
            case .add: expected = [alpha, alpha + alpha * (1 - alpha), alpha]
            case .subtract: expected = [alpha, alpha * (1 - alpha), 0]
            case .intersect: expected = [0, alpha * alpha, 0]
            case .exclude: expected = [alpha, 2 * alpha * (1 - alpha), alpha]
            }
            for (value, target) in zip(samples, expected) { #expect(abs(value - target) < 0.02) }
        }
    }
    #expect(try pixel(red.size(10).maskLayers([]), x: 20, y: 20)[3] == 255)
}

@MainActor @Test func maskLayerSourcesKeepOrientationScaleAndLogicalCorners() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let draw: (inout GraphicsContext, CGSize) -> Void = { context, size in
        context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: size.height / 2)), with: .color(.white))
    }
    for scale in [1.0, 2.0] {
        let direct = red.size(10).mask { Canvas { context, size in draw(&context, size) } }
            .environment(\.displayScale, scale)
        let layered = red.size(10).maskLayers([TW.MaskLayer(draw: draw)]).environment(\.displayScale, scale)
        for y in [5, 35] { #expect(try pixel(direct, x: 20, y: y)[3] == pixel(layered, x: 20, y: y)[3]) }
    }
    let half = red.size(10).maskLayers([TW.MaskLayer(GraphicsContext.Shading.color(.white.opacity(0.5)))])
    #expect(abs(Int(try pixel(half, x: 20, y: 20)[3]) - 128) <= 2)
    let logical = red.size(10).maskLayers([TW.MaskLayer(TW.logicalRoundedShape(topStart: .full))])
        .environment(\.layoutDirection, .rightToLeft)
    #expect(try pixel(logical, x: 2, y: 2)[3] == 255)
    #expect(try pixel(logical, x: 2, y: 37)[3] == 255)
    let right = try [pixel(logical, x: 37, y: 2)[3], pixel(logical, x: 37, y: 37)[3]]
    #expect(right.contains(0) && right.contains(255))
}

@MainActor @Test func startPaddingFollowsRTL() throws {
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let native = Color.red.frame(width: 8, height: 20).padding(.leading, 12)
            .environment(\.layoutDirection, direction)
        let reference = try renderedImage(native)
        let rtl = direction == .rightToLeft
        #expect(try pixel(image: reference, x: rtl ? 2 : 17, y: 10)[3] == 255)
        #expect(try pixel(image: reference, x: rtl ? 17 : 2, y: 10)[3] == 0)
        try expectNativeRaster(Color.red.size(5).ps(3).environment(\.layoutDirection, direction), reference)
        try expectNativeRaster(Color.red.ps(3).size(5).environment(\.layoutDirection, direction), reference)
    }
}

@MainActor @Test func darkVariantUsesLocalColorScheme() throws {
    let variant = Color.clear.size(5).bg(TW.Palette.blue500)
        .dark { view, active in view.bg(active ? .white : TW.Palette.blue500) }
    let nativeUnderlay = Color.clear.size(5)
        .dark { view, active in view.bg(active ? .white : .clear) }
        .background(TW.Palette.blue500)
    let overridden = variant.bg(TW.Palette.blue500)
    for scheme in [ColorScheme.dark, .light] {
        let blue: [UInt8] = [43, 127, 255, 255]
        let expected = scheme == .dark ? [255, 255, 255, 255] : blue
        #expect(try pixel(variant.environment(\.colorScheme, scheme), x: 10, y: 10) == expected)
        #expect(try pixel(nativeUnderlay.environment(\.colorScheme, scheme), x: 10, y: 10) == expected)
        #expect(try pixel(overridden.environment(\.colorScheme, scheme), x: 10, y: 10) == blue)
    }
}

@MainActor @Test func textSizeFollowsMacOSDynamicTypePolicy() throws {
    let small = try #require(ImageRenderer(content: Text("Aa").text(.base)
        .environment(\.dynamicTypeSize, .large)).cgImage)
    let large = try #require(ImageRenderer(content: Text("Aa").text(.base)
        .environment(\.dynamicTypeSize, .accessibility3)).cgImage)
    // Apple's dynamicTypeSize contract does not scale macOS text.
    #expect(large.height == small.height)
    #expect(large.width == small.width)
}
#endif

#if os(iOS)
@MainActor @Test func textSizeRespectsIOSDynamicType() throws {
    let small = try #require(ImageRenderer(content: Text("Aa").text(.base)
        .environment(\.dynamicTypeSize, .large)).cgImage)
    let large = try #require(ImageRenderer(content: Text("Aa").text(.base)
        .environment(\.dynamicTypeSize, .accessibility3)).cgImage)
    #expect(large.height > small.height)
    #expect(large.width > small.width)
}
#endif

@Test func shadowLayersMatchTailwindReference() {
    #expect(TW.Shadow.md.layers == [
        .init(x: 0, y: 4, blur: 6, spread: -1, opacity: 0.1),
        .init(x: 0, y: 2, blur: 4, spread: -2, opacity: 0.1)
    ])
    #expect(TW.Shadow.xxs.layers.first?.blur == 0)
    #expect(TW.Shadow.none.layers.isEmpty)
}

#if os(macOS)
@MainActor @Test func boxShadowPaintsOutsideWithoutFillingInterior() throws {
    let view = Color.clear.size(10).shadow(TW.Shadow.md).padding(40).background(.white)
    let outside = try pixel(view, x: 38, y: 60)
    #expect(outside[0] < 255)
    #expect(outside[0] == outside[1])
    #expect(try pixel(view, x: 60, y: 60) == [255, 255, 255, 255])
    let image = try #require(ImageRenderer(content: view).cgImage)
    #expect(image.width == 120)
    #expect(image.height == 120)
}

@MainActor @Test func shadowNoneAddsNoPaint() throws {
    let view = Color.clear.size(10).shadow(TW.Shadow.none).padding(40).background(.white)
    #expect(try pixel(view, x: 38, y: 60) == [255, 255, 255, 255])
}
#endif

#if os(macOS)
@MainActor @Test func hardShadowUsesPhysicalOffsetAndExplicitColor() throws {
    let layer = TW.ShadowLayer(x: 4, y: 0, blur: 0, spread: 0, opacity: 1)
    let view = Color.clear.size(10).shadow(layers: [layer], color: TW.Palette.blue500)
        .padding(40).background(.white)
    let native = Canvas { context, _ in
        context.fill(Path(CGRect(x: 80, y: 40, width: 4, height: 40)), with: .color(TW.Palette.blue500))
    }.frame(width: 120, height: 120).background(.white)
    let expected = try renderedImage(native)
    #expect(try pixel(image: expected, x: 82, y: 60) == [43, 127, 255, 255])
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let actual = try renderedImage(view.environment(\.layoutDirection, direction))
        #expect(actual.width == 120 && actual.height == 120)
        #expect(actual.dataProvider?.data == expected.dataProvider?.data)
    }
}
#endif

@Test func signedSpacingPreservesNegativeValues() {
    #expect(TW.spacingUnit == 4)
    #expect(TW.signedSpacing(-4) == -16)
}

#if os(macOS)
@Test func invalidSpacingIsRejected() async {
    await #expect(processExitsWith: .failure) { _ = TW.spacing(-1) }
}
@Test func nonfiniteTranslationIsRejected() async {
    await #expect(processExitsWith: .failure) { await MainActor.run { _ = Color.clear.translateX(.infinity) } }
}
@Test func invalidAspectRatioIsRejected() async {
    await #expect(processExitsWith: .failure) { await MainActor.run { _ = Color.clear.aspect(0) } }
}
#endif

@Test func shadowCornerSpreadMatchesSpecificationExamples() {
    #expect(twShadowCornerRadius(radius: 10, spread: 20) == 27.5)
    #expect(twShadowCornerRadius(radius: 0, spread: 5) == 0)
    #expect(twShadowCornerRadius(radius: 10, spread: -2) == 8)
}

#if os(macOS)
@MainActor @Test func preflightInheritsNativeForegroundDefaults() throws {
    for scheme in [ColorScheme.light, .dark] {
        let actual = Rectangle().fill(.foreground).size(5).preflight().environment(\.colorScheme, scheme)
        let native = Rectangle().fill(.foreground).size(5).environment(\.colorScheme, scheme)
        #expect(try pixel(actual, x: 10, y: 10) == pixel(native, x: 10, y: 10))
    }
}
#endif

#if os(macOS)
@MainActor @Test func fractionalSizesUseParentProposalsAndPreserveIntrinsicFallback() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    for rtl in [false, true] {
        let view = red.wFraction(0.5).hFraction(0.25).frame(width: 200, height: 160, alignment: .topLeading)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        #expect(try pixel(view, x: rtl ? 150 : 50, y: 20) == [255, 0, 0, 255])
        #expect(try pixel(view, x: rtl ? 50 : 150, y: 20)[3] == 0)
        #expect(try pixel(view, x: 150, y: 80)[3] == 0)
    }
    let text = Text("Native size").font(.system(size: 16))
    let natural = try #require(ImageRenderer(content: text.fixedSize()).cgImage)
    let fallback = try #require(ImageRenderer(content: text.wFraction(0.5).hFraction(0.5).fixedSize()).cgImage)
    #expect(fallback.width == natural.width && fallback.height == natural.height)
}
#endif

#if os(macOS)
@MainActor @Test func nativeTextDecorationsCombineAndClearWithoutChangingSize() throws {
    let text = Text("X    X").font(.system(size: 32, design: .monospaced)).foregroundStyle(.black)
    func rows(_ image: CGImage) throws -> Set<Int> {
        var result = Set<Int>()
        for y in 0..<image.height where try pixel(image: image, x: image.width / 2, y: y)[3] > 128 { result.insert(y) }
        return result
    }
    let plain = try #require(ImageRenderer(content: text).cgImage)
    let under = try #require(ImageRenderer(content: text.underlineText()).cgImage)
    let strike = try #require(ImageRenderer(content: text.lineThrough()).cgImage)
    let both = try #require(ImageRenderer(content: text.textDecoration(underline: true, lineThrough: true)).cgImage)
    let cleared = try #require(ImageRenderer(content: text.textDecoration(underline: true, lineThrough: true).noUnderline()).cgImage)
    #expect(plain.width == both.width && plain.height == both.height)
    let underRows = try rows(under), strikeRows = try rows(strike), bothRows = try rows(both)
    #expect(!underRows.isEmpty && !strikeRows.isEmpty && underRows.isDisjoint(with: strikeRows))
    #expect(bothRows.isSuperset(of: underRows.union(strikeRows)))
    #expect(try rows(cleared).isEmpty)
    let replaced = try #require(ImageRenderer(content: text.underlineText().lineThrough()).cgImage)
    #expect(try rows(replaced) == strikeRows)
}
#endif

#if os(macOS)
@MainActor @Test func groupHoverKeepsNamedAndUnnamedScopesSeparate() throws {
    let view = HStack(spacing: 0) {
        Color.clear.groupHover { view, active in view.bg(active ? .red : .clear) }.frame(width: 20, height: 20)
        Color.clear.groupHover(name: "outer") { view, active in view.bg(active ? Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1) : .clear) }.frame(width: 20, height: 20)
        Color.clear.groupHover(name: "missing") { view, active in view.bg(active ? .red : .clear) }.frame(width: 20, height: 20)
    }.group(name: "inner", hovered: false).group(name: "outer", hovered: true)
    #expect(try pixel(view, x: 10, y: 10)[3] == 0)
    #expect(try pixel(view, x: 30, y: 10) == [0, 255, 0, 255])
    #expect(try pixel(view, x: 50, y: 10)[3] == 0)
}
#endif

#if os(macOS)
@MainActor @Test func groupPressedFocusAndDisabledUseTheirOwnParentStates() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let active = HStack(spacing: 0) {
        Color.clear.groupPressed { view, matches in view.bg(matches ? red : .clear) }.frame(width: 20, height: 20)
        Color.clear.groupFocus { view, matches in view.bg(matches ? green : .clear) }.frame(width: 20, height: 20)
        Color.clear.groupDisabled { view, matches in view.bg(matches ? blue : .clear) }.frame(width: 20, height: 20)
    }.group(pressed: true, focused: true)
    #expect(try pixel(active, x: 10, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(active, x: 30, y: 10) == [0, 255, 0, 255])
    #expect(try pixel(active, x: 50, y: 10)[3] == 0)
    let disabled = Color.clear.groupDisabled { view, matches in view.bg(matches ? blue : .clear) }
        .frame(width: 20, height: 20).group().disabled(true)
    #expect(try pixel(disabled, x: 10, y: 10) == [0, 0, 255, 255])
}
#endif

#if os(macOS)
@MainActor @Test func groupCheckedSelectedAndInvalidTrackIndependentStates() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    for checked in [false, true] {
        for selected in [false, true] {
            let view = HStack(spacing: 0) {
                Color.clear.groupChecked { view, matches in view.bg(matches ? green : .clear) }.frame(width: 20, height: 20)
                Color.clear.groupSelected { view, matches in view.bg(matches ? blue : .clear) }.frame(width: 20, height: 20)
                Color.clear.groupInvalid { view, matches in view.bg(matches ? red : .clear) }.frame(width: 20, height: 20)
            }.group(checked: checked, selected: selected, invalid: !checked)
            #expect(try pixel(view, x: 10, y: 10) == (checked ? [0, 255, 0, 255] : [0, 0, 0, 0]))
            #expect(try pixel(view, x: 30, y: 10) == (selected ? [0, 0, 255, 255] : [0, 0, 0, 0]))
            #expect(try pixel(view, x: 50, y: 10) == (!checked ? [255, 0, 0, 255] : [0, 0, 0, 0]))
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func groupConditionsMatchAnyEligibleAncestorAndKeepConjunctionsTogether() throws {
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let view = HStack(spacing: 0) {
        Color.clear.groupChecked(name: "shared") { view, active in view.bg(active ? green : .clear) }.frame(width: 20, height: 20)
        Color.clear.groupWhen(.all([.checked, .not(.invalid)]), name: "shared") { view, active in view.bg(active ? green : .clear) }.frame(width: 20, height: 20)
        Color.clear.groupWhen(.any([.checked, .selected]), name: "shared") { view, active in view.bg(active ? green : .clear) }.frame(width: 20, height: 20)
        Color.clear.groupWhen(.all([.checked, .selected]), name: "shared") { view, active in view.bg(active ? green : .clear) }.frame(width: 20, height: 20)
        Color.clear.groupWhen(.not(.checked), name: "missing") { view, active in view.bg(active ? green : .clear) }.frame(width: 20, height: 20)
    }.group(name: "shared", selected: true, invalid: true)
        .group(name: "shared", checked: true)
    #expect(try pixel(view, x: 10, y: 10) == [0, 255, 0, 255])
    #expect(try pixel(view, x: 30, y: 10) == [0, 255, 0, 255])
    #expect(try pixel(view, x: 50, y: 10) == [0, 255, 0, 255])
    #expect(try pixel(view, x: 70, y: 10)[3] == 0)
    #expect(try pixel(view, x: 90, y: 10)[3] == 0)
    let unnamed = Color.clear.groupChecked { view, active in view.bg(active ? green : .clear) }
        .frame(width: 20, height: 20).group(checked: false).group(checked: true)
    #expect(try pixel(unnamed, x: 10, y: 10) == [0, 255, 0, 255])
}
#endif

#if os(macOS)
@MainActor @Test func colorThemesExtendOverrideReplaceAndFallBack() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let brand = TW.ThemeColor("brand", fallback: .white)
    let accent = TW.ThemeColor("accent", fallback: .white)
    for replace in [false, true] {
        let view = HStack(spacing: 0) {
            Color.clear.bg(brand).frame(width: 20, height: 20)
            HStack(spacing: 0) {
                Color.clear.bg(brand).frame(width: 20, height: 20)
                Color.clear.bg(accent).frame(width: 20, height: 20)
            }.theme(colors: ["brand": blue], replace: replace)
            Color.clear.bg(TW.ThemeColor("missing", fallback: green)).frame(width: 20, height: 20)
        }.theme(colors: ["brand": red, "accent": green])
        #expect(try pixel(view, x: 10, y: 10) == [255, 0, 0, 255])
        #expect(try pixel(view, x: 30, y: 10) == [0, 0, 255, 255])
        #expect(try pixel(view, x: 50, y: 10) == (replace ? [255, 255, 255, 255] : [0, 255, 0, 255]))
        #expect(try pixel(view, x: 70, y: 10) == [0, 255, 0, 255])
    }
    let foreground = Text("I").font(.system(size: 32, design: .monospaced)).text(brand).theme(colors: ["brand": blue])
    let image = try #require(ImageRenderer(content: foreground).cgImage)
    var foundBlue = false
    for y in 0..<image.height { for x in 0..<image.width {
        if try pixel(image: image, x: x, y: y) == [0, 0, 255, 255] { foundBlue = true }
    } }
    #expect(foundBlue)

}
#endif

#if os(macOS)
@MainActor @Test func themedBreakpointsOverrideDefaultsAndExtendWithCustomNames() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let custom = TW.ThemeBreakpoint("compact", fallback: 500)
    let missing = TW.ThemeBreakpoint("missing", fallback: 100)
    let view = HStack(spacing: 0) {
        Color.clear.at(.md, until: .lg, width: 150) { view, active in view.bg(active ? red : .clear) }.frame(width: 20, height: 20)
        Color.clear.at(custom, width: 150) { view, active in view.bg(active ? green : .clear) }.frame(width: 20, height: 20)
        Color.clear.at(missing, width: 150) { view, active in view.bg(active ? green : .clear) }.frame(width: 20, height: 20)
        HStack(spacing: 0) {
            Color.clear.at(.md, width: 150) { view, active in view.bg(active ? red : .clear) }.frame(width: 20, height: 20)
            Color.clear.below(.md, width: 150) { view, active in view.bg(active ? green : .clear) }.frame(width: 20, height: 20)
            Color.clear.at(custom, width: 150) { view, active in view.bg(active ? green : .clear) }.frame(width: 20, height: 20)
        }.theme(breakpoints: ["md": 160])
        Color.clear.at(custom, width: 150) { view, active in view.bg(active ? green : .clear) }.frame(width: 20, height: 20)
            .theme(breakpoints: [:], replace: true)
    }.theme(breakpoints: ["md": 100, "lg": 200, "compact": 120])
    #expect(try pixel(view, x: 10, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(view, x: 30, y: 10) == [0, 255, 0, 255])
    #expect(try pixel(view, x: 50, y: 10) == [0, 255, 0, 255])
    #expect(try pixel(view, x: 70, y: 10)[3] == 0)
    #expect(try pixel(view, x: 90, y: 10) == [0, 255, 0, 255])
    #expect(try pixel(view, x: 110, y: 10) == [0, 255, 0, 255])
    #expect(try pixel(view, x: 130, y: 10)[3] == 0)
}
#endif

#if os(macOS)
@MainActor @Test func themedColorOpacityMultipliesResolvedAlphaAfterOverrides() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 0.5)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 0.5)
    let token = TW.ThemeColor("tone", fallback: red)
    for override in [false, true] {
        for percent in [0.0, 50.0, 100.0] {
            let view = ZStack {
                Color.white
                Color.clear.bg(token.opacityPercent(80).opacityPercent(percent))
            }.frame(width: 20, height: 20).theme(colors: override ? ["tone": blue] : [:])
            let actual = try pixel(view, x: 10, y: 10)
            let pale = Int((255 * (1 - 0.5 * percent / 100)).rounded())
            let expected = override ? [pale, pale, 255, 255] : [255, pale, pale, 255]
            #expect(zip(actual, expected).allSatisfy { abs(Int($0) - $1) <= 1 })
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func themedLengthsMeasureNativeSizesPaddingAndFlexConstraints() throws {
    let token = TW.ThemeLength("control", fallback: 12)
    let inset = TW.ThemeLength("inset", fallback: 8)
    for value in [24.0, 40.0] {
        let sized = Color.clear.w(token).h(TW.ThemeLength("missing", fallback: 10)).theme(lengths: ["control": value])
        let image = try #require(ImageRenderer(content: sized).cgImage)
        #expect(image.width == Int(value) && image.height == 10)
        let padded = Color.clear.frame(width: 20, height: 20).p(inset)
        let paddingImage = try #require(ImageRenderer(content: padded).cgImage)
        #expect(paddingImage.width == 36 && paddingImage.height == 36)
        let constraints = Color.clear.minW(token).maxW(token).minH(token).maxH(token).theme(lengths: ["control": value])
        let constrainedImage = try #require(ImageRenderer(content: constraints).cgImage)
        #expect(constrainedImage.width == Int(value) && constrainedImage.height == Int(value))
    }
    let cap = TW.ThemeLength("cap", fallback: 20)
    let maximum = TWFlex(wrap: .wrap) {
        Color.red.frame(height: 20).basis(20).maxW(cap)
        Color.green.frame(height: 20).basis(20).maxW(cap)
        Color.blue.frame(height: 20).basis(20).maxW(cap)
    }.frame(width: 60)
    #expect(try #require(ImageRenderer(content: maximum).cgImage).height == 20)
    let minimum = TWFlex(wrap: .wrap) {
        Color.red.frame(height: 20).basis(5).minW(token)
        Color.blue.frame(height: 20).basis(5).minW(token)
    }.frame(width: 60).theme(lengths: ["control": 40])
    #expect(try #require(ImageRenderer(content: minimum).cgImage).height == 40)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let logical = green.frame(width: 20, height: 20).ps(inset).frame(width: 100, height: 20, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
    let physical = green.frame(width: 20, height: 20).pl(inset).frame(width: 100, height: 20, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
    #expect(try pixel(logical, x: 95, y: 10)[3] == 0)
    #expect(try pixel(physical, x: 95, y: 10) == [0, 255, 0, 255])
}
#endif

#if os(macOS)
@MainActor @Test func themedMarginsReflowNativeRowsWithNegativeValuesAndRTL() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let token = TW.ThemeLength("gutter", fallback: 4)
    for rtl in [false, true] { for negative in [false, true] { for amount in [4.0, 8.0] {
        let margin = negative ? -amount : amount
        let view = HStack(spacing: 0) {
            red.frame(width: 20, height: 20).me(token, negative: negative)
            blue.frame(width: 20, height: 20)
        }.theme(lengths: ["gutter": amount]).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == Int(40 + margin))
        let second = Int(20 + margin) + 1
        #expect(try pixel(image: image, x: rtl ? image.width - 1 - second : second, y: 10) == [0, 0, 255, 255])
        let gap = Int(20 + margin / 2)
        let sample = try pixel(image: image, x: rtl ? image.width - 1 - gap : gap, y: 10)
        #expect(negative ? sample == [0, 0, 255, 255] : sample[3] == 0)
        let all = red.frame(width: 20, height: 20).m(token, negative: negative).theme(lengths: ["gutter": amount])
        let allImage = try #require(ImageRenderer(content: all).cgImage)
        #expect(allImage.width == Int(20 + 2 * margin) && allImage.height == Int(20 + 2 * margin))
    } } }
}
#endif

#if os(macOS)
@MainActor @Test func themedGapsMeasureBothFlexAndGridAxes() throws {
    let x = TW.ThemeLength("gap-x", fallback: 4), y = TW.ThemeLength("gap-y", fallback: 8)
    for gap in [12.0, 20.0] {
        let flex = TWFlex(wrap: .wrap) {
            Color.red.frame(width: 20, height: 20).flexNone()
            Color.green.frame(width: 20, height: 20).flexNone()
            Color.blue.frame(width: 20, height: 20).flexNone()
        }.gapX(x).gapY(y).frame(width: 40 + gap).theme(lengths: ["gap-x": gap, "gap-y": gap + 4])
        #expect(try #require(ImageRenderer(content: flex).cgImage).height == Int(44 + gap))
        let layout = TWGridLayout(columns: [.points(20), .points(20)], rows: [.points(20), .points(20)]).gapX(x).gapY(y)
        let grid = layout {
            Color.red; Color.green; Color.blue; Color.yellow
        }.theme(lengths: ["gap-x": gap, "gap-y": gap + 4])
        let image = try #require(ImageRenderer(content: grid).cgImage)
        #expect(image.width == Int(40 + gap) && image.height == Int(44 + gap))
    }
}
#endif

#if os(macOS)
@MainActor @Test func themedBordersResolvePaletteOpacityAndFallback() throws {
    let token = TW.ThemeColor("edge", fallback: Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)).opacityPercent(50)
    for color in [Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1), Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)] {
        let reference = try pixel(Color.white.frame(width: 20, height: 20).border(color.opacity(0.5), width: 4), x: 1, y: 10)
        let border = Color.white.frame(width: 20, height: 20).border(token, width: 4).theme(colors: ["edge": color])
        #expect(try pixel(border, x: 1, y: 10) == reference)
        let logical = Color.white.frame(width: 20, height: 20).borderS(token, width: 4)
            .environment(\.layoutDirection, .rightToLeft).theme(colors: ["edge": color])
        #expect(try pixel(logical, x: 18, y: 10) == reference)
        #expect(try pixel(logical, x: 1, y: 10) == [255, 255, 255, 255])
        let outline = Color.white.frame(width: 20, height: 20).outline(token, width: 4).padding(8)
            .background(.white).theme(colors: ["edge": color])
        #expect(try pixel(outline, x: 6, y: 18) == reference)
        let ring = Color.white.frame(width: 20, height: 20).ring(token, width: 4, inset: true)
            .theme(colors: ["edge": color])
        #expect(try pixel(ring, x: 1, y: 10) == reference)
    }
    let fallback = Color.white.frame(width: 20, height: 20).border(token, width: 4)
    let actual = try pixel(fallback, x: 1, y: 10)
    #expect(abs(Int(actual[0]) - 128) <= 1 && abs(Int(actual[1]) - 128) <= 1 && actual[2] == 255)
}

@MainActor @Test func themedBordersPreserveNativeContentAndUseTailwindBorderBoxSizing() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let token = TW.ThemeColor("edge", fallback: blue).opacityPercent(50)
    for color in [red, blue] {
        let theme = color == red ? ["edge": color] : [:]
        let nativeFrame = Color.yellow.frame(width: 20, height: 20)
        let stroke = color.opacity(0.5)
        let larger = try renderedImage(nativeFrame.padding(4).background(stroke).background(.white))
        let fixed = try renderedImage(Color.yellow.frame(width: 12, height: 12)
            .padding(4).background(stroke).background(.white))
        #expect(larger.width == 28 && larger.height == 28)
        #expect(fixed.width == 20 && fixed.height == 20)
        try expectNativeRaster(nativeFrame.border(token, width: 4).theme(colors: theme).background(.white), larger)
        try expectNativeRaster(Color.yellow.size(5).border(token, width: 4)
            .theme(colors: theme).background(.white), fixed)
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let side = try renderedImage(HStack(spacing: 0) {
                stroke.frame(width: 4, height: 20)
                nativeFrame
            }.environment(\.layoutDirection, direction).background(.white))
            try expectNativeRaster(nativeFrame.borderS(token, width: 4).theme(colors: theme)
                .environment(\.layoutDirection, direction).background(.white), side)
        }
        let overlay = try pixel(Color.white.frame(width: 20, height: 20)
            .overlay(Rectangle().strokeBorder(stroke, lineWidth: 4)), x: 1, y: 10)
        #expect(try pixel(Color.white.frame(width: 20, height: 20).ring(token, width: 4, inset: true)
            .theme(colors: theme), x: 1, y: 10) == overlay)
        #expect(try pixel(Color.white.frame(width: 20, height: 20).outline(token, width: 4).padding(8)
            .background(.white).theme(colors: theme), x: 6, y: 18) == overlay)
    }
}
#endif


#if os(macOS)
@MainActor @Test func sepiaMatchesChannelMatrixAndPreservesAlphaAndOverflow() throws {
    let color = Color(.sRGB, red: 0.2, green: 0.4, blue: 0.6, opacity: 1)
    for amount in [0.0, 50.0, 100.0, 200.0] {
        let a = min(1, amount / 100)
        let expected = [
            0.2 * (1 - 0.607 * a) + 0.4 * 0.769 * a + 0.6 * 0.189 * a,
            0.2 * 0.349 * a + 0.4 * (1 - 0.314 * a) + 0.6 * 0.168 * a,
            0.2 * 0.272 * a + 0.4 * 0.534 * a + 0.6 * (1 - 0.869 * a)
        ]
        for alpha in [1.0, 0.5] {
            let view = color.opacity(alpha).frame(width: 20, height: 20).sepia(amount)
            let rgba = try pixel(view, x: 10, y: 10)
            for channel in 0..<3 { #expect(abs(Double(rgba[channel]) / 255 - expected[channel] * alpha) < 0.015) }
            #expect(abs(Double(rgba[3]) / 255 - alpha) < 0.01)
        }
        let overflow = Color.clear.frame(width: 20, height: 20)
            .overlay(alignment: .topLeading) { color.frame(width: 40, height: 40) }
            .sepia(amount).frame(width: 60, height: 60, alignment: .topLeading)
        let rgba = try pixel(overflow, x: 30, y: 30)
        for channel in 0..<3 { #expect(abs(Double(rgba[channel]) / 255 - expected[channel]) < 0.015) }
        #expect(rgba[3] == 255)
    }
}
#endif


#if os(macOS)
@MainActor @Test func oversizedFractionsPreserveLogicalOverflowAndClipping() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    for rtl in [false, true] {
        let content = red.wFraction(1.5).hFraction(1.5)
            .frame(width: 40, height: 40, alignment: .topLeading)
        let overflow = content.padding(20).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        #expect(try pixel(overflow, x: rtl ? 10 : 70, y: 70) == [255, 0, 0, 255])
        let clipped = content.clipped().padding(20)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        #expect(try pixel(clipped, x: rtl ? 10 : 70, y: 70)[3] == 0)
    }
}
#endif


#if os(macOS)
@MainActor @Test func flexAllocationOverridesFixedUtilitySizes() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let row = TWFlex {
        red.w(5).h(5).grow()
        blue.size(5).grow(3)
    }.frame(width: 100, height: 20)
    let column = TWFlex(direction: .column) {
        red.size(5).grow()
        blue.size(5).grow(3)
    }.frame(width: 20, height: 100)
    let rowPixel = try pixel(row, x: 30, y: 10)
    let columnPixel = try pixel(column, x: 10, y: 30)
    #expect(rowPixel == [255, 0, 0, 255])
    #expect(columnPixel == [255, 0, 0, 255])
}
#endif


#if os(macOS)
@MainActor @Test func physicalTextAlignmentStaysPhysicalAcrossLayoutDirections() throws {
    let text = Text("MMMMMMMM\nI").font(.system(size: 20, design: .monospaced)).foregroundStyle(.black)
    func leftEdge<V: View>(_ view: V) throws -> Int {
        let image = try #require(ImageRenderer(content: view).cgImage)
        var occupied: [Int] = []
        for x in 0..<image.width {
            for y in (image.height / 2)..<image.height where try pixel(image: image, x: x, y: y)[3] > 128 {
                occupied.append(x); break
            }
        }
        return try #require(occupied.min())
    }
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let left = try leftEdge(text.textLeft().environment(\.layoutDirection, direction))
        let right = try leftEdge(text.textRight().environment(\.layoutDirection, direction))
        #expect(left < 10 && right - left > 60)
        #expect(try leftEdge(text.textStart().environment(\.layoutDirection, direction)) == (direction == .leftToRight ? left : right))
        #expect(try leftEdge(text.textEnd().environment(\.layoutDirection, direction)) == (direction == .leftToRight ? right : left))
    }
}
#endif

#if os(macOS)
@MainActor @Test func linearGradientsAndMasksRespectStopsOutsideTheirBox() throws {
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let negative = Color.clear.frame(width: 80, height: 20).bgLinear([
            .init(color: .black, location: -1), .init(color: .white, location: 1)
        ], degrees: 90).environment(\.layoutDirection, direction)
        #expect(abs(Int(try pixel(negative, x: 0, y: 10)[0]) - 99) <= 3)
        #expect(abs(Int(try pixel(negative, x: 40, y: 10)[0]) - 174) <= 3)
        let beyond = Color.clear.frame(width: 80, height: 20).bgLinear([
            .init(color: .black, location: 0), .init(color: .white, location: 2)
        ], degrees: 90).environment(\.layoutDirection, direction)
        #expect(abs(Int(try pixel(beyond, x: 40, y: 10)[0]) - 34) <= 3)
        let before = Color.clear.frame(width: 80, height: 20).bgLinear([
            .init(color: .black, location: -2), .init(color: .white, location: -1)
        ], degrees: 90)
        let beforePixel = try pixel(before, x: 40, y: 10)
        #expect(beforePixel == [255, 255, 255, 255])
        let after = Color.clear.frame(width: 80, height: 20).bgLinear([
            .init(color: .black, location: 2), .init(color: .white, location: 1)
        ], degrees: 90)
        #expect(try pixel(after, x: 40, y: 10) == [0, 0, 0, 255])
        let mask = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).frame(width: 80, height: 20)
            .maskLinear([.init(color: .black, location: -1), .init(color: .clear, location: 1)], degrees: 90)
            .environment(\.layoutDirection, direction)
        #expect(abs(Int(try pixel(mask, x: 0, y: 10)[3]) - 128) <= 3)
        #expect(abs(Int(try pixel(mask, x: 40, y: 10)[3]) - 64) <= 3)
    }
}
#endif

#if os(macOS)
@MainActor @Test func allGradientShapesUsePremultipliedOklabColors() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let stops = [Gradient.Stop(color: red, location: 0), .init(color: blue, location: 1)]
    let linear = Color.clear.frame(width: 80, height: 80).bgLinear(stops, degrees: 90)
    let radial = Color.clear.frame(width: 80, height: 80).bgRadial(stops, center: .topLeading, shape: .circle)
    let conic = Color.clear.frame(width: 80, height: 80).bgConic(stops)
    for rgba in [try pixel(linear, x: 40, y: 40), try pixel(radial, x: 40, y: 40), try pixel(conic, x: 40, y: 70)] {
        for (index, expected) in [140, 83, 162].enumerated() { #expect(abs(Int(rgba[index]) - expected) <= 4) }
        #expect(rgba[3] >= 254)
    }
    let transparent = Color.clear.frame(width: 80, height: 20)
        .bgLinear([.init(color: red.opacity(0), location: 0), .init(color: blue, location: 1)], degrees: 90)
    let rgba = try pixel(transparent, x: 40, y: 10)
    #expect(rgba[0] <= 1 && rgba[1] <= 1 && abs(Int(rgba[2]) - 128) <= 3 && abs(Int(rgba[3]) - 128) <= 3)
}
#endif

#if os(macOS)
@MainActor @Test func radialAndConicGradientsAndMasksRespectOutsideStops() throws {
    let stops = [Gradient.Stop(color: .black, location: -1), .init(color: .white, location: 1)]
    let radial = Color.clear.frame(width: 80, height: 80).bgRadial(stops, center: .topLeading, shape: .circle)
    let conic = Color.clear.frame(width: 80, height: 80).bgConic(stops)
    for rgba in [try pixel(radial, x: 40, y: 40), try pixel(conic, x: 40, y: 70)] {
        #expect(abs(Int(rgba[0]) - 174) <= 4)
    }
    let maskStops = [Gradient.Stop(color: .black, location: -1), .init(color: .clear, location: 1)]
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).frame(width: 80, height: 80)
    let radialMask = red.maskRadial(maskStops, center: .topLeading, shape: .circle)
    let conicMask = red.maskConic(maskStops)
    #expect(abs(Int(try pixel(radialMask, x: 40, y: 40)[3]) - 64) <= 3)
    #expect(abs(Int(try pixel(conicMask, x: 40, y: 70)[3]) - 64) <= 3)
}
#endif

#if os(macOS)
@MainActor @Test func gradientInterpolationCanSelectSRGBAndLinearRGBWithoutChangingAlpha() throws {
    let stops = [Gradient.Stop(color: .black, location: -0.5), .init(color: .white, location: 1.5)]
    let maskStops = [Gradient.Stop(color: .black, location: 0), .init(color: .clear, location: 1)]
    for (mode, expected) in [(TW.GradientInterpolation.oklab, 99), (.sRGB, 128), (.linearRGB, 188)] {
        let linear = Color.clear.frame(width: 80, height: 80).bgLinear(stops, degrees: 90, interpolation: mode)
        let radial = Color.clear.frame(width: 80, height: 80).bgRadial(stops, center: .topLeading, shape: .circle, interpolation: mode)
        let conic = Color.clear.frame(width: 80, height: 80).bgConic(stops, interpolation: mode)
        for rgba in [try pixel(linear, x: 40, y: 40), try pixel(radial, x: 40, y: 40), try pixel(conic, x: 40, y: 70)] {
            #expect(abs(Int(rgba[0]) - expected) <= 4)
        }
        let color = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).frame(width: 80, height: 80)
        let linearMask = color.maskLinear(maskStops, degrees: 90, interpolation: mode)
        let radialMask = color.maskRadial(maskStops, center: .topLeading, shape: .circle, interpolation: mode)
        let conicMask = color.maskConic(maskStops, interpolation: mode)
        for rgba in [try pixel(linearMask, x: 40, y: 40), try pixel(radialMask, x: 40, y: 40), try pixel(conicMask, x: 40, y: 70)] {
            #expect(abs(Int(rgba[3]) - 128) <= 4)
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func relativeInsetsKeepFlowAndResolvePhysicalAndLogicalDirections() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let opposing = HStack(spacing: 0) {
            red.frame(width: 40, height: 40).relativeInset(top: -1, right: 6, bottom: 4, left: 3)
            blue.frame(width: 40, height: 40)
        }.environment(\.layoutDirection, direction)
        #expect(try pixel(opposing, x: direction == .leftToRight ? 5 : 70, y: 10)[3] == 0)
        #expect(try pixel(opposing, x: direction == .leftToRight ? 20 : 50, y: 10) == [255, 0, 0, 255])
        #expect(try pixel(opposing, x: direction == .leftToRight ? 60 : 20, y: 10) == [0, 0, 255, 255])
        #expect(try pixel(opposing, x: direction == .leftToRight ? 20 : 50, y: 38)[3] == 0)
        let physical = HStack(spacing: 0) {
            red.frame(width: 40, height: 40).relativeInset(left: 3)
            blue.frame(width: 40, height: 40)
        }.environment(\.layoutDirection, direction)
        #expect(try pixel(physical, x: direction == .leftToRight ? 5 : 45, y: 10)[3] == 0)
        #expect(try pixel(physical, x: direction == .leftToRight ? 20 : 60, y: 10) == [255, 0, 0, 255])
        let logical = HStack(spacing: 0) {
            red.frame(width: 40, height: 40).relativeInset(left: 9, start: 3, end: 6)
            blue.frame(width: 40, height: 40)
        }.environment(\.layoutDirection, direction)
        #expect(try pixel(logical, x: direction == .leftToRight ? 20 : 50, y: 10) == [255, 0, 0, 255])
        #expect(try pixel(logical, x: direction == .leftToRight ? 5 : 75, y: 10)[3] == 0)
    }
}
#endif


#if os(macOS)
@MainActor @Test func horizontalTranslationUsesPhysicalDirectionInRTL() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let positive = HStack(spacing: 0) {
            red.frame(width: 40, height: 40).translateX(3)
            blue.frame(width: 40, height: 40)
        }.environment(\.layoutDirection, direction)
        #expect(try pixel(positive, x: direction == .leftToRight ? 5 : 45, y: 10)[3] == 0)
        #expect(try pixel(positive, x: direction == .leftToRight ? 20 : 60, y: 10) == [255, 0, 0, 255])
        let negative = HStack(spacing: 0) {
            red.frame(width: 40, height: 40).translateX(-3)
            blue.frame(width: 40, height: 40)
        }.environment(\.layoutDirection, direction)
        #expect(try pixel(negative, x: direction == .leftToRight ? 35 : 75, y: 10)[3] == 0)
        #expect(try pixel(negative, x: direction == .leftToRight ? 20 : 50, y: 10) == [255, 0, 0, 255])
    }
}
#endif

#if os(macOS)
@MainActor @Test func dividersUseSourceOrderLogicalEdgesAndExcludeLastChild() throws {
    let token = TW.ThemeColor("divider", fallback: .black).opacityPercent(50)
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for reverse in [false, true] {
            for style in [TW.LineStyle.solid, .none] {
                let row = HStack(spacing: 0) {
                    ForEach(0..<3) { index in
                        Color.white.frame(width: 20, height: 20)
                            .divideX(token, index: index, count: 3, width: 4, reverse: reverse, style: style)
                    }
                }.environment(\.layoutDirection, direction).theme(colors: ["divider": red])
                let image = try #require(ImageRenderer(content: row).cgImage)
                #expect(image.width == 60 && image.height == 20)
                for index in 0..<3 {
                    let origin = (direction == .leftToRight ? index : 2 - index) * 20
                    let left = reverse == (direction == .leftToRight)
                    let rgba = try pixel(image: image, x: origin + (left ? 1 : 18), y: 10)
                    if index < 2 && style == .solid {
                        #expect(rgba[0] == 255 && abs(Int(rgba[1]) - 128) <= 1 && abs(Int(rgba[2]) - 128) <= 1)
                    } else { #expect(rgba == [255, 255, 255, 255]) }
                }
                let column = VStack(spacing: 0) {
                    ForEach(0..<3) { index in
                        Color.white.frame(width: 20, height: 20)
                            .divideY(red, index: index, count: 3, width: 4, reverse: reverse, style: style)
                    }
                }
                for index in 0..<3 {
                    let rgba = try pixel(column, x: 10, y: index * 20 + (reverse ? 1 : 18))
                    #expect(rgba == (index < 2 && style == .solid ? [255, 0, 0, 255] : [255, 255, 255, 255]))
                }
            }
        }
    }
    let single = Color.white.frame(width: 20, height: 20).divideX(red, index: 0, count: 1, width: 4)
    #expect(try pixel(single, x: 18, y: 10) == [255, 255, 255, 255])
}

@MainActor @Test func dividerTracksMatchNativeBandsAndPreserveOpaqueChildren() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let token = TW.ThemeColor("divider", fallback: .black).opacityPercent(50)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for reverse in [false, true] { for explicitSize in [false, true] {
            for style in [TW.LineStyle.solid, .none] {
                let row = HStack(spacing: 0) {
                    ForEach(0..<3) { index in
                        if explicitSize {
                            Color.white.size(5).divideX(token, index: index, count: 3,
                                width: 4, reverse: reverse, style: style)
                        } else {
                            Color.white.frame(width: 20, height: 20).divideX(token, index: index, count: 3,
                                width: 4, reverse: reverse, style: style)
                        }
                    }
                }.environment(\.layoutDirection, direction).theme(colors: ["divider": red]).background(.white)
                let column = VStack(spacing: 0) {
                    ForEach(0..<3) { index in
                        if explicitSize {
                            Color.white.size(5).divideY(red, index: index, count: 3,
                                width: 4, reverse: reverse, style: style)
                        } else {
                            Color.white.frame(width: 20, height: 20).divideY(red, index: index, count: 3,
                                width: 4, reverse: reverse, style: style)
                        }
                    }
                }
                let nativeRow = HStack(spacing: 0) {
                    ForEach(0..<3) { index in
                        let stripe = index < 2 && style == .solid
                        HStack(spacing: 0) {
                            if stripe && reverse { red.opacity(0.5).frame(width: 4, height: 20) }
                            Color.white.frame(width: stripe && explicitSize ? 16 : 20, height: 20)
                            if stripe && !reverse { red.opacity(0.5).frame(width: 4, height: 20) }
                        }
                    }
                }.environment(\.layoutDirection, direction).background(.white)
                let nativeColumn = VStack(spacing: 0) {
                    ForEach(0..<3) { index in
                        let stripe = index < 2 && style == .solid
                        VStack(spacing: 0) {
                            if stripe && reverse { red.frame(width: 20, height: 4) }
                            Color.white.frame(width: 20, height: stripe && explicitSize ? 16 : 20)
                            if stripe && !reverse { red.frame(width: 20, height: 4) }
                        }
                    }
                }
                try expectNativeRaster(row, renderedImage(nativeRow))
                try expectNativeRaster(column, renderedImage(nativeColumn))
            }
        } }
    }
}
#endif

#if os(macOS)
@MainActor @Test func childSpaceUsesMarginsAndExcludesOuterGapsInReverseAndRTL() throws {
    let token = TW.ThemeLength("gutter", fallback: 4)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for reverse in [false, true] {
            for negative in [false, true] {
                let units = negative ? -2.0 : 2.0
                let extent = negative ? 44 : 76
                let row = TWFlex(direction: reverse ? .rowReverse : .row) {
                    ForEach(0..<3) { index in
                        Color.red.size(5).spaceX(units, index: index, count: 3, reverse: reverse).flexNone()
                    }
                }.environment(\.layoutDirection, direction)
                let themed = TWFlex(direction: reverse ? .rowReverse : .row) {
                    ForEach(0..<3) { index in
                        Color.red.size(5).spaceX(token, index: index, count: 3, reverse: reverse, negative: negative).flexNone()
                    }
                }.theme(lengths: ["gutter": 8]).environment(\.layoutDirection, direction)
                let image = try #require(ImageRenderer(content: row).cgImage)
                let themedImage = try #require(ImageRenderer(content: themed).cgImage)
                #expect(image.width == extent && image.height == 20)
                #expect(themedImage.width == extent && themedImage.height == 20)
                #expect(try pixel(image: image, x: 1, y: 10)[3] == 255)
                #expect(try pixel(image: image, x: extent - 2, y: 10)[3] == 255)
                if !negative {
                    #expect(try pixel(image: image, x: 24, y: 10)[3] == 0)
                    #expect(try pixel(image: themedImage, x: 52, y: 10)[3] == 0)
                }
                let column = TWFlex(direction: reverse ? .columnReverse : .column) {
                    ForEach(0..<3) { index in
                        Color.red.size(5).spaceY(token, index: index, count: 3, reverse: reverse, negative: negative).flexNone()
                    }
                }.theme(lengths: ["gutter": 8]).environment(\.layoutDirection, direction)
                let columnImage = try #require(ImageRenderer(content: column).cgImage)
                #expect(columnImage.width == 20 && columnImage.height == extent)
                #expect(try pixel(image: columnImage, x: 10, y: 1)[3] == 255)
                #expect(try pixel(image: columnImage, x: 10, y: extent - 2)[3] == 255)
                if !negative { #expect(try pixel(image: columnImage, x: 10, y: 24)[3] == 0) }
            }
        }
    }
    let only = Color.red.size(5).spaceX(2, index: 0, count: 1).spaceY(token, index: 0, count: 1)
    let image = try #require(ImageRenderer(content: only).cgImage)
    #expect(image.width == 20 && image.height == 20)
}
#endif

#if os(macOS)
@MainActor @Test func gridAutoMarginsAbsorbFreeSpaceBeforeAlignmentAndRespectOverflow() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let cases: [(Set<TW.Edge>, Int, Int, Int)] = [
        ([], 60, 0, 40), ([.start], 60, 0, 40), ([.end], 0, 60, 40),
        ([.left], 60, 60, 40), ([.right], 0, 0, 40),
        ([.start, .end], 30, 30, 40), ([.bottom], 60, 0, 0),
        ([.top, .bottom], 60, 0, 20), ([.left, .start], 60, 30, 40),
        ([.left, .right, .top, .bottom], 30, 30, 20)
    ]
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for (edges, ltr, rtl, y) in cases {
            let view = TWGridLayout(columns: [.points(80)], rows: [.points(60)]) {
                red.frame(width: 20, height: 20).gridItem(alignment: .bottomTrailing, autoMargins: edges)
            }.environment(\.layoutDirection, direction)
            let image = try #require(ImageRenderer(content: view).cgImage)
            let x = direction == .leftToRight ? ltr : rtl
            #expect(try pixel(image: image, x: x + 10, y: y + 10) == [255, 0, 0, 255])
            if x > 0 { #expect(try pixel(image: image, x: x - 1, y: y + 10)[3] == 0) }
            if x < 60 { #expect(try pixel(image: image, x: x + 20, y: y + 10)[3] == 0) }
            if y > 0 { #expect(try pixel(image: image, x: x + 10, y: y - 1)[3] == 0) }
            if y < 40 { #expect(try pixel(image: image, x: x + 10, y: y + 20)[3] == 0) }
        }
        let span = TWGridLayout(columns: [.points(40), .points(40)], rows: [.points(20)], gap: 2) {
            red.frame(width: 20, height: 20).gridItem(columnSpan: 2, autoMargins: [.start, .end])
        }.environment(\.layoutDirection, direction)
        #expect(try pixel(span, x: 35, y: 10) == [255, 0, 0, 255])
        #expect(try pixel(span, x: 33, y: 10)[3] == 0)
        let overflow = TWGridLayout(columns: [.points(10)], rows: [.points(10)]) {
            red.frame(width: 20, height: 20).gridItem(alignment: .center, autoMargins: [.start, .end, .top, .bottom])
        }.padding(10).environment(\.layoutDirection, direction)
        #expect(try pixel(overflow, x: 6, y: 6) == [255, 0, 0, 255])
        #expect(try pixel(overflow, x: 4, y: 15)[3] == 0)
    }
}
#endif

#if os(macOS)
@MainActor @Test func sizingUtilitiesMatchNativeFramesOutsideFlex() throws {
    func rgba(_ image: CGImage) throws -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        try bytes.withUnsafeMutableBytes { storage in
            let context = try #require(CGContext(data: storage.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return bytes
    }
    func compare<A: View, B: View>(_ native: A, _ utility: B, _ name: String) throws {
        let first = try #require(ImageRenderer(content: native).cgImage)
        let second = try #require(ImageRenderer(content: utility).cgImage)
        #expect(first.width == second.width && first.height == second.height, "\(name): dimensions")
        if first.width == second.width && first.height == second.height {
            let a = try rgba(first), b = try rgba(second)
            #expect(zip(a, b).allSatisfy { abs(Int($0) - Int($1)) <= 1 }, "\(name): drawing")
        }
    }
    let text = Text("A").font(.system(size: 20)).foregroundStyle(.black)
    for (name, alignment) in [("top", VerticalAlignment.top), ("center", .center), ("bottom", .bottom),
                              ("firstBaseline", .firstTextBaseline), ("lastBaseline", .lastTextBaseline)] {
        try compare(HStack(alignment: alignment, spacing: 0) {
            text.frame(width: 40, height: 60).background(.yellow)
            Color.blue.frame(width: 20, height: 20)
        }, HStack(alignment: alignment, spacing: 0) {
            text.w(10).h(15).background(.yellow)
            Color.blue.size(5)
        }, name)
    }
    try compare(HStack(spacing: 0) {
        Spacer(minLength: 0).background(.red).frame(width: 20)
        Color.blue.frame(width: 20, height: 20)
    }.frame(width: 100, height: 100), HStack(spacing: 0) {
        Spacer(minLength: 0).background(.red).w(5)
        Color.blue.size(5)
    }.frame(width: 100, height: 100), "native Spacer")
    try compare(VStack(spacing: 0) {
        Spacer(minLength: 0).background(.red).frame(height: 20)
        Color.blue.frame(width: 20, height: 20)
    }.frame(width: 100, height: 100), VStack(spacing: 0) {
        Spacer(minLength: 0).background(.red).h(5)
        Color.blue.size(5)
    }.frame(width: 100, height: 100), "native vertical Spacer")
    try compare(text.fixedSize().frame(width: 8, height: 12).background(.yellow),
                text.fixedSize().w(2).h(3).background(.yellow), "overflowing intrinsic content")
    let first = Text("AAAAAAA").font(.system(size: 12, design: .monospaced)).foregroundStyle(.red)
    let second = Text("BBBBBB").font(.system(size: 12, design: .monospaced)).foregroundStyle(.blue)
    try compare(HStack(spacing: 0) {
        first.layoutPriority(1).frame(height: 20); second
    }.frame(width: 80, height: 20), HStack(spacing: 0) {
        first.layoutPriority(1).h(5); second
    }.frame(width: 80, height: 20), "native layout priority")
}

@MainActor @Test func flexSizingRetainsInnerTraitsAcrossDecorations() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let value = TW.ThemeLength("preferred", fallback: 20)
    let view = TWFlex {
        red.grow().w(5).bg(.clear).h(5)
        blue.grow(3).w(value).bg(.clear).h(value)
    }.frame(width: 100, height: 20)
    #expect(try pixel(view, x: 30, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(view, x: 40, y: 10) == [0, 0, 255, 255])
    let limited = TWFlex {
        red.basis(20).grow().maxW(10).w(5).h(5)
        blue.basis(20).grow().w(5).h(5)
    }.frame(width: 100, height: 20)
    #expect(try pixel(limited, x: 35, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(limited, x: 45, y: 10) == [0, 0, 255, 255])
}
#endif

#if os(macOS)
private struct FlexSizingDirectionScene: View {
    let horizontal: Bool
    var body: some View {
        TWFlex(direction: horizontal ? .row : .column) {
            Color(.sRGB, red: 1, green: 0, blue: 0).w(5).h(5).grow()
            Color(.sRGB, red: 0, green: 0, blue: 1).size(5).grow(3)
        }.frame(width: horizontal ? 100 : 20, height: horizontal ? 20 : 100)
    }
}
@MainActor @Test func flexSizingRecalculatesWhenChangingAxes() throws {
    let renderer = ImageRenderer(content: FlexSizingDirectionScene(horizontal: true))
    for horizontal in [true, false, true, false] {
        renderer.content = FlexSizingDirectionScene(horizontal: horizontal)
        let image = try #require(renderer.cgImage)
        #expect(try pixel(image: image, x: horizontal ? 30 : 10, y: horizontal ? 10 : 30) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: horizontal ? 40 : 10, y: horizontal ? 10 : 40) == [0, 0, 255, 255])
    }
}
@MainActor @Test func flexSizingDoesNotChangeDescendantFixedSizes() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let view = TWFlex {
        HStack(spacing: 0) {
            red.w(5).h(5)
            blue.w(5).h(5)
        }.w(10).h(5).grow()
    }.frame(width: 100, height: 20)
    #expect(try pixel(view, x: 35, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(view, x: 65, y: 10) == [0, 0, 255, 255])
    #expect(try pixel(view, x: 10, y: 10)[3] == 0)
    #expect(try pixel(view, x: 90, y: 10)[3] == 0)
}
#endif

#if os(macOS)
@MainActor @Test func flexFixedSizesShrinkAndKeepTheirCrossAxis() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    for horizontal in [true, false] {
        let view = TWFlex(direction: horizontal ? .row : .column) {
            red.w(horizontal ? 15 : 5).h(horizontal ? 5 : 15)
            blue.size(15)
        }.frame(width: horizontal ? 100 : 60, height: horizontal ? 60 : 100)
        #expect(try pixel(view, x: horizontal ? 45 : 10, y: horizontal ? 10 : 45) == [255, 0, 0, 255])
        #expect(try pixel(view, x: horizontal ? 55 : 30, y: horizontal ? 30 : 55) == [0, 0, 255, 255])
        #expect(try pixel(view, x: horizontal ? 25 : 30, y: horizontal ? 30 : 25)[3] == 0)
    }
}
#endif

#if os(macOS)
@MainActor @Test func flexAutoMarginsResolvePhysicalLogicalAndReversedAxes() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    for rtl in [false, true] {
        for direction in [TW.FlexDirection.row, .rowReverse] {
            for (edges, x) in [(Set<TW.Edge>([.left]), 85), ([.right], 5), ([.start], rtl ? 5 : 85), ([.end], rtl ? 85 : 5)] {
                let view = TWFlex(direction: direction, justify: .center) {
                    red.size(5).autoMargins(edges).flexNone()
                }.frame(width: 100, height: 20).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                #expect(try pixel(view, x: x, y: 10) == [255, 0, 0, 255])
                #expect(try pixel(view, x: 50, y: 10)[3] == 0)
            }
        }
        for direction in [TW.FlexDirection.column, .columnReverse] {
            let view = TWFlex(direction: direction) {
                red.size(5).autoMargins([.top]).flexNone()
            }.frame(width: 20, height: 100).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            #expect(try pixel(view, x: 10, y: 85) == [255, 0, 0, 255])
            #expect(try pixel(view, x: 10, y: 5)[3] == 0)
        }
    }
}

@MainActor @Test func flexAutoMarginsShareRemainingSpaceAfterGrowing() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let shared = TWFlex(justify: .between) {
        red.size(5).flexNone().autoMargins([.start])
        blue.size(5).flexNone().autoMargins([.start, .end])
    }.frame(width: 100, height: 20)
    #expect(try pixel(shared, x: 25, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(shared, x: 65, y: 10) == [0, 0, 255, 255])
    #expect(try pixel(shared, x: 5, y: 10)[3] == 0)
    #expect(try pixel(shared, x: 95, y: 10)[3] == 0)
    let grown = TWFlex {
        red.size(5).grow().autoMargins([.start])
        blue.size(5).flexNone()
    }.frame(width: 100, height: 20)
    #expect(try pixel(grown, x: 5, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(grown, x: 75, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(grown, x: 85, y: 10) == [0, 0, 255, 255])
}

@MainActor @Test func flexAutoMarginsOverrideCrossAlignmentAndAvoidOverflowCentering() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    for wrap in [TW.FlexWrap.nowrap, .wrap, .wrapReverse] {
        let view = TWFlex(wrap: wrap, items: .end) {
            red.size(5).autoMargins([.start, .end, .top, .bottom]).flexNone()
        }.frame(width: 100, height: 80)
        #expect(try pixel(view, x: 45, y: 35) == [255, 0, 0, 255])
        #expect(try pixel(view, x: 45, y: 5)[3] == 0)
        #expect(try pixel(view, x: 45, y: 75)[3] == 0)
    }
    let overflow = TWFlex(items: .center) {
        red.size(5).autoMargins([.start, .end, .top, .bottom]).flexNone()
    }.frame(width: 100, height: 10).padding(20)
    #expect(try pixel(overflow, x: 65, y: 25) == [255, 0, 0, 255])
    #expect(try pixel(overflow, x: 65, y: 15)[3] == 0)
    let grid = TWGridLayout(columns: [.points(100)], rows: [.points(80)]) {
        red.size(5).autoMargins([.start, .end, .top, .bottom])
    }
    #expect(try pixel(grid, x: 45, y: 35) == [255, 0, 0, 255])
    #expect(try pixel(grid, x: 5, y: 5)[3] == 0)
}
#endif

#if os(macOS)
@MainActor @Test func flexAutoMarginsDistributePerLineAndRespectPartialGrowAndOverflow() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0)
    for reversed in [false, true] {
        let view = TWFlex(wrap: reversed ? .wrapReverse : .wrap) {
            red.size(5).flexNone().autoMargins([.start])
            blue.size(5).flexNone().autoMargins([.start])
            green.size(5).flexNone().autoMargins([.start])
        }.frame(width: 50, height: 40)
        let firstY = reversed ? 30 : 10, lastY = reversed ? 10 : 30
        #expect(try pixel(view, x: 10, y: firstY) == [255, 0, 0, 255])
        #expect(try pixel(view, x: 35, y: firstY) == [0, 0, 255, 255])
        #expect(try pixel(view, x: 35, y: lastY) == [0, 255, 0, 255])
        #expect(try pixel(view, x: 10, y: lastY)[3] == 0)
    }
    let partial = TWFlex {
        red.size(5).grow(0.25).autoMargins([.start])
    }.frame(width: 100, height: 20)
    #expect(try pixel(partial, x: 65, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(partial, x: 55, y: 10)[3] == 0)
    let overflow = TWFlex(justify: .center) {
        red.size(5).flexNone().autoMargins([.start])
        blue.size(5).flexNone().autoMargins([.end])
    }.frame(width: 30, height: 20).padding(10)
    #expect(try pixel(overflow, x: 11, y: 20) == [255, 0, 0, 255])
    #expect(try pixel(overflow, x: 26, y: 20) == [0, 0, 255, 255])
}
#endif

#if os(macOS)
@MainActor @Test func flexFractionsUseContainerSizeBeforeFlexing() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    for vertical in [false, true] {
        let view = TWFlex(direction: vertical ? .column : .row) {
            red.wFraction(vertical ? 1 : 0.5).hFraction(vertical ? 0.5 : 1).flexNone()
            blue.wFraction(vertical ? 1 : 0.5).hFraction(vertical ? 0.5 : 1).flexNone()
        }.frame(width: vertical ? 20 : 100, height: vertical ? 100 : 20)
        #expect(try pixel(view, x: vertical ? 10 : 45, y: vertical ? 45 : 10) == [255, 0, 0, 255])
        #expect(try pixel(view, x: vertical ? 10 : 55, y: vertical ? 55 : 10) == [0, 0, 255, 255])
    }
    let grown = TWFlex {
        red.wFraction(0.25).h(5).grow()
        blue.wFraction(0.25).h(5).grow(3)
    }.frame(width: 100, height: 20)
    #expect(try pixel(grown, x: 35, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(grown, x: 45, y: 10) == [0, 0, 255, 255])
}
#endif

#if os(macOS)
private struct FlexFractionScene: View {
    let vertical: Bool
    let growing: Bool
    var body: some View {
        TWFlex(direction: vertical ? .column : .row) {
            Color(.sRGB, red: 1, green: 0, blue: 0).grow(growing ? 1 : 0)
                .wFraction(growing ? 0.25 : 0.5).hFraction(growing ? 0.25 : 0.5)
            Color(.sRGB, red: 0, green: 0, blue: 1).wFraction(growing ? 0.25 : 0.5)
                .hFraction(growing ? 0.25 : 0.5).grow(growing ? 3 : 0)
        }.frame(width: 100, height: 100)
    }
}
@MainActor @Test func flexFractionsRecalculateAxesAndForwardInnerGrowth() throws {
    let renderer = ImageRenderer(content: FlexFractionScene(vertical: false, growing: false))
    for growing in [false, true, false] {
        for vertical in [false, true, false] {
            renderer.content = FlexFractionScene(vertical: vertical, growing: growing)
            let image = try #require(renderer.cgImage)
            #expect(try pixel(image: image, x: vertical ? 10 : 35, y: vertical ? 35 : 10) == [255, 0, 0, 255])
            #expect(try pixel(image: image, x: vertical ? 10 : 55, y: vertical ? 55 : 10) == [0, 0, 255, 255])
            #expect(try pixel(image: image, x: vertical ? 75 : 55, y: vertical ? 55 : 75)[3] == 0)
        }
    }
}
@MainActor @Test func flexFractionsOverflowWithoutScalingAgainAndRespectReverseCrossAxis() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let overflow = TWFlex {
        red.wFraction(1.5).h(5).flexNone()
    }.frame(width: 100, height: 20).padding(30)
    #expect(try pixel(overflow, x: 145, y: 40) == [255, 0, 0, 255])
    let clipped = TWFlex {
        red.wFraction(1.5).h(5).flexNone()
    }.frame(width: 100, height: 20).clipped().padding(30)
    #expect(try pixel(clipped, x: 145, y: 40)[3] == 0)
    let reverse = TWFlex(wrap: .wrapReverse) {
        red.wFraction(0.5).hFraction(0.5).flexNone()
    }.frame(width: 100, height: 80)
    #expect(try pixel(reverse, x: 25, y: 60) == [255, 0, 0, 255])
    #expect(try pixel(reverse, x: 25, y: 20)[3] == 0)
    let fixed = TWFlex(wrap: .wrapReverse) { red.size(5).flexNone() }.frame(width: 100, height: 80)
    #expect(try pixel(fixed, x: 10, y: 70) == [255, 0, 0, 255])
    #expect(try pixel(fixed, x: 10, y: 10)[3] == 0)
}
#endif

#if os(macOS)
private struct UnspecifiedFlexProposal: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(.unspecified)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
    }
}
@MainActor @Test func flexFractionsRemainIntrinsicWhenTheContainerAxisIsUnspecified() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    for direction in [TW.FlexDirection.row, .column] {
        for basis in [TW.FlexBasis.auto, .fraction(0.5)] {
            let view = UnspecifiedFlexProposal {
                TWFlex(direction: direction) {
                    red.frame(width: 20, height: 20).wFraction(0.5).hFraction(0.5).flex(0, shrink: 0, basis: basis)
                }
            }
            let image = try #require(ImageRenderer(content: view).cgImage)
            #expect(image.width == 20 && image.height == 20)
            #expect(try pixel(image: image, x: 1, y: 1) == [255, 0, 0, 255])
            #expect(try pixel(image: image, x: 18, y: 18) == [255, 0, 0, 255])
        }
    }
}
#endif

#if os(macOS)
private struct GridFlexFractionSwitch: View {
    let grid: Bool
    var body: some View {
        let layout = grid ? AnyLayout(TWGridLayout(columns: 2, rows: 1))
            : AnyLayout(TWFlexLayout(direction: .row, wrap: .nowrap, gapX: 0, gapY: 0,
                                     justify: .start, items: .stretch, contentAlignment: .stretch))
        layout {
            Color(.sRGB, red: 1, green: 0, blue: 0).wFraction(0.5).hFraction(1).flexNone()
            Color(.sRGB, red: 0, green: 0, blue: 1).wFraction(0.5).hFraction(1).flexNone()
        }.frame(width: 100, height: 40)
    }
}
@MainActor @Test func gridFractionsChangeReferenceAfterSwitchingFromFlex() throws {
    let renderer = ImageRenderer(content: GridFlexFractionSwitch(grid: false))
    for grid in [false, true, false, true] {
        renderer.content = GridFlexFractionSwitch(grid: grid)
        let image = try #require(renderer.cgImage)
        #expect(try pixel(image: image, x: 35, y: 10) == (grid ? [0, 0, 0, 0] : [255, 0, 0, 255]))
        #expect(try pixel(image: image, x: 60, y: 10) == [0, 0, 255, 255])
        #expect(try pixel(image: image, x: 85, y: 10) == (grid ? [0, 0, 0, 0] : [0, 0, 255, 255]))
    }
}

@MainActor @Test func gridFractionsUseSpannedCellAndCenterActualOverflow() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let span = TWGridLayout(columns: [.points(40), .points(40)], rows: [.points(30), .points(30)], gap: 2) {
        red.wFraction(0.5).hFraction(0.5).gridItem(rowSpan: 2, columnSpan: 2, autoMargins: [.start, .end, .top, .bottom])
    }
    #expect(try pixel(span, x: 25, y: 20) == [255, 0, 0, 255])
    #expect(try pixel(span, x: 20, y: 20)[3] == 0)
    #expect(try pixel(span, x: 25, y: 15)[3] == 0)
    let overflow = TWGridLayout(columns: [.points(40)], rows: [.points(40)]) {
        red.wFraction(1.5).hFraction(1.5).gridItem(alignment: .center)
    }.padding(20)
    #expect(try pixel(overflow, x: 15, y: 15) == [255, 0, 0, 255])
    #expect(try pixel(overflow, x: 5, y: 15)[3] == 0)
    #expect(try pixel(overflow, x: 65, y: 65) == [255, 0, 0, 255])
}
#endif

#if os(macOS)
@MainActor @Test func absoluteFlexItemsUsePhysicalAndLogicalInsetsWithoutTakingFlowSpace() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0)
    let flow = TWFlex {
        red.size(5).flexNone()
        green.size(5).absolute(top: 10, left: 15)
        blue.size(5).flexNone()
    }.frame(width: 100, height: 80)
    #expect(try pixel(flow, x: 10, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(flow, x: 30, y: 10) == [0, 0, 255, 255])
    #expect(try pixel(flow, x: 70, y: 50) == [0, 255, 0, 255])
    #expect(try pixel(flow, x: 50, y: 10)[3] == 0)
    for rtl in [false, true] {
        for direction in [TW.FlexDirection.row, .rowReverse, .column, .columnReverse] {
            let physical = TWFlex(direction: direction) { red.size(5).absolute(top: 5, left: 2.5) }
                .frame(width: 100, height: 80).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            #expect(try pixel(physical, x: 15, y: 25) == [255, 0, 0, 255])
            #expect(try pixel(physical, x: 85, y: 25)[3] == 0)
            let logical = TWFlex(direction: direction) { red.size(5).absolute(top: 5, start: 2.5) }
                .frame(width: 100, height: 80).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            #expect(try pixel(logical, x: rtl ? 75 : 15, y: 25) == [255, 0, 0, 255])
        }
    }
}

@MainActor @Test func absoluteFlexItemsStretchOrKeepDefiniteSizesAndResolvePercentages() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let fill = TWFlex { red.absolute(top: 5, right: 5, bottom: 2.5, left: 2.5) }.frame(width: 100, height: 80)
    #expect(try pixel(fill, x: 15, y: 25) == [255, 0, 0, 255])
    #expect(try pixel(fill, x: 75, y: 65) == [255, 0, 0, 255])
    #expect(try pixel(fill, x: 85, y: 65)[3] == 0)
    #expect(try pixel(fill, x: 15, y: 75)[3] == 0)
    for rtl in [false, true] {
        let fixed = TWFlex { red.size(5).absolute(top: 0, right: 0, bottom: 0, left: 0) }
            .frame(width: 100, height: 80).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        #expect(try pixel(fixed, x: rtl ? 85 : 5, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(fixed, x: 50, y: 5)[3] == 0)
    }
    let centered = TWFlex { red.size(5).autoMargins([.start, .end, .top, .bottom]).absolute(top: 0, right: 0, bottom: 0, left: 0) }
        .frame(width: 100, height: 80)
    #expect(try pixel(centered, x: 45, y: 35) == [255, 0, 0, 255])
    #expect(try pixel(centered, x: 5, y: 5)[3] == 0)
    let fraction = TWFlex { red.wFraction(0.5).hFraction(0.5).absolute(right: 0, bottom: 0) }.frame(width: 100, height: 80)
    #expect(try pixel(fraction, x: 55, y: 45) == [255, 0, 0, 255])
    #expect(try pixel(fraction, x: 5, y: 5)[3] == 0)
}
#endif

#if os(macOS)
@MainActor @Test func absolutePositioningCanPrecedeFractionalSizing() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let view = TWFlex {
        red.absolute(right: 0, bottom: 0).wFraction(0.5).hFraction(0.5)
        Color(.sRGB, red: 0, green: 0, blue: 1).size(5).flexNone()
    }.frame(width: 100, height: 80)
    #expect(try pixel(view, x: 55, y: 45) == [255, 0, 0, 255])
    #expect(try pixel(view, x: 5, y: 5) == [0, 0, 255, 255])
    #expect(try pixel(view, x: 35, y: 5)[3] == 0)
    let negative = TWFlex { red.size(5).absolute(top: -1, left: -2.5) }.frame(width: 100, height: 80).padding(20)
    #expect(try pixel(negative, x: 15, y: 20) == [255, 0, 0, 255])
    let limits = TWFlex {
        red.maxW(10).maxH(10).autoMargins([.start, .end, .top, .bottom])
            .absolute(top: 0, right: 0, bottom: 0, left: 0)
    }.frame(width: 100, height: 80)
    #expect(try pixel(limits, x: 35, y: 25) == [255, 0, 0, 255])
    #expect(try pixel(limits, x: 15, y: 15)[3] == 0)
}
#endif

#if os(macOS)
private struct AbsoluteFractionSwitch: View {
    let enabled: Bool
    var body: some View {
        TWFlex {
            Color(.sRGB, red: 1, green: 0, blue: 0).absolute(right: 0, bottom: 0, enabled: enabled)
                .wFraction(0.5).hFraction(0.5)
            Color(.sRGB, red: 0, green: 0, blue: 1).size(5).flexNone()
        }.frame(width: 100, height: 80)
    }
}
@MainActor @Test func absoluteBeforeFractionSizingCanToggleBackToNormalFlow() throws {
    let renderer = ImageRenderer(content: AbsoluteFractionSwitch(enabled: false))
    for enabled in [false, true, false, true, false] {
        renderer.content = AbsoluteFractionSwitch(enabled: enabled)
        let image = try #require(renderer.cgImage)
        #expect(try pixel(image: image, x: 5, y: 5) == (enabled ? [0, 0, 255, 255] : [255, 0, 0, 255]))
        #expect(try pixel(image: image, x: 55, y: 45) == (enabled ? [255, 0, 0, 255] : [0, 0, 0, 0]))
        #expect(try pixel(image: image, x: 55, y: 5) == (enabled ? [0, 0, 0, 0] : [0, 0, 255, 255]))
    }
}
#endif

#if os(macOS)
@MainActor @Test func gridAbsoluteItemsDoNotOccupyCellsOrCreateImplicitTracks() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0)
    let view = TWGridLayout(columns: 2, rows: 2) {
        red.size(5)
        Color.clear.size(50).gridItem(row: Int.min, column: Int.max, rowSpan: Int.max, columnSpan: Int.max).absolute(top: 0, left: 0)
        blue.size(5)
        green.size(5).gridItem(row: 10, column: 10).absolute(top: 10, left: 15)
    }.frame(width: 100, height: 80)
    #expect(try pixel(view, x: 10, y: 10) == [255, 0, 0, 255])
    #expect(try pixel(view, x: 60, y: 10) == [0, 0, 255, 255])
    #expect(try pixel(view, x: 70, y: 50) == [0, 255, 0, 255])
}

@MainActor @Test func gridAbsoluteFractionsUseTheSelectedAreaInBothDirections() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    for rtl in [false, true] {
        let view = TWGridLayout(columns: [.points(40), .points(40)], rows: [.points(30), .points(30)], gap: 2) {
            red.gridItem(row: 1, column: 2, rowEnd: 3, columnEnd: 3)
                .wFraction(0.5).hFraction(0.5).absolute(top: 0, left: 0)
        }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        #expect(try pixel(view, x: rtl ? 5 : 53, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(view, x: rtl ? 25 : 73, y: 5)[3] == 0)
        #expect(try pixel(view, x: rtl ? 5 : 53, y: 39)[3] == 0)
    }
}

@MainActor @Test func gridAbsoluteAutoEdgesDifferFromExplicitSpansAndNegativeLines() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let cases: [(Int, Int, Int?, Int, Int)] = [
        (2, 0, nil, 40, 60), (2, 0, 1, 40, 20), (2, 0, 2, 40, 48), (2, 0, Int.max, 40, 60),
        (-2, -1, nil, 68, 20), (4, 2, nil, 40, 48), (Int.max, Int.min, Int.max, 0, 100)
    ]
    for rtl in [false, true] {
        for (column, end, span, start, length) in cases {
            let view = TWGridLayout(columns: [.points(20), .points(20), .points(20)], rows: [.points(40)],
                                    gapX: 2, justifyContent: .center) {
                red.gridItem(column: column, columnSpan: span, columnEnd: end)
                    .absolute(top: 0, right: 0, bottom: 0, left: 0)
            }.frame(width: 100, height: 40).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            let origin = rtl ? 100 - start - length : start
            #expect(try pixel(view, x: origin + 2, y: 10) == [255, 0, 0, 255])
            if origin > 0 { #expect(try pixel(view, x: origin - 1, y: 10)[3] == 0) }
            if origin + length < 100 { #expect(try pixel(view, x: origin + length + 1, y: 10)[3] == 0) }
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func gridAbsoluteLinesCanReferenceExistingImplicitTracksAndKeepExplicitNegativeIndices() throws {
    let green = Color(.sRGB, red: 0, green: 1, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    for before in [false, true] {
        let view = TWGridLayout(columns: [.points(20), .points(20)], rows: [.points(40)], autoColumns: [.points(30)]) {
            Color.clear.size(5).gridItem(column: before ? -4 : 3)
            green.gridItem(column: before ? 1 : -2, columnEnd: before ? 2 : -1)
                .absolute(top: 0, right: 0, bottom: 0, left: 0)
            blue.gridItem(column: before ? -2 : 3, columnEnd: before ? -1 : 4)
                .absolute(top: 0, right: 0, bottom: 0, left: 0)
        }.frame(width: 100, height: 40)
        #expect(try pixel(view, x: before ? 35 : 25, y: 10) == [0, 255, 0, 255])
        #expect(try pixel(view, x: before ? 55 : 45, y: 10) == [0, 0, 255, 255])
        #expect(try pixel(view, x: 75, y: 10)[3] == 0)
    }
}
#endif

#if os(macOS)
@MainActor @Test func absoluteStaticFlexPositionsFollowSoleItemAlignment() throws {
    let cases: [(TW.FlexDirection, TW.FlexWrap, TW.Justify, TW.Align, Int, Int)] = [
        (.row, .nowrap, .center, .center, 40, 30),
        (.rowReverse, .nowrap, .end, .end, 0, 60),
        (.columnReverse, .nowrap, .start, .center, 40, 60),
        (.column, .nowrap, .around, .end, 80, 30),
        (.row, .nowrap, .between, .stretch, 0, 0),
        (.rowReverse, .nowrap, .evenly, .start, 40, 0),
        (.row, .wrapReverse, .start, .start, 0, 60),
        (.row, .wrapReverse, .end, .end, 80, 0),
        (.column, .wrapReverse, .center, .start, 80, 30)
    ]
    for rtl in [false, true] {
        for (direction, wrap, justify, align, logicalX, y) in cases {
            let view = TWFlex(direction: direction, wrap: wrap, justify: justify, items: align) {
                Color.clear.size(5).flexNone()
                Color(.sRGB, red: 1, green: 0, blue: 0).size(5).flexAuto().autoMargins([.start, .end, .top, .bottom]).absolute()
            }.frame(width: 100, height: 80).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            let image = try #require(ImageRenderer(content: view).cgImage)
            let x = rtl ? 80 - logicalX : logicalX
            #expect(try pixel(image: image, x: x + 5, y: y + 5) == [255, 0, 0, 255])
            if y > 0 { #expect(try pixel(image: image, x: x + 5, y: y - 1)[3] == 0) }
        }
    }
    let override = TWFlex(justify: .center, items: .center) {
        Color(.sRGB, red: 1, green: 0, blue: 0).size(5).selfAlign(.end).absolute()
    }.frame(width: 100, height: 80)
    #expect(try pixel(override, x: 45, y: 65) == [255, 0, 0, 255])
    #expect(try pixel(override, x: 45, y: 35)[3] == 0)
}

@MainActor @Test func absoluteStaticGridAlignmentUsesTheContainerAndExplicitInsetsWinPerAxis() throws {
    for rtl in [false, true] {
        for alignment in [UnitPoint.topLeading, .center, .bottomTrailing] {
            for mode in 0..<3 {
                let view = TWGridLayout(columns: 2, rows: 2) {
                    Color(.sRGB, red: 1, green: 0, blue: 0).size(5)
                        .gridItem(row: 2, column: 2, alignment: alignment, rowEnd: 3, columnEnd: 3)
                        .absolute(top: mode == 2 ? 0 : nil, left: mode == 1 ? 0 : nil)
                }.frame(width: 100, height: 80).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                let logicalX = Int(80 * alignment.x)
                let x = mode == 1 ? (rtl ? 0 : 50) : (rtl ? 80 - logicalX : logicalX)
                let y = mode == 2 ? 40 : Int(60 * alignment.y)
                let image = try #require(ImageRenderer(content: view).cgImage)
                #expect(try pixel(image: image, x: x + 5, y: y + 5) == [255, 0, 0, 255])
                if y > 0 { #expect(try pixel(image: image, x: x + 5, y: y - 1)[3] == 0) }
            }
        }
    }
    let fraction = TWGridLayout(columns: 2, rows: 2) {
        Color(.sRGB, red: 1, green: 0, blue: 0).wFraction(0.5).hFraction(0.5)
            .gridItem(row: 2, column: 2, alignment: .center, rowEnd: 3, columnEnd: 3).absolute()
    }.frame(width: 104, height: 80)
    #expect(try pixel(fraction, x: 40, y: 35) == [255, 0, 0, 255])
    #expect(try pixel(fraction, x: 30, y: 35)[3] == 0)
    #expect(try pixel(fraction, x: 70, y: 35)[3] == 0)
}
#endif

#if os(macOS)
@MainActor @Test func absoluteStaticOverflowKeepsCenteringAndUsesSafeDistributedFallback() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let centered = TWFlex(justify: .center, items: .center) { red.size(30).absolute() }
        .frame(width: 100, height: 80).padding(30)
    #expect(try pixel(centered, x: 25, y: 15) == [255, 0, 0, 255])
    #expect(try pixel(centered, x: 15, y: 15)[3] == 0)
    for justify in [TW.Justify.around, .evenly, .between] {
        let safe = TWFlex(direction: .rowReverse, justify: justify, items: .start) { red.size(30).absolute() }
            .frame(width: 100, height: 80).padding(30)
        #expect(try pixel(safe, x: 35, y: 35) == [255, 0, 0, 255])
        #expect(try pixel(safe, x: 15, y: 35)[3] == 0)
    }
}
#endif

@MainActor @Test func fullSizesUsePercentageBasesInFlexAndGrid() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    for direction in [TW.FlexDirection.row, .column] {
        let scene = TWFlex(direction: direction) {
            red.wFull().hFull()
            blue.wFraction(0.5).hFraction(0.5)
        }.frame(width: 120, height: 120)
        // 100% and 50% bases shrink proportionally to 80 and 40.
        #expect(try pixel(scene, x: 75, y: 75) == [255, 0, 0, 255])
        #expect(try pixel(scene, x: direction == .row ? 85 : 10,
                          y: direction == .row ? 10 : 85) == [0, 0, 255, 255])
    }
    let grid = TWGridLayout(columns: 2, rows: 2, gapX: 2, gapY: 2) {
        red.wFull().hFull().gridItem(rowSpan: 2, columnSpan: 2)
    }.frame(width: 100, height: 80)
    #expect(try pixel(grid, x: 95, y: 75) == [255, 0, 0, 255])
}

@MainActor @Test func gridStretchFillsOnlyAutomaticAxesAndHonorsSizeLimits() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let stretched = TWGridLayout(columns: 2, rows: 2, gap: 2) {
        Text("X").foregroundStyle(.clear)
            .gridItem(rowSpan: 2, columnSpan: 2, stretchWidth: true, stretchHeight: true).background(red)
    }.frame(width: 100, height: 80)
    #expect(try pixel(stretched, x: 95, y: 75) == [255, 0, 0, 255])
    let fixed = TWGridLayout(columns: 1, rows: 1) {
        Text("X").foregroundStyle(.clear).w(5).h(5)
            .gridItem(stretchWidth: true, stretchHeight: true).background(red)
    }.frame(width: 100, height: 80)
    #expect(try pixel(fixed, x: 15, y: 15) == [255, 0, 0, 255])
    #expect(try pixel(fixed, x: 25, y: 25)[3] == 0)
    let limited = TWGridLayout(columns: 1, rows: 1) {
        Text("X").foregroundStyle(.clear).maxW(10).maxH(8)
            .gridItem(alignment: .bottomTrailing, stretchWidth: true, stretchHeight: true).background(red)
    }.frame(width: 100, height: 80)
    #expect(try pixel(limited, x: 65, y: 55) == [255, 0, 0, 255])
    #expect(try pixel(limited, x: 55, y: 55)[3] == 0)
    let fraction = TWGridLayout(columns: 1, rows: 1) {
        Text("X").foregroundStyle(.clear)
            .gridItem(stretchWidth: true, stretchHeight: true).wFraction(0.5).hFraction(0.5).background(red)
    }.frame(width: 100, height: 80)
    #expect(try pixel(fraction, x: 45, y: 35) == [255, 0, 0, 255])
    #expect(try pixel(fraction, x: 55, y: 45)[3] == 0)
}

@MainActor @Test func gridStretchRespectsAutoMarginsPerAxisAndMinimumOverflow() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    for rtl in [false, true] {
        let horizontalMargins = TWGridLayout(columns: 1, rows: 1) {
            Text("X").foregroundStyle(.clear).autoMargins([.start, .end])
                .gridItem(stretchWidth: true, stretchHeight: true).background(red)
        }.frame(width: 100, height: 80).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        #expect(try pixel(horizontalMargins, x: 50, y: 75) == [255, 0, 0, 255])
        #expect(try pixel(horizontalMargins, x: 10, y: 75)[3] == 0)
        let verticalMargins = TWGridLayout(columns: 1, rows: 1) {
            Text("X").foregroundStyle(.clear).autoMargins([.top, .bottom])
                .gridItem(stretchWidth: true, stretchHeight: true).background(red)
        }.frame(width: 100, height: 80).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        #expect(try pixel(verticalMargins, x: 95, y: 40) == [255, 0, 0, 255])
        #expect(try pixel(verticalMargins, x: 95, y: 10)[3] == 0)
    }
    let overflow = TWGridLayout(columns: 1, rows: 1) {
        Text("X").foregroundStyle(.clear).minW(30).minH(25)
            .gridItem(alignment: .center, stretchWidth: true, stretchHeight: true).background(red)
    }.frame(width: 100, height: 80).padding(20)
    #expect(try pixel(overflow, x: 12, y: 12) == [255, 0, 0, 255])
    #expect(try pixel(overflow, x: 5, y: 5)[3] == 0)
}

@MainActor @Test func gridAutoMarginStretchSizesTheOwnedPaintBoxInEitherOrder() throws {
    let red = Color(.sRGB,red:1,green:0,blue:0)
    let text = Text("X").foregroundStyle(.clear)
    let before = TWGridLayout(columns:1,rows:1) {
        text.autoMargins([.start,.end]).gridItem(stretchWidth:true,stretchHeight:true).bg(red)
    }.frame(width:100,height:80)
    let after = TWGridLayout(columns:1,rows:1) {
        text.gridItem(stretchWidth:true,stretchHeight:true).autoMargins([.start,.end]).bg(red)
    }.frame(width:100,height:80)
    #expect(try pixel(before,x:50,y:75) == [255,0,0,255])
    #expect(try pixel(after,x:50,y:75) == [255,0,0,255])
    #expect(try pixel(before,x:10,y:75)[3] == 0)
    #expect(try pixel(after,x:10,y:75)[3] == 0)
}

private struct GridStretchLayoutSwitch: View {
    let grid: Bool
    var body: some View {
        let layout = grid ? AnyLayout(TWGridLayout(columns: 1, rows: 1))
            : AnyLayout(TWFlexLayout(direction: .row, wrap: .nowrap, gapX: 0, gapY: 0,
                                     justify: .start, items: .start, contentAlignment: .stretch))
        layout {
            Text("X").foregroundStyle(.clear).gridItem(stretchWidth: true, stretchHeight: true)
                .background(Color(.sRGB, red: 1, green: 0, blue: 0))
        }.frame(width: 100, height: 80)
    }
}

@MainActor @Test func gridStretchDoesNotLeakWhenChangingToFlex() throws {
    let renderer = ImageRenderer(content: GridStretchLayoutSwitch(grid: true))
    for grid in [true, false, true, false] {
        renderer.content = GridStretchLayoutSwitch(grid: grid)
        let image = try #require(renderer.cgImage)
        #expect(try pixel(image: image, x: 95, y: 75) == (grid ? [255, 0, 0, 255] : [0, 0, 0, 0]))
    }
}

@MainActor @Test func gridAutoTracksStretchWithoutExpandingMaxContentOrFixedTracks() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0)
    for rtl in [false, true] {
        let view = TWGridLayout(columns: [.auto, .maxContent, .points(20)],
                                rows: [.auto, .maxContent, .points(10)], gap: 1,
                                justifyContent: .stretch, alignContent: .stretch) {
            red.frame(idealWidth: 20, idealHeight: 20).gridItem(row: 1, column: 1)
            blue.frame(idealWidth: 30, idealHeight: 30).gridItem(row: 2, column: 2)
            green.gridItem(row: 3, column: 3)
        }.frame(width: 200, height: 120).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        #expect(try pixel(view, x: rtl ? 60 : 140, y: 70) == [255, 0, 0, 255])
        #expect(try pixel(view, x: rtl ? 30 : 170, y: 100) == [0, 0, 255, 255])
        #expect(try pixel(view, x: rtl ? 10 : 190, y: 115) == [0, 255, 0, 255])
        #expect(try pixel(view, x: rtl ? 56 : 144, y: 70)[3] == 0)
    }
    let start = TWGridLayout(columns: [.auto], rows: [.auto], justifyContent: .start, alignContent: .start) {
        red.frame(idealWidth: 20, idealHeight: 20)
    }.frame(width: 100, height: 80)
    #expect(try pixel(start, x: 15, y: 15) == [255, 0, 0, 255])
    #expect(try pixel(start, x: 25, y: 25)[3] == 0)
}

@MainActor @Test func gridAutoStretchRunsAfterFlexibleTrackExpansion() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    for fractional in [false, true] {
        let view = TWGridLayout(columns: [.auto, .fr(fractional ? 0.5 : 1)], rows: 1, gapX: 2) {
            red.frame(idealWidth: 20)
            blue
        }.frame(width: 200, height: 20)
        #expect(try pixel(view, x: fractional ? 100 : 15, y: 10) == [255, 0, 0, 255])
        #expect(try pixel(view, x: fractional ? 120 : 30, y: 10) == [0, 0, 255, 255])
    }
}

@MainActor @Test func autoTracksStayIntrinsicOnAnUnspecifiedAxisAndDoNotShrinkBelowMinima() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let intrinsic = TWGridLayout(columns: [.auto, .auto], rows: [.points(20)], gapX: 1) {
        red.frame(idealWidth: 20)
        blue.frame(idealWidth: 30)
    }.fixedSize(horizontal: true, vertical: false)
    #expect(try #require(ImageRenderer(content: intrinsic).cgImage).width == 54)
    let overflow = TWGridLayout(columns: [.auto], rows: [.points(20)]) {
        red.w(30).h(5)
    }.frame(width: 100, height: 20).padding(20)
    #expect(try pixel(overflow, x: 135, y: 25) == [255, 0, 0, 255])
    #expect(try pixel(overflow, x: 10, y: 25)[3] == 0)
}

private struct GridSpanPlanningScene: View {
    let vertical: Bool
    let reversed: Bool
    let rtl: Bool
    var body: some View {
        let auto: [TW.GridTrack] = [.auto, .auto, .auto]
        let fixed: [TW.GridTrack] = [.points(20), .points(20)]
        TWGridLayout(columns: vertical ? fixed : auto, rows: vertical ? auto : fixed,
                     justifyContent: .start, alignContent: .start) {
            ForEach(reversed ? [1, 0] : [0, 1], id: \.self) { index in
                Color.clear.w(vertical ? 5 : 25).h(vertical ? 25 : 5)
                    .gridItem(row: vertical ? index + 1 : 1, column: vertical ? 1 : index + 1,
                              rowSpan: vertical ? 2 : 1, columnSpan: vertical ? 1 : 2)
            }
            ForEach(0..<3) { index in
                [Color(.sRGB, red: 1, green: 0, blue: 0), Color(.sRGB, red: 0, green: 0, blue: 1),
                 Color(.sRGB, red: 0, green: 1, blue: 0)][index]
                    .gridItem(row: vertical ? index + 1 : 2, column: vertical ? 2 : index + 1)
            }
        }.frame(width: vertical ? 40 : 150, height: vertical ? 150 : 40)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
    }
}

@MainActor @Test func gridSpanPlanningIsIndependentOfSourceOrderOnBothAxes() throws {
    for vertical in [false, true] {
        for reversed in [false, true] { for rtl in [false, true] {
            let view = GridSpanPlanningScene(vertical: vertical, reversed: reversed, rtl: rtl)
            let samples: [(Int, [UInt8])] = [(45, [255, 0, 0, 255]), (55, [0, 0, 255, 255]),
                                             (95, [0, 0, 255, 255]), (105, [0, 255, 0, 255])]
            for (position, expected) in samples {
                let x = vertical ? (rtl ? 10 : 30) : (rtl ? 149 - position : position)
                #expect(try pixel(view, x: x, y: vertical ? position : 30) == expected)
            }
        } }
    }
}

@MainActor @Test func gridSpanningMinimumIsSharedBeforeMaxContentGrowth() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let view = TWGridLayout(columns: [.auto, .maxContent], rows: [.points(20), .points(20)], justifyContent: .start) {
        Color.clear.w(25).h(5).gridItem(row: 1, columnSpan: 2)
        red.frame(idealWidth: 0).gridItem(row: 2, column: 1)
        blue.frame(idealWidth: 0).gridItem(row: 2, column: 2)
    }.frame(width: 100, height: 40)
    #expect(try pixel(view, x: 45, y: 30) == [255, 0, 0, 255])
    #expect(try pixel(view, x: 55, y: 30) == [0, 0, 255, 255])
}

@MainActor @Test func emTrackingChangesNativeTextMeasurementInBothDirections() throws {
    let text = Text("HHHHHH").font(.system(size: 16, design: .monospaced))
    let base = try #require(ImageRenderer(content: text).cgImage)
    let positive = try #require(ImageRenderer(content: text.tracking(0.25, size: .base)).cgImage)
    let negative = try #require(ImageRenderer(content: text.tracking(-0.1, size: .base)).cgImage)
    #expect(positive.width > base.width)
    #expect(negative.width < base.width)
    #expect(positive.height == base.height && negative.height == base.height)
}

#if os(iOS)
@MainActor @Test func emTrackingScalesWithNativeDynamicType() throws {
    func trackingWidth(_ dynamicType: DynamicTypeSize, enabled: Bool) throws -> Int {
        try #require(ImageRenderer(content: Text("HHHHHH").text(.base)
            .tracking(enabled ? 0.25 : 0, size: .base)
            .environment(\.dynamicTypeSize, dynamicType)).cgImage).width
    }
    let normal = try trackingWidth(.large, enabled: true) - trackingWidth(.large, enabled: false)
    let accessible = try trackingWidth(.accessibility3, enabled: true) - trackingWidth(.accessibility3, enabled: false)
    #expect(normal > 0 && accessible > normal)
}
#endif

#if os(macOS)
@MainActor @Test func luminanceMasksCombineSRGBBrightnessAndSourceAlpha() throws {
    let colors: [Color] = [
        Color(.sRGB, red: 1, green: 0, blue: 0),
        Color(.sRGB, red: 0, green: 1, blue: 0),
        Color(.sRGB, red: 0, green: 0, blue: 1),
        .white.opacity(0.5), .black, .white,
        Color(.sRGB, red: 0.5, green: 0.5, blue: 0.5),
        Color(.sRGB, red: 0.4, green: 0.2, blue: 0.6),
        Color(.sRGB, red: 1, green: 0, blue: 0).opacity(0.5),
        Color(.sRGB, red: 0.5, green: 0.5, blue: 0.5).opacity(0.5)
    ]
    for (mode, expected) in [(TW.MaskMode.luminance, [54, 182, 18, 128, 0, 255, 128, 69, 27, 64]),
                             (TW.MaskMode.alpha, [255, 255, 255, 128, 255, 255, 255, 255, 128, 128])] {
        let view = Color.red.frame(width: 200, height: 20).maskLayers([
            TW.MaskLayer(mode: mode) { context, _ in
                for (index, color) in colors.enumerated() {
                    context.fill(Path(CGRect(x: index * 20, y: 0, width: 20, height: 20)), with: .color(color))
                }
            }
        ])
        for (index, alpha) in expected.enumerated() {
            let actual = try pixel(view, x: index * 20 + 10, y: 10)[3]
            #expect(abs(Int(actual) - alpha) <= 2, "Mode \(mode), stripe \(index): \(actual)")
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func gradientMaskModesPreserveColorAndAlphaAcrossAllGeometries() throws {
    let color = Color(.sRGB, red: 0.4, green: 0.2, blue: 0.6).opacity(0.5)
    let stops: [Gradient.Stop] = [.init(color: color, location: 0), .init(color: color, location: 1)]
    let source = Color.red.frame(width: 40, height: 40)
    for (mode, alpha) in [(TW.MaskMode.alpha, 128), (.luminance, 35)] {
        let masks: [AnyView] = [
            AnyView(source.maskLinear(stops, mode: mode)),
            AnyView(source.maskRadial(stops, mode: mode)),
            AnyView(source.maskConic(stops, mode: mode))
        ]
        for masked in masks {
            let actual = try pixel(masked, x: 20, y: 20)[3]
            #expect(abs(Int(actual) - alpha) <= 2, "Mode \(mode): actual \(actual), expected \(alpha)")
        }
    }
}

@MainActor @Test func luminanceConversionPrecedesMaskLayerComposition() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0).opacity(0.5)
    let a = 0.2125 * 0.5, b = 0.5
    for (operation, alpha) in [(TW.MaskComposite.add, a + b * (1 - a)),
                               (.subtract, a * (1 - b)), (.intersect, a * b),
                               (.exclude, a * (1 - b) + b * (1 - a))] {
        let masked = Color.red.frame(width: 40, height: 40).maskLayers([
            TW.MaskLayer(GraphicsContext.Shading.color(red), composite: operation, mode: .luminance),
            TW.MaskLayer(GraphicsContext.Shading.color(.black.opacity(b)), mode: .alpha)
        ])
        let actual = try pixel(masked, x: 20, y: 20)[3]
        #expect(abs(Double(actual) - alpha * 255) <= 2)
    }
}
#endif

#if os(macOS)
@MainActor @Test func gradientMaskLuminanceUsesTheInterpolatedColorSpace() throws {
    let stops: [Gradient.Stop] = [.init(color: .black, location: 0), .init(color: .white, location: 1)]
    let source = Color.red.frame(width: 40, height: 40)
    let oklab = try pixel(source.maskLinear(stops, degrees: 90, interpolation: .oklab, mode: .luminance), x: 20, y: 20)[3]
    let srgb = try pixel(source.maskLinear(stops, degrees: 90, interpolation: .sRGB, mode: .luminance), x: 20, y: 20)[3]
    #expect((96...108).contains(Int(oklab)))
    #expect((124...136).contains(Int(srgb)))
    #expect(Int(srgb) - Int(oklab) > 20)
}
#endif

#if os(macOS)
@MainActor @Test func blockAxisSpacingKeepsItsPhysicalEdgesInLTRAndRTL() throws {
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let view = Color.red.frame(width: 12, height: 8).pbs(2).pbe(3).mbs(-1).mbe(2)
            .environment(\.layoutDirection, direction)
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == 12 && image.height == 32)
        #expect(try pixel(image: image, x: 6, y: 3)[3] == 0)
        #expect(try pixel(image: image, x: 6, y: 4)[3] == 255)
        #expect(try pixel(image: image, x: 6, y: 11)[3] == 255)
        #expect(try pixel(image: image, x: 6, y: 12)[3] == 0)
    }
}

@MainActor @Test func blockAxisSpacingUsesThemePointsAndSignedMargins() throws {
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let before = direction == .leftToRight ? 8.0 : 16.0
        let view = Color.red.frame(width: 12, height: 8)
            .pbs(TW.ThemeLength("before", fallback: 1)).pbe(TW.ThemeLength("after", fallback: 1))
            .mbs(TW.ThemeLength("overlap", fallback: 1), negative: true).mbe(TW.ThemeLength("bottom", fallback: 1))
            .theme(lengths: ["before": before, "after": 12, "overlap": 4, "bottom": 8])
            .environment(\.layoutDirection, direction)
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == 12 && image.height == Int(before) + 24)
        #expect(try pixel(image: image, x: 6, y: Int(before) - 5)[3] == 0)
        #expect(try pixel(image: image, x: 6, y: Int(before) - 4)[3] == 255)
        #expect(try pixel(image: image, x: 6, y: Int(before) + 4)[3] == 0)
    }
}
#endif

#if os(macOS)
@MainActor @Test func blockBordersKeepEdgeWidthsStylesAndThemeColorsInEitherDirection() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for style in [TW.LineStyle.solid, .dashed, .dotted, .double, .none] {
            let base = Color.white.frame(width: 48, height: 24)
            let reference = try renderedImage(base.borderT(red, width: 6, style: style)
                .borderB(blue, width: 3, style: style).environment(\.layoutDirection, direction))
            let views = [
                AnyView(base.borderBS(red, width: 6, style: style).borderBE(blue, width: 3, style: style)),
                AnyView(base.borderBS(TW.ThemeColor("start", fallback: .blue), width: 6, style: style)
                    .borderBE(TW.ThemeColor("end", fallback: .red), width: 3, style: style)
                    .theme(colors: ["start": red, "end": blue]))
            ]
            for view in views {
                let image = try renderedImage(view.environment(\.layoutDirection, direction))
                #expect(image.width == 48 && image.height == 24)
                for y in stride(from: 0, to: 24, by: 2) {
                    for x in stride(from: 0, to: 48, by: 2) {
                        let actual = try pixel(image: image, x: x, y: y)
                        let expected = try pixel(image: reference, x: x, y: y)
                        #expect(actual == expected, "style \(style), direction \(direction), x \(x), y \(y)")
                    }
                }
            }
        }
        let solid = Color.white.frame(width: 48, height: 24).borderBS(red, width: 6).borderBE(blue, width: 3)
            .environment(\.layoutDirection, direction)
        #expect(try pixel(solid, x: 24, y: 2)[0] == 255)
        #expect(try pixel(solid, x: 24, y: 2)[2] == 0)
        #expect(try pixel(solid, x: 24, y: 22)[2] == 255)
        #expect(try pixel(solid, x: 24, y: 22)[0] == 0)
    }
}

@MainActor @Test func blockBorderBandsMatchIndependentNativeGeometry() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for explicitSize in [false, true] { for style in [TW.LineStyle.solid, .double, .none] {
            let contentHeight: CGFloat = explicitSize && style != .none ? 15 : 24
            let native = VStack(spacing: 0) {
                if style == .solid { red.frame(height: 6) }
                if style == .double {
                    red.frame(height: 2)
                    Color.clear.frame(height: 2)
                    red.frame(height: 2)
                }
                Color.yellow.frame(height: contentHeight)
                if style == .solid { blue.frame(height: 3) }
                if style == .double {
                    blue.frame(height: 1)
                    Color.clear.frame(height: 1)
                    blue.frame(height: 1)
                }
            }.frame(width: 48).background(.white)
            func withBorders<V: View>(_ content: V) -> some View {
                content.borderBS(TW.ThemeColor("start", fallback: .blue), width: 6, style: style)
                    .borderBE(TW.ThemeColor("end", fallback: .red), width: 3, style: style)
                    .theme(colors: ["start": red, "end": blue]).environment(\.layoutDirection, direction)
                    .background(.white)
            }
            let reference = try renderedImage(native)
            if explicitSize { try expectNativeRaster(withBorders(Color.yellow.w(12).h(6)), reference) }
            else { try expectNativeRaster(withBorders(Color.yellow.frame(width: 48, height: 24)), reference) }
        } }
    }
}
#endif

@MainActor @Test func paletteRetainsOKLCHPrecisionAndOutOfSRGBComponents() {
    let environment = EnvironmentValues()
    let blue = TW.Palette.blue500.resolve(in: environment)
    let green = TW.Palette.green500.resolve(in: environment)
    let mauve = TW.Palette.mauve500.resolve(in: environment)
    for (color, expected) in [(blue, [0.02434084024, 0.21224019436, 1.05273246872]),
                              (green, [-0.03129547928, 0.58228517702, 0.08121351067]),
                              (mauve, [0.19145037337, 0.14103503545, 0.19840166924])] {
        #expect(abs(Double(color.linearRed) - expected[0]) < 0.00001)
        #expect(abs(Double(color.linearGreen) - expected[1]) < 0.00001)
        #expect(abs(Double(color.linearBlue) - expected[2]) < 0.00001)
    }
    #expect(blue.linearBlue > 1)
    #expect(green.linearRed < 0)
}

#if os(macOS)
@MainActor @Test func precisePaletteColorsRenderThroughBackgroundBordersAndThemes() throws {
    let view = Color.clear.frame(width: 24, height: 24)
        .bg(TW.ThemeColor("brand", fallback: .clear)).border(TW.ThemeColor("edge", fallback: .clear), width: 4)
        .theme(colors: ["brand": TW.Palette.mauve500, "edge": TW.Palette.olive500])
    let center = try pixel(view, x: 12, y: 12)
    let edge = try pixel(view, x: 1, y: 12)
    for (actual, expected) in zip(center.prefix(3), [121, 105, 123]) { #expect(abs(Int(actual) - expected) <= 1) }
    for (actual, expected) in zip(edge.prefix(3), [124, 124, 103]) { #expect(abs(Int(actual) - expected) <= 1) }
}
#endif

@MainActor @Test func gradientInterpolationRetainsWideGamutUntilNativeRendering() throws {
    let environment = EnvironmentValues()
    let stops = [Gradient.Stop(color: TW.Palette.green500, location: 0), .init(color: TW.Palette.blue500, location: 1)]
    let middle = twGradientStops(stops, environment: environment, interpolation: .linearRGB)[32].color.resolve(in: environment)
    #expect(abs(Double(middle.linearRed) - (-0.00347731952)) < 0.00001)
    #expect(abs(Double(middle.linearGreen) - 0.39726268569) < 0.00001)
    #expect(abs(Double(middle.linearBlue) - 0.56697298970) < 0.00001)
    #expect(middle.linearRed < 0)
    let encoded = twGradientStops(stops, environment: environment, interpolation: .sRGB)[32].color.resolve(in: environment)
    #expect(encoded.linearRed < 0)
    let labStops = [Gradient.Stop(color: TW.Palette.green500, location: 0), .init(color: .blue, location: 1)]
    let lab = twGradientStops(labStops, environment: environment, interpolation: .oklab)[32].color.resolve(in: environment)
    #expect(lab.linearRed < 0)
    let outside = [Gradient.Stop(color: TW.Palette.green500.opacity(0.5), location: -0.5), .init(color: .white, location: 1.5)]
    let boundary = twGradientStops(outside, environment: environment, clipToUnit: true, interpolation: .linearRGB)[0].color.resolve(in: environment)
    #expect(abs(Double(boundary.linearRed) - 0.38122271243) < 0.00001)
    #expect(abs(Double(boundary.opacity) - 0.625) < 0.00001)
}

#if os(macOS)
@MainActor @Test func wideGamutGradientDrawsItsUnclippedLinearMidpoint() throws {
    let view = Color.clear.frame(width: 100, height: 100)
        .bgLinear([.init(color: TW.Palette.green500, location: 0), .init(color: .white, location: 1)], interpolation: .linearRGB)
    let center = try pixel(view, x: 50, y: 50)
    #expect(abs(Int(center[0]) - 185) <= 1)
    #expect(abs(Int(center[1]) - 230) <= 1)
    #expect(abs(Int(center[2]) - 195) <= 1)
}
#endif

#if os(macOS)
@MainActor @Test func nativeFloatRenderingRetainsPaletteAndGradientGamut() throws {
    let base = Color.clear.frame(width: 20, height: 20)
    let stops = [Gradient.Stop(color: TW.Palette.green500, location: 0), .init(color: TW.Palette.green500, location: 1)]
    let views = [AnyView(base.bg(TW.Palette.green500)),
                 AnyView(base.border(TW.Palette.blue500, width: 4)),
                 AnyView(base.bgLinear(stops)), AnyView(base.bgRadial(stops)), AnyView(base.bgConic(stops))]
    for (index, view) in views.enumerated() {
        let data = try floatPixel(view, x: index == 1 ? 1 : 10, y: 10)
        if index == 1 { #expect(data[2] > 1.04, "Blue border retains its extended component") }
        else { #expect(data[0] < -0.02, "Wide-gamut rendering path \(index)") }
        #expect(abs(data[3] - 1) < 0.001)
    }
}
#endif

#if os(macOS)
@MainActor @Test func dropShadowRetainsFloatingPointColorInTheSourceAndShadow() throws {
    let blue = TW.Palette.blue500
    let green = TW.Palette.green500
    let original = HStack(spacing: 4) {
        Color.clear.frame(width: 8, height: 20).bg(blue)
        Color.clear.frame(width: 8, height: 20).bg(blue).opacity(0.5)
    }
    let plain = HStack(spacing: 4) {
        blue.frame(width: 8, height: 20)
        blue.frame(width: 8, height: 20).opacity(0.5)
    }
    let points = [(4, 10), (10, 10), (16, 10), (44, 10), (50, 10), (56, 10)]
    let actual = try floatPixels(original.dropShadow(color: green, x: 40).padding(.trailing, 40), at: points)
    let native = try floatPixels(original.compositingGroup().shadow(color: green, radius: 0, x: 40)
        .padding(.trailing, 40), at: points)
    let nativePlain = try floatPixels(plain.compositingGroup().shadow(color: green, radius: 0, x: 40)
        .padding(.trailing, 40), at: points)
    #expect(actual == native)
    #expect(native == nativePlain)
    #expect(actual[0][2] > 1.04)
    #expect(actual[3][0] < -0.02)
    #expect(actual[0][3] == 1 && actual[3][3] == 1)
    #expect(actual[1] == [0, 0, 0, 0] && actual[4] == [0, 0, 0, 0])
    #expect(actual[2] == actual[0].map { $0 * 0.5 })
    #expect(actual[5] == actual[3].map { $0 * 0.5 })
}

@MainActor private func floatPixel<V: View>(_ view: V, x: Int, y: Int) throws -> [Float] {
    try floatPixels(view, at: [(x, y)])[0]
}

@MainActor private func floatPixels<V: View>(_ view: V, at points: [(Int, Int)]) throws -> [[Float]] {
    let renderer = ImageRenderer(content: view)
    renderer.colorMode = .extendedLinear
    let space = try #require(CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
    var bitmap: CGContext?
    // Draw into the measured color space. The intermediate cgImage path
    // color-converts native shadows over Canvas content before readback.
    renderer.render { size, draw in
        let width = Int(ceil(size.width)), height = Int(ceil(size.height))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 32,
            bytesPerRow: width * 16, space: space,
            bitmapInfo: CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
                | CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        context.clear(CGRect(origin: .zero, size: size))
        draw(context)
        bitmap = context
    }
    let context = try #require(bitmap)
    let data = try #require(context.data?.assumingMemoryBound(to: Float.self))
    let rowStride = context.bytesPerRow / MemoryLayout<Float>.stride
    return try withExtendedLifetime(context) {
        try points.map { x, y in
            try #require(x >= 0 && x < context.width && y >= 0 && y < context.height)
            return Array(UnsafeBufferPointer(start: data + y * rowStride + x * 4, count: 4))
        }
    }
}

#endif

#if os(macOS)
@MainActor @Test func insetShadowRetainsFloatingPointColorAcrossBothCornerPaths() throws {
    for rounded in [false, true] {
        let view = Color.clear.frame(width: 40, height: 40)
            .insetShadow(layers: [.init(x: 10, y: 0, blur: 0, spread: rounded ? -2 : 0, opacity: 1)],
                color: TW.Palette.green500, radius: rounded ? .lg : .none).bg(.white)
        let color = try floatPixel(view, x: 3, y: 20)
        #expect(color[0] < -0.02, "Rounded path \(rounded)")
        #expect(abs(color[3] - 1) < 0.001)
    }
}
#endif

#if os(macOS)
@MainActor @Test func nativeAttributedSpanDecorationsReplaceAndClearWithoutChangingOtherRuns() throws {
    func pixels(_ image: CGImage) throws -> [UInt8] {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: image.width, height: image.height,
            bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.clear(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let data = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
        return withExtendedLifetime(context) { Array(UnsafeBufferPointer(start: data, count: context.bytesPerRow * image.height)) }
    }
    var source = AttributedString("Before X    X after")
    source.font = .system(size: 32, design: .monospaced)
    source.foregroundColor = .black
    let range = try #require(source.range(of: "X    X"))
    source[range].foregroundColor = .red
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        func image(_ value: AttributedString) throws -> CGImage {
            try #require(ImageRenderer(content: Text(value).fixedSize().environment(\.layoutDirection, direction)).cgImage)
        }
        let plain = try image(source)
        for mode in 0..<5 {
            let base = AttributedString(source[range])
            let span: AttributedString = switch mode {
            case 1: base.variant(true) { text, active in text.textDecoration(underline: active) }
            case 2: base.lineThrough()
            case 3: base.textDecoration(underline: true, lineThrough: true)
            case 4: base.underlineText().lineThrough().noUnderline()
            default: base.variant(false) { text, active in text.textDecoration(underline: active) }
            }
            var utility = source
            utility.replaceSubrange(range, with: span)
            var native = source
            native[range].swiftUI.underlineStyle = mode == 1 || mode == 3 ? .single : nil
            native[range].swiftUI.strikethroughStyle = mode == 2 || mode == 3 ? .single : nil
            #expect(utility == native)
            let rendered = try image(utility)
            let expected = try image(native)
            #expect(rendered.width == plain.width && rendered.height == plain.height)
            #expect(try pixels(rendered) == pixels(expected))
            if mode == 0 || mode == 4 { #expect(try pixels(rendered) == pixels(plain)) }
            else { #expect(try pixels(rendered) != pixels(plain)) }
        }
    }
}
#endif
