import Foundation
import Testing
@testable import swiftui

@Test func paragraphRangesUseMatchingUTF16SeparatorIntersection() {
    let text = "😀a\r\nb\u{2028}c\u{2029}\n"
    let global = TW.ParagraphFragmentation()
    let keep = TW.ParagraphFragmentation(avoidInside: true)
    let minimum = TW.ParagraphFragmentation(widows: 3, orphans: 1)
    #expect(twSourceParagraphRanges(text) == [NSRange(location: 0, length: 5), NSRange(location: 5, length: 4),
        NSRange(location: 9, length: 1), NSRange(location: 10, length: 0)])
    let original = NSAttributedString(string: text, attributes: [.link: URL(string: "https://example.com")!])
    let source = twParagraphFragmentationSource(original, policy: global, ranges: [
        .init(start: 1, end: 2, policy: keep),
        .init(start: 4, end: 5, policy: minimum),
        .init(start: 8, end: 9, policy: keep),
        .init(start: 9, end: 10, policy: minimum),
        .init(start: 10, end: 10, policy: keep)])
    #expect(source.string == text && original.string == text)
    for (offset, policy) in [(0, minimum), (5, keep), (9, minimum)] {
        #expect(source.attribute(.twParagraphFragmentation, at: offset, effectiveRange: nil) as? TW.ParagraphFragmentation == policy)
        #expect(source.attribute(.link, at: offset, effectiveRange: nil) as? URL == URL(string: "https://example.com"))
    }
    #expect(original.attribute(.twParagraphFragmentation, at: 0, effectiveRange: nil) == nil)
    let emoji = twParagraphFragmentationSource(original, policy: global, ranges: [.init(start: 1, end: 2, policy: keep)])
    #expect(emoji.attribute(.twParagraphFragmentation, at: 0, effectiveRange: nil) as? TW.ParagraphFragmentation == keep)
    #expect(emoji.attribute(.twParagraphFragmentation, at: 5, effectiveRange: nil) as? TW.ParagraphFragmentation == global)
    let empty = twParagraphFragmentationSource(original, policy: global, ranges: [.init(start: 5, end: 5, policy: keep)])
    #expect(empty.isEqual(to: twParagraphFragmentationSource(original, policy: global, ranges: [])))
    for offset in 0..<(text as NSString).length {
        let expected = (text as NSString).paragraphRange(for: NSRange(location: offset, length: 1))
        let actual = twSourceParagraphRanges(text).first { NSLocationInRange(offset, $0) }
        #expect(actual == expected)
    }
    #expect((text as NSString).paragraphRange(for: NSRange(location: 10, length: 0)) == NSRange(location: 10, length: 0))
}

#if canImport(AppKit)
import AppKit
import SwiftUI

@MainActor @Observable private final class ParagraphRangeState {
    var ranges: [TW.ParagraphFragmentationRange] = []
}

