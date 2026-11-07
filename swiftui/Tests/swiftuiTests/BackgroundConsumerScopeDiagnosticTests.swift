#if os(macOS)
import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import swiftui

@MainActor struct BackgroundConsumerScopeDiagnosticTests {
    @Test func backgroundConsumerScopeRastersExposeBothPaintOwners() throws {
        let leaf = Color.clear.frame(width: 48, height: 40)
        let rounded = leaf.roundedS(12.0)
            .transformEnvironment(\.layoutDirection) { $0 = .rightToLeft }
        let shape = UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0,
            bottomTrailingRadius: 12, topTrailingRadius: 12, style: .circular)
        let inner = leaf.background(shape.fill(.black))

        func render<V: View>(_ view: V) throws -> CGImage {
            try renderedImage(view.environment(\.layoutDirection, .leftToRight))
        }
        func bytes(_ image: CGImage) throws -> Data {
            try #require(image.dataProvider?.data) as Data
        }
        func compare(_ label: String, actual: CGImage, reference: CGImage, collapsed: CGImage) throws {
            let actualBytes = try bytes(actual), expectedBytes = try bytes(reference), collapsedBytes = try bytes(collapsed)
            try #require(actual.width == reference.width && actual.height == reference.height)
            try #require(collapsed.width == reference.width && collapsed.height == reference.height)
            let samples = [(0, actual.height / 2), (actual.width / 2, actual.height / 2), (0, 0), (actual.width - 1, 0)]
            print("BACKGROUND_CONSUMER_SCOPE", label, "size", actual.width, actual.height,
                "expectedMatch", actualBytes == expectedBytes, "collapsedMatch", actualBytes == collapsedBytes)
            for (x, y) in samples {
                print("BACKGROUND_CONSUMER_PIXEL", label, x, y, "actual", try pixel(image: actual, x: x, y: y),
                    "native", try pixel(image: reference, x: x, y: y), "collapsed", try pixel(image: collapsed, x: x, y: y))
            }
            #expect(actualBytes == expectedBytes)
        }

        let nativePadding = try render(inner.padding(4).background(shape.fill(.blue)))
        let nativeBlue = try pixel(image: render(leaf.background(Color.blue)), x: 24, y: 20)
        #expect(nativeBlue[3] == 255 && nativeBlue[2] > nativeBlue[1] && nativeBlue[1] >= nativeBlue[0])
        #expect(try pixel(image: nativePadding, x: 0, y: 24) == nativeBlue)
        #expect(try pixel(image: nativePadding, x: 28, y: 24) == [0, 0, 0, 255])
        try compare("explicit-native-padding",
            actual: render(rounded.bg(.black).padding(4).bg(Color.blue)),
            reference: nativePadding,
            collapsed: render(leaf.background(shape.fill(.blue)).padding(4)))

        try compare("padding-with-outer-native-direction-transform",
            actual: render(rounded.bg(.black).padding(4)
                .transformEnvironment(\.layoutDirection) { $0 = .leftToRight }.bg(Color.blue)),
            reference: nativePadding,
            collapsed: render(leaf.background(shape.fill(.blue)).padding(4)))

        let nativeFrame = try render(inner.frame(width: 56, height: 48).background(shape.fill(.blue)))
        try compare("explicit-native-frame",
            actual: render(rounded.bg(.black).frame(width: 56, height: 48).bg(Color.blue)),
            reference: nativeFrame,
            collapsed: render(leaf.background(shape.fill(.blue)).frame(width: 56, height: 48)))

        let signedInsets = EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: -4)
        try compare("native-padding-with-canceling-insets",
            actual: render(rounded.bg(.black).padding(signedInsets).bg(Color.blue)),
            reference: render(inner.padding(signedInsets).background(shape.fill(.blue))),
            collapsed: render(leaf.background(shape.fill(.blue)).padding(signedInsets)))

        let finalColor = Color.blue.opacity(0.5)
        let onePaint = try render(leaf.background(shape.fill(finalColor)))
        let nativeLayers = try render(inner.background(shape.fill(finalColor)))
        #expect(try bytes(onePaint) != bytes(nativeLayers))
        try compare("direct-tailwind-repeated-background",
            actual: render(rounded.bg(.black).bg(finalColor)),
            reference: onePaint, collapsed: nativeLayers)

        try compare("identity-native-padding-reduces-backgrounds",
            actual: render(rounded.bg(.black).padding(0).bg(finalColor)),
            reference: onePaint, collapsed: nativeLayers)

        let outerColor = Color.green.opacity(0.5)
        let nested = try render(rounded.bg(.black).padding(4).bg(Color.blue).padding(4)
            .bg(Color.red).bg(outerColor))
        let nativeNested = try render(inner.padding(4).background(shape.fill(.blue)).padding(4)
            .background(shape.fill(outerColor)))
        #expect(try bytes(nested) == bytes(nativeNested))
    }
}
#endif
