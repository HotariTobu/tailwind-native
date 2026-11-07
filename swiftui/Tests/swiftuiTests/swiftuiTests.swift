import SwiftUI
import Testing
@testable import swiftui

@Test func spacingUsesFourPointsPerUnit() {
    #expect(TW.spacing(0) == 0)
    #expect(TW.spacing(0.5) == 2)
    #expect(TW.spacing(4) == 16)
    #expect(TW.spacing(96) == 384)
}
@Test func defaultTokensMatchTailwind() {
    #expect(TW.Radius.sm.rawValue == 4)
    #expect(TW.Radius.lg.rawValue == 8)
    #expect(TW.TextSize.base.rawValue == 16)
    #expect(TW.TextSize.xxxl.rawValue == 30)
}
@MainActor @Test func utilityChainsCompile() {
    let content = VStack(alignment: .leading, spacing: TW.spacing(4)) {
        Text("Tailwind Native").text(.xl).font(TW.Weight.bold)
        Button("Continue") {}.preflight().px(4).py(2)
            .bg(.blue).text(.white).rounded(.lg)
    }.p(6).w(80).minH(20).border(.gray, radius: .lg)
        .opacityPercent(90).translateX(-1).variant(true) { view, active in view.rotate(active ? 5 : 0) }
    #expect(String(describing: type(of: content)).contains("ModifiedContent"))
}

#if os(macOS)
import AppKit

@MainActor @Test func spacingAndSizingAffectRenderedBounds() throws {
    let image = try renderedImage(Color.red.w(10).h(5).p(2))
    let native = try renderedImage(Color.red.frame(width: 24, height: 4).padding(8))
    #expect(image.width == 40 && image.height == 20)
    #expect(image.dataProvider?.data == native.dataProvider?.data)
}

@MainActor @Test func rowGapAffectsRenderedBounds() throws {
    let renderer = ImageRenderer(content: HStack(spacing: TW.spacing(3)) {
        Color.red.size(5)
        Color.blue.size(5)
    })
    let image = try #require(renderer.cgImage)
    #expect(image.width == 52)
    #expect(image.height == 20)
}

@MainActor @Test func backgroundUsesGeneratedColor() throws {
    let renderer = ImageRenderer(content: Color.clear.size(5).bg(TW.Palette.blue500))
    let image = try #require(renderer.cgImage)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try #require(CGContext(data: nil, width: image.width, height: image.height,
        bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.clear(CGRect(x: 0, y: 0, width: image.width, height: image.height))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let pixels = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
    let index = (10 * image.width + 10) * 4
    let color = NSColor(srgbRed: Double(pixels[index])/255, green: Double(pixels[index + 1])/255,
                        blue: Double(pixels[index + 2])/255, alpha: 1)
    #expect(abs(color.redComponent - 43.0/255) < 0.01)
    #expect(abs(color.greenComponent - 127.0/255) < 0.01)
    #expect(abs(color.blueComponent - 1) < 0.01)
}
#endif

@Test func breakpointBoundariesAreInclusive() {
    #expect(!TW.Breakpoint.md.matches(width: 767))
    #expect(TW.Breakpoint.md.matches(width: 768))
}

@MainActor @Test func controlsAndVariantsCompile() {
    _ = VStack(alignment: .leading, spacing: 0) {
        TextField("Name", text: .constant(""))
        Button(action: {}) { Text("Save") }.pressed { view, active in view.opacityPercent(active ? 80 : 100) }
            .dark { view, active in view.bg(active ? TW.Palette.slate900 : .clear) }
            .hover { view, active in view.opacityPercent(active ? 80 : 100) }
            .at(.md, width: 800) { view, active in view.p(active ? 8 : 0) }
        Text("Heading").tracking(0.025, size: .xl).underlineText()
            .text(.xl).textCenter().lineClamp(2)
    }.preflight()
}

@Test func childConditionsUseCSSOrdinalsAndComposeWithoutIntegerOverflow() {
    func selected(_ condition: TW.ChildCondition, count: Int = 6) -> [Int] {
        (0..<count).filter { TW.matchesChild(condition, index: $0, count: count) }.map { $0 + 1 }
    }
    #expect(selected(.first) == [1])
    #expect(selected(.last) == [6])
    #expect(selected(.only).isEmpty)
    #expect(selected(.only, count: 1) == [1])
    #expect(selected(.odd) == [1, 3, 5])
    #expect(selected(.even) == [2, 4, 6])
    #expect(selected(.nth(a: 3, b: -1)) == [2, 5])
    #expect(selected(.nth(a: -1, b: 3)) == [1, 2, 3])
    #expect(selected(.nth(a: 0, b: 4)) == [4])
    #expect(selected(.nthLast(a: 2, b: 1)) == [2, 4, 6])
    #expect(selected(.all([.odd, .not(.first)])) == [3, 5])
    #expect(selected(.any([.first, .last])) == [1, 6])
    #expect(TW.matchesChild(.nth(a: Int.max, b: Int.min), index: Int.max - 2, count: Int.max))
    #expect(TW.matchesChild(.nth(a: Int.min, b: Int.max), index: Int.max - 1, count: Int.max))
}