@MainActor @Test func paragraphRangePublicFactoryKeepsNativeSourceSelectionAndFont() async throws {
    _ = NSApplication.shared
    let font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
    let source = NSAttributedString(string: "😀a\u{2028}a\u{2028}a\u{2028}a\u{2028}a\nb\u{2028}b\u{2028}b\u{2028}b\u{2028}b", attributes: [.font: font])
    let state = ParagraphRangeState()
    let host = NSHostingView(rootView: ParagraphRangeScene(source: source, state: state))
    host.frame = CGRect(x: 0, y: 0, width: 380, height: 240)
    func settle() async throws {
        for _ in 0..<3 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(25)) }
        host.layoutSubtreeIfNeeded()
    }
    func find(_ view: NSView) -> TWNativeParagraphColumnsView? {
        if let paragraph = view as? TWNativeParagraphColumnsView { return paragraph }
        return view.subviews.lazy.compactMap { find($0) }.first
    }
    try await settle()
    let native = try #require(find(host))
    #expect(native.textViews.count == 3)
    let original = try #require(native.textViews.first)
    let requested = NSRange(location: 1, length: source.length - 2)
    original.setSelectedRange(requested)
    let selection = original.selectedRange()
    #expect(selection == NSRange(location: 0, length: source.length - 1))
    let originalStorage = try #require(native.manager.textStorage)
    let originalFonts = (0..<source.length).map { originalStorage.attribute(.font, at: $0, effectiveRange: nil) as? NSFont }
    state.ranges = [.init(start: 1, end: 2, policy: .init(avoidInside: true))]
    try await settle()
    #expect(find(host) === native && native.textViews.first === original)
    #expect(native.textViews.count == 2)
    #expect(original.selectedRange() == selection)
    let storage = try #require(native.manager.textStorage)
    #expect(storage.string == source.string)
    for offset in 0..<source.length {
        #expect(storage.attribute(.font, at: offset, effectiveRange: nil) as? NSFont == originalFonts[offset])
    }
    var end = 0
    for container in native.manager.textContainers {
        let range = native.manager.characterRange(forGlyphRange: native.manager.glyphRange(for: container), actualGlyphRange: nil)
        #expect(range.location == end)
        end = NSMaxRange(range)
    }
    #expect(end == source.length)
    original.setSelectedRange(NSRange(location: 2, length: 1))
    let validSelection = original.selectedRange()
    #expect(validSelection == NSRange(location: 2, length: 1))
    state.ranges = []
    try await settle()
    #expect(find(host) === native && native.textViews.first === original)
    #expect(native.textViews.count == 3 && original.selectedRange() == validSelection)
}

private struct ParagraphRangeScene: View {
    let source: NSAttributedString
    let state: ParagraphRangeState
    var body: some View {
        TW.columns(source, count: 3, columnGap: 10, fragmentation: .init(widows: 1, orphans: 1),
            fragmentationRanges: state.ranges).fixedSize(horizontal: false, vertical: true).frame(width: 380)
    }
}

@MainActor @Test func paragraphRangeMinimaChooseDistinctNativeParagraphBoundaries() {
    _ = NSApplication.shared
    let raw = "a\u{2028}a\u{2028}a\nb\u{2028}b\u{2028}b\u{2028}b\u{2028}b"
    let source = NSAttributedString(string: raw, attributes: [.font: NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)])
    let start = (raw as NSString).range(of: "b").location
    let styled = twParagraphFragmentationSource(source, policy: .init(widows: 1, orphans: 1),
        ranges: [.init(start: start, end: start + 1, policy: .init(widows: 3, orphans: 2))])
    let plan = twNativeParagraphPlan(styled, proposal: ProposedViewSize(width: 380, height: nil), count: 3, preferredWidth: nil, gap: 10, fill: .balance)
    let storage = NSTextStorage(attributedString: styled)
    let manager = NSLayoutManager()
    storage.addLayoutManager(manager)
    for height in plan.columnHeights {
        let container = NSTextContainer(size: CGSize(width: plan.columnWidth, height: height))
        container.lineFragmentPadding = 0; manager.addTextContainer(container)
    }
    var columns: [Int] = []
    for (index, container) in manager.textContainers.enumerated() {
        manager.ensureLayout(for: container)
        manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { _, _, _, _, _ in columns.append(index) }
    }
    #expect(columns == [0, 0, 0, 1, 1, 2, 2, 2])
    #expect(storage.string == source.string)
}

