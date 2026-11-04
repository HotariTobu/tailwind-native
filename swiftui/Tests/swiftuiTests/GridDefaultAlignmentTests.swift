import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor @Test func defaultGridContentStretchesAutomaticRowsButKeepsNativeFixedChildHeights() throws {
    for explicitRows in [false, true] {
        let red = Color(.sRGB, red: 1, green: 0, blue: 0)
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
        let layout = explicitRows
            ? TWGridLayout(columns: [.points(80)], rows: [.auto, .auto], gapY: 2)
            : TWGridLayout(columns: [.points(80)], gapY: 2)
        let content = layout {
            red.frame(height: 10)
            blue.frame(height: 20)
        }
        let image = try #require(ImageRenderer(content: content.frame(width: 80, height: 100)).cgImage)
        // 62 free points are shared by the two auto rows: 41 and 51 points, plus an 8-point gap.
        #expect(try pixel(image: image, x: 5, y: 5) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: 5, y: 15)[3] == 0)
        #expect(try pixel(image: image, x: 5, y: 50) == [0, 0, 255, 255])
        #expect(try pixel(image: image, x: 5, y: 75)[3] == 0)
        let intrinsic = try #require(ImageRenderer(content: content.frame(width: 80)).cgImage)
        #expect(intrinsic.height == 38)
    }
}
#endif
