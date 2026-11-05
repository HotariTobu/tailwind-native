import Foundation
import Testing
@testable import swiftui

@Suite struct WhitespaceDataTests {
    @Test func displayCollapseFollowsSegmentTabAndBoundaryRulesWithoutChangingSource() {
        let fixtures = [
            (" A  \t B\r\nC ", "A B C", "A B\nC"),
            ("A\rB", "A B", "A B"), ("A\n\nB", "A B", "A\n\nB"),
            ("\n  A  \n", "A", "\nA\n"), ("A\u{00a0}B", "A\u{00a0}B", "A\u{00a0}B"),
            ("漢\n字", "漢 字", "漢\n字"), ("👩‍💻   B", "👩‍💻 B", "👩‍💻 B"),
            ("A\u{200b}\nB", "A\u{200b}B", "A\u{200b}\nB"),
            ("A \u{200e} B", "A \u{200e}B", "A \u{200e}B"),
            ("", "", ""), (" \t\r", "", "")]
        for (raw, normal, preLine) in fixtures {
            let source = NSAttributedString(string: raw)
            #expect(source.whitespaceCollapse().string == normal)
            #expect(source.whitespaceCollapse(preserveLineBreaks: true).string == preLine)
            #expect(source.string == raw)
            #expect(source.whitespaceCollapse(active: false) === source)
            #expect(source.whitespaceCollapse(preserveLineBreaks: true, active: false) === source)
        }
    }
}

#if os(macOS)
import AppKit

@Suite @MainActor struct NativeWhitespaceTests {
    private func letters(_ source: NSAttributedString, width: CGFloat) -> [NSPoint] {
        let storage = NSTextStorage(attributedString: source)
        let manager = NSLayoutManager()
        let container = NSTextContainer(containerSize: NSSize(width: width, height: 10_000))
        container.lineFragmentPadding = 0
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)
        manager.ensureLayout(for: container)
        let text = storage.string as NSString
        return (0..<text.length).compactMap { index in
            guard ![UInt16(32), 9, 10, 13].contains(text.character(at: index)) else { return nil }
            let glyph = manager.glyphIndexForCharacter(at: index)
            var point = manager.location(forGlyphAt: glyph)
            point.y += manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY
            return point
        }
    }

    @Test func normalizedNativeDataPreservesProportionalKerningWrappingAndAlignment() {
        for size: CGFloat? in [nil, 20, 40] {
            for alignment: NSTextAlignment in [.left, .center, .right] {
                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = alignment
                var attributes: [NSAttributedString.Key: Any] = [.paragraphStyle: paragraph]
                if let size { attributes[.font] = NSFont.systemFont(ofSize: size) }
                for (raw, normalized) in [(" A  \t B\r\nC ", "A B C"), ("A\nB", "A B"), ("漢\n字", "漢 字")] {
                    let source = NSAttributedString(string: raw, attributes: attributes)
                    let control = NSAttributedString(string: normalized, attributes: attributes)
                    for width: CGFloat in [37.09, 49.453125, 1000] {
                        #expect(letters(source.whitespaceCollapse(), width: width) == letters(control, width: width),
                                "font=\(String(describing: size)), source=\(String(reflecting: raw)), width=\(width), alignment=\(alignment)")
                    }
                }
            }
        }
    }

    @Test func richNativeAttributesAndLinkRangesMapToTheDisplayedCharacters() throws {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byClipping
        paragraph.paragraphSpacing = 7
        let source = NSMutableAttributedString(string: " A \t B\nC ", attributes: [
            .font: NSFont.systemFont(ofSize: 20), .paragraphStyle: paragraph, .foregroundColor: NSColor.blue])
        let link = URL(string: "https://example.invalid/a")!
        source.addAttributes([.link: link, .foregroundColor: NSColor.red, .font: NSFont.boldSystemFont(ofSize: 30)],
                             range: NSRange(location: 5, length: 1))
        let original = NSAttributedString(attributedString: source)
        for preserve in [false, true] {
            let output = source.whitespaceCollapse(preserveLineBreaks: preserve)
            #expect(output.string == (preserve ? "A B\nC" : "A B C"))
            var range = NSRange()
            #expect(output.attribute(.link, at: 2, effectiveRange: &range) as? URL == link)
            #expect(range == NSRange(location: 2, length: 1))
            #expect(output.attributes(at: 2, effectiveRange: nil) as NSDictionary == original.attributes(at: 5, effectiveRange: nil) as NSDictionary)
            #expect(output.attributes(at: 4, effectiveRange: nil) as NSDictionary == original.attributes(at: 7, effectiveRange: nil) as NSDictionary)
            #expect((output.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.lineBreakMode == .byClipping)
            #expect(source.isEqual(to: original))
        }
    }

    @Test func nativeReadOnlySelectionAndCopyUseMappedDisplayData() async throws {
        try await withNativeApplication(testName: "nativeReadOnlySelectionAndCopyUseMappedDisplayData") {
            let source = NSMutableAttributedString(string: " A \t B\nC ", attributes: [.font: NSFont.systemFont(ofSize: 20)])
            let link = URL(string: "https://example.invalid/a")!
            source.addAttribute(.link, value: link, range: NSRange(location: 5, length: 1))
            let original = NSAttributedString(attributedString: source)
            let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 250, height: 180))
            view.isEditable = false
            view.isSelectable = true
            let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = view
            defer { window.close() }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            try #require(window.makeFirstResponder(view))
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            board.declareTypes([.string], owner: nil)
            try #require(board.setString("native-positive", forType: .string), "Owned native pasteboard service must work")
            try #require(board.string(forType: .string) == "native-positive")
            view.textStorage?.setAttributedString(NSAttributedString(string: "A B C"))
            view.setSelectedRange(NSRange(location: 2, length: 1))
            try #require(view.writeSelection(to: board, types: view.writablePasteboardTypes))
            try #require(board.string(forType: .string) == "B", "Ordinary native copy baseline must work")
            for preserve in [false, true, false] {
                let output = source.whitespaceCollapse(preserveLineBreaks: preserve)
                view.textStorage?.setAttributedString(output)
                view.setSelectedRange(NSRange(location: 2, length: 1))
                board.clearContents()
                try #require(view.writeSelection(to: board, types: view.writablePasteboardTypes))
                try #require(board.string(forType: .string) == "B")
                try #require(view.textStorage?.attribute(.link, at: 2, effectiveRange: nil) as? URL == link)
                view.setSelectedRange(NSRange(location: 0, length: output.length))
                board.clearContents()
                try #require(view.writeSelection(to: board, types: view.writablePasteboardTypes))
                try #require(board.string(forType: .string) == output.string)
                try #require(source.isEqual(to: original) && window.firstResponder === view)
                try #require(!view.isEditable && view.isSelectable)
            }
        }
    }
}
#endif