@MainActor @Test(arguments: ["", "\n", "\r\n", "\u{2029}"])
func paragraphRangeTerminalRowsStayOutsideAttributedPolicyLookups(ending: String) throws {
    _ = NSApplication.shared
    let font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
    let global = TW.ParagraphFragmentation(widows: 4, orphans: 3)
    let override = TW.ParagraphFragmentation(avoidInside: true, widows: 1, orphans: 1)
    for stem in ["", "one two three four five six seven eight nine"] {
        for modern in [false, true] {
            let raw = stem + ending
            let base = NSMutableAttributedString(string: raw, attributes: [.font: font])
            if modern {
                let rule = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: .exact(points: 8)))
                base.addAttributes([.paragraphStyle: rule, .twNativeModernLineHeight: true], range: NSRange(location: 0, length: base.length))
            }
            let styled = twParagraphFragmentationSource(base, policy: global, ranges: [
                .init(start: 0, end: base.length, policy: override),
                .init(start: base.length, end: base.length, policy: .init(avoidInside: true, widows: 9, orphans: 9))])
            let withoutEmptyRange = twParagraphFragmentationSource(base, policy: global,
                ranges: [.init(start: 0, end: base.length, policy: override)])
            #expect(styled.isEqual(to: withoutEmptyRange))
            if styled.length == 0 {
                // The real planner returns before constructing any native
                // layout manager or attempting an attributed policy lookup.
                for fill in [TW.ColumnFill.auto, .balance] {
                    for maximum in [CGFloat?.none, CGFloat?(32)] {
                        let plan = twNativeParagraphPlan(styled, proposal: ProposedViewSize(width: 250, height: maximum),
                            count: 2, preferredWidth: nil, gap: 10, fill: fill)
                        #expect(plan.columnCount == 0 && plan.size.height == 0)
                    }
                }
                continue
            }
            func nativeChain(_ heights: [CGFloat]) -> (NSTextStorage, TWNativeParagraphLayoutManager, [NSRange]) {
                let storage = NSTextStorage(attributedString: styled)
                let manager = TWNativeParagraphLayoutManager()
                let geometry = TWNativeParagraphLineGeometry()
                manager.backgroundLayoutEnabled = false
                geometry.prepare(source: styled, storage: storage, width: 120, padding: 0)
                manager.typesetter = TWNativeParagraphTypesetter(geometry: geometry)
                manager.nativeLineGeometry = geometry; manager.delegate = geometry
                storage.addLayoutManager(manager)
                for height in heights {
                    let container = NSTextContainer(size: CGSize(width: 120, height: height))
                    container.lineFragmentPadding = 0; manager.addTextContainer(container)
                }
                for container in manager.textContainers { manager.ensureLayout(for: container) }
                var ranges: [NSRange] = []
                for container in manager.textContainers {
                    manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { _, _, _, glyphs, _ in
                        ranges.append(manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil))
                    }
                }
                // Match the planner's glyph-range enumeration exactly. Its
                // terminal extra fragment is a separate native property, never
                // an intrinsic line whose paragraph start may equal length.
                for range in ranges {
                    #expect(range.length > 0 && range.location < styled.length)
                    #expect((raw as NSString).paragraphRange(for: range).location < styled.length)
                }
                withExtendedLifetime(geometry) {}
                return (storage, manager, ranges)
            }
            let (fullStorage, full, intrinsicRanges) = nativeChain([CGFloat.greatestFiniteMagnitude])
            #expect(!intrinsicRanges.contains(NSRange(location: styled.length, length: 0)))
            if !ending.isEmpty && styled.length > 0 {
                #expect(twSourceParagraphRanges(raw).last == NSRange(location: styled.length, length: 0))
            }
            for fill in [TW.ColumnFill.auto, .balance] {
                for maximum in [CGFloat?.none, CGFloat?(32)] {
                    let plan = twNativeParagraphPlan(styled, proposal: ProposedViewSize(width: 250, height: maximum),
                        count: 2, preferredWidth: nil, gap: 10, fill: fill)
                    let (linkedStorage, linked, _) = nativeChain(plan.columnHeights)
                    var end = 0
                    for container in linked.textContainers {
                        let range = linked.characterRange(forGlyphRange: linked.glyphRange(for: container), actualGlyphRange: nil)
                        #expect(range.location == end); end = NSMaxRange(range)
                    }
                    #expect(end == styled.length)
                    #expect(linkedStorage.string == raw)
                    #expect((linked.extraLineFragmentTextContainer != nil) == (full.extraLineFragmentTextContainer != nil))
                    withExtendedLifetime(linkedStorage) {}
                }
            }
            withExtendedLifetime(fullStorage) {}
        }
    }
}
#endif
