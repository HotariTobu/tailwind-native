import SwiftUI
import Combine
import Testing
@testable import swiftui

@Test func objectFitComputesTheConcreteImageSize() {
    let natural = CGSize(width: 80, height: 40)
    let box = CGSize(width: 40, height: 40)
    #expect(twObjectSize(natural: natural, box: box, fit: .contain) == CGSize(width: 40, height: 20))
    #expect(twObjectSize(natural: natural, box: box, fit: .cover) == CGSize(width: 80, height: 40))
    #expect(twObjectSize(natural: natural, box: box, fit: .fill) == box)
    #expect(twObjectSize(natural: natural, box: box, fit: .none) == natural)
    #expect(twObjectSize(natural: natural, box: box, fit: .scaleDown) == CGSize(width: 40, height: 20))
    #expect(twObjectSize(natural: CGSize(width: 8, height: 4), box: box, fit: .scaleDown) == CGSize(width: 8, height: 4))
}

#if os(macOS)
import AppKit

@MainActor private final class ImagePositionState: ObservableObject {
    @Published var moved = false
}
private struct ImagePositionScene: View {
    @ObservedObject var state: ImagePositionState
    let image: Image
    let gate: ShapeAnimationGate
    let background: Bool
    var body: some View {
        let position = TW.ObjectPosition(offsetX: state.moved ? 20 : 0)
        Group {
            if background {
                Color.clear.frame(width: 40, height: 40)
                    .bgImage(image, size: .points(width: 40, height: 40), position: position, repeat: .noRepeat)
            } else {
                image.objectFit(.fill, position: position).frame(width: 40, height: 40)
            }
        }.foregroundStyle(.black).padding(40).background(.white)
            .animation(Animation(HalfwayShapeAnimation(gate: gate)), value: state.moved)
    }
}

@MainActor @Test func imagePositionsInterpolateOnTheNativeView() async throws {
    _ = NSApplication.shared
    let image = try stripeImage().renderingMode(.template)
    for background in [false, true] {
        let state = ImagePositionState()
        let gate = ShapeAnimationGate()
        let host = NSHostingView(rootView: ImagePositionScene(state: state, image: image, gate: gate, background: background))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 120),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        defer { gate.release(); window.close() }
        func samples() throws -> (CGFloat, CGFloat) {
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
            func green(_ x: CGFloat) throws -> CGFloat {
                try #require(bitmap.colorAt(x: Int(x * scale), y: Int(60.5 * scale))?.usingColorSpace(.sRGB)).greenComponent
            }
            #expect(try green(65.5) < 0.01)
            return try (green(45.5), green(55.5))
        }
        try await Task.sleep(for: .milliseconds(50))
        let initial = try samples()
        #expect(initial.0 < 0.01 && initial.1 < 0.01)
        state.moved = true
        var halfway = false
        for _ in 0..<30 {
            try await Task.sleep(for: .milliseconds(20))
            let value = try samples()
            if value.0 > 0.99 && value.1 < 0.01 { halfway = true; break }
        }
        #expect(halfway, "Image position must pass through its halfway offset; background=\(background)")
        gate.release()
        var finished = false
        for _ in 0..<30 {
            try await Task.sleep(for: .milliseconds(20))
            let value = try samples()
            if value.0 > 0.99 && value.1 > 0.99 { finished = true; break }
        }
        #expect(finished)
    }
}

@MainActor private func stripeImage(width: Int = 8, height: Int = 4, scale: CGFloat = 1) throws -> Image {
    let colors: [[UInt8]] = [[255, 0, 0, 255], [0, 255, 0, 255], [0, 0, 255, 255], [255, 255, 0, 255]]
    let bytes = (0..<height).flatMap { _ in (0..<width).flatMap { colors[$0 * 4 / width] } }
    let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
    let image = try #require(CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    return Image(image, scale: scale, label: Text("Stripes")).interpolation(.none)
}

