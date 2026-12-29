import CoreGraphics
import SwiftUI
import TailwindSwiftUI
import Testing

@Suite
struct ElementPaintBoundsTests {
    @MainActor
    private func renderRGBA<V: View>(_ view: V, proposedSize: ProposedViewSize = .unspecified) async throws -> RGBAImage {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        renderer.proposedSize = proposedSize
        var last: CGImage?
        for _ in 0..<6 {
            autoreleasepool { last = renderer.cgImage }
            try await Task.sleep(for: .milliseconds(10))
        }
        let cgImage = try #require(last)
        return try cgImageToRGBA(cgImage)
    }

    private func pixel(_ image: RGBAImage, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
        let i = (y * image.width + x) * 4
        return (image.bytes[i], image.bytes[i + 1], image.bytes[i + 2], image.bytes[i + 3])
    }

    // MARK: - Issue #7: .rounded(.xl) clips .bgLinear / .bgRadial / .bgConic

    @Test
    @MainActor
    func bgLinearRespectsRoundedCorners() async throws {
        let stops: [Gradient.Stop] = [
            .init(color: TW.Palette.blue600, location: 0),
            .init(color: TW.Palette.indigo600, location: 1),
        ]
        let view = HStack {
            Text("Gradient Banner").text(TW.Palette.white)
        }
        .p(5)
        .bgLinear(stops, degrees: 135)
        .rounded(.xl)

        let image = try await renderRGBA(view)
        #expect(image.width >= 40 && image.height >= 40)

        // All 4 extreme corners must be clipped transparent by .rounded(.xl) (12pt radius).
        #expect(pixel(image, x: 0, y: 0).a == 0)
        #expect(pixel(image, x: image.width - 1, y: 0).a == 0)
        #expect(pixel(image, x: 0, y: image.height - 1).a == 0)
        #expect(pixel(image, x: image.width - 1, y: image.height - 1).a == 0)

        // Interior must be painted opaque by the gradient.
        #expect(pixel(image, x: 16, y: 16).a == 255)
    }

    @Test
    @MainActor
    func bgRadialAndConicRespectRoundedCorners() async throws {
        let stops: [Gradient.Stop] = [
            .init(color: TW.Palette.emerald500, location: 0),
            .init(color: TW.Palette.teal700, location: 1),
        ]
        let radial = HStack {
            Text("Radial").text(TW.Palette.white)
        }
        .p(5)
        .bgRadial(stops)
        .rounded(.xl)

        let radialImg = try await renderRGBA(radial)
        #expect(pixel(radialImg, x: 0, y: 0).a == 0)
        #expect(pixel(radialImg, x: radialImg.width - 1, y: 0).a == 0)
        #expect(pixel(radialImg, x: 0, y: radialImg.height - 1).a == 0)
        #expect(pixel(radialImg, x: radialImg.width - 1, y: radialImg.height - 1).a == 0)
        #expect(pixel(radialImg, x: 16, y: 16).a == 255)

        let conic = HStack {
            Text("Conic").text(TW.Palette.white)
        }
        .p(5)
        .bgConic(stops)
        .rounded(.xl)

        let conicImg = try await renderRGBA(conic)
        #expect(pixel(conicImg, x: 0, y: 0).a == 0)
        #expect(pixel(conicImg, x: conicImg.width - 1, y: 0).a == 0)
        #expect(pixel(conicImg, x: 0, y: conicImg.height - 1).a == 0)
        #expect(pixel(conicImg, x: conicImg.width - 1, y: conicImg.height - 1).a == 0)
        #expect(pixel(conicImg, x: 16, y: 16).a == 255)
    }

