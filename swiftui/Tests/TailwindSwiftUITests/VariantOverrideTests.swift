import CoreGraphics
import SwiftUI
import TailwindSwiftUI
import Testing

@Suite
struct VariantOverrideTests {
    @MainActor
    private func renderRGBA<V: View>(
        _ view: V,
        colorScheme: ColorScheme = .light,
        proposedSize: ProposedViewSize = .unspecified
    ) async throws -> RGBAImage {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, colorScheme))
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

    private func countMatchingPixels(
        _ image: RGBAImage,
        where predicate: ((r: UInt8, g: UInt8, b: UInt8, a: UInt8)) -> Bool
    ) -> Int {
        var count = 0
        for y in 0..<image.height {
            for x in 0..<image.width {
                if predicate(pixel(image, x: x, y: y)) { count += 1 }
            }
        }
        return count
    }

    private func isWhite(_ p: (r: UInt8, g: UInt8, b: UInt8, a: UInt8)) -> Bool {
        p.a > 200 && p.r > 235 && p.g > 235 && p.b > 235
    }

    private func isSlate900(_ p: (r: UInt8, g: UInt8, b: UInt8, a: UInt8)) -> Bool {
        // Tailwind slate-900 is #0f172a (15, 23, 42)
        p.a > 200 && p.r < 45 && p.g < 55 && p.b < 75
    }

    private func isRed500(_ p: (r: UInt8, g: UInt8, b: UInt8, a: UInt8)) -> Bool {
        // Tailwind red-500 is #ef4444 (239, 68, 68)
        p.a > 200 && p.r > 200 && p.g < 110 && p.b < 110
    }

    private func isBlue600(_ p: (r: UInt8, g: UInt8, b: UInt8, a: UInt8)) -> Bool {
        // Tailwind blue-600 is #2563eb (37, 99, 235)
        p.a > 200 && p.r < 90 && p.g < 140 && p.b > 190
    }

    private func isEmerald500(_ p: (r: UInt8, g: UInt8, b: UInt8, a: UInt8)) -> Bool {
        // Tailwind emerald-500 is #10b981 (16, 185, 129)
        p.a > 200 && p.r < 70 && p.g > 150 && p.b > 90 && p.b < 170
    }

    // MARK: - Issue #6: .text(...) and .bg(...) overrides across .dark

    @Test
    @MainActor
    func textDarkOverrideRendersWhiteInDarkAndSlate900InLight() async throws {
        let view = Text("Tailwind Native")
            .font(.system(size: 24, weight: .bold))
            .text(TW.Palette.slate900)
            .dark { view, active in
                view.text(active ? TW.Palette.white : TW.Palette.slate900)
            }
            .padding(8)

        let light = try await renderRGBA(view, colorScheme: .light)
        #expect(countMatchingPixels(light, where: isSlate900) > 100)
        #expect(countMatchingPixels(light, where: isWhite) == 0)

        let dark = try await renderRGBA(view, colorScheme: .dark)
        #expect(countMatchingPixels(dark, where: isWhite) > 100)
        #expect(countMatchingPixels(dark, where: isSlate900) == 0)
    }

    @Test
    @MainActor
    func textDarkConditionalBranchOverride() async throws {
        let view = Text("Tailwind Native")
            .font(.system(size: 24, weight: .bold))
            .text(TW.Palette.slate900)
            .dark { view, active in
                if active {
                    view.text(TW.Palette.white)
                } else {
                    view
                }
            }
            .padding(8)

        let light = try await renderRGBA(view, colorScheme: .light)
        #expect(countMatchingPixels(light, where: isSlate900) > 100)
        #expect(countMatchingPixels(light, where: isWhite) == 0)

        let dark = try await renderRGBA(view, colorScheme: .dark)
        #expect(countMatchingPixels(dark, where: isWhite) > 100)
        #expect(countMatchingPixels(dark, where: isSlate900) == 0)
    }

    @Test
    @MainActor
    func bgDarkOverrideRendersSlate900InDarkAndWhiteInLight() async throws {
        let view = VStack {
            Text("Card").font(.system(size: 18, weight: .bold))
        }
        .p(4)
        .bg(TW.Palette.white)
        .dark { view, active in
            view.bg(active ? TW.Palette.slate900 : TW.Palette.white)
        }

        let light = try await renderRGBA(view, colorScheme: .light)
        let lightCorner = pixel(light, x: 2, y: 2)
        #expect(isWhite(lightCorner))

        let dark = try await renderRGBA(view, colorScheme: .dark)
        let darkCorner = pixel(dark, x: 2, y: 2)
        #expect(isSlate900(darkCorner))
    }

    @Test
    @MainActor
    func bgDarkConditionalBranchOverride() async throws {
        let view = VStack {
            Text("Card").font(.system(size: 18, weight: .bold))
        }
        .p(4)
        .bg(TW.Palette.white)
        .dark { view, active in
            if active {
                view.bg(TW.Palette.slate900)
            } else {
                view
            }
        }

        let light = try await renderRGBA(view, colorScheme: .light)
        #expect(isWhite(pixel(light, x: 2, y: 2)))

        let dark = try await renderRGBA(view, colorScheme: .dark)
        #expect(isSlate900(pixel(dark, x: 2, y: 2)))
    }

    // MARK: - Direct chained overrides & mixed .bg / .text / theme tokens

    @Test
    @MainActor
    func directChainedTextAndBgOverridesLaterWins() async throws {
        let textChain = Text("Override")
            .font(.system(size: 24, weight: .bold))
            .text(TW.Palette.red500)
            .text(TW.Palette.blue600)
            .padding(8)

        let textImg = try await renderRGBA(textChain)
        #expect(countMatchingPixels(textImg, where: isBlue600) > 100)
        #expect(countMatchingPixels(textImg, where: isRed500) == 0)

        let mixedChain = Text("Override")
            .font(.system(size: 24, weight: .bold))
            .bg(TW.Palette.red500)
            .text(TW.Palette.red500)
            .p(4)
            .bg(TW.Palette.white)
            .text(TW.Palette.blue600)

        let mixedImg = try await renderRGBA(mixedChain)
        #expect(isWhite(pixel(mixedImg, x: 2, y: 2)))
        #expect(countMatchingPixels(mixedImg, where: isBlue600) > 100)
        #expect(countMatchingPixels(mixedImg, where: isRed500) == 0)

        let themeToken = TW.ThemeColor("brand", fallback: TW.Palette.red500)
        let themeChain = Text("Theme")
            .font(.system(size: 24, weight: .bold))
            .text(themeToken)
            .text(TW.Palette.emerald500)
            .padding(8)

        let themeImg = try await renderRGBA(themeChain)
        #expect(countMatchingPixels(themeImg, where: isEmerald500) > 100)
        #expect(countMatchingPixels(themeImg, where: isRed500) == 0)
    }

    @Test
    @MainActor
    func textAfterDarkVariantOverridesVariantText() async throws {
        let view = Text("Final")
            .font(.system(size: 24, weight: .bold))
            .text(TW.Palette.red500)
            .dark { view, active in
                view.text(active ? TW.Palette.white : TW.Palette.slate900)
            }
            .text(TW.Palette.emerald500)
            .padding(8)

        let dark = try await renderRGBA(view, colorScheme: .dark)
        #expect(countMatchingPixels(dark, where: isEmerald500) > 100)
        #expect(countMatchingPixels(dark, where: isWhite) == 0)
        #expect(countMatchingPixels(dark, where: isRed500) == 0)
    }

    // MARK: - Child foreground inheritance is preserved

    @Test
    @MainActor
    func containerDarkTextOverridePreservesChildSpecificTextColor() async throws {
        let view = VStack(spacing: 8) {
            Text("Inherited").font(.system(size: 20, weight: .bold))
            Text("Child").font(.system(size: 20, weight: .bold)).text(TW.Palette.red500)
        }
        .text(TW.Palette.slate900)
        .dark { view, active in
            view.text(active ? TW.Palette.white : TW.Palette.slate900)
        }
        .padding(8)

        let dark = try await renderRGBA(view, colorScheme: .dark)
        // Top half ("Inherited") should be white; bottom half ("Child") should still be red500.
        #expect(countMatchingPixels(dark, where: isWhite) > 50)
        #expect(countMatchingPixels(dark, where: isRed500) > 50)
        #expect(countMatchingPixels(dark, where: isSlate900) == 0)

        let light = try await renderRGBA(view, colorScheme: .light)
        #expect(countMatchingPixels(light, where: isSlate900) > 50)
        #expect(countMatchingPixels(light, where: isRed500) > 50)
        #expect(countMatchingPixels(light, where: isWhite) == 0)
    }

    // MARK: - Group, Peer, and Breakpoint variant overrides

    @Test
    @MainActor
    func groupInvalidOverridesTextAndBg() async throws {
        func makeView(invalid: Bool) -> some View {
            VStack {
                Text("Field")
                    .font(.system(size: 24, weight: .bold))
                    .p(4)
                    .bg(TW.Palette.white)
                    .text(TW.Palette.slate900)
                    .groupInvalid { view, active in
                        view
                            .bg(active ? TW.Palette.blue600 : TW.Palette.white)
                            .text(active ? TW.Palette.white : TW.Palette.slate900)
                    }
            }
            .group(invalid: invalid)
        }

        let validImg = try await renderRGBA(makeView(invalid: false))
        #expect(isWhite(pixel(validImg, x: 2, y: 2)))
        #expect(countMatchingPixels(validImg, where: isSlate900) > 50)

        let invalidImg = try await renderRGBA(makeView(invalid: true))
        #expect(isBlue600(pixel(invalidImg, x: 2, y: 2)))
        #expect(countMatchingPixels(invalidImg, where: isWhite) > 50)
        #expect(countMatchingPixels(invalidImg, where: isSlate900) == 0)
    }

    @Test
    @MainActor
    func peerWhenOverridesTextColor() async throws {
        struct PeerHost: View {
            @StateObject private var scope = TWPeerScope()
            let invalid: Bool
            var body: some View {
                VStack(spacing: 4) {
                    Color.clear.frame(width: 1, height: 1)
                        .peer(scope, index: 0, invalid: invalid)
                    Text("Helper")
                        .font(.system(size: 24, weight: .bold))
                        .text(TW.Palette.slate900)
                        .peerWhen(.invalid, scope: scope, index: 1) { view, active in
                            view.text(active ? TW.Palette.red500 : TW.Palette.slate900)
                        }
                }
                .padding(8)
            }
        }

        let validImg = try await renderRGBA(PeerHost(invalid: false))
        #expect(countMatchingPixels(validImg, where: isSlate900) > 50)
        #expect(countMatchingPixels(validImg, where: isRed500) == 0)

        let invalidImg = try await renderRGBA(PeerHost(invalid: true))
        #expect(countMatchingPixels(invalidImg, where: isRed500) > 50)
        #expect(countMatchingPixels(invalidImg, where: isSlate900) == 0)
    }

    @Test
    @MainActor
    func breakpointAtOverridesTextColor() async throws {
        let view = Text("Responsive")
            .font(.system(size: 24, weight: .bold))
            .text(TW.Palette.slate900)
            .at(minWidth: 768, width: 800) { view, active in
                view.text(active ? TW.Palette.blue600 : TW.Palette.slate900)
            }
            .padding(8)

        let img = try await renderRGBA(view)
        #expect(countMatchingPixels(img, where: isBlue600) > 100)
        #expect(countMatchingPixels(img, where: isSlate900) == 0)
    }
}
