#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import swiftui

@MainActor @Test func contrastLessRequiresAnAppPreferenceAndRespectsSystemContrast() throws {
    let increased = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    let content = Color.red.frame(width: 8, height: 8)
        .contrastLess { view, active in view.opacity(active ? 1 : 0) }
    let more = Color.red.frame(width: 8, height: 8)
        .contrastMore { view, active in view.opacity(active ? 1 : 0) }

    func alpha(_ view: some View) throws -> CGFloat {
        let image = try #require(ImageRenderer(content: view).cgImage)
        return try #require(NSBitmapImageRep(cgImage: image).colorAt(x: 4, y: 4)).alphaComponent
    }

    #expect(try alpha(content) == 0)
    #expect(try alpha(content.reducedContrastPreference()) == (increased ? 0 : 1))
    #expect(try alpha(content.reducedContrastPreference(false).reducedContrastPreference()) == 0)
    #expect(try alpha(more.reducedContrastPreference()) == (increased ? 1 : 0))
}
#endif
