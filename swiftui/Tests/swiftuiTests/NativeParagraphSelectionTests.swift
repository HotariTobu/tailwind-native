#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import swiftui

@MainActor private func selectionParagraph() -> (TWNativeParagraphColumnsView, NSAttributedString) {
    _ = NSApplication.shared
    let source = NSAttributedString(string: String(
        repeating: "alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu. ", count: 3))
    let view = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: 480, height: 300))
    view.count = 3
    view.gap = 20
    view.update(source: source, font: .monospacedSystemFont(ofSize: 16, weight: .regular))
    view.layoutSubtreeIfNeeded()
    return (view, source)
}

@MainActor @Test func paragraphLinkedNativeSelectionCollectionSurvivesReflow() throws {
    let (view, _) = selectionParagraph()
    let target = try #require(view.textViews.last)
    let ranges = [NSValue(range: NSRange(location: 7, length: 3)),
                  NSValue(range: NSRange(location: 18, length: 4))]
    target.setSelectedRanges(ranges, affinity: .upstream, stillSelecting: false)
    #expect(view.textViews.allSatisfy { $0.selectedRanges == ranges })
    view.rightToLeft = true
    view.frame.size.width = 420
    view.needsLayout = true
    view.layoutSubtreeIfNeeded()
    #expect(target.selectedRanges == ranges)
    #expect(target.selectionAffinity == .upstream)
}

extension NativeControlTests {
    @Test func nativeParagraphSecondAndThirdColumnFocusKeepsNativeSelectionOnReflow() async throws {
        try await withNativeApplication(testName: "nativeParagraphSecondAndThirdColumnFocusKeepsNativeSelectionOnReflow") {
            for focusedIndex in [1, 2] {
                let (view, source) = selectionParagraph()
                let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 400),
                    styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = view
                window.makeKeyAndOrderFront(nil)
                defer { window.close() }
                view.frame = CGRect(x: 0, y: 0, width: 480, height: 300)
                view.needsLayout = true
                view.layoutSubtreeIfNeeded()
                try #require(view.textViews.count == 3)
                let focused = view.textViews[focusedIndex]
                try #require(window.makeFirstResponder(focused))
                let container = try #require(focused.textContainer)
                let visible = view.manager.characterRange(forGlyphRange: view.manager.glyphRange(for: container),
                    actualGlyphRange: nil)
                try #require(visible.length >= 14)
                let ranges = [NSValue(range: NSRange(location: visible.location + 1, length: 3)),
                              NSValue(range: NSRange(location: visible.location + 9, length: 4))]
                focused.setSelectedRanges(ranges, affinity: .upstream, stillSelecting: false)
                try #require(window.firstResponder === focused)
                try #require(view.textViews.allSatisfy { $0.selectedRanges == ranges })
                let storage = view.storage, manager = view.manager
                for (width, count, size, rtl) in [(420.0, 3, 16.0, true), (420, 3, 20, false),
                    (480, 2, 18, true), (520, 1, 16, false)] {
                    view.count = count
                    view.rightToLeft = rtl
                    view.frame.size.width = width
                    view.update(source: source, font: .monospacedSystemFont(ofSize: size, weight: .regular))
                    view.layoutSubtreeIfNeeded()
                    try #require(view.storage === storage && view.manager === manager)
                    try #require(view.textViews.contains { $0 === focused } && window.firstResponder === focused)
                    try #require(focused.selectedRanges == ranges,
                        "focusedColumn=\(focusedIndex) count=\(count) selected=\(focused.selectedRanges) expected=\(ranges)")
                    try #require(focused.selectionAffinity == .upstream)
                    try #require(focused.accessibilitySelectedTextRanges()?.map(\.rangeValue) == ranges.map(\.rangeValue))
                    let board = NSPasteboard.withUniqueName()
                    defer { board.releaseGlobally() }
                    board.declareTypes(focused.writablePasteboardTypes, owner: nil)
                    try #require(focused.writeSelection(to: board, types: focused.writablePasteboardTypes))
                    let copied = try #require(board.string(forType: .string)
                        ?? board.string(forType: NSPasteboard.PasteboardType("NSStringPboardType")))
                    let pieces = ranges.map { (source.string as NSString).substring(with: $0.rangeValue) }
                    try #require(pieces.allSatisfy { copied.contains($0) })
                }
                view.update(source: NSAttributedString(string: "short"),
                    font: .monospacedSystemFont(ofSize: 16, weight: .regular))
                view.layoutSubtreeIfNeeded()
                try #require(window.firstResponder === focused)
                try #require(focused.selectedRanges == [NSValue(range: NSRange(location: 5, length: 0))])
                print("FOCUSED_NATIVE_PARAGRAPH_PASS originalColumn=\(focusedIndex) sameNativeView/LM/storage/focus fullSelection/affinity/copy/AX reflow+sourceShrink")
            }
        }
    }
}
#endif
