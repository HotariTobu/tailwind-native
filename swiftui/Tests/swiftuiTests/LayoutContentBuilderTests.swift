import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import Foundation

private struct LayoutBuilderCallerRenderer: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        context.opacity = 0.35
        context.translateBy(x: 5, y: 0)
        for line in layout { context.draw(line) }
    }
}
@MainActor private func layoutBuilderPixels<Content: View>(_ content: Content) throws -> Data {
    let renderer = ImageRenderer(content: content.frame(width: 160, height: 80, alignment: .topLeading).background(.white))
    renderer.scale = 1
    return try #require(renderer.cgImage?.dataProvider?.data) as Data
}

@MainActor @Test func scopedLayoutBuilderPreservesCallerRendererAndSiblingModifiers() throws {
    let plain = Text("Alpha").font(.system(size: 24)).foregroundStyle(.blue)
    let caller = plain.textRenderer(LayoutBuilderCallerRenderer())
    let native = try layoutBuilderPixels(HStack(alignment: .top, spacing: 0) { caller; Color.red.frame(width: 10, height: 12) })
    #expect(native != (try layoutBuilderPixels(HStack(alignment: .top, spacing: 0) { plain; Color.red.frame(width: 10, height: 12) })))
    #expect(try layoutBuilderPixels(TWFlex(items: .start) { caller; Color.red.frame(width: 10, height: 12) }) == native)
    let grid = TWGridLayout(columns: [.auto, .points(10)], rows: [.points(80)])
    let nativeGrid = try layoutBuilderPixels(AnyLayout(grid) { caller; Color.red.frame(width: 10, height: 12) })
    #expect(try layoutBuilderPixels(grid { caller; Color.red.frame(width: 10, height: 12) }) == nativeGrid)
}

@MainActor @Test func scopedLayoutBuilderAcceptsOriginalClosuresAndNativeControlFlowOnce() throws {
    var calls = 0
    let content: () -> Text = { calls += 1; return Text("original").font(.system(size: 24)) }
    let flex = TWFlex(items: .start, content: content)
    #expect(calls == 1)
    _ = try layoutBuilderPixels(flex)
    #expect(calls == 1)
    let grid = TWGridLayout(columns: [.auto], rows: [.points(80)])
    let builtGrid = grid(content: content)
    #expect(calls == 2)
    _ = try layoutBuilderPixels(builtGrid)
    #expect(calls == 2)
    let enabled = true
    let layout = TWFlex(items: .start) {
        if enabled { Color.red.frame(width: 10, height: 12) }
        if enabled { Color.blue.frame(width: 10, height: 12) } else { Color.green.frame(width: 10, height: 12) }
        if #available(macOS 26, *) { Color.yellow.frame(width: 10, height: 12) }
    }
    let native = HStack(alignment: .top, spacing: 0) {
        Color.red.frame(width: 10, height: 12)
        Color.blue.frame(width: 10, height: 12)
        Color.yellow.frame(width: 10, height: 12)
    }
    #expect(try layoutBuilderPixels(layout) == layoutBuilderPixels(native))
}
#endif
