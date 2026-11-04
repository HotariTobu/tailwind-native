import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor @Test func maxContentWidthOverridesFixedAndFractionalWidthsAndHonorsBounds() throws {
    let text = Text("alpha beta gamma delta").font(.system(size: 20))
    let ideal = try #require(ImageRenderer(content: text).cgImage)
    let views = [AnyView(text.wMax()), AnyView(text.w(5).wMax()), AnyView(text.wFraction(0.25).wMax()), AnyView(text.wMax().hMax())]
    for view in views {
        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(width: 40, height: 8)
        let image = try #require(renderer.cgImage)
        #expect(image.width == ideal.width)
    }
    let reference = try #require(ImageRenderer(content: text.frame(width: 80)).cgImage)
    for view in [AnyView(text.wMax().w(20)), AnyView(text.wMax().maxW(20)), AnyView(text.maxW(20).wMax())] {
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == reference.width && image.height == reference.height)
    }
}

@MainActor @Test func maxContentHeightUsesTheFullWrappedNativeText() throws {
    let text = Text("alpha beta gamma delta").font(.system(size: 20))
    let reference = try #require(ImageRenderer(content: text.frame(width: 80)).cgImage)
    let views = [AnyView(text.w(20).hMax()), AnyView(text.h(2).w(20).hMax()), AnyView(text.hFraction(0.25).w(20).hMax())]
    for view in views {
        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(width: 80, height: 8)
        let image = try #require(renderer.cgImage)
        #expect(image.width == reference.width && image.height == reference.height)
    }
    let fixed = try #require(ImageRenderer(content: text.w(20).hMax().h(2)).cgImage)
    #expect(fixed.height == 8)
}

@MainActor @Test func maxContentSizingAcceptsFlexAllocationWithoutReplacingNativeText() throws {
    let text = Text("alpha beta gamma delta").font(.system(size: 20))
    let reference = try #require(ImageRenderer(content: text.frame(width: 80)).cgImage)
    let image = try #require(ImageRenderer(content: TWFlex(items: .start) {
        text.wMax().hMax()
    }.frame(width: 80)).cgImage)
    #expect(image.width == reference.width && image.height == reference.height)
}
@MainActor @Test func maxContentSizingPreventsGridStretch() throws {
    let text = Text("alpha beta gamma delta").font(.system(size: 20))
    let ideal = try #require(ImageRenderer(content: text).cgImage)
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let white = Color(.sRGB, red: 1, green: 1, blue: 1)
    let view = TWGridLayout(columns: [.points(260)], rows: [.points(100)]) {
        text.wMax().hMax().bg(red).gridItem(stretchWidth: true, stretchHeight: true)
    }.background(white)
    let image = try #require(ImageRenderer(content: view).cgImage)
    try #require(ideal.width + 3 < image.width && ideal.height + 3 < image.height)
    #expect(try pixel(image: image, x: 1, y: 1) == [255, 0, 0, 255])
    #expect(try pixel(image: image, x: ideal.width + 2, y: 1) == [255, 255, 255, 255])
    #expect(try pixel(image: image, x: 1, y: ideal.height + 2) == [255, 255, 255, 255])
}
#endif