@MainActor @Test func imageObjectFitRendersAllFiveModes() throws {
    let source = try stripeImage()
    let contain = source.objectFit(.contain).size(10).bg(.white)
    #expect(try pixel(contain, x: 5, y: 5) == [255, 255, 255, 255])
    #expect(try pixel(contain, x: 5, y: 20) == [255, 0, 0, 255])
    let cover = source.objectFit(.cover).size(10).bg(.white)
    #expect(try pixel(cover, x: 5, y: 5) == [0, 255, 0, 255])
    #expect(try pixel(cover, x: 35, y: 35) == [0, 0, 255, 255])
    let fill = source.objectFit(.fill).size(10).bg(.white)
    #expect(try pixel(fill, x: 5, y: 5) == [255, 0, 0, 255])
    #expect(try pixel(fill, x: 35, y: 35) == [255, 255, 0, 255])
    for mode in [TW.ObjectFit.none, .scaleDown] {
        let view = source.objectFit(mode).size(10).bg(.white)
        #expect(try pixel(view, x: 5, y: 20) == [255, 255, 255, 255])
        #expect(try pixel(view, x: 16, y: 20) == [255, 0, 0, 255])
        #expect(try pixel(view, x: 20, y: 20) == [0, 0, 255, 255])
    }
    let down = try stripeImage(width: 80, height: 40).objectFit(.scaleDown).size(10).bg(.white)
    #expect(try pixel(down, x: 5, y: 5) == [255, 255, 255, 255])
    #expect(try pixel(down, x: 5, y: 20) == [255, 0, 0, 255])
    let retina = try stripeImage(scale: 2).objectFit(.none).size(10).bg(.white)
    #expect(try pixel(retina, x: 17, y: 20) == [255, 255, 255, 255])
    #expect(try pixel(retina, x: 18, y: 20) == [255, 0, 0, 255])
}

@MainActor @Test func imageAndBackgroundPositionsSupportPhysicalPointOffsets() throws {
    let source = try stripeImage()
    for rtl in [false, true] { for offset in [-8.0, 8.0] {
        let position = TW.ObjectPosition(offsetX: offset, offsetY: 4)
        let expected: [UInt8] = offset > 0 ? [255, 0, 0, 255] : [0, 0, 255, 255]
        let image = source.objectFit(.fill, position: position).frame(width: 40, height: 40).background(.white)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        #expect(try pixel(image, x: 15, y: 15) == expected)
        #expect(try pixel(image, x: 15, y: 1) == [255, 255, 255, 255])
        for repeatX in [TW.BackgroundAxisRepeat.noRepeat, .repeat, .space] {
            let background = Color.clear.frame(width: 40, height: 40)
                .bgImage(source, size: .points(width: 40, height: 40), position: position,
                    repeatX: repeatX, repeatY: .space).background(.white)
                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            #expect(try pixel(background, x: 15, y: 15) == expected)
            #expect(try pixel(background, x: 15, y: 1) == [255, 255, 255, 255])
        }
    } }
}

@MainActor @Test func imagePositionUsesPhysicalFractionsAndClipsToItsBox() throws {
    let source = try stripeImage()
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let left = source.objectFit(.cover).objectPosition(.left).size(10).bg(.white)
            .environment(\.layoutDirection, direction)
        #expect(try pixel(left, x: 5, y: 20) == [255, 0, 0, 255])
        #expect(try pixel(left, x: 35, y: 20) == [0, 255, 0, 255])
        let right = source.objectFit(.cover, position: .right).size(10).bg(.white)
            .environment(\.layoutDirection, direction)
        #expect(try pixel(right, x: 5, y: 20) == [0, 0, 255, 255])
        #expect(try pixel(right, x: 35, y: 20) == [255, 255, 0, 255])
    }
    let quarter = source.objectFit(.cover, position: .init(x: 0.25)).size(10).bg(.white)
    #expect(try pixel(quarter, x: 5, y: 20) == [255, 0, 0, 255])
    #expect(try pixel(quarter, x: 15, y: 20) == [0, 255, 0, 255])
    #expect(try pixel(quarter, x: 35, y: 20) == [0, 0, 255, 255])
    let beyond = source.objectFit(.cover, position: .init(x: 1.5)).size(10).bg(.white).p(2)
    #expect(try pixel(beyond, x: 13, y: 28) == [255, 255, 0, 255])
    #expect(try pixel(beyond, x: 38, y: 28) == [255, 255, 255, 255])
    // A 40pt border box leaves 24pt for the object after 8pt of padding on each side.
    let native = GeometryReader { _ in
        source.resizable().frame(width: 48, height: 24).position(x: -12, y: 12)
    }.frame(width: 24, height: 24).clipped().padding(8).background(.white)
    let actual = try renderedImage(beyond)
    let expected = try renderedImage(native)
    #expect(actual.width == 40 && actual.height == 40)
    #expect(try pixel(image: expected, x: 2, y: 28) == [255, 255, 255, 255])
    #expect(try pixel(image: expected, x: 13, y: 28) == [255, 255, 0, 255])
    let actualPixels = try #require(actual.dataProvider?.data) as Data
    let expectedPixels = try #require(expected.dataProvider?.data) as Data
    #expect(actualPixels == expectedPixels)
    let top = source.objectFit(.contain, position: .top).size(10).bg(.white)
    let bottom = source.objectFit(.contain, position: .bottom).size(10).bg(.white)
    #expect(try pixel(top, x: 5, y: 2) == [255, 0, 0, 255])
    #expect(try pixel(top, x: 5, y: 38) == [255, 255, 255, 255])
    #expect(try pixel(bottom, x: 5, y: 2) == [255, 255, 255, 255])
    #expect(try pixel(bottom, x: 5, y: 38) == [255, 0, 0, 255])
    let explicit = source.objectFit(.cover, position: .right).objectPosition(.left).size(10).bg(.white)
    #expect(try pixel(explicit, x: 5, y: 20) == [0, 0, 255, 255])
}

