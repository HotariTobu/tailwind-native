import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor @Test func physicalTransformsKeepTheirDirectionAndOriginInRTL() throws {
    let source = Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 40, height: 30)
    let transforms: [AnyView] = [
        AnyView(source.rotate(30, origin: .topLeading)),
        AnyView(source.scaleX(50, origin: .topLeading)),
        AnyView(source.skewX(30, origin: .topLeading)),
        AnyView(source.skewY(30, origin: .topLeading)),
        AnyView(source.rotateX(45, perspective: 100, origin: .topLeading)),
        AnyView(source.rotateY(45, perspective: 100, origin: .topLeading))
    ]
    for (index, transformed) in transforms.enumerated() {
        let scene = transformed.padding(30).background(.white)
        let ltr = try #require(ImageRenderer(content: scene.environment(\.layoutDirection, .leftToRight)).cgImage)
        let rtl = try #require(ImageRenderer(content: scene.environment(\.layoutDirection, .rightToLeft)).cgImage)
        #expect(ltr.width == rtl.width && ltr.height == rtl.height)
        var differences = 0
        for y in stride(from: 2, to: ltr.height, by: 4) {
            for x in stride(from: 2, to: ltr.width, by: 4) {
                if try pixel(image: ltr, x: x, y: y) != pixel(image: rtl, x: x, y: y) { differences += 1 }
            }
        }
        #expect(differences == 0, "Transform \(index) changed physical direction in RTL")
    }
}
#endif
