#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import swiftui

@MainActor @Test func paragraphModernGeometryOnlyMarksInheritedLineHeight() throws {
    let font = NSFont.systemFont(ofSize: 24)
    let inherited = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: .exact(points: 64)))
    let explicit = NSMutableParagraphStyle()
    explicit.lineHeightMultiple = 1.5
    let source = NSMutableAttributedString(string: "inherited\nexplicit")
    source.addAttribute(.paragraphStyle, value: explicit, range: NSRange(location: 10, length: 8))
    let resolved = twNativeParagraphSource(source, font: font, foreground: .black,
        paragraph: inherited, modernLineHeight: true)
    #expect(resolved.attribute(.twNativeModernLineHeight, at: 0, effectiveRange: nil) as? Bool == true)
    #expect(resolved.attribute(.twNativeModernLineHeight, at: 10, effectiveRange: nil) == nil)
    #expect((resolved.attribute(.paragraphStyle, at: 10, effectiveRange: nil) as? NSParagraphStyle) == explicit)
    let ordinary = twNativeParagraphSource(NSAttributedString(string: "ordinary"), font: font,
        foreground: .black, paragraph: .default)
    #expect(ordinary.attribute(.twNativeModernLineHeight, at: 0, effectiveRange: nil) == nil)
}

@MainActor @Test func paragraphLinkedGeometryMatchesModernNativeLineMetrics() throws {
    let font = NSFont.systemFont(ofSize: 24)
    for height in [AttributedString.LineHeight.exact(points: 64), .multiple(factor: 1.5)] {
        let rule = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: height))
        let source = NSMutableAttributedString(string: "A😀日本語 alpha beta gamma\nsecond",
            attributes: [.font: font, .paragraphStyle: rule, .twNativeModernLineHeight: true])
        source.addAttribute(.font, value: NSFont.systemFont(ofSize: 60), range: NSRange(location: 0, length: 1))
        let content = NSTextContentStorage(), modern = NSTextLayoutManager()
        content.addTextLayoutManager(modern)
        let box = NSTextContainer(size: CGSize(width: 180, height: 1000))
        box.lineFragmentPadding = 0
        modern.textContainer = box
        content.textStorage?.setAttributedString(source)
        modern.ensureLayout(for: content.documentRange)
        var expected: [Int: (CGFloat, CGFloat)] = [:]
        modern.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
            let element = fragment.textElement!
            let start = content.offset(from: content.documentRange.location, to: element.elementRange!.location)
            for line in fragment.textLineFragments where line.characterRange.length > 0 {
                expected[start + line.characterRange.location] = (line.typographicBounds.height, line.glyphOrigin.y)
            }
            return true
        }
        #expect(expected.count > 2)
        let storage = NSTextStorage(attributedString: source), linked = NSLayoutManager()
        let geometry = TWNativeParagraphLineGeometry()
        geometry.prepare(source: source, storage: storage, width: 180, padding: 0)
        storage.addLayoutManager(linked)
        linked.typesetter = TWNativeParagraphTypesetter(geometry: geometry)
        linked.delegate = geometry
        let column = NSTextContainer(size: CGSize(width: 180, height: 1000))
        column.lineFragmentPadding = 0
        linked.addTextContainer(column)
        linked.ensureLayout(for: column)
        var visited: Set<Int> = []
        linked.enumerateLineFragments(forGlyphRange: linked.glyphRange(for: column)) { rect, _, _, glyphs, _ in
            let start = linked.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil).location
            guard let reference = expected[start] else { Issue.record("No independent native line at UTF-16 offset \(start)"); return }
            visited.insert(start)
            #expect(abs(rect.height - reference.0) < 0.001)
            #expect(abs(linked.location(forGlyphAt: glyphs.location).y - reference.1) < 0.001)
        }
        #expect(visited == Set(expected.keys))
        #expect(geometry.unmatchedLineStarts.isEmpty)
        let plan = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 180, height: nil),
            count: 1, preferredWidth: nil, gap: 0, fill: .auto)
        let modernHeight = modern.usageBoundsForTextContainer.maxY
        #expect(abs(plan.size.height - modernHeight) < 0.001)
        #expect(plan.columnCount == 1)
    }
}

@MainActor @Test func paragraphModernMultipleFitsExactNativeColumnBoundary() throws {
    let font = NSFont.systemFont(ofSize: 24)
    let rule = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: .multiple(factor: 1.5)))
    let source = NSAttributedString(string: "one\ntwo\nthree",
        attributes: [.font: font, .paragraphStyle: rule, .twNativeModernLineHeight: true])
    let native = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: 240, height: 108))
    native.count = 1
    native.fill = .auto
    native.committedPlan = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 240, height: 108),
        count: 1, preferredWidth: nil, gap: 0, fill: .auto)
    native.update(source: source, font: font)
    native.layout()
    #expect(native.manager.textContainers.count == 1)
    let box = try #require(native.manager.textContainers.first)
    #expect(native.manager.characterRange(forGlyphRange: native.manager.glyphRange(for: box), actualGlyphRange: nil) == NSRange(location: 0, length: source.length))
    #expect(native.manager.usedRect(for: box).maxY == 108)
    let geometry = try #require(native.manager.delegate as? TWNativeParagraphLineGeometry)
    #expect(geometry.unmatchedLines.isEmpty)
}
#endif