@MainActor @Test func imageFitPreservesNativeDirectionalSymbols() throws {
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let image = Image(systemName: "arrow.forward")
        let reference = try #require(ImageRenderer(content:
            image.resizable().size(10).environment(\.layoutDirection, direction)).cgImage)
        let fitted = try #require(ImageRenderer(content:
            image.objectFit(.fill).size(10).environment(\.layoutDirection, direction)).cgImage)
        #expect(reference.width == fitted.width && reference.height == fitted.height)
        for y in stride(from: 0, to: 40, by: 2) {
            for x in stride(from: 0, to: 40, by: 2) {
                #expect(try pixel(image: reference, x: x, y: y) == pixel(image: fitted, x: x, y: y))
            }
        }
    }
}

@MainActor private final class ImagePresentationState: ObservableObject {
    @Published var fit = TW.ObjectFit.contain
    @Published var position = TW.ObjectPosition.center
}

private struct ReactiveImageScene: View {
    let image: Image
    @ObservedObject var state: ImagePresentationState
    var body: some View {
        image.objectFit(state.fit).objectPosition(state.position).size(10).bg(.white)
    }
}

@MainActor @Test func imageFitAndPositionUpdateWithNativeState() async throws {
    let state = ImagePresentationState()
    let renderer = ImageRenderer(content: ReactiveImageScene(image: try stripeImage(), state: state))
    #expect(try pixel(image: #require(renderer.cgImage), x: 5, y: 5) == [255, 255, 255, 255])
    state.fit = .cover
    state.position = .right
    try await Task.sleep(for: .milliseconds(20))
    let updated = try #require(renderer.cgImage)
    #expect(updated.width == 40 && updated.height == 40)
    #expect(try pixel(image: updated, x: 5, y: 5) == [0, 0, 255, 255])
    #expect(try pixel(image: updated, x: 35, y: 35) == [255, 255, 0, 255])
}
#endif

#if os(macOS)
@MainActor @Test func backgroundImagesTileAndClipInBothLayoutDirections() throws {
    let source = try stripeImage()
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for repetition in [TW.BackgroundRepeat.repeat, .repeatX, .repeatY, .noRepeat] {
            let view = Color.clear.size(10).bgImage(source, repeat: repetition).bg(.white)
                .environment(\.layoutDirection, direction)
            #expect(try pixel(view, x: 1, y: 1) == [255, 0, 0, 255])
            #expect(try pixel(view, x: 3, y: 1) == [0, 255, 0, 255])
            #expect(try pixel(view, x: 9, y: 1) == (repetition == .repeat || repetition == .repeatX ? [255, 0, 0, 255] : [255, 255, 255, 255]))
            #expect(try pixel(view, x: 1, y: 9) == (repetition == .repeat || repetition == .repeatY ? [255, 0, 0, 255] : [255, 255, 255, 255]))
        }
        let centered = Color.clear.size(10).bgImage(source, position: .center, repeat: .noRepeat).bg(.white)
            .environment(\.layoutDirection, direction)
        #expect(try pixel(centered, x: 17, y: 19) == [255, 0, 0, 255])
        #expect(try pixel(centered, x: 23, y: 19) == [255, 255, 0, 255])
        #expect(try pixel(centered, x: 1, y: 1) == [255, 255, 255, 255])
    }
}

