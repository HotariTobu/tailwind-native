import Foundation
import Testing
@testable import swiftui

#if os(macOS)
import AppKit
import SwiftUI

@Suite @MainActor struct ParagraphWhitespaceTests {
    private func layout(_ source: NSAttributedString, width: CGFloat, whitespace: TW.ParagraphWhitespace? = nil) -> (NSTextStorage, NSLayoutManager, NSTextContainer) {
        let storage = NSTextStorage(attributedString: source)
        let manager = NSLayoutManager(); storage.addLayoutManager(manager)
        let container = NSTextContainer(size: CGSize(width: width, height: 10_000))
        container.lineFragmentPadding = 0; manager.addTextContainer(container)
        let delegate = whitespace == .pre ? TWParagraphWhitespaceLayout(source: source) : nil
        manager.delegate = delegate
        withExtendedLifetime(delegate) { manager.ensureLayout(for: container) }
        return (storage, manager, container)
    }
    private func positions(_ source: NSAttributedString, width: CGFloat, whitespace: TW.ParagraphWhitespace? = nil) -> [CGPoint] {
        let (storage, manager, _) = layout(source, width: width, whitespace: whitespace)
        return (0..<storage.length).map { index in
            let glyph = manager.glyphIndexForCharacter(at: index)
            let point = manager.location(forGlyphAt: glyph)
            let rect = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            return CGPoint(x: point.x + rect.minX, y: point.y + rect.minY)
        }
    }

    @Test func preservedAndCollapsedNoWrapReachNativeGlyphLayoutWithoutEmergencyBreaks() throws {
        _ = NSApplication.shared
        for size: CGFloat in [20, 30] {
            let font = try #require(NSFont(name: "Menlo-Regular", size: size))
            for (raw, collapsed) in [("ab     cd", "ab cd"), ("ab     ", "ab"),
                                     ("abcdefghijk", "abcdefghijk"), ("ab\ncd", "ab cd"),
                                     (" A\t B  ", "A B"), ("漢字 👩‍💻   B", "漢字 👩‍💻 B")] {
                let source = NSAttributedString(string: raw, attributes: [.font: font])
                for mode in [TW.ParagraphWhitespace.pre, .nowrap] {
                    let actual = twParagraphWhitespace(source, mode: mode)
                    let control = NSAttributedString(string: mode == .pre ? raw : collapsed, attributes: [.font: font])
                    #expect(actual.string == control.string)
                    #expect(positions(actual, width: 50, whitespace: mode) == positions(control, width: 1000))
                    #expect(source.string == raw)
                }
            }
        }
    }

    @Test func prePreservesTrailingSpaceAlignmentAndItsNativeIdealWidth() throws {
        _ = NSApplication.shared
        for size: CGFloat in [20, 30] {
            let font = try #require(NSFont(name: "Menlo-Regular", size: size))
            let advance = positions(NSAttributedString(string: "aaaaaa", attributes: [.font: font]), width: 1000)[5].x
            for alignment: NSTextAlignment in [.left, .center, .right] {
                let paragraph = NSMutableParagraphStyle(); paragraph.alignment = alignment
                let source = NSAttributedString(string: "ab   ", attributes: [.font: font, .paragraphStyle: paragraph])
                let display = twParagraphWhitespace(source, mode: .pre)
                for width: CGFloat in [50, 200] {
                    let factor: CGFloat = alignment == .center ? 0.5 : (alignment == .right ? 1 : 0)
                    let expected = width < advance ? 0 : (width - advance) * factor
                    #expect(positions(display, width: width, whitespace: .pre)[0].x == expected)
                }
                let ideal = twNativeParagraphPlan(display, proposal: .unspecified, count: 1, preferredWidth: nil,
                    gap: 0, fill: .balance, whitespace: .pre)
                #expect(ideal.size.width == advance)
                let collapsed = twParagraphWhitespace(source, mode: .nowrap)
                let collapsedIdeal = twNativeParagraphPlan(collapsed, proposal: .unspecified, count: 1,
                    preferredWidth: nil, gap: 0, fill: .balance, whitespace: .nowrap)
                #expect(ideal.size.width > collapsedIdeal.size.width)
            }
        }
    }

