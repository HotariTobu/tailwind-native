import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor @Test func opacityClampsFinitePercentagesAndCompositesTheWholeGroup() throws {
    for percent in [-Double.greatestFiniteMagnitude, -1, 0, 25, 50, 100, 101, Double.greatestFiniteMagnitude] {
        let group = ZStack {
            Rectangle().fill(.red).frame(width: 30, height: 30).offset(x: -5)
            Rectangle().fill(.blue).frame(width: 30, height: 30).offset(x: 5)
        }.frame(width: 40, height: 30)
        let actual = try #require(ImageRenderer(content:
            group.opacityPercent(percent).background(.white)).cgImage)
        let expected = try #require(ImageRenderer(content:
            group.opacity(min(1, max(0, percent / 100))).background(.white)).cgImage)
        #expect(actual.width == expected.width && actual.height == expected.height)
        #expect(Array(try #require(actual.dataProvider?.data) as Data) ==
            Array(try #require(expected.dataProvider?.data) as Data))
    }
}
#endif
