#if os(macOS)
import AppKit
import Testing
@testable import swiftui

struct NativeParagraphTestMetrics {
    let alignment: NSTextAlignment
    let direction: NSWritingDirection
    // Typographic used bounds, not the available full-width line fragment.
    let lineRects: [CGRect]
    let glyphLocations: [CGPoint]
    let characterRanges: [NSRange]
}

/// Read each existing native engine without requesting TextKit 1 from a rich
/// TextKit 2 reference. All coordinates are in the same text-container space.
@MainActor func nativeParagraphTestMetrics(_ text: NSTextView) throws -> NativeParagraphTestMetrics {
    let modern = text.textLayoutManager
    let container = try #require(text.textContainer)
    container.lineFragmentPadding = 0
    text.textContainerInset = .zero
    var lines: [CGRect] = [], glyphs: [CGPoint] = [], characters: [NSRange] = []
    let storage: NSTextStorage
    if let manager = modern {
        let content = try #require(manager.textContentManager as? NSTextContentStorage)
        storage = try #require(content.textStorage)
        manager.ensureLayout(for: content.documentRange)
        manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
            guard let element = fragment.textElement, let range = element.elementRange else { return false }
            let start = content.offset(from: content.documentRange.location, to: range.location)
            for line in fragment.textLineFragments where line.characterRange.length > 0 {
                let rect = line.typographicBounds.offsetBy(dx: fragment.layoutFragmentFrame.minX,
                                                          dy: fragment.layoutFragmentFrame.minY)
                lines.append(rect)
                glyphs.append(CGPoint(x: rect.minX + line.glyphOrigin.x, y: rect.minY + line.glyphOrigin.y))
                characters.append(NSRange(location: start + line.characterRange.location, length: line.characterRange.length))
            }
            return true
        }
        try #require(text.textLayoutManager === manager, "Metric inspection must retain the original TextKit 2 engine")
    } else {
        try #require(text is TWNativeParagraphTextView, "An independent rich native reference must retain TextKit 2")
        storage = try #require(text.textStorage)
        let manager = try #require(text.layoutManager)
        manager.ensureLayout(for: container)
        manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { rect, used, _, range, _ in
            let glyph = manager.location(forGlyphAt: range.location)
            lines.append(used)
            glyphs.append(CGPoint(x: rect.minX + glyph.x, y: rect.minY + glyph.y))
            characters.append(manager.characterRange(forGlyphRange: range, actualGlyphRange: nil))
        }
    }
    let paragraph = try #require(storage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
    return NativeParagraphTestMetrics(alignment: paragraph.alignment, direction: paragraph.baseWritingDirection,
        lineRects: lines, glyphLocations: glyphs, characterRanges: characters)
}
#endif
