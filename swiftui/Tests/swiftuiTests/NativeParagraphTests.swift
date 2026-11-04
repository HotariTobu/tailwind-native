import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit
import CoreText

extension NativeControlTests {
    @Test func nativeParagraphHyphenationChangesRealLineBreaksAndKeepsSourceAndSelection() async throws {
        _ = NSApplication.shared
        let view = NSTextView(usingTextLayoutManager: true)
        view.frame = CGRect(x: 0, y: 0, width: 110, height: 600)
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        defer { window.close() }
        let paragraph = NSMutableParagraphStyle()
        paragraph.usesDefaultHyphenation = false
        paragraph.hyphenationFactor = 0
        paragraph.paragraphSpacing = 7
        let string = "acknowledgement acknowledgement acknowledgement"
        let source = NSAttributedString(string: string, attributes: [
            .font: NSFont.systemFont(ofSize: 20), .foregroundColor: NSColor.blue,
            NSAttributedString.Key(kCTLanguageAttributeName as String): "en-US",
            .paragraphStyle: paragraph.copy()])
        view.textStorage?.setAttributedString(source)
        view.setSelectedRange(NSRange(location: 1, length: 3))
        try #require(window.makeFirstResponder(view))
        let manager = try #require(view.textLayoutManager)
        func breaks() throws -> [Int] {
            let range = try #require(manager.textContentManager?.documentRange)
            manager.ensureLayout(for: range)
            var ends: [Int] = []
            manager.enumerateTextLayoutFragments(from: range.location, options: [.ensuresLayout]) { fragment in
                for line in fragment.textLineFragments { ends.append(NSMaxRange(line.characterRange)) }
                return true
            }
            return ends
        }
        let baseline = try breaks()
        try #require(baseline.count > 1)
        for automatic in [true, false, true] {
            let value = automatic ? source.hyphensAuto() : source.hyphensNone()
            view.textStorage?.beginEditing()
            value.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: value.length)) { style, range, _ in
                view.textStorage?.addAttribute(.paragraphStyle, value: style!, range: range)
            }
            view.textStorage?.endEditing()
            let actual = try breaks()
            if automatic { #expect(actual != baseline) } else { #expect(actual == baseline) }
            #expect(view.string == string && view.selectedRange() == NSRange(location: 1, length: 3))
            #expect(window.firstResponder === view && view.isEditable && view.isSelectable)
            let style = try #require(view.textStorage?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
            #expect(style.paragraphSpacing == 7)
            #expect(view.textStorage?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .blue)
        }
        #expect((source.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.usesDefaultHyphenation == false)
    }

    @Test func nativeDisabledHyphenationIgnoresSoftHyphensAndKeepsTheNativeEditor() async throws {
        _ = NSApplication.shared
        let view = NSTextView(usingTextLayoutManager: true)
        view.frame = CGRect(x: 0, y: 0, width: 100, height: 500)
        view.textContainerInset = .zero; view.textContainer?.lineFragmentPadding = 0
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = view
        defer { window.close() }
        let paragraph = NSMutableParagraphStyle()
        paragraph.usesDefaultHyphenation = true
        paragraph.paragraphSpacing = 7
        let string = "ack\u{00ad}nowledgement ack\u{00ad}nowledgement"
        let source = NSAttributedString(string: string, attributes: [
            .font: NSFont.systemFont(ofSize: 20), .foregroundColor: NSColor.blue,
            NSAttributedString.Key(kCTLanguageAttributeName as String): "en-US",
            .paragraphStyle: paragraph.copy()])
        view.textStorage?.setAttributedString(source)
        try #require(window.makeFirstResponder(view))
        view.setSelectedRange(NSRange(location: string.utf16.count, length: 0))
        view.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        let marked = view.markedRange(), selection = view.selectedRange(), text = view.string
        try #require(view.hasMarkedText())
        let manager = try #require(view.textLayoutManager)
        func breaks() throws -> [Int] {
            let range = try #require(manager.textContentManager?.documentRange)
            manager.ensureLayout(for: range)
            var ends: [Int] = []
            manager.enumerateTextLayoutFragments(from: range.location, options: [.ensuresLayout]) { fragment in
                ends += fragment.textLineFragments.map { NSMaxRange($0.characterRange) }
                return true
            }
            return ends
        }
        for disabled in [true, false, true] {
            let formatted = disabled ? source.hyphensNone() : source.hyphensAuto()
            view.textStorage?.beginEditing()
            formatted.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: formatted.length)) { style, range, _ in
                view.textStorage?.addAttribute(.paragraphStyle, value: style!, range: range)
            }
            view.textStorage?.endEditing()
            let ends = try breaks()
            if disabled {
                #expect(!ends.contains { $0 > 0 && $0 <= source.length && (string as NSString).character(at: $0 - 1) == 0x00ad })
            }
            #expect(window.firstResponder === view && view.isEditable && view.isSelectable)
            #expect(view.string == text && view.selectedRange() == selection)
            #expect(view.hasMarkedText() && view.markedRange() == marked)
            let style = try #require(view.textStorage?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
            #expect(style.usesDefaultHyphenation == !disabled)
            if disabled { #expect(style.hyphenationFactor == 0) }
            #expect(style.paragraphSpacing == 7)
            #expect(view.textStorage?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .blue)
        }
        #expect((source.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.usesDefaultHyphenation == true)
        #expect(source.string == string)
        view.unmarkText()
        view.insertText("!", replacementRange: view.selectedRange())
        #expect(view.string.hasSuffix("仮!"))
    }

    @Test func nativeParagraphJustificationAndIndentChangeLayoutWithoutChangingTextOrSelection() async throws {
        _ = NSApplication.shared
        let view = NSTextView(usingTextLayoutManager: true)
        view.frame = CGRect(x: 0, y: 0, width: 220, height: 240)
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = true
        view.backgroundColor = .white
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        defer { window.close() }
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left
        paragraph.headIndent = 12
        paragraph.firstLineHeadIndent = 12
        paragraph.tailIndent = -8
        paragraph.paragraphSpacing = 3
        let string = "Alpha beta gamma delta epsilon zeta eta theta iota kappa\nSecond paragraph words"
        let source = NSAttributedString(string: string, attributes: [.font: NSFont.systemFont(ofSize: 20),
            .foregroundColor: NSColor.black, .paragraphStyle: paragraph.copy()])
        view.textStorage?.setAttributedString(source)
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let manager = try #require(view.textLayoutManager)
        func layoutLines() throws -> [(range: NSRange, frame: CGRect, first: CGPoint)] {
            let range = try #require(manager.textContentManager?.documentRange)
            manager.ensureLayout(for: range)
            var lines: [(NSRange, CGRect, CGPoint)] = []
            manager.enumerateTextLayoutFragments(from: range.location, options: [.ensuresLayout]) { fragment in
                for line in fragment.textLineFragments {
                    let position = line.locationForCharacter(at: line.characterRange.location)
                    lines.append((line.characterRange, line.typographicBounds,
                        CGPoint(x: fragment.layoutFragmentFrame.minX + line.typographicBounds.minX + position.x,
                                y: fragment.layoutFragmentFrame.minY + line.typographicBounds.minY + position.y)))
                }
                return true
            }
            return lines
        }
        func image() throws -> Data {
            view.needsDisplay = true
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            return try #require(bitmap.representation(using: .png, properties: [:]))
        }
        func apply(_ value: NSAttributedString) {
            view.textStorage?.beginEditing()
            value.enumerateAttributes(in: NSRange(location: 0, length: value.length)) { attributes, range, _ in
                view.textStorage?.setAttributes(attributes, range: range)
            }
            view.textStorage?.endEditing()
        }
        view.setSelectedRange(NSRange(location: 6, length: 4))
        try #require(window.makeFirstResponder(view))
        let plain = try layoutLines(), plainImage = try image()
        try #require(plain.count >= 3)
        let selection = view.selectedRange()
        let role = try #require(view.accessibilityRole())
        let justified = source.textJustify()
        apply(justified)
        let justifiedLines = try layoutLines()
        #expect(justifiedLines.count == plain.count)
        #expect(justifiedLines[0].frame.width > plain[0].frame.width)
        #expect(try image() != plainImage)
        #expect(view.string == string && view.selectedRange() == selection)
        #expect(window.firstResponder === view)
        #expect(view.accessibilityRole() == role && view.isSelectable)
        for units in [2.0, -1.0, 0.0, 3.0] {
            apply(justified.indent(units))
            let lines = try layoutLines()
            #expect(abs(lines[0].first.x - (12 + units * 4)) < 0.01)
            #expect(abs(lines[1].first.x - 12) < 0.01)
            #expect(view.string == string && view.selectedRange() == selection)
            #expect(window.firstResponder === view)
        }
        #expect(source.string == string)
        let original = try #require(source.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        #expect(original.alignment == .left && original.firstLineHeadIndent == 12)
        let result = justified.indent(2).indent(3)
        let style = try #require(result.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        #expect(style.firstLineHeadIndent == 24)
        #expect(style.headIndent == 12 && style.tailIndent == -8 && style.paragraphSpacing == 3)
        #expect(style.alignment == .justified)
        #expect(result.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == source.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
        #expect(result.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == NSColor.black)
        // A paragraph-style value also applies to an empty native editor's future input.
        let typingStyle = paragraph.textJustify().indent(2)
        view.isEditable = true
        view.textStorage?.setAttributedString(NSAttributedString(string: ""))
        view.setSelectedRange(NSRange(location: 0, length: 0))
        view.defaultParagraphStyle = typingStyle
        view.typingAttributes = [.font: NSFont.systemFont(ofSize: 20), .paragraphStyle: typingStyle, .foregroundColor: NSColor.black]
        view.insertText(string, replacementRange: NSRange(location: NSNotFound, length: 0))
        let typedLines = try layoutLines()
        #expect(view.string == string)
        #expect(abs(typedLines[0].first.x - 20) < 0.01)
        let typedStyle = try #require(view.textStorage?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        #expect(typedStyle.alignment == .justified && typedStyle.firstLineHeadIndent == 20)
        #expect(window.firstResponder === view)
        view.setSelectedRange(NSRange(location: 6, length: 4))
        view.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 6, length: 4))
        try #require(view.hasMarkedText())
        let composingText = view.string, composingSelection = view.selectedRange(), marked = view.markedRange()
        let composing = NSAttributedString(attributedString: try #require(view.textStorage))
        apply(composing.textJustify().indent(-1))
        _ = try layoutLines()
        #expect(view.hasMarkedText() && view.markedRange() == marked)
        #expect(view.selectedRange() == composingSelection && view.string == composingText)
        #expect(window.firstResponder === view)
        view.unmarkText()
    }
}
#endif
