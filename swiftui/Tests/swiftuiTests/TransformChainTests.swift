import SwiftUI
import Testing
import ImageIO
import Synchronization
@testable import swiftui

private func transformRasterBytes(_ image: CGImage) throws -> [UInt8] {
    let context = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return Array(UnsafeBufferPointer(start: try #require(context.data?.assumingMemoryBound(to: UInt8.self)), count: image.width * image.height * 4))
}
@MainActor @Test func orderedDepthTransformsMatchIndependentBrowserRasters() throws {
    var renders: [[UInt8]] = []
    for reversed in [false, true] {
        let source = Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 80, height: 60)
        let transformed = reversed
            ? source.rotate3D(x: 30, y: 45, origin: .topLeading).translateZ(10, perspective: 300, origin: .topLeading)
            : source.translateZ(10, origin: .topLeading).rotate3D(x: 30, y: 45, perspective: 300, origin: .topLeading)
        let image = try #require(ImageRenderer(content: ZStack(alignment: .topLeading) {
            Color.white; transformed.offset(x: 80, y: 80)
        }.frame(width: 320, height: 240)).cgImage)
        let name = reversed ? "rotation-before-depth" : "depth-before-rotation"
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "TransformChain"))
        let referenceSource = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let reference = try #require(CGImageSourceCreateImageAtIndex(referenceSource, 0, nil))
        #expect(image.width == reference.width && image.height == reference.height)
        let actual = try transformRasterBytes(image), oracle = try transformRasterBytes(reference)
        func color(_ pixels: [UInt8], _ x: Int, _ y: Int) -> [UInt8] { Array(pixels[(y * 320 + x) * 4..<(y * 320 + x) * 4 + 4]) }
        var red = 0, white = 0, mismatches = 0
        // Native browser antialiasing is a separate rasterizer. Compare interior
        // samples only, using the fixture pixels rather than duplicating our matrix.
        for y in stride(from: 4, to: 236, by: 4) { for x in stride(from: 4, to: 316, by: 4) {
            let expected = color(oracle, x, y)
            guard expected == [255,0,0,255] || expected == [255,255,255,255],
                  (-2...2).allSatisfy({dy in (-2...2).allSatisfy {dx in color(oracle,x+dx,y+dy) == expected }}) else { continue }
            if expected[1] == 0 { red += 1 } else { white += 1 }
            if color(actual, x, y) != expected { mismatches += 1 }
        }}
        #expect(red > 100 && white > 100)
        #expect(mismatches == 0, "Independent Chrome CSS raster, reversed=\(reversed)")
        renders.append(actual)
    }
    #expect(renders[0] != renders[1], "Z translation and rotation must remain noncommutative")
}

@MainActor @Test func depthTransformKeepsNativeGroupLeavesAndNativeStackBoundaries() throws {
    let direct = HStack(spacing: 8) {
        Group {
            Color.red.frame(width: 20, height: 10)
            Color.blue.frame(width: 20, height: 10)
        }.rotation3DEffect(.zero, axis: (x: 0, y: 1, z: 0), perspective: 0)
    }
    let transformed = HStack(spacing: 8) {
        Group {
            Color.red.frame(width: 20, height: 10)
            Color.blue.frame(width: 20, height: 10)
        }.rotateY(0)
    }
    let baseline = try #require(ImageRenderer(content: direct).cgImage)
    let candidate = try #require(ImageRenderer(content: transformed).cgImage)
    #expect(baseline.width == 48 && baseline.height == 10)
    #expect(candidate.width == baseline.width && candidate.height == baseline.height)
    if candidate.width == baseline.width && candidate.height == baseline.height {
        #expect(try transformRasterBytes(candidate) == transformRasterBytes(baseline))
    }
    let atomic = try #require(ImageRenderer(content: HStack(spacing: 8) {
        HStack(spacing: 0) { Color.red.frame(width: 20, height: 10); Color.blue.frame(width: 20, height: 10) }.rotateY(0)
        Color.green.frame(width: 10, height: 10)
    }).cgImage)
    #expect(atomic.width == 58 && atomic.height == 10)
}

private final class TransformNativeTraits: Sendable {
    let values = Synchronization.Mutex([Double]())
}
private struct TransformNativeTraitProbe: Layout {
    let report: TransformNativeTraits
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(proposal)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let child = subviews[0], dimensions = child.dimensions(in: proposal)
        report.values.withLock { $0 = [child.priority, Double(dimensions[explicit: .firstTextBaseline] ?? -1),
            Double(dimensions[explicit: .lastTextBaseline] ?? -1), Double(dimensions[explicit: HorizontalAlignment.center] ?? -1)] }
        child.place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
    }
}
@MainActor @Test func depthTransformKeepsNativePriorityAndExplicitAlignmentGuides() throws {
    let baseline = TransformNativeTraits(), candidate = TransformNativeTraits()
    let source = Color.red.frame(width: 20, height: 10).layoutPriority(17)
        .alignmentGuide(.firstTextBaseline) { _ in 3 }.alignmentGuide(.lastTextBaseline) { _ in 7 }
        .alignmentGuide(HorizontalAlignment.center) { _ in 2 }
    _ = try #require(ImageRenderer(content: TransformNativeTraitProbe(report: baseline) {
        source.rotation3DEffect(.zero, axis: (x: 0, y: 1, z: 0), perspective: 0)
    }).cgImage)
    _ = try #require(ImageRenderer(content: TransformNativeTraitProbe(report: candidate) { source.rotateY(0) }).cgImage)
    let expected = baseline.values.withLock { $0 }, actual = candidate.values.withLock { $0 }
    #expect(expected == [17, 3, 7, 2])
    #expect(actual == expected)
}
