import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor @Test func fractionalSizingPreservesTheNativeProposalAcrossAnOrthogonalBoundary() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let parent: CGFloat = 200
    let fraction: CGFloat = 0.5
    let capped = min(parent * fraction, 64)
    let free = parent * fraction

    func viewport<V: View>(_ view: V, _ direction: LayoutDirection, sibling: Bool) -> some View {
        view.frame(width: parent, height: parent, alignment: .topLeading)
            .overlay(alignment: .bottomTrailing) {
                if sibling { blue.frame(width: 12, height: 10) }
            }
            .background(.white)
            .environment(\.layoutDirection, direction)
    }

    func redBounds(_ image: CGImage, bytes: Data) throws -> CGRect {
        var minX = image.width, minY = image.height, maxX = -1, maxY = -1
        for y in 0..<image.height { for x in 0..<image.width {
            let offset = y * image.bytesPerRow + x * 4
            if bytes[offset] == 255 && bytes[offset + 1] == 0 && bytes[offset + 2] == 0 && bytes[offset + 3] == 255 {
                minX = min(minX, x); minY = min(minY, y)
                maxX = max(maxX, x); maxY = max(maxY, y)
            }
        }}
        try #require(maxX >= minX && maxY >= minY, "Native solid red paint must be present")
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    func verify<V: View>(_ label: String, _ view: V, width: CGFloat, height: CGFloat,
                        direction: LayoutDirection, sibling: Bool = false) throws {
        let native = try renderedImage(viewport(red.frame(width: width, height: height), direction, sibling: sibling))
        let actual = try renderedImage(viewport(view, direction, sibling: sibling))
        let expected = try #require(native.dataProvider?.data) as Data
        let pixels = try #require(actual.dataProvider?.data) as Data
        let nativeBounds = try redBounds(native, bytes: expected)
        let actualBounds = try redBounds(actual, bytes: pixels)
        #expect(nativeBounds.size == CGSize(width: width, height: height))
        #expect(actual.width == native.width && actual.height == native.height)
        let same = pixels == expected
        print("FRACTION_NATIVE_BOUNDARY \(direction) \(label) actual=\(actualBounds) native=\(nativeBounds) exact=\(same)")
        #expect(same, "\(direction) \(label): \(actualBounds) vs native \(nativeBounds)")
    }

    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let maxWidth = red.wFraction(0.5).maxW(16)
        let reversedWidth = red.maxW(16).wFraction(0.5)
        try verify("width direct", maxWidth.h(2), width: capped, height: 8, direction: direction)
        try verify("width direct reversed", reversedWidth.h(2), width: capped, height: 8, direction: direction)
        try verify("width erased native frame", AnyView(maxWidth).frame(height: 8), width: capped, height: 8, direction: direction)
        try verify("width erased utility", AnyView(maxWidth).h(2), width: capped, height: 8, direction: direction)
        try verify("width erased utility reversed + sibling", AnyView(reversedWidth).h(2), width: capped, height: 8, direction: direction, sibling: true)
        try verify("width no maximum direct", red.wFraction(0.5).h(2), width: free, height: 8, direction: direction)
        try verify("width no maximum erased", AnyView(red.wFraction(0.5)).h(2), width: free, height: 8, direction: direction)

        let maxHeight = red.hFraction(0.5).maxH(16)
        let reversedHeight = red.maxH(16).hFraction(0.5)
        try verify("height direct", maxHeight.w(2), width: 8, height: capped, direction: direction)
        try verify("height direct reversed", reversedHeight.w(2), width: 8, height: capped, direction: direction)
        try verify("height erased native frame", AnyView(maxHeight).frame(width: 8), width: 8, height: capped, direction: direction)
        try verify("height erased utility", AnyView(maxHeight).w(2), width: 8, height: capped, direction: direction)
        try verify("height erased utility reversed + sibling", AnyView(reversedHeight).w(2), width: 8, height: capped, direction: direction, sibling: true)
        try verify("height no maximum direct", red.hFraction(0.5).w(2), width: 8, height: free, direction: direction)
        try verify("height no maximum erased", AnyView(red.hFraction(0.5)).w(2), width: 8, height: free, direction: direction)
    }
}
#endif
