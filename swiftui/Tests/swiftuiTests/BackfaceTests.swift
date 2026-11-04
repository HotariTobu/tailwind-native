import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
private struct BackfaceScene: View {
    let x: Double
    let y: Double
    let mode: TW.Backface
    let kind: Int
    var body: some View {
        let source = Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 40, height: 30)
        Group {
            if kind == 0 { source.rotate3D(x: x, y: y, z: 20, perspective: 100, backface: mode) }
            else if kind == 1 { source.rotateX(x, perspective: 100, backface: mode) }
            else { source.rotateY(y, perspective: 100, backface: mode) }
        }.padding(40).background(.white)
    }
}

@MainActor @Test func backfaceVisibilityUsesTheCombinedSurfaceOrientation() throws {
    for kind in 0...2 { for rtl in [false, true] {
        let renderer = ImageRenderer(content: BackfaceScene(x: 0, y: 0, mode: .hidden, kind: kind)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight))
        for (x, y) in [(0.0, 0.0), (60, 0), (120, 0), (0, 120), (120, 120), (180, 180), (-120, 0), (0, 0)] {
            for mode in TW.Backface.allCases {
                renderer.content = BackfaceScene(x: x, y: y, mode: mode, kind: kind)
                    .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                let image = try #require(renderer.cgImage)
                #expect(image.width == 120 && image.height == 110)
                let ax = kind == 2 ? 0 : x, ay = kind == 1 ? 0 : y
                let visible = mode == .visible || cos(ax * .pi / 180) * cos(ay * .pi / 180) >= 0
                var found = false
                for y in stride(from: 30, to: 80, by: 4) { for x in stride(from: 30, to: 90, by: 4) {
                    let value = try pixel(image: image, x: x, y: y)
                    if value[0] > 200 && value[1] < 128 && value[2] < 128 { found = true }
                } }
                #expect(found == visible, "Kind \(kind), angles \(x),\(y), mode \(mode), RTL \(rtl)")
            }
        }
    } }
}
#endif
