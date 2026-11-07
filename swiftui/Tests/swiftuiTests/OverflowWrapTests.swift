import Foundation
import Testing
@testable import swiftui

@Test func overflowWrapDeclarationsSeparateEmergencyBreaksAndIntrinsicOpportunities() {
    for policy in [TW.OverflowWrap.normal, .breakWord, .anywhere] {
        let enabled = TWOverflowWrapDeclaration(policy: policy, allowsWrapping: true)
        #expect(enabled.permitsEmergencyBreaks == (policy != .normal))
        #expect(enabled.intrinsicWrapping == (policy == .anywhere ? .anywhere : .normal))
        let disabled = TWOverflowWrapDeclaration(policy: policy, allowsWrapping: false)
        #expect(!disabled.permitsEmergencyBreaks && disabled.intrinsicWrapping == .nowrap)
    }
}

#if os(macOS)
import AppKit

@MainActor @Test func anywhereIntrinsicReadsWholeNativeSourceCaretsAndKeepsGraphemes() throws {
    let font = try #require(NSFont(name: "Menlo-Regular", size: 20))
    let source = NSAttributedString(string: "abcdefghijk", attributes: [.font: font])
    let before = NSAttributedString(attributedString: source)
    let anywhere = try #require(twTextAnywhereIntrinsicRecord(source))
    let normal = try #require(twTextIntrinsicMetrics(source, locale: Locale(identifier: "und"), wrapping: .normal, hyphens: .none))
    #expect(anywhere.graphemes.count == 11)
    #expect(anywhere.minimum > 0 && anywhere.minimum < normal.minimum)
    #expect(anywhere.maximum == normal.maximum)
    for text in ["a\u{0301}bc", "👨‍👩‍👧‍👦ab", "العربيةالعربية", "a العربية z"] {
        let rich = NSAttributedString(string: text, attributes: [.font: font])
        let record = try #require(twTextAnywhereIntrinsicRecord(rich))
        var ranges: [NSRange] = []
        text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: .byComposedCharacterSequences) { value, range, _, _ in
            if value != " " { ranges.append(NSRange(range, in: text)) }
        }
        #expect(record.graphemes.map(\.characters) == ranges)
        #expect(record.graphemes.allSatisfy { $0.advance.isFinite && $0.advance >= 0 })
    }
    #expect(source.isEqual(to: before))
}

@MainActor @Test func nativeEmergencyWrappingKeepsWholeWordJoiningAndUnicodeGraphemes() throws {
    for text in ["العربيةالعربية", "👨‍👩‍👧‍👦a\u{0301}abcdef", "a\u{0301}bcdefghijk"] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.baseWritingDirection = .rightToLeft
        paragraph.alignment = .right
        paragraph.lineBreakMode = .byWordWrapping
        let source = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 20), .paragraphStyle: paragraph.copy()])
        let before = NSAttributedString(attributedString: source)
        func native(_ width: CGFloat) -> (NSTextStorage, NSLayoutManager, NSTextContainer) {
            let storage = NSTextStorage(attributedString: source), manager = NSLayoutManager()
            manager.backgroundLayoutEnabled = false; storage.addLayoutManager(manager)
            let box = NSTextContainer(size: CGSize(width: width, height: 10000)); box.lineFragmentPadding = 0
            manager.addTextContainer(box); manager.ensureLayout(for: box)
            return (storage, manager, box)
        }
        let (wideStorage, wide, _) = native(10000)
        let (narrowStorage, narrow, box) = native(40)
        #expect(wide.numberOfGlyphs == narrow.numberOfGlyphs)
        for glyph in 0..<wide.numberOfGlyphs {
            #expect(wide.glyph(at: glyph) == narrow.glyph(at: glyph))
            #expect(wide.characterIndexForGlyph(at: glyph) == narrow.characterIndexForGlyph(at: glyph))
            let character = wide.characterIndexForGlyph(at: glyph)
            #expect((wideStorage.attribute(.font, at: character, effectiveRange: nil) as? NSFont)
                == (narrowStorage.attribute(.font, at: character, effectiveRange: nil) as? NSFont))
        }
        let boundaries = Set(text.indices.map { NSRange(text.startIndex..<$0, in: text).length } + [text.utf16.count])
        var rows = 0
        narrow.enumerateLineFragments(forGlyphRange: narrow.glyphRange(for: box)) { _, _, _, glyphs, _ in
            let characters = narrow.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            #expect(boundaries.contains(characters.location) && boundaries.contains(NSMaxRange(characters)))
            rows += 1
        }
        #expect(rows > 1)
        #expect(source.isEqual(to: before) && narrowStorage.string == text)
    }
}
#endif
