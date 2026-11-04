import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor private func textPaintImage() throws -> Image {
    let colors: [[UInt8]] = [[255, 0, 0, 255], [0, 255, 0, 255], [0, 0, 255, 255], [255, 255, 0, 255]]
    let bytes = (0..<4).flatMap { _ in (0..<8).flatMap { colors[$0 / 2] } }
    let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
    let image = try #require(CGImage(width: 8, height: 4, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 32,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    return Image(image, scale: 1, label: Text("Pattern")).interpolation(.none)
}

private func textPaintPixels(_ image: CGImage) throws -> [UInt8] {
    let context = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.clear(CGRect(x: 0, y: 0, width: image.width, height: image.height))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let data = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
    return Array(UnsafeBufferPointer(start: data, count: image.height * context.bytesPerRow))
}

@MainActor private func compareNativeGlyphPaint<S: ShapeStyle>(_ background: S) throws {
    let box = CGRect(x: -13, y: -7, width: 140, height: 90)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] { for size: CGFloat in [32, 48] {
        var source = AttributedString("Native glyphs\nABCD مرحبا")
        source.swiftUI.font = .system(size: size, weight: .black, design: .monospaced)
        source.swiftUI.foregroundColor = .clear
        source.appKit.foregroundColor = .clear
        let original = source
        let clipped = TW.bgClipText(source, background: background, paintBox: box)
        #expect(source == original)
        let actual = clipped.frame(width: 240, height: 180, alignment: .topLeading).background(.white)
            .environment(\.layoutDirection, direction)
        var maskSource = source
        maskSource.swiftUI.foregroundColor = .black
        maskSource.appKit.foregroundColor = .black
        let mask = Text(maskSource).frame(width: 240, height: 180, alignment: .topLeading).background(.white)
            .environment(\.layoutDirection, direction)
        var paintSource = source
        paintSource.swiftUI.foregroundColor = .clear
        paintSource.appKit.foregroundColor = .clear
        let paint = Text(paintSource).background { Rectangle().fill(background.in(box)) }
            .frame(width: 240, height: 180, alignment: .topLeading).background(.white)
            .environment(\.layoutDirection, direction)
        var whiteSource = source
        whiteSource.swiftUI.foregroundColor = .white
        whiteSource.appKit.foregroundColor = .white
        let nativeMaskedPlane = Text(paintSource).background {
            Rectangle().fill(background.in(box)).mask { Text(whiteSource) }
        }.frame(width: 240, height: 180, alignment: .topLeading).background(.white)
            .environment(\.layoutDirection, direction)
        let image = try renderedImage(actual), nativeMask = try renderedImage(mask), nativePaint = try renderedImage(paint)
        let nativeMaskedImage = try renderedImage(nativeMaskedPlane)
        #expect(try textPaintPixels(image) == textPaintPixels(nativeMaskedImage), "Native masked-plane baseline: \(S.self), \(direction), \(size)")
        #expect(image.width == nativeMask.width && image.height == nativeMask.height)
        let a = try textPaintPixels(image), m = try textPaintPixels(nativeMask), p = try textPaintPixels(nativePaint)
        let nativeMaskedPixels = try textPaintPixels(nativeMaskedImage)
        var inside = 0, outside = 0, mismatches = 0
        var first = ""
        func dark(_ x: Int, _ y: Int) -> Bool {
            guard x >= 0 && x < 240 && y >= 0 && y < 180 else { return false }
            let i = (y * 240 + x) * 4
            return m[i] < 254 || m[i + 1] < 254 || m[i + 2] < 254
        }
        func opaque(_ x: Int, _ y: Int) -> Bool {
            guard x >= 0 && x < 240 && y >= 0 && y < 180 else { return false }
            let i = (y * 240 + x) * 4
            return m[i] < 2 && m[i + 1] < 2 && m[i + 2] < 2
        }
        for y in 0..<180 { for x in 0..<240 {
            let nearInk = (-1...1).contains { dy in (-1...1).contains { dx in dark(x + dx, y + dy) } }
            let core = (-1...1).allSatisfy { dy in (-1...1).allSatisfy { dx in opaque(x + dx, y + dy) } }
            let i = (y * 240 + x) * 4
            // Native colored-text and black-text antialiasing differ; compare fully opaque glyph interiors
            // and every pixel outside a one-pixel expansion of the native glyph mask, not those edge samples.
            if core || !nearInk {
                // Native masking rasterizes AngularGradient stop boundaries differently from an
                // unmasked plane. Use the independent native masked control at those samples;
                // elsewhere the unmasked plane remains the coordinate/alpha oracle.
                let plane = Array(p[i..<i+4])
                let native = Array(nativeMaskedPixels[i..<i+4])
                let nativeMatchesPlane = zip(native, plane).allSatisfy { abs(Int($0) - Int($1)) <= 3 }
                let expected: [UInt8] = core ? (nativeMatchesPlane ? plane : native) : [255, 255, 255, 255]
                if core { inside += 1 } else { outside += 1 }
                if !zip(a[i..<i+4], expected).allSatisfy({ abs(Int($0) - Int($1)) <= 3 }) {
                    mismatches += 1
                    if first.isEmpty { first = "x=\(x), y=\(y), actual=\(Array(a[i..<i+4])), expected=\(expected)" }
                }
            }
        } }
        #expect(mismatches == 0, "paint=\(S.self), direction=\(direction), size=\(size), \(first)")
        #expect(inside > 100 && outside > 1_000)
    } }
}

