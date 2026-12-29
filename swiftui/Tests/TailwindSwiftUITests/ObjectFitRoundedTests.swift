import CoreGraphics
import SwiftUI
import TailwindSwiftUI
import Testing

@Suite
struct ObjectFitRoundedTests {
    private static func makeSolidImage(width: Int, height: Int, r: UInt8, g: UInt8, b: UInt8) throws -> Image {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for i in stride(from: 0, to: bytes.count, by: 4) {
            bytes[i] = r
            bytes[i + 1] = g
            bytes[i + 2] = b
            bytes[i + 3] = 255
        }
        guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cgImage = CGImage(
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: width * 4,
                  space: srgb,
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: false,
                  intent: .defaultIntent
              )
        else {
            throw NSError(domain: "ObjectFitRoundedTests", code: 1)
        }
        return Image(decorative: cgImage, scale: 1)
    }

    @MainActor
    private static func renderRGBA<V: View>(_ view: V) throws -> RGBAImage {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        guard let cgImage = renderer.cgImage else {
            throw NSError(domain: "ObjectFitRoundedTests", code: 2)
        }
        return try cgImageToRGBA(cgImage)
    }

    private static func pixel(_ image: RGBAImage, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
        let idx = (y * image.width + x) * 4
        return (image.bytes[idx], image.bytes[idx + 1], image.bytes[idx + 2], image.bytes[idx + 3])
    }

    @Test
    @MainActor
    func containBottomWithBgBorderAndRoundedKeepsInnerTopCornersSquare() throws {
        let redImage = try Self.makeSolidImage(width: 200, height: 100, r: 239, g: 68, b: 68)
        let view = redImage
            .objectFit(.contain, position: .bottom)
            .frame(width: 96, height: 96)
            .bg(Color(red: 0.2, green: 0.4, blue: 0.9))
            .border(Color(red: 0.1, green: 0.1, blue: 0.1), width: 2)
            .rounded(.lg)

        let rendered = try Self.renderRGBA(view)
        #expect(rendered.width == 100)
        #expect(rendered.height == 100)

        // Outer 4 corners of the 100x100 border box must be clipped transparent.
        #expect(Self.pixel(rendered, x: 0, y: 0).a == 0)
        #expect(Self.pixel(rendered, x: 99, y: 0).a == 0)
        #expect(Self.pixel(rendered, x: 0, y: 99).a == 0)
        #expect(Self.pixel(rendered, x: 99, y: 99).a == 0)

        // Top half of the content box shows the blue background.
        let bgPx = Self.pixel(rendered, x: 50, y: 20)
        #expect(bgPx.b > 180 && bgPx.r < 90)

        // Inner 96x48 image sits at x=2..<98, y=50..<98.
        // Its top-left and top-right corners must stay square (red, not rounded to blue).
        let innerTL = Self.pixel(rendered, x: 2, y: 50)
        let innerTR = Self.pixel(rendered, x: 97, y: 50)
        #expect(innerTL.r > 200 && innerTL.b < 100)
        #expect(innerTR.r > 200 && innerTR.b < 100)
    }

    @Test
    @MainActor
    func coverTopLeftWithFrameAndRoundedClipsAllFourCornersWithoutOverflowHidden() throws {
        let redImage = try Self.makeSolidImage(width: 200, height: 100, r: 239, g: 68, b: 68)
        let view = redImage
            .objectFit(.cover, position: .topLeft)
            .frame(width: 96, height: 96)
            .rounded(.lg)

        let rendered = try Self.renderRGBA(view)
        #expect(rendered.width == 96)
        #expect(rendered.height == 96)

        // All 4 corners of the 96x96 box (including right corners where the 192x96 cover image extends) must be rounded.
        #expect(Self.pixel(rendered, x: 0, y: 0).a == 0)
        #expect(Self.pixel(rendered, x: 95, y: 0).a == 0)
        #expect(Self.pixel(rendered, x: 0, y: 95).a == 0)
        #expect(Self.pixel(rendered, x: 95, y: 95).a == 0)

        // Interior and edge midpoints must remain opaque red.
        for (x, y) in [(48, 48), (48, 1), (48, 94), (1, 48), (94, 48)] {
            let px = Self.pixel(rendered, x: x, y: y)
            #expect(px.a == 255 && px.r > 200 && px.b < 100)
        }
    }

    @Test
    @MainActor
    func coverTopLeftWithTailwindSizingAndRoundedClipsAllFourCorners() throws {
        let redImage = try Self.makeSolidImage(width: 200, height: 100, r: 239, g: 68, b: 68)
        let view = redImage
            .objectFit(.cover, position: .topLeft)
            .w(24)
            .h(24)
            .rounded(.lg)

        let rendered = try Self.renderRGBA(view)
        #expect(rendered.width == 96)
        #expect(rendered.height == 96)

        #expect(Self.pixel(rendered, x: 0, y: 0).a == 0)
        #expect(Self.pixel(rendered, x: 95, y: 0).a == 0)
        #expect(Self.pixel(rendered, x: 0, y: 95).a == 0)
        #expect(Self.pixel(rendered, x: 95, y: 95).a == 0)

        let center = Self.pixel(rendered, x: 48, y: 48)
        #expect(center.a == 255 && center.r > 200 && center.b < 100)
    }

    @Test
    @MainActor
    func coverWithRtlLogicalRoundedRoundsStartEdgeOnly() throws {
        let redImage = try Self.makeSolidImage(width: 200, height: 100, r: 239, g: 68, b: 68)
        let view = redImage
            .objectFit(.cover, position: .topLeft)
            .frame(width: 96, height: 96)
            .roundedS(.lg)
            .environment(\.layoutDirection, .rightToLeft)

        let rendered = try Self.renderRGBA(view)
        #expect(rendered.width == 96)
        #expect(rendered.height == 96)

        // In RTL, start = physical right (TR and BR rounded, TL and BL square).
        #expect(Self.pixel(rendered, x: 95, y: 0).a == 0)
        #expect(Self.pixel(rendered, x: 95, y: 95).a == 0)

        let tl = Self.pixel(rendered, x: 0, y: 0)
        let bl = Self.pixel(rendered, x: 0, y: 95)
        #expect(tl.a == 255 && tl.r > 200 && tl.b < 100)
        #expect(bl.a == 255 && bl.r > 200 && bl.b < 100)
    }

    @Test
    @MainActor
    func containWithInheritedObjectPositionAndRoundedKeepsInnerTopCornersSquare() throws {
        let redImage = try Self.makeSolidImage(width: 200, height: 100, r: 239, g: 68, b: 68)
        let view = redImage
            .objectFit(.contain)
            .objectPosition(.bottom)
            .frame(width: 96, height: 96)
            .bg(Color(red: 0.2, green: 0.4, blue: 0.9))
            .rounded(.lg)

        let rendered = try Self.renderRGBA(view)
        #expect(rendered.width == 96)
        #expect(rendered.height == 96)

        #expect(Self.pixel(rendered, x: 0, y: 0).a == 0)
        #expect(Self.pixel(rendered, x: 95, y: 0).a == 0)
        #expect(Self.pixel(rendered, x: 0, y: 95).a == 0)
        #expect(Self.pixel(rendered, x: 95, y: 95).a == 0)

        let innerTL = Self.pixel(rendered, x: 0, y: 48)
        let innerTR = Self.pixel(rendered, x: 95, y: 48)
        #expect(innerTL.r > 200 && innerTL.b < 100)
        #expect(innerTR.r > 200 && innerTR.b < 100)
    }
}
