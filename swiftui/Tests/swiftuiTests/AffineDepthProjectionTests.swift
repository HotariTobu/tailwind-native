import SwiftUI
import Testing
import ImageIO
@testable import swiftui

@Test func positiveConstantWNormalizesOnlyTheFinalPlane() {
    let original: [Double] = [2,1,7,10, -1,3,11,20, 13,17,19,23, 0,0,29,0.25]
    let matrix = TWTransformMatrix4(original)
    let projection = matrix.projection
    let affine = CGAffineTransform(a: 8, b: -4, c: 4, d: 12, tx: 40, ty: 80)
    #expect(projection == ProjectionTransform(affine))
    #expect(projection.isAffine)
    #expect(matrix.values == original, "Depth and the ordered 4×4 matrix remain intact")
    for point in [CGPoint.zero, CGPoint(x: 1, y: 2), CGPoint(x: -4, y: 3), CGPoint(x: 1000, y: -2000)] {
        let homogeneous = CGPoint(x: (2 * point.x + point.y + 10) / 0.25,
                                  y: (-point.x + 3 * point.y + 20) / 0.25)
        #expect(point.applying(affine) == homogeneous)
    }
}

@Test func projectiveOrNonpositiveWRetainsItsOriginalRepresentation() {
    var projective = TWTransformMatrix4.identity
    projective.values[0] = 2; projective.values[3] = 7
    projective.values[12] = 0.125; projective.values[13] = -0.25; projective.values[15] = 0.5
    let p = projective.projection
    #expect(p.m11 == 2 && p.m31 == 7 && p.m13 == 0.125 && p.m23 == -0.25 && p.m33 == 0.5)
    #expect(!p.isAffine)
    for w in [0.0, -0.25, Double.infinity, Double.nan] {
        var matrix = TWTransformMatrix4.identity
        matrix.values[15] = w
        let result = matrix.projection
        #expect(result.m11 == 1 && result.m22 == 1)
        #expect(w.isNaN ? result.m33.isNaN : result.m33 == CGFloat(w))
        #expect(!result.isAffine)
    }
}

@Test func anUnrepresentableAffineRatioKeepsTheFiniteHomogeneousMatrix() {
    var matrix = TWTransformMatrix4.identity
    matrix.values[15] = Double.leastNonzeroMagnitude
    let p = matrix.projection
    #expect(p.m11 == 1 && p.m22 == 1 && p.m33 == CGFloat(Double.leastNonzeroMagnitude))
    #expect(!p.isAffine)
}

private func affineDepthPixels(_ image: CGImage) throws -> [UInt8] {
    let context = try #require(CGContext(data: nil, width: image.width, height: image.height,
        bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return Array(UnsafeBufferPointer(start: try #require(context.data?.assumingMemoryBound(to: UInt8.self)),
        count: image.width * image.height * 4))
}

@MainActor @Test func constantDepthPerspectiveMatchesNativeAffineAndBrowserPaint() throws {
    for depth in [-25.0, 0, 25, 50] {
        let source = Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 80, height: 60)
        let scale = 1 / (1 - depth * 4 / 300)
        let actualImage = try #require(ImageRenderer(content: ZStack(alignment: .topLeading) {
            Color.white
            source.translateZ(depth, perspective: 300, origin: .topLeading).offset(x: 80, y: 80)
        }.frame(width: 320, height: 240).clipped()).cgImage)
        let nativeImage = try #require(ImageRenderer(content: ZStack(alignment: .topLeading) {
            Color.white
            source.scaleEffect(scale, anchor: .topLeading).offset(x: 80, y: 80)
        }.frame(width: 320, height: 240).clipped()).cgImage)
        try #require(actualImage.width == 320 && actualImage.height == 240)
        try #require(nativeImage.width == actualImage.width && nativeImage.height == actualImage.height)
        let actual = try affineDepthPixels(actualImage), native = try affineDepthPixels(nativeImage)
        let nativeDifferences = zip(actual, native).filter { pair in pair.0 != pair.1 }.count
        #expect(nativeDifferences == 0, "Original view versus native affine, depth=\(depth)")
        if depth == 50 {
            let url = try #require(Bundle.module.url(forResource: "near-front", withExtension: "png", subdirectory: "TransformChain"))
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let oracle = try affineDepthPixels(#require(CGImageSourceCreateImageAtIndex(source, 0, nil)))
            func pixel(_ bytes: [UInt8], _ x: Int, _ y: Int) -> [UInt8] {
                Array(bytes[(y * 320 + x) * 4..<(y * 320 + x) * 4 + 4])
            }
            var compared = 0, differences = 0
            for y in 2..<238 { for x in 2..<318 {
                let expected = pixel(oracle, x, y)
                guard expected == [255,0,0,255] || expected == [255,255,255,255],
                      (-2...2).allSatisfy({ dy in (-2...2).allSatisfy { dx in pixel(oracle, x + dx, y + dy) == expected } }) else { continue }
                compared += 1
                if pixel(actual, x, y) != expected { differences += 1 }
            }}
            #expect(compared == 72_992)
            #expect(differences == 0, "Independent browser front-plane pixels, with the original strict ROI")
        }
    }
}