@MainActor @Test func backgroundImagesUseCoverContainExplicitSizesAndNativeImageScale() throws {
    let source = try stripeImage()
    let cover = Color.clear.size(10).bgImage(source, size: .cover, position: .center, repeat: .noRepeat)
    #expect(try pixel(cover, x: 5, y: 20) == [0, 255, 0, 255])
    #expect(try pixel(cover, x: 35, y: 20) == [0, 0, 255, 255])
    let contain = Color.clear.size(10).bgImage(source, size: .contain, repeat: .noRepeat).bg(.white)
    #expect(try pixel(contain, x: 5, y: 5) == [255, 0, 0, 255])
    #expect(try pixel(contain, x: 35, y: 5) == [255, 255, 0, 255])
    #expect(try pixel(contain, x: 5, y: 25) == [255, 255, 255, 255])
    let fixed = Color.clear.size(10).bgImage(source, size: .points(width: 16), repeat: .noRepeat).bg(.white)
    #expect(try pixel(fixed, x: 5, y: 5) == [0, 255, 0, 255])
    #expect(try pixel(fixed, x: 17, y: 5) == [255, 255, 255, 255])
    #expect(try pixel(fixed, x: 5, y: 9) == [255, 255, 255, 255])
    let stretched = Color.clear.size(10).bgImage(source, size: .points(width: 16, height: 16), repeat: .noRepeat).bg(.white)
    #expect(try pixel(stretched, x: 13, y: 13) == [255, 255, 0, 255])
    #expect(try pixel(stretched, x: 13, y: 17) == [255, 255, 255, 255])
    let heightOnly = Color.clear.size(10).bgImage(source, size: .points(height: 8), repeat: .noRepeat)
    #expect(try pixel(heightOnly, x: 13, y: 5) == [255, 255, 0, 255])
    let scaled = try stripeImage(scale: 2)
    #expect(try pixel(Color.clear.size(10).bgImage(scaled), x: 5, y: 5) == [0, 255, 0, 255])
    #expect(try pixel(Color.clear.size(10).bgImage(source, size: .points(width: 0)).bg(.white), x: 1, y: 1) == [255, 255, 255, 255])
}
#endif

#if os(macOS)
@MainActor @Test func backgroundFractionSizesUseTheBackgroundBoxAndPreserveAutoAspectRatio() throws {
    let source = try stripeImage()
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let halfWidth = Color.clear.size(10).bgImage(source, size: .fraction(width: 0.5), repeat: .noRepeat).bg(.white)
            .environment(\.layoutDirection, direction)
        #expect(try pixel(halfWidth, x: 3, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(halfWidth, x: 8, y: 5) == [0, 255, 0, 255])
        #expect(try pixel(halfWidth, x: 17, y: 5) == [255, 255, 0, 255])
        #expect(try pixel(halfWidth, x: 23, y: 5) == [255, 255, 255, 255])
        #expect(try pixel(halfWidth, x: 5, y: 13) == [255, 255, 255, 255])
        let halfHeight = Color.clear.size(10).bgImage(source, size: .fraction(height: 0.5), repeat: .noRepeat).bg(.white)
            .environment(\.layoutDirection, direction)
        #expect(try pixel(halfHeight, x: 35, y: 15) == [255, 255, 0, 255])
        #expect(try pixel(halfHeight, x: 5, y: 25) == [255, 255, 255, 255])
        let stretched = Color.clear.size(10).bgImage(source, size: .fraction(width: 1.5, height: 0.5), position: .center, repeat: .noRepeat).bg(.white)
            .environment(\.layoutDirection, direction)
        #expect(try pixel(stretched, x: 10, y: 15) == [0, 255, 0, 255])
        #expect(try pixel(stretched, x: 25, y: 15) == [0, 0, 255, 255])
        #expect(try pixel(stretched, x: 37, y: 15) == [255, 255, 0, 255])
        #expect(try pixel(stretched, x: 10, y: 5) == [255, 255, 255, 255])
    }
    let wide = Color.clear.w(20).h(10).bgImage(source, size: .fraction(width: 0.5), repeat: .noRepeat).bg(.white)
    #expect(try pixel(wide, x: 35, y: 15) == [255, 255, 0, 255])
    #expect(try pixel(wide, x: 45, y: 5) == [255, 255, 255, 255])
    let zero = Color.clear.size(10).bgImage(source, size: .fraction(width: 0), repeat: .noRepeat).bg(.white)
    #expect(try pixel(zero, x: 1, y: 1) == [255, 255, 255, 255])
}
#endif