    @Test
    @MainActor
    func bgLinearAfterNativeFrameRespectsRoundedCorners() async throws {
        let stops: [Gradient.Stop] = [
            .init(color: TW.Palette.blue600, location: 0),
            .init(color: TW.Palette.indigo600, location: 1),
        ]
        let view = HStack {
            Text("Banner").text(TW.Palette.white)
        }
        .p(5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bgLinear(stops, degrees: 135)
        .rounded(.xl)
        .frame(width: 240)

        let image = try await renderRGBA(view)
        #expect(image.width == 240)
        #expect(pixel(image, x: 0, y: 0).a == 0)
        #expect(pixel(image, x: image.width - 1, y: 0).a == 0)
        #expect(pixel(image, x: 0, y: image.height - 1).a == 0)
        #expect(pixel(image, x: image.width - 1, y: image.height - 1).a == 0)
        // Must fill far right side as well, not shrink to text width.
        #expect(pixel(image, x: 220, y: image.height / 2).a == 255)
    }

    // MARK: - Issue #8: Grid card .p().frame(maxWidth: .infinity).bg().border().rounded().shadow()

    @Test
    @MainActor
    func gridCardBorderRoundedShadowMatchFullColumnWidth() async throws {
        let view = TWGridLayout(columns: 2, gap: 4) {
            ForEach(0..<2, id: \.self) { idx in
                Text("Hi \(idx)")
                    .p(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .bg(TW.Palette.white)
                    .border(TW.Palette.red500, width: 2)
                    .rounded(.xl)
                    .shadow(.md)
            }
        }
        .frame(width: 400)
        .padding(16)

        let image = try await renderRGBA(view)
        // Padding is 16, grid width is 400, gap is 16 (4*4), so col 0 spans x = 16 ..< 208 (width 192).
        let col0Left = 16
        let col0Right = 16 + 192 - 1 // 207
        let midY = image.height / 2

        // Right border of col 0 must be at col0Right (red500), NOT shrunk to text width (~70px).
        let rightBorder = pixel(image, x: col0Right, y: midY)
        #expect(rightBorder.a == 255 && rightBorder.r > 200 && rightBorder.g < 100 && rightBorder.b < 100)

        // Interior near right side of col 0 must be white background.
        let rightInterior = pixel(image, x: col0Right - 10, y: midY)
        #expect(rightInterior.a == 255 && rightInterior.r > 240 && rightInterior.g > 240 && rightInterior.b > 240)

        // Top-right corner of col 0 must be rounded (not solid red/white).
        let topRightCorner = pixel(image, x: col0Right, y: 16)
        #expect(topRightCorner.r < 200 || topRightCorner.a < 100)

        // Outer shadow must extend below the right half of col 0 (x = col0Left + 150).
        let cardBottom = image.height - 16
        let shadowPixel = pixel(image, x: col0Left + 150, y: cardBottom + 3)
        #expect(shadowPixel.a > 0)
    }

    // MARK: - Issue #10: .frame(maxWidth: .infinity).divideY(...) spans full container width

    @Test
    @MainActor
    func divideYAfterFrameMaxWidthInfinitySpansFullWidth() async throws {
        // Case A: with inner padding (.py(3) creates a TWElementDeclarationSource before .frame)
        let withPadding = VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<3, id: \.self) { idx in
                Text("Row \(idx)")
                    .py(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .divideY(TW.Palette.red500, index: idx, count: 3, width: 2)
            }
        }
        .frame(width: 300)

        let imgA = try await renderRGBA(withPadding)
        #expect(imgA.width == 300)
        // Find the first divider row (red pixels) and verify it spans x = 280 (far past "Row 0" intrinsic width).
        let redY_A = (0..<imgA.height).first { y in
            let p = pixel(imgA, x: 10, y: y)
            return p.a == 255 && p.r > 200 && p.g < 100 && p.b < 100
        }
        let dividerY_A = try #require(redY_A)
        let farRightA = pixel(imgA, x: 280, y: dividerY_A)
        #expect(farRightA.a == 255 && farRightA.r > 200 && farRightA.g < 100 && farRightA.b < 100)

        // Case B: direct Text without inner element declaration before .frame
        let withoutPadding = VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<3, id: \.self) { idx in
                Text("Row \(idx)")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .divideY(TW.Palette.red500, index: idx, count: 3, width: 2)
            }
        }
        .frame(width: 300)

        let imgB = try await renderRGBA(withoutPadding)
        #expect(imgB.width == 300)
        let redY_B = (0..<imgB.height).first { y in
            let p = pixel(imgB, x: 10, y: y)
            return p.a == 255 && p.r > 200 && p.g < 100 && p.b < 100
        }
        let dividerY_B = try #require(redY_B)
        let farRightB = pixel(imgB, x: 280, y: dividerY_B)
        #expect(farRightB.a == 255 && farRightB.r > 200 && farRightB.g < 100 && farRightB.b < 100)
    }
}
