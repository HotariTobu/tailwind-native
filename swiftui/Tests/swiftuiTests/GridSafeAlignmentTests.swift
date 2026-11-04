import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor @Test func gridItemSafeAxesPreserveFittingAlignmentAndLogicalStartInRTL() throws {
    for rtl in [false, true] {
        for end in [false, true] {
            for safeX in [false, true] {
                for safeY in [false, true] {
                    for size in [40, 120] {
                        let view = TWGridLayout(columns: [.points(Double(size))], rows: [.points(Double(size))]) {
                            Color.red.w(20).h(20).gridItem(alignment: end ? .bottomTrailing : .center,
                                justifySafe: safeX, alignSafe: safeY)
                        }.frame(width: CGFloat(size), height: CGFloat(size))
                            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight).padding(80)
                        let image = try #require(ImageRenderer(content: view).cgImage)
                        let free = size - 80
                        let wanted = end ? free : free / 2
                        var x = safeX && free < 0 ? 0 : wanted
                        let y = 80 + (safeY && free < 0 ? 0 : wanted)
                        if rtl { x = size - x - 80 }
                        x += 80
                        for coordinate in 0..<(size + 160) {
                            #expect(try pixel(image: image, x: coordinate, y: y + 40)[3] == ((x..<(x + 80)).contains(coordinate) ? 255 : 0))
                            #expect(try pixel(image: image, x: x + 40, y: coordinate)[3] == ((y..<(y + 80)).contains(coordinate) ? 255 : 0))
                        }
                    }
                }
            }
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func unboundedFractionTracksKeepExplicitItemWidthBeyondTheGridEdge() throws {
    let view = TWGridLayout(columns: [.points(20), .fr(0.5)], rows: 1, gapX: 2) {
        Color.red.w(2.5).h(5)
        Color.blue.w(5).h(5)
    }.fixedSize(horizontal: true, vertical: false).frame(height: 20).padding(.trailing, 10)
    let image = try #require(ImageRenderer(content: view).cgImage)
    #expect(image.width == 48 && image.height == 20)
    #expect(try pixel(image: image, x: 27, y: 10)[3] == 0)
    #expect(try pixel(image: image, x: 28, y: 10)[3] == 255)
    #expect(try pixel(image: image, x: 47, y: 10)[3] == 255)
}
#endif