#if os(macOS)
@MainActor @Test func backgroundSpaceDistributesGapsAndKeepsSingleAxisPosition() throws {
    let source = try stripeImage()
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let spaced = Color.clear.size(10).bgImage(source, size: .points(width: 16, height: 16), position: .bottomRight, repeat: .space).bg(.white)
            .environment(\.layoutDirection, direction)
        #expect(try pixel(spaced, x: 1, y: 1) == [255, 0, 0, 255])
        #expect(try pixel(spaced, x: 18, y: 1) == [255, 255, 255, 255])
        #expect(try pixel(spaced, x: 25, y: 1) == [255, 0, 0, 255])
        #expect(try pixel(spaced, x: 1, y: 18) == [255, 255, 255, 255])
        #expect(try pixel(spaced, x: 39, y: 39) == [255, 255, 0, 255])
        let single = Color.clear.size(10).bgImage(source, size: .points(width: 24, height: 16), position: .bottomRight, repeat: .space).bg(.white)
            .environment(\.layoutDirection, direction)
        #expect(try pixel(single, x: 1, y: 1) == [255, 255, 255, 255])
        #expect(try pixel(single, x: 17, y: 1) == [255, 0, 0, 255])
        #expect(try pixel(single, x: 17, y: 18) == [255, 255, 255, 255])
        #expect(try pixel(single, x: 17, y: 25) == [255, 0, 0, 255])
    }
}

@MainActor @Test func backgroundRoundResizesTilesToAnIntegerCountAndUsesPosition() throws {
    let source = try stripeImage()
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let rounded = Color.clear.size(10).bgImage(source, size: .points(width: 16, height: 16), repeat: .round)
            .environment(\.layoutDirection, direction)
        #expect(try pixel(rounded, x: 1, y: 1) == [255, 0, 0, 255])
        #expect(try pixel(rounded, x: 5, y: 1) == [0, 255, 0, 255])
        #expect(try pixel(rounded, x: 8, y: 1) == [0, 0, 255, 255])
        #expect(try pixel(rounded, x: 15, y: 1) == [255, 0, 0, 255])
        let shifted = Color.clear.size(10).bgImage(source, size: .points(width: 16, height: 16), position: TW.ObjectPosition(x: 0.25, y: 0), repeat: .round)
            .environment(\.layoutDirection, direction)
        #expect(try pixel(shifted, x: 1, y: 1) == [0, 0, 255, 255])
        let oversized = Color.clear.size(10).bgImage(source, size: .points(width: 60, height: 60), repeat: .round)
        #expect(try pixel(oversized, x: 5, y: 35) == [255, 0, 0, 255])
        #expect(try pixel(oversized, x: 35, y: 35) == [255, 255, 0, 255])
    }
}
#endif

#if os(macOS)
@MainActor @Test func backgroundDimensionsCanMixPointsFractionsAndAuto() throws {
    let source = try stripeImage()
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let mixed = Color.clear.size(10).bgImage(source,
            size: .dimensions(width: .points(16), height: .fraction(0.5)), repeat: .noRepeat).bg(.white)
            .environment(\.layoutDirection, direction)
        #expect(try pixel(mixed, x: 13, y: 15) == [255, 255, 0, 255])
        #expect(try pixel(mixed, x: 17, y: 15) == [255, 255, 255, 255])
        #expect(try pixel(mixed, x: 13, y: 23) == [255, 255, 255, 255])
        let reversed = Color.clear.size(10).bgImage(source,
            size: .dimensions(width: .fraction(0.5), height: .points(12)), repeat: .noRepeat).bg(.white)
            .environment(\.layoutDirection, direction)
        #expect(try pixel(reversed, x: 17, y: 5) == [255, 255, 0, 255])
        #expect(try pixel(reversed, x: 23, y: 5) == [255, 255, 255, 255])
        #expect(try pixel(reversed, x: 17, y: 15) == [255, 255, 255, 255])
        let auto = Color.clear.size(10).bgImage(source,
            size: .dimensions(height: .points(10)), repeat: .noRepeat).bg(.white)
        #expect(try pixel(auto, x: 17, y: 5) == [255, 255, 0, 255])
        #expect(try pixel(auto, x: 23, y: 5) == [255, 255, 255, 255])
        #expect(try pixel(auto, x: 17, y: 13) == [255, 255, 255, 255])
    }
    let natural = CGSize(width: 8, height: 4), box = CGSize(width: 40, height: 40)
    #expect(twBackgroundImageSize(natural: natural, box: box, size: .dimensions()) == natural)
    #expect(twBackgroundImageSize(natural: natural, box: box, size: .dimensions(width: .fraction(0.5))) == CGSize(width: 20, height: 10))
}
#endif