@MainActor @Test func nativeTextBackgroundPaintClipsGradientsToGlyphsInAnExplicitBox() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 0.7)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 0.9)
    try compareNativeGlyphPaint(LinearGradient(colors: [red, blue], startPoint: .topLeading, endPoint: .bottomTrailing))
    try compareNativeGlyphPaint(RadialGradient(colors: [red, blue], center: .center, startRadius: 0, endRadius: 80))
    try compareNativeGlyphPaint(AngularGradient(colors: [red, blue], center: .center, angle: .degrees(37)))
}

@MainActor @Test func nativeTextBackgroundPaintClipsImagePatternsWithoutReplacingText() throws {
    try compareNativeGlyphPaint(ImagePaint(image: textPaintImage(), scale: 2))
}

@MainActor @Test func inactiveAndEmptyTextBackgroundPaintPreserveNativeAttributedTextLayout() throws {
    var source = AttributedString("Kept text")
    source.swiftUI.font = .system(size: 28, weight: .bold)
    source.swiftUI.foregroundColor = .red
    source.appKit.foregroundColor = .red
    source.swiftUI.underlineStyle = .single
    source.link = URL(string: "https://example.com/native")
    let original = source
    let gradient = LinearGradient(colors: [.blue, .green], startPoint: .leading, endPoint: .trailing)
    let baseline = try renderedImage(Text(source))
    let inactive = try renderedImage(TW.bgClipText(source, false, background: gradient,
        paintBox: CGRect(x: CGFloat.infinity, y: 0, width: 1, height: 1)))
    #expect(baseline.width == inactive.width && baseline.height == inactive.height)
    #expect(try textPaintPixels(baseline) == textPaintPixels(inactive))
    let empty = try renderedImage(TW.bgClipText(source, background: gradient, paintBox: .zero))
    #expect(empty.width == baseline.width && empty.height == baseline.height)
    let bytes = try textPaintPixels(empty)
    #expect(stride(from: 3, to: bytes.count, by: 4).allSatisfy { bytes[$0] == 0 })
    source.swiftUI.foregroundColor = .clear
    source.appKit.foregroundColor = .clear
    let painted = try renderedImage(TW.bgClipText(source, background: Color.red))
    #expect(try textPaintPixels(painted).enumerated().contains { $0.offset % 4 == 3 && $0.element > 0 })
    #expect(original.link == source.link && original.font == source.font && original.underlineStyle == source.underlineStyle)
}

private struct TextPaintProbeLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        _ = child.sizeThatFits(.zero)
        let size = child.sizeThatFits(ProposedViewSize(width: proposal.width ?? 180, height: nil))
        _ = child.sizeThatFits(ProposedViewSize(width: 500, height: nil))
        return size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}

@MainActor private func compareTextPaintGraphs<A: View, B: View, M: View>(_ actual: A, expected: B, mask: M) throws {
    let a = try renderedImage(actual), b = try renderedImage(expected), m = try renderedImage(mask)
    #expect(a.width == b.width && a.height == b.height && a.width == m.width && a.height == m.height)
    guard a.width == b.width && a.height == b.height && a.width == m.width && a.height == m.height else { return }
    let aa = try textPaintPixels(a), bb = try textPaintPixels(b), mm = try textPaintPixels(m)
    var samples = 0, mismatch = 0
    for y in 1..<a.height - 1 { for x in 1..<a.width - 1 {
        let core = (-1...1).allSatisfy { dy in (-1...1).allSatisfy { dx in
            let index = ((y + dy) * a.width + x + dx) * 4
            return mm[index] < 2 && mm[index + 1] < 2 && mm[index + 2] < 2
        } }
        guard core else { continue }
        samples += 1
        let i = (y * a.width + x) * 4
        if !zip(aa[i..<i+4], bb[i..<i+4]).allSatisfy({ abs(Int($0) - Int($1)) <= 3 }) { mismatch += 1 }
    } }
    #expect(samples > 100 && mismatch == 0, "samples=\(samples), mismatch=\(mismatch)")
}

