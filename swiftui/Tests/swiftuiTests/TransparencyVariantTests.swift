import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor struct TransparencyVariantTests {
    @Test func transparencyVariantsFollowTheNativeEnvironmentAndRemainComplements() throws {
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let reduce = ImageRenderer(content: Color.red.frame(width: 8, height: 8)
            .transparencyReduce { view, active in view.opacity(active ? 1 : 0.25) })
        let safe = ImageRenderer(content: Color.red.frame(width: 8, height: 8)
            .transparencySafe { view, active in view.opacity(active ? 1 : 0.25) })
        let reducedImage = NSBitmapImageRep(cgImage: try #require(reduce.cgImage))
        let safeImage = NSBitmapImageRep(cgImage: try #require(safe.cgImage))
        let reducedAlpha = try #require(reducedImage.colorAt(x: 4, y: 4)).alphaComponent
        let safeAlpha = try #require(safeImage.colorAt(x: 4, y: 4)).alphaComponent
        #expect(abs(reducedAlpha - (reduced ? 1 : 0.25)) < 0.01)
        #expect(abs(safeAlpha - (reduced ? 0.25 : 1)) < 0.01)
    }
}
#endif