#if os(macOS)
@MainActor @Test func backgroundAxesMixSpaceRoundAndPreserveAutoAspectRatio() throws {
    let source = try stripeImage()
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let horizontalSpace = Color.clear.size(10).bgImage(source, size: .points(width: 16, height: 16),
            repeatX: .space, repeatY: .round).bg(.white).environment(\.layoutDirection, direction)
        #expect(try pixel(horizontalSpace, x: 18, y: 18) == [255, 255, 255, 255])
        #expect(try pixel(horizontalSpace, x: 1, y: 18) == [255, 0, 0, 255])
        let verticalSpace = Color.clear.size(10).bgImage(source, size: .points(width: 16, height: 16),
            repeatX: .round, repeatY: .space).bg(.white).environment(\.layoutDirection, direction)
        #expect(try pixel(verticalSpace, x: 18, y: 18) == [255, 255, 255, 255])
        #expect(try pixel(verticalSpace, x: 1, y: 25) == [255, 0, 0, 255])
        let horizontalRound = Color.clear.size(10).bgImage(source, size: .points(width: 16),
            repeatX: .round, repeatY: .noRepeat).bg(.white).environment(\.layoutDirection, direction)
        #expect(try pixel(horizontalRound, x: 1, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(horizontalRound, x: 1, y: 8) == [255, 255, 255, 255])
        let verticalRound = Color.clear.size(10).bgImage(source, size: .points(height: 16),
            repeatX: .noRepeat, repeatY: .round).bg(.white).environment(\.layoutDirection, direction)
        #expect(try pixel(verticalRound, x: 25, y: 1) == [255, 255, 0, 255])
        #expect(try pixel(verticalRound, x: 29, y: 1) == [255, 255, 255, 255])
    }
}
#endif

#if os(macOS)
@MainActor @Test func fixedBackgroundImagesUseViewportCoordinatesWhileTheElementMoves() throws {
    let source = try stripeImage()
    for rtl in [false, true] { for fixed in [false, true] {
        let alignment = Alignment(horizontal: rtl ? .trailing : .leading, vertical: .top)
        let view = Color.clear.frame(width: 200, height: 100)
            .bgImage(source, size: .points(width: 40, height: 20), attachment: fixed ? .fixed : .scroll)
            .offset(x: rtl ? 25 : -25)
            .frame(width: 100, height: 100, alignment: alignment).clipped().queryViewport()
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        #expect(try pixel(view, x: 5, y: 5) == (fixed ? [255, 0, 0, 255] : [255, 255, 0, 255]))
    } }
}

@MainActor @Test func fixedBackgroundPercentagesUseTheViewportSize() throws {
    let source = try stripeImage()
    for fixed in [false, true] {
        let view = Color.clear.frame(width: 200, height: 100)
            .bgImage(source, size: .fraction(width: 1, height: 1), repeat: .noRepeat,
                     attachment: fixed ? .fixed : .scroll)
            .frame(width: 100, height: 100, alignment: .topLeading).clipped().queryViewport()
        #expect(try pixel(view, x: 35, y: 5) == (fixed ? [0, 255, 0, 255] : [255, 0, 0, 255]))
    }
}
#endif

#if os(macOS)
@MainActor @Test func fixedBackgroundSpaceAndRoundUseViewportTiling() throws {
    let source = try stripeImage()
    for repetition in [TW.BackgroundAxisRepeat.space, .round] {
        for offset in [CGFloat.zero, -25] {
            let view = Color.clear.frame(width: 200, height: 100)
                .bgImage(source, size: .points(width: 16, height: 16), repeatX: repetition, repeatY: .noRepeat, attachment: .fixed)
                .offset(x: offset).frame(width: 100, height: 100, alignment: .topLeading).clipped().queryViewport()
            #expect(try pixel(view, x: 5, y: 5) == [0, 255, 0, 255])
        }
    }
}
#endif
