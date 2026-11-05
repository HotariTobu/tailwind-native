#if os(macOS)
import AppKit
import Combine
import SwiftUI
import Testing
@testable import swiftui

private struct ParagraphEnvironmentReference: View {
    @State var value = AttributedString("one\ntwo\nthree")
    let alignment: TextAlignment
    let height: AttributedString.LineHeight?
    let direction: LayoutDirection
    var body: some View {
        TextEditor(text: $value).font(.system(size: 24))
            .multilineTextAlignment(strategy: .layoutBased).multilineTextAlignment(alignment)
            .lineHeight(height).environment(\.layoutDirection, direction)
            .frame(width: 240, height: 240)
    }
}
@MainActor private func paragraphEnvironmentViews(_ root: NSView) -> [NSView] {
    [root] + root.subviews.flatMap(paragraphEnvironmentViews)
}
@MainActor private func paragraphEnvironmentSettle(_ host: NSView) async throws {
    host.layoutSubtreeIfNeeded()
    try await Task.sleep(for: .milliseconds(25))
    host.layoutSubtreeIfNeeded()
}
private struct ParagraphEnvironmentMetrics {
    let alignment: NSTextAlignment
    let direction: NSWritingDirection
    let lineRects: [CGRect]
    let glyphLocations: [CGPoint]
}
@MainActor private func paragraphEnvironmentMetrics(_ text: NSTextView) throws -> ParagraphEnvironmentMetrics {
    let storage = try #require(text.textStorage)
    let paragraph = try #require(storage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
    let manager = try #require(text.layoutManager)
    let container = try #require(text.textContainer)
    // Normalize only native text-container padding, not paragraph metrics or glyph positions.
    container.lineFragmentPadding = 0
    text.textContainerInset = .zero
    manager.ensureLayout(for: container)
    var lines: [CGRect] = [], glyphs: [CGPoint] = []
    manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { rect, _, _, range, _ in
        lines.append(rect)
        glyphs.append(manager.location(forGlyphAt: range.location))
    }
    return ParagraphEnvironmentMetrics(alignment: paragraph.alignment, direction: paragraph.baseWritingDirection,
        lineRects: lines, glyphLocations: glyphs)
}

@MainActor @Test func nativeParagraphDefaultsMatchIndependentNativeAlignmentAndLineHeight() async throws {
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for alignment in [TextAlignment.leading, .center, .trailing] {
            for height: AttributedString.LineHeight? in [nil, .exact(points: 64), .multiple(factor: 1.5)] {
                let content = TW.columns(NSAttributedString(string: "one\ntwo\nthree"), count: 1, columnGap: 0, fill: .auto)
                    .font(.system(size: 24)).multilineTextAlignment(strategy: .layoutBased)
                    .multilineTextAlignment(alignment).lineHeight(height)
                    .environment(\.layoutDirection, direction).frame(width: 240, height: 240)
                let host = NSHostingView(rootView: content)
                host.frame = CGRect(x: 0, y: 0, width: 240, height: 240)
                try await paragraphEnvironmentSettle(host)
                let native = try #require(paragraphEnvironmentViews(host).compactMap { $0 as? TWNativeParagraphColumnsView }.first)
                let text = try #require(native.textViews.first)
                let actual = try paragraphEnvironmentMetrics(text)
                let reference = NSHostingView(rootView: ParagraphEnvironmentReference(alignment: alignment, height: height, direction: direction))
                reference.frame = host.frame
                try await paragraphEnvironmentSettle(reference)
                let referenceText = try #require(paragraphEnvironmentViews(reference).compactMap { $0 as? NSTextView }.first)
                let expected = try paragraphEnvironmentMetrics(referenceText)
                #expect(actual.alignment == expected.alignment)
                #expect(actual.direction == expected.direction)
                #expect(actual.lineRects.count == 3 && expected.lineRects.count == 3)
                for (line, target) in zip(actual.lineRects, expected.lineRects) {
                    #expect(abs(line.minY - target.minY) < 0.001)
                    #expect(abs(line.height - target.height) < 0.001)
                }
                for (glyph, target) in zip(actual.glyphLocations, expected.glyphLocations) {
                    #expect(abs(glyph.x - target.x) < 0.001)
                    #expect(abs(glyph.y - target.y) < 0.001)
                }
            }
        }
    }
}

