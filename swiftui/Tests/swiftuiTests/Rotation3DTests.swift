import SwiftUI
import Testing
@testable import swiftui

private func rotated3DPoint(_ point: CGPoint, angles: (Double, Double, Double), distance: Double?, origin: CGPoint) -> CGPoint {
    let x = angles.0 * .pi / 180, y = angles.1 * .pi / 180, z = angles.2 * .pi / 180
    let px = point.x - origin.x, py = point.y - origin.y
    let zx = cos(z) * px - sin(z) * py, zy = sin(z) * px + cos(z) * py
    let yx = cos(y) * zx, yz = -sin(y) * zx
    let xy = cos(x) * zy - sin(x) * yz, xz = sin(x) * zy + cos(x) * yz
    let w = distance.map { 1 - xz / $0 } ?? 1
    return CGPoint(x: origin.x + yx / w, y: origin.y + xy / w)
}

private func polygonSample(_ point: CGPoint, corners: [CGPoint]) -> Bool? {
    var positive = false, negative = false
    for index in corners.indices {
        let a = corners[index], b = corners[(index + 1) % corners.count]
        let dx = b.x - a.x, dy = b.y - a.y
        let cross = dx * (point.y - a.y) - dy * (point.x - a.x)
        if abs(cross) / max(0.00001, hypot(dx, dy)) < 1.5 { return nil }
        positive = positive || cross > 0; negative = negative || cross < 0
    }
    return !(positive && negative)
}

#if os(macOS)
@MainActor @Test func combined3DRotationMatchesProjectedNativePixels() throws {
    for angles in [(35.0, 25.0, 20.0), (-35, 25, -20), (180, 0, 20), (0, 0, 30), (180, 180, 0), (0, 60, 0)] {
        for distance: Double? in [nil, 100] {
            for origin in [UnitPoint.center, UnitPoint(x: 0.25, y: 0.75)] {
                let pivot = CGPoint(x: 40 * origin.x, y: 30 * origin.y)
                let corners = [CGPoint.zero, CGPoint(x: 40, y: 0), CGPoint(x: 40, y: 30), CGPoint(x: 0, y: 30)].map {
                    let p = rotated3DPoint($0, angles: angles, distance: distance, origin: pivot)
                    return CGPoint(x: 40 + p.x, y: 40 + p.y)
                }
                for rtl in [false, true] {
                    let scene = Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 40, height: 30)
                        .rotate3D(x: angles.0, y: angles.1, z: angles.2, perspective: distance, origin: origin)
                        .padding(40).background(.white).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                    let image = try #require(ImageRenderer(content: scene).cgImage)
                    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
                    let context = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                        bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                    let data = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
                    var mismatches = 0
                    for y in stride(from: 2, to: image.height, by: 4) { for x in stride(from: 2, to: image.width, by: 4) {
                        guard let inside = polygonSample(CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5), corners: corners) else { continue }
                        let offset = (y * image.width + x) * 4
                        let red = data[offset] > 200 && data[offset + 1] < 128 && data[offset + 2] < 128
                        if red != inside { mismatches += 1 }
                    } }
                    #expect(mismatches == 0, "Angles \(angles), distance \(String(describing: distance)), origin \(origin), RTL \(rtl)")
                }
            }
        }
    }
}
#endif
