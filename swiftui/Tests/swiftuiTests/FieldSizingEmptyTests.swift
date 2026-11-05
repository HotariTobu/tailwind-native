import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@ViewBuilder @MainActor private func emptySizedField(_ mode: String) -> some View {
    switch mode {
    case "fixed": EmptyView().fieldSizingFixed()
    case "content": EmptyView().fieldSizingContent()
    default: EmptyView().fieldSizingContent(false)
    }
}

@MainActor @Test(arguments: ["fixed", "content", "inactive"])
func fieldSizingEmptyDoesNotCreateAStackSlot(_ mode: String) throws {
    let native = ImageRenderer(content: HStack(spacing: 9) {
        Color.red.frame(width: 20, height: 10)
        EmptyView()
        Color.blue.frame(width: 20, height: 10)
    })
    let original = try #require(native.cgImage)
    try #require(original.width == 49 && original.height == 10)
    let renderer = ImageRenderer(content: HStack(spacing: 9) {
        Color.red.frame(width: 20, height: 10)
        emptySizedField(mode)
        Color.blue.frame(width: 20, height: 10)
    })
    let image = try #require(renderer.cgImage)
    #expect(image.width == original.width)
    #expect(image.height == original.height)
    #expect(ImageRenderer(content: emptySizedField(mode)).cgImage == nil)
}
#endif
