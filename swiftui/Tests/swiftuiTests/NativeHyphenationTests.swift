import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit
import CoreText

private final class NativeHyphenationObserver: NSObject, NSTextLayoutManagerDelegate {
    var candidates = 0
    var fragments = 0
    var vetoSoftHyphens = false

    func textLayoutManager(_ manager: NSTextLayoutManager, shouldBreakLineBefore location: any NSTextLocation,
                           hyphenating: Bool) -> Bool {
        candidates += 1
        guard vetoSoftHyphens, let content = manager.textContentManager as? NSTextContentStorage,
              let storage = content.textStorage else { return true }
        let offset = content.offset(from: content.documentRange.location, to: location)
        let text = storage.string as NSString
        return offset <= 0 || offset > text.length || text.character(at: offset - 1) != 0x00ad
    }

    func textLayoutManager(_ manager: NSTextLayoutManager, textLayoutFragmentFor location: any NSTextLocation,
                           in element: NSTextElement) -> NSTextLayoutFragment {
        fragments += 1
        return NSTextLayoutFragment(textElement: element, range: element.elementRange)
    }
}

extension NativeControlTests {
    @Test(arguments: ["ack\u{00ad}nowledge\u{00ad}ment acknowledgement", "🙂 ack\u{00ad}nowledge\u{00ad}ment acknowledgement"])
    func nativeManualHyphenationKeepsSoftHyphensEditorStateAndExistingDelegate(string: String) async throws {
        _ = NSApplication.shared
        let view = NSTextView(usingTextLayoutManager: true)
        view.frame = CGRect(x: 0, y: 0, width: 100, height: 500)
        view.textContainerInset = .zero; view.textContainer?.lineFragmentPadding = 0
        view.drawsBackground = true; view.backgroundColor = .white
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = view
        defer { window.close() }
        let font = NSFont.systemFont(ofSize: 20)
        let paragraph = NSMutableParagraphStyle(); paragraph.usesDefaultHyphenation = true
        let source = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: NSColor.blue,
            .paragraphStyle: paragraph, NSAttributedString.Key(kCTLanguageAttributeName as String): "en-US"])
        view.textStorage?.setAttributedString(source)
        try #require(window.makeFirstResponder(view))
        view.setSelectedRange(NSRange(location: string.utf16.count, length: 0))
        view.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        try #require(view.hasMarkedText())
        let marked = view.markedRange(), selection = view.selectedRange(), text = view.string
        let manager = try #require(view.textLayoutManager)
        let observer = NativeHyphenationObserver()
        manager.delegate = observer
        let originalUse = manager.usesHyphenation
        let firstSoftEnd = (string as NSString).range(of: "\u{00ad}").location + 1
        func lines() throws -> [(NSRange, CGFloat, CGFloat)] {
            let range = try #require(manager.textContentManager?.documentRange)
            manager.ensureLayout(for: range)
            var result: [(NSRange, CGFloat, CGFloat)] = []
            manager.enumerateTextLayoutFragments(from: range.location, options: [.ensuresLayout]) { fragment in
                result += fragment.textLineFragments.map { ($0.characterRange, $0.typographicBounds.width, $0.typographicBounds.height) }
                return true
            }
            return result
        }
        let initial = try lines().map { NSMaxRange($0.0) }
        for manual in [true, true, false, true, false] {
            manager.hyphensManual(manual)
            let layout = try lines()
            let ends = layout.map { NSMaxRange($0.0) }
            if manual {
                #expect(ends.first == firstSoftEnd)
                let prefix = (string as NSString).substring(to: firstSoftEnd - 1)
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: prefix, attributes: [.font: font]))
                let prefixWidth = CTLineGetTypographicBounds(line, nil, nil, nil)
                let first = try #require(layout.first)
                #expect(first.1 > prefixWidth + 2, "native line reserves width for the explicit hyphen")
                let bounds = CGRect(x: 0, y: 0, width: view.bounds.width, height: ceil(first.2))
                view.needsDisplay = true
                let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: bounds))
                view.cacheDisplay(in: bounds, to: bitmap)
                let scale = Double(bitmap.pixelsWide) / bounds.width
                let start = Int(ceil((prefixWidth + 2) * scale))
                let end = min(bitmap.pixelsWide, Int(ceil(Double(first.1) * scale)))
                var bluePixels = 0
                if start < end {
                    for y in 0..<bitmap.pixelsHigh { for x in start..<end {
                        if let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                           color.blueComponent > 0.6 && color.redComponent < 0.5 && color.greenComponent < 0.5 {
                            bluePixels += 1
                        }
                    } }
                }
                #expect(bluePixels > 0, "native TextKit paints the explicit hyphen after the prefix")
            } else {
                #expect(ends == initial)
                #expect(manager.delegate === observer && manager.usesHyphenation == originalUse)
            }
            #expect(window.firstResponder === view && view.isEditable && view.isSelectable)
            #expect(view.string == text && view.selectedRange() == selection)
            #expect(view.hasMarkedText() && view.markedRange() == marked)
            #expect(view.textStorage?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .blue)
        }
        #expect(observer.candidates > 0)
        manager.hyphensManual()
        observer.vetoSoftHyphens = true
        manager.invalidateLayout(for: try #require(manager.textContentManager?.documentRange))
        #expect(try lines().first.map { NSMaxRange($0.0) } != firstSoftEnd, "existing delegate can still veto a break")
        manager.hyphensManual(false)
        #expect(manager.delegate === observer && manager.usesHyphenation == originalUse)
        #expect(source.string == string)
        view.unmarkText(); view.insertText("!", replacementRange: view.selectedRange())
        #expect(view.string.hasSuffix("仮!"))
    }

    @Test func nativeManualHyphenationForwardsNativeFragmentCreation() throws {
        let view = NSTextView(usingTextLayoutManager: true)
        view.frame = CGRect(x: 0, y: 0, width: 100, height: 500)
        let manager = try #require(view.textLayoutManager)
        let observer = NativeHyphenationObserver()
        manager.delegate = observer
        manager.hyphensManual()
        view.textStorage?.setAttributedString(NSAttributedString(string: "first paragraph\nsecond paragraph\nthird paragraph",
            attributes: [.font: NSFont.systemFont(ofSize: 20)]))
        let range = try #require(manager.textContentManager?.documentRange)
        manager.ensureLayout(for: range)
        #expect(observer.fragments >= 3, "native layout still obtains its fragments from the original delegate")
        manager.hyphensManual(false)
        #expect(manager.delegate === observer)
    }

    @Test func nativeManualHyphenationDoesNotOverwriteAReplacementDelegate() throws {
        let view = NSTextView(usingTextLayoutManager: true)
        let manager = try #require(view.textLayoutManager)
        let original = NativeHyphenationObserver(), replacement = NativeHyphenationObserver()
        manager.delegate = original
        manager.hyphensManual()
        manager.delegate = replacement
        manager.hyphensManual(false)
        #expect(manager.delegate === replacement)
        let current = manager.usesHyphenation
        manager.hyphensManual().hyphensManual(false)
        #expect(manager.delegate === replacement && manager.usesHyphenation == current)
    }
}
#endif
