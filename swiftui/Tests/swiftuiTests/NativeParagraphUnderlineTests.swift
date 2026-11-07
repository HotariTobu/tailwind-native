#if os(macOS)
import AppKit
import Testing
@testable import swiftui

@MainActor @Test func paragraphUnderlineSourcePreservesNativeShapeAndIsolatesInk() throws {
    let font = NSFont.systemFont(ofSize: 24)
    let image = NSImage(size: CGSize(width: 19, height: 17))
    let attachment = NSTextAttachment()
    attachment.attachmentCell = NSTextAttachmentCell(imageCell: image)
    let source = NSMutableAttributedString(string: "link 😀 ", attributes: [
        .font: font, .foregroundColor: NSColor.blue, .underlineColor: NSColor.red,
        .underlineStyle: NSUnderlineStyle.double.rawValue, .link: "https://example.invalid",
        .backgroundColor: NSColor.yellow, .shadow: NSShadow()
    ])
    source.append(NSAttributedString(attachment: attachment))
    #expect(TWNativeParagraphUnderline.supportsAttachments(source))
    let native = try #require(TWNativeParagraphUnderline.layout(source, width: 240, padding: 0))
    let row = NSRange(location: 0, length: source.length)
    let painted = try #require(TWNativeParagraphUnderline.source(source, attachments: native.attachments, row: row))
    let isolated = try #require(TWNativeParagraphUnderline.layout(painted, width: 240, padding: 0))
    #expect(painted.string == source.string && painted.length == 9)
    #expect(source.attribute(.link, at: 0, effectiveRange: nil) != nil)
    #expect(painted.attribute(.link, at: 0, effectiveRange: nil) == nil)
    #expect(painted.attribute(.shadow, at: 0, effectiveRange: nil) == nil)
    #expect(painted.attribute(.backgroundColor, at: 0, effectiveRange: nil) == nil)
    #expect(painted.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .clear)
    #expect(painted.attribute(.underlineStyle, at: 0, effectiveRange: nil) as? Int == NSUnderlineStyle.double.rawValue)
    #expect(painted.attribute(.underlineColor, at: 0, effectiveRange: nil) as? NSColor == .red)
    #expect(painted.attribute(.underlineStyle, at: 8, effectiveRange: nil) == nil)
    for index in 0..<source.length {
        #expect(painted.attribute(.font, at: index, effectiveRange: nil) as? NSFont
            == source.attribute(.font, at: index, effectiveRange: nil) as? NSFont)
    }
    #expect(painted.attribute(.attachment, at: 8, effectiveRange: nil) as? NSTextAttachment !== attachment)
    #expect(source.attribute(.attachment, at: 8, effectiveRange: nil) as? NSTextAttachment === attachment)
    #expect(native.lines.map(\.characters) == isolated.lines.map(\.characters))
    for (original, copy) in zip(native.lines, isolated.lines) {
        #expect(original.positions == copy.positions)
        #expect(original.fragment.typographicBounds == copy.fragment.typographicBounds)
        #expect(original.fragment.glyphOrigin == copy.fragment.glyphOrigin)
    }
}

private final class UnderlineOffsetCell: NSTextAttachmentCell {
    override func cellBaselineOffset() -> NSPoint { CGPoint(x: 3, y: -5) }
}
@MainActor @Test func paragraphUnderlineRejectsCustomCellsAndImplicitNativeLinkPaint() {
    let attachment = NSTextAttachment()
    attachment.attachmentCell = UnderlineOffsetCell(imageCell: NSImage(size: CGSize(width: 19, height: 17)))
    #expect(!TWNativeParagraphUnderline.supportsAttachments(NSAttributedString(attachment: attachment)))
    let link = NSAttributedString(string: "link", attributes: [
        .font: NSFont.systemFont(ofSize: 24), .foregroundColor: NSColor.black,
        .link: "https://example.invalid", .underlineStyle: NSUnderlineStyle.single.rawValue
    ])
    #expect(TWNativeParagraphUnderline.source(link, attachments: [], row: NSRange(location: 0, length: link.length)) == nil)
}

@MainActor @Test func paragraphNativeGeometryRefreshesWhenSameImageChangesSize() throws {
    let image = NSImage(size: CGSize(width: 19, height: 17))
    let attachment = NSTextAttachment()
    attachment.attachmentCell = NSTextAttachmentCell(imageCell: image)
    let source = NSMutableAttributedString(string: "before ", attributes: [
        .font: NSFont.systemFont(ofSize: 24), .twNativeModernLineHeight: true
    ])
    source.append(NSAttributedString(attachment: attachment))
    source.addAttribute(.twNativeModernLineHeight, value: true, range: NSRange(location: 0, length: source.length))
    let unchangedAttributedCopy = NSAttributedString(attributedString: source)
    let storage = NSTextStorage(attributedString: source)
    let geometry = TWNativeParagraphLineGeometry()
    geometry.prepare(source: source, storage: storage, width: 240, padding: 0)
    let before = try #require(geometry.lines[0])
    image.size = CGSize(width: 37, height: 80)
    #expect(source.isEqual(to: unchangedAttributedCopy))
    geometry.prepare(source: source, storage: storage, width: 240, padding: 0)
    let after = try #require(geometry.lines[0])
    // Independently let the original native modern control lay out the changed image.
    let native = NSTextView(usingTextLayoutManager: true)
    native.textContainerInset = .zero
    native.textContainer?.lineFragmentPadding = 0
    native.textContainer?.widthTracksTextView = false
    native.textContainer?.heightTracksTextView = false
    native.textContainer?.size = CGSize(width: 240, height: 1000)
    native.font = NSFont.systemFont(ofSize: 24)
    native.textStorage?.setAttributedString(source)
    let manager = try #require(native.textLayoutManager), content = try #require(manager.textContentManager)
    manager.ensureLayout(for: content.documentRange)
    var expected: NSTextLineFragment?
    manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
        expected = fragment.textLineFragments.first
        return false
    }
    let line = try #require(expected)
    #expect(after.height == line.typographicBounds.height)
    #expect(after.baseline == line.glyphOrigin.y)
    #expect(after.height != before.height || after.baseline != before.baseline)
}
#endif