@MainActor @Test func defaultTextPaintBoxIncludesNativeTrailingWhitespaceAndLineHeight() throws {
    let paint = LinearGradient(colors: [.red, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
    for size: CGFloat in [32, 48] {
        var source = AttributedString("W    \nMMMM  ")
        source.font = .system(size: size, weight: .black, design: .monospaced)
        source.foregroundColor = .clear
        var white = source; white.foregroundColor = .white
        var black = source; black.foregroundColor = .black
        let actual = TW.bgClipText(source, background: paint).padding(10).background(.white)
        let expected = Text(source).background { Rectangle().fill(paint) }.mask { Text(white) }.padding(10).background(.white)
        let mask = Text(black).padding(10).background(.white)
        try compareTextPaintGraphs(actual, expected: expected, mask: mask)
    }
}

@MainActor @Test func reusedTextPaintFactoryKeepsPerLocationBoundsAcrossNativeLayoutProbes() throws {
    let paint = LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)
    var source = AttributedString("WORD WORD WORD")
    source.font = .system(size: 32, weight: .black, design: .monospaced)
    source.foregroundColor = .clear
    var white = source; white.foregroundColor = .white
    var black = source; black.foregroundColor = .black
    let shared = TW.bgClipText(source, background: paint)
    let reference = Text(source).background { Rectangle().fill(paint) }.mask { Text(white) }
    let actual = VStack(alignment: .leading, spacing: 15) {
        TextPaintProbeLayout { shared }.frame(width: 100)
        TextPaintProbeLayout { shared }.frame(width: 240)
    }.padding(10).background(.white)
    let expected = VStack(alignment: .leading, spacing: 15) {
        TextPaintProbeLayout { reference }.frame(width: 100)
        TextPaintProbeLayout { reference }.frame(width: 240)
    }.padding(10).background(.white)
    let mask = VStack(alignment: .leading, spacing: 15) {
        TextPaintProbeLayout { Text(black) }.frame(width: 100)
        TextPaintProbeLayout { Text(black) }.frame(width: 240)
    }.padding(10).background(.white)
    try compareTextPaintGraphs(actual, expected: expected, mask: mask)
}

@MainActor @Test func nativeTextBackgroundPaintComposesWithDirectAndAncestorTextShadowsAtMultipleSizes() throws {
    let green = Color(.sRGB, red: 0, green: 1, blue: 0)
    let paint = LinearGradient(colors: [Color.red.opacity(0.3), Color.blue.opacity(0.7)], startPoint: .leading, endPoint: .trailing)
    var small = AttributedString("Native ")
    small.font = .system(size: 32, weight: .black, design: .monospaced)
    small.foregroundColor = .clear
    var large = small; large.font = .system(size: 48, weight: .black, design: .monospaced)
    let direct = VStack(alignment: .leading, spacing: 20) {
        TW.bgClipText(small, background: paint).textShadow(color: green, x: 12, y: 5)
        TW.bgClipText(large, background: paint).textShadow(color: green, x: 12, y: 5)
    }.padding(20).background(.white)
    let ancestor = VStack(alignment: .leading, spacing: 20) {
        TW.bgClipText(small, background: paint)
        TW.bgClipText(large, background: paint)
    }.textShadow(color: green, x: 12, y: 5).padding(20).background(.white)
    let unshadowed = VStack(alignment: .leading, spacing: 20) {
        TW.bgClipText(small, background: paint)
        TW.bgClipText(large, background: paint)
    }.padding(20).background(.white)
    let a = try renderedImage(direct), b = try renderedImage(ancestor), plain = try renderedImage(unshadowed)
    #expect(a.width == b.width && a.height == b.height)
    #expect(try textPaintPixels(a) == textPaintPixels(b))
    func greens(_ image: CGImage) throws -> Int {
        let data = try textPaintPixels(image)
        return stride(from: 0, to: data.count, by: 4).filter { data[$0] < 30 && data[$0+1] > 220 && data[$0+2] < 30 }.count
    }
    #expect(try greens(a) > greens(plain) + 100, "Both composition paths must actually render the native glyph shadow")
}
@MainActor @Test func nativeBackgroundTextKeepsOrdinaryAndShadowedFittingAcrossDirectionsAndDynamicType() throws {
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for typeSize in [DynamicTypeSize.large, .accessibility3] {
            for string in ["W    \nMMMM  ", "Native glyphs\nABCD مرحبا"] {
                var source = AttributedString(string)
                source.swiftUI.foregroundColor = .clear
                source.appKit.foregroundColor = .clear
                let original = Text(source).font(.body).environment(\.dynamicTypeSize, typeSize)
                    .environment(\.layoutDirection, direction)
                let painted = TW.bgClipText(source, background: Color.red).font(.body)
                    .environment(\.dynamicTypeSize, typeSize).environment(\.layoutDirection, direction)
                let native = try renderedImage(original), actual = try renderedImage(painted)
                #expect(actual.width == native.width && actual.height == native.height)
                let nativeShadow = try renderedImage(original.textShadow(color: .green, x: 12, y: 5))
                let actualShadow = try renderedImage(painted.textShadow(color: .green, x: 12, y: 5))
                #expect(actualShadow.width == nativeShadow.width && actualShadow.height == nativeShadow.height)
            }
        }
    }
}
#endif
