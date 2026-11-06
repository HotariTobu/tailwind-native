import Testing
import Foundation
@testable import swiftui

@Test func paragraphFragmentationChoosesNativeBoundaries() {
    #expect(twParagraphFragmentEnd(start: 0, end: 4, paragraphs: [0, 0, 1, 1, 1],
        heights: [10, 10, 10, 10, 10], limit: 40, policy: .init(avoidInside: true)) == 2)
    #expect(twParagraphFragmentEnd(start: 0, end: 4, paragraphs: [0, 0, 0, 1, 1, 1, 1, 1],
        heights: Array(repeating: 10, count: 8), limit: 40, policy: .init()) == 3)
    #expect(twParagraphFragmentEnd(start: 4, end: 8, paragraphs: Array(repeating: 0, count: 9),
        heights: Array(repeating: 10, count: 9), limit: 40, policy: .init(avoidInside: true)) == 7)
    #expect(twParagraphFragmentEnd(start: 0, end: 1, paragraphs: [0, 0, 0, 0],
        heights: [10, 10, 10, 10], limit: 5, policy: .init(widows: 8, orphans: 8)) == 1)
}

#if canImport(AppKit)
import AppKit
import SwiftUI

@MainActor @Test func paragraphKeepUsesNativeLinkedContainerBoundaries() {
    _ = NSApplication.shared
    let source = NSMutableAttributedString(string: "one\u{2028}two\nthree\u{2028}four\u{2028}five",
        attributes: [.font: NSFont.monospacedSystemFont(ofSize: 16, weight: .regular),
                     .twParagraphFragmentation: TW.ParagraphFragmentation(avoidInside: true)])
    let storage = NSTextStorage(attributedString: source)
    let manager = NSLayoutManager()
    storage.addLayoutManager(manager)
    let container = NSTextContainer(size: CGSize(width: 120, height: CGFloat.greatestFiniteMagnitude))
    container.lineFragmentPadding = 0
    manager.addTextContainer(container)
    manager.ensureLayout(for: container)
    var nativeLines: [(NSRange, CGRect)] = []
    manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { rect, _, _, glyphs, _ in
        nativeLines.append((manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil), rect))
    }
    #expect(nativeLines.count == 5)
    guard nativeLines.count == 5 else { return }
    let height = nativeLines[3].1.maxY
    let plan = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 250, height: height),
        count: 2, preferredWidth: nil, gap: 10, fill: .auto)
    let linkedStorage = NSTextStorage(attributedString: source)
    let linked = NSLayoutManager()
    linkedStorage.addLayoutManager(linked)
    for capacity in plan.columnHeights {
        let next = NSTextContainer(size: CGSize(width: 120, height: capacity))
        next.lineFragmentPadding = 0
        linked.addTextContainer(next)
    }
    for next in linked.textContainers { linked.ensureLayout(for: next) }
    let ranges = linked.textContainers.map {
        linked.characterRange(forGlyphRange: linked.glyphRange(for: $0), actualGlyphRange: nil)
    }
    #expect(ranges.count == 2)
    #expect(ranges.first?.length == NSMaxRange(nativeLines[1].0))
    #expect(ranges.reduce(0) { $0 + $1.length } == source.length)
    #expect(linkedStorage.string == source.string)
    let single = NSMutableAttributedString(string: "one\u{2028}two\u{2028}three\u{2028}four\u{2028}five",
        attributes: [.font: NSFont.monospacedSystemFont(ofSize: 16, weight: .regular),
                     .twParagraphFragmentation: TW.ParagraphFragmentation(avoidInside: true)])
    let kept = twNativeParagraphPlan(single, proposal: ProposedViewSize(width: 380, height: nil),
        count: 3, preferredWidth: nil, gap: 10, fill: .balance)
    #expect(kept.columnCount == 1)
    single.addAttribute(.twParagraphFragmentation, value: TW.ParagraphFragmentation(), range: NSRange(location: 0, length: single.length))
    let minimum = twNativeParagraphPlan(single, proposal: ProposedViewSize(width: 380, height: nil),
        count: 3, preferredWidth: nil, gap: 10, fill: .balance)
    #expect(minimum.columnCount == 2)
}

@MainActor @Test func paragraphPublicFactoryHonorsBalancedFragmentation() async throws {
    _ = NSApplication.shared
    let source = NSAttributedString(string: "one\u{2028}two\u{2028}three\u{2028}four\u{2028}five",
        attributes: [.font: NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)])
    func paragraphView(_ view: NSView) -> TWNativeParagraphColumnsView? {
        if let paragraph = view as? TWNativeParagraphColumnsView { return paragraph }
        return view.subviews.lazy.compactMap { paragraphView($0) }.first
    }
    for keep in [true, false] {
        let content = TW.columns(source, count: 3, columnGap: 10, fill: .balance,
            fragmentation: .init(avoidInside: keep)).fixedSize(horizontal: false, vertical: true).frame(width: 380)
        let host = NSHostingView(rootView: content)
        host.frame = CGRect(x: 0, y: 0, width: 380, height: 200)
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(25))
        }
        host.layoutSubtreeIfNeeded()
        let native = try #require(paragraphView(host))
        #expect(native.textViews.count == (keep ? 1 : 2))
        #expect(native.manager.textStorage?.string == source.string)
        let ranges = native.manager.textContainers.map {
            native.manager.characterRange(forGlyphRange: native.manager.glyphRange(for: $0), actualGlyphRange: nil)
        }
        var end = 0
        for range in ranges {
            #expect(range.location == end)
            end = NSMaxRange(range)
        }
        #expect(end == source.length)
    }
}
#endif