@MainActor @Test func nativeParagraphDefaultsPreserveExplicitNativeParagraphAndRuns() throws {
    let font = NSFont.systemFont(ofSize: 24)
    let style = NSMutableParagraphStyle()
    style.alignment = .right
    style.minimumLineHeight = 41
    style.maximumLineHeight = 41
    style.firstLineHeadIndent = 7
    style.hyphenationFactor = 0.7
    let source = NSMutableAttributedString(string: "explicit\ninherited")
    let explicit = NSRange(location: 0, length: 9)
    source.addAttributes([.paragraphStyle: style, .font: NSFont.boldSystemFont(ofSize: 32), .foregroundColor: NSColor.red], range: explicit)
    let original = NSAttributedString(attributedString: source)
    let defaults = try #require(TWNativeParagraphDefaults().resolve(font: font, height: .exact(points: 64), alignment: .center, direction: .rightToLeft))
    let result = twNativeParagraphSource(source, font: font, foreground: .blue, paragraph: defaults)
    #expect(source.isEqual(to: original))
    #expect((result.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.isEqual(style) == true)
    #expect((result.attribute(.font, at: 0, effectiveRange: nil) as? NSFont) == NSFont.boldSystemFont(ofSize: 32))
    #expect((result.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor) == .red)
    #expect((result.attribute(.paragraphStyle, at: 9, effectiveRange: nil) as? NSParagraphStyle)?.isEqual(defaults) == true)
    #expect((result.attribute(.font, at: 9, effectiveRange: nil) as? NSFont) == font)
    #expect((result.attribute(.foregroundColor, at: 9, effectiveRange: nil) as? NSColor) == .blue)
}
@MainActor @Test func nativeParagraphInheritsPreflightLeadingAndPublicOverrides() async throws {
    for override in [false, true] {
        let content = Group {
            if override {
                TW.columns(NSAttributedString(string: "one\ntwo\nthree"), count: 1, columnGap: 0, fill: .auto)
                    .textCenter().leading(16)
            } else {
                TW.columns(NSAttributedString(string: "one\ntwo\nthree"), count: 1, columnGap: 0, fill: .auto).textCenter()
            }
        }.preflight().font(.system(size: 24)).frame(width: 240, height: 240)
        let host = NSHostingView(rootView: content)
        host.frame = CGRect(x: 0, y: 0, width: 240, height: 240)
        try await paragraphEnvironmentSettle(host)
        let native = try #require(paragraphEnvironmentViews(host).compactMap { $0 as? TWNativeParagraphColumnsView }.first)
        let text = try #require(native.textViews.first)
        let actual = try paragraphEnvironmentMetrics(text)
        let reference = NSHostingView(rootView: ParagraphEnvironmentReference(alignment: .center,
            height: .exact(points: override ? 64 : 36), direction: .leftToRight))
        reference.frame = host.frame
        try await paragraphEnvironmentSettle(reference)
        let referenceText = try #require(paragraphEnvironmentViews(reference).compactMap { $0 as? NSTextView }.first)
        let expected = try paragraphEnvironmentMetrics(referenceText)
        #expect(actual.alignment == expected.alignment)
        #expect(actual.lineRects == expected.lineRects)
        #expect(actual.glyphLocations == expected.glyphLocations)
        #expect(host.window == nil && reference.window == nil)
    }
}
@MainActor private final class ParagraphEnvironmentState: ObservableObject {
    @Published var alignment = TextAlignment.leading
    @Published var height: AttributedString.LineHeight?
    @Published var direction = LayoutDirection.leftToRight
}
private struct UpdatingParagraphEnvironment: View {
    @ObservedObject var state: ParagraphEnvironmentState
    var body: some View {
        TW.columns(NSAttributedString(string: "one\ntwo\nthree"), count: 1, columnGap: 0, fill: .auto)
            .font(.system(size: 24)).multilineTextAlignment(state.alignment).lineHeight(state.height)
            .environment(\.layoutDirection, state.direction).frame(width: 240, height: 240)
    }
}
@MainActor @Test func nativeParagraphEnvironmentUpdatesKeepOriginalTextViewAndSelection() async throws {
    let state = ParagraphEnvironmentState()
    let host = NSHostingView(rootView: UpdatingParagraphEnvironment(state: state))
    host.frame = CGRect(x: 0, y: 0, width: 240, height: 240)
    try await paragraphEnvironmentSettle(host)
    let native = try #require(paragraphEnvironmentViews(host).compactMap { $0 as? TWNativeParagraphColumnsView }.first)
    let text = try #require(native.textViews.first)
    let selection = NSRange(location: 2, length: 3)
    text.setSelectedRange(selection)
    for (alignment, height, direction): (TextAlignment, AttributedString.LineHeight?, LayoutDirection) in [
        (.center, .exact(points: 64), .leftToRight),
        (.trailing, .multiple(factor: 1.5), .rightToLeft),
        (.leading, nil, .leftToRight),
    ] {
        state.alignment = alignment; state.height = height; state.direction = direction
        try await paragraphEnvironmentSettle(host)
        #expect(paragraphEnvironmentViews(host).contains { $0 === native })
        #expect(native.textViews.first === text)
        #expect(text.selectedRange() == selection)
        #expect(text.string == "one\ntwo\nthree")
        let actual = try paragraphEnvironmentMetrics(text)
        let reference = NSHostingView(rootView: ParagraphEnvironmentReference(alignment: alignment, height: height, direction: direction))
        reference.frame = host.frame
        try await paragraphEnvironmentSettle(reference)
        let referenceText = try #require(paragraphEnvironmentViews(reference).compactMap { $0 as? NSTextView }.first)
        let expected = try paragraphEnvironmentMetrics(referenceText)
        #expect(actual.alignment == expected.alignment)
        #expect(actual.lineRects == expected.lineRects)
        #expect(actual.glyphLocations == expected.glyphLocations)
    }
}
#endif
