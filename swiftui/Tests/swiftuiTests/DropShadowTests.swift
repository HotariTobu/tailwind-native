import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor @Test func dropShadowFollowsAlphaHolesAndUsesPhysicalOffsets() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    for rtl in [false, true] {
        let view = HStack(spacing: 10) { red.frame(width: 10, height: 10); red.frame(width: 10, height: 10) }
            .dropShadow(color: blue, x: 40).padding(10)
            .frame(width: 100, height: 40, alignment: rtl ? .topTrailing : .topLeading).background(.white)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        #expect(try pixel(view, x: 15, y: 15) == [255, 0, 0, 255])
        #expect(try pixel(view, x: 55, y: 15) == [0, 0, 255, 255])
        #expect(try pixel(view, x: 65, y: 15) == [255, 255, 255, 255])
        #expect(try pixel(view, x: 75, y: 15) == [0, 0, 255, 255])
    }
}

@MainActor @Test func dropShadowBlurUsesGaussianStandardDeviation() throws {
    let view = ZStack(alignment: .topLeading) {
        Color.white.frame(width: 160, height: 120)
        Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 20, height: 80)
            .dropShadow(color: Color(.sRGB, red: 0, green: 0, blue: 1), blur: 4, x: 60).offset(x: 20, y: 20)
    }
    let sample = try pixel(view, x: 104, y: 60)
    #expect(abs(Int(sample[0]) - 222) <= 12)
    #expect(abs(Int(sample[1]) - 222) <= 12)
    #expect(sample[2] == 255)
    #expect(try pixel(view, x: 25, y: 60) == [255, 0, 0, 255])
}
#endif

#if os(macOS)
@MainActor @Test func dropShadowMultipliesAlphaAndChainsFiltersInOrder() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0)
    let translucent = HStack(spacing: 10) {
        red.opacity(0.5).frame(width: 10, height: 10)
        red.opacity(0.5).frame(width: 10, height: 10)
    }.dropShadow(color: blue.opacity(0.5), x: 40).padding(10)
        .frame(width: 100, height: 60, alignment: .topLeading).background(.white)
    let sample = try pixel(translucent, x: 55, y: 15)
    #expect(abs(Int(sample[0]) - 191) <= 2 && abs(Int(sample[1]) - 191) <= 2 && sample[2] == 255)
    let chained = HStack(spacing: 10) { red.frame(width: 10, height: 10); red.frame(width: 10, height: 10) }
        .dropShadow(color: blue, x: 40).dropShadow(color: green, y: 20).padding(10)
        .frame(width: 100, height: 60, alignment: .topLeading).background(.white)
    #expect(try pixel(chained, x: 55, y: 15) == [0, 0, 255, 255])
    #expect(try pixel(chained, x: 55, y: 35) == [0, 255, 0, 255])
    #expect(try pixel(chained, x: 75, y: 35) == [0, 255, 0, 255])
    #expect(try pixel(chained, x: 15, y: 35) == [0, 255, 0, 255])
    #expect(try pixel(chained, x: 65, y: 35) == [255, 255, 255, 255])
}
#endif

#if os(macOS)
@MainActor @Test func overflowingContentCastsDropShadowBackIntoVisibleBounds() throws {
    let view = ZStack(alignment: .topLeading) {
        Color.white.frame(width: 100, height: 60)
        Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 10, height: 10)
            .offset(x: 150, y: 10).dropShadow(color: Color(.sRGB, red: 0, green: 0, blue: 1), x: -100)
    }
    #expect(try pixel(view, x: 55, y: 15) == [0, 0, 255, 255])
    #expect(try pixel(view, x: 45, y: 15) == [255, 255, 255, 255])
}
#endif