    @Test func modesPreserveNativeRichRunsAndMapConditionalSelectionToTheSameCharacters() throws {
        let paragraph = NSMutableParagraphStyle(); paragraph.paragraphSpacing = 7
        paragraph.firstLineHeadIndent = 3; paragraph.defaultTabInterval = 40
        let source = NSMutableAttributedString(string: " A    B  👩‍💻 C ", attributes: [
            .font: NSFont.systemFont(ofSize: 20), .foregroundColor: NSColor.blue, .paragraphStyle: paragraph])
        let link = URL(string: "https://example.invalid/b")!
        let b = (source.string as NSString).range(of: "B")
        source.addAttributes([.link: link, .foregroundColor: NSColor.red, .font: NSFont.boldSystemFont(ofSize: 24)], range: b)
        let original = NSAttributedString(attributedString: source)
        var mapping = TWParagraphWhitespaceMapping(source: source, mode: nil)
        var selection = b
        for mode: TW.ParagraphWhitespace? in [nil, .pre, .nowrap, .pre, nil] {
            let next = TWParagraphWhitespaceMapping(source: source, mode: mode)
            selection = try #require(mapping.remap(selection, to: next)); mapping = next
            let output = twParagraphWhitespace(source, mode: mode)
            #expect((output.string as NSString).substring(with: selection) == "B")
            #expect(output.attribute(.link, at: selection.location, effectiveRange: nil) as? URL == link)
            #expect(output.attribute(.foregroundColor, at: selection.location, effectiveRange: nil) as? NSColor == .red)
            #expect(output.attribute(.font, at: selection.location, effectiveRange: nil) as? NSFont == NSFont.boldSystemFont(ofSize: 24))
            let style = try #require(output.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
            #expect(style.paragraphSpacing == 7 && style.firstLineHeadIndent == 3 && style.defaultTabInterval == 40)
            #expect(style.lineBreakMode == (mode == nil ? .byWordWrapping : .byClipping))
            #expect(source.isEqual(to: original))
            if mode == nil { #expect(output === source) }
        }
    }
}

@MainActor @Observable private final class ParagraphWhitespaceState {
    var mode: TW.ParagraphWhitespace? = .pre
    var opened: [URL] = []
}
@MainActor private final class ParagraphWhitespaceRoot: NSView { override var isFlipped: Bool { true } }
private struct ParagraphWhitespaceScene: View {
    let source: NSAttributedString
    let state: ParagraphWhitespaceState
    var body: some View {
        TW.columns(source, count: 1, columnGap: 0, whitespace: state.mode)
            .frame(width: 50, height: 140, alignment: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Color.white)
            .environment(\.openURL, OpenURLAction { url in state.opened.append(url); return .handled })
    }
}
extension NativeControlTests {
    @Test func nativeParagraphWhitespaceKeepsOverflowGlyphsAndMappedSelectionAndCopy() async throws {
        try await withNativeApplication(testName: "nativeParagraphWhitespaceKeepsOverflowGlyphsAndMappedSelectionAndCopy") {
            let source = NSMutableAttributedString(string: " A    B  abcdefghijk  ", attributes: [
                .font: NSFont(name: "Menlo-Regular", size: 20)!, .foregroundColor: NSColor.red])
            let b = (source.string as NSString).range(of: "B")
            let link = URL(string: "https://example.invalid/b")!; source.addAttribute(.link, value: link, range: b)
            let original = NSAttributedString(attributedString: source)
            let state = ParagraphWhitespaceState()
            let host = NSHostingView(rootView: ParagraphWhitespaceScene(source: source, state: state))
            host.frame = NSRect(x: 20, y: 20, width: 300, height: 140)
            let root = ParagraphWhitespaceRoot(frame: NSRect(x: 0, y: 0, width: 700, height: 180))
            root.addSubview(host)
            let referenceStorage = NSTextStorage(); let referenceManager = NSLayoutManager()
            referenceStorage.addLayoutManager(referenceManager)
            let referenceContainer = NSTextContainer(size: CGSize(width: 50, height: 140))
            referenceContainer.lineFragmentPadding = 0; referenceManager.addTextContainer(referenceContainer)
            let control = NSTextView(frame: NSRect(x: 360, y: 20, width: 300, height: 140), textContainer: referenceContainer)
            control.isEditable = false; control.isSelectable = true; control.drawsBackground = true; control.backgroundColor = .white
            control.textContainerInset = .zero; control.isHorizontallyResizable = false; control.isVerticallyResizable = false
            referenceContainer.widthTracksTextView = false; referenceContainer.heightTracksTextView = false
            root.addSubview(control)
            let window = NSWindow(contentRect: root.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .aqua)
            window.isReleasedWhenClosed = false; window.contentView = root; window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            @MainActor func find(_ view: NSView) -> TWNativeParagraphColumnsView? {
                (view as? TWNativeParagraphColumnsView) ?? view.subviews.lazy.compactMap { find($0) }.first
            }
            try await Task.sleep(for: .milliseconds(40)); host.layoutSubtreeIfNeeded()
            let native = try #require(find(host)); let storage = ObjectIdentifier(native.storage)
            let text = try #require(native.textViews.first)
            try #require(window.makeFirstResponder(text)); text.setSelectedRange(b)
            let board = NSPasteboard.withUniqueName(); defer { board.releaseGlobally() }
            board.declareTypes([.string], owner: nil)
            try #require(board.setString("native-positive", forType: .string) && board.string(forType: .string) == "native-positive")
            for mode: TW.ParagraphWhitespace? in [.pre, .nowrap, .pre, nil, .nowrap] {
                state.mode = mode
                try await Task.sleep(for: .milliseconds(40)); host.layoutSubtreeIfNeeded()
                try #require(find(host) === native && ObjectIdentifier(native.storage) == storage && window.firstResponder === text)
                let selection = text.selectedRange()
                try #require((native.storage.string as NSString).substring(with: selection) == "B")
                try #require(native.storage.attribute(.link, at: selection.location, effectiveRange: nil) as? URL == link)
                board.clearContents(); try #require(text.writeSelection(to: board, types: text.writablePasteboardTypes))
                try #require(board.string(forType: .string) == "B")
                try #require(native.textDelegate?.textView?(text, clickedOnLink: link, at: selection.location) == true)
                try #require(state.opened.last == link)
                let expectedText = mode == .nowrap ? "A B abcdefghijk" : original.string
                try #require(native.storage.string == expectedText)
                referenceStorage.setAttributedString(NSAttributedString(attributedString: native.storage))
                referenceContainer.size = CGSize(width: 50, height: 140)
                referenceManager.ensureLayout(for: referenceContainer)
                control.setSelectedRange(NSRange(location: 0, length: 0))
                text.setSelectedRange(NSRange(location: selection.location, length: 0))
                root.layoutSubtreeIfNeeded()
                let image = try #require(root.bitmapImageRepForCachingDisplay(in: root.bounds))
                root.cacheDisplay(in: root.bounds, to: image)
                let scale = CGFloat(image.pixelsWide) / root.bounds.width
                var positive = 0, different = 0
                for y in 0..<Int(120 * scale) { for x in 0..<Int(250 * scale) {
                    let actual = try #require(image.colorAt(x: Int(host.frame.minX * scale) + x, y: Int(host.frame.minY * scale) + y)?.usingColorSpace(.sRGB))
                    let expected = try #require(image.colorAt(x: Int(control.frame.minX * scale) + x, y: Int(control.frame.minY * scale) + y)?.usingColorSpace(.sRGB))
                    let a = Int((max(0, actual.redComponent - actual.greenComponent) * 255).rounded())
                    let e = Int((max(0, expected.redComponent - expected.greenComponent) * 255).rounded())
                    if x > Int(50 * scale) && e > 0 { positive += 1 }
                    if a != e { different += 1 }
                } }
                text.setSelectedRange(selection)
                try #require(text.selectedRange() == selection && window.firstResponder === text)
                if mode != nil { try #require(positive > 20, "Independent native text view must paint real glyphs beyond logical50") }
                try #require(different == 0, "Public factory must paint the same native glyphs including overflow; mode=\(String(describing: mode)), differences=\(different)")
                try #require(source.isEqual(to: original))
            }
        }
    }
}
#endif
