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
}
#endif
