import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import Synchronization

@MainActor @Test func luminanceMaskCapturesItsOriginalSourceOnceAndRetainsAlpha() throws {
    let source = Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 40, height: 40)
    let color = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 0.5)
    func capture(_ mode: TW.MaskMode) throws -> (alpha: UInt8, count: Int) {
        let calls = Mutex(0)
        let image = try renderedImage(source.maskLayers([TW.MaskLayer(mode: mode) { context, size in
            calls.withLock { $0 += 1 }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(color))
        }]))
        return (try pixel(image: image, x: 20, y: 20)[3], calls.withLock { $0 })
    }
    let nativeAlpha = try capture(.alpha)
    let luminance = try capture(.luminance)
    try #require(nativeAlpha.count > 0 && nativeAlpha.alpha == 128)
    #expect(luminance.count == nativeAlpha.count)
    #expect(luminance.alpha == 27)
}

#endif
