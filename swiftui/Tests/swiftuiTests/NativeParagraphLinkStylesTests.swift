#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
import Foundation
#if os(macOS)
import AppKit
#elseif os(iOS) || os(tvOS) || os(visionOS)
import UIKit
#endif
import Testing
@testable import swiftui

@Test func paragraphLinkStylesKeepImmutableSourceAndNativeAttributes() throws {
    let source = NSMutableAttributedString(string: "a link b")
    let range = NSRange(location: 2, length: 4)
    source.addAttribute(.link, value: "https://example.invalid", range: range)
    let custom = NSAttributedString.Key("Caller.attribute")
    source.addAttribute(custom, value: "kept", range: range)
    let styles = TW.LinkStyles(style: [custom: "normal"], focused: [custom: "focus"],
                              hovered: [custom: "hover"], pressed: [custom: "press"])
    let result = source.linkStyles(styles, in: range)
    #expect(source.attribute(twNativeParagraphLinkStylesKey, at: 2, effectiveRange: nil) == nil)
    #expect(result.string == source.string)
    #expect(result.attribute(.link, at: 2, effectiveRange: nil) as? String == "https://example.invalid")
    #expect(result.attribute(custom, at: 2, effectiveRange: nil) as? String == "kept")
    #expect(result.attribute(twNativeParagraphLinkStylesKey, at: 0, effectiveRange: nil) == nil)
    let value = try #require(result.attribute(twNativeParagraphLinkStylesKey, at: 2, effectiveRange: nil) as? TWNativeParagraphLinkStylesValue)
    #expect(value.styles.pressed[custom] as? String == "press")
    source.replaceCharacters(in: range, with: "changed")
    #expect(result.string == "a link b")
    #expect(result.isEqual(to: result.linkStyles(styles, in: range)))
}

@Test func paragraphLinkStylesSupportEmptySource() {
    let source = NSAttributedString(string: "")
    #expect(source.linkStyles(TW.LinkStyles()).length == 0)
}

@Test func paragraphLinkDeclarationsKeepRawUTF16IntervalsDespiteStyleBoundaries() {
    let source = NSMutableAttributedString(string: "  😀link  next")
    let range = NSRange(location: 0, length: 8)
    source.addAttribute(.link, value: "https://example.invalid", range: range)
    let styled = source.linkStyles(TW.LinkStyles(), in: NSRange(location: 4, length: 2))
    let declarations = twNativeParagraphLinkDeclarations(styled)
    #expect(declarations.count == 1)
    #expect(declarations.first?.key == TWNativeParagraphLinkKey(location: 0, length: 8, occurrence: 0))
}

@Test func paragraphLinkStatesMergeNativeAttributesWithoutChangingDestination() throws {
    let key = NSAttributedString.Key("Caller.state")
    let source = NSMutableAttributedString(string: "link other")
    source.addAttribute(.link, value: "original", range: NSRange(location: 0, length: 4))
    let styled = source.linkStyles(TW.LinkStyles(style: [key: "normal"], focused: [key: "focus"],
        hovered: [key: "hover"], pressed: [key: "press", .link: "wrong"]), in: NSRange(location: 0, length: 4))
    let declarations = twNativeParagraphLinkDeclarations(styled)
    let link = try #require(declarations.first?.key)
    let active = twNativeParagraphStyledLinks(styled, declarations: declarations,
                                             focused: link, hovered: link, pressed: link)
    #expect(active.attribute(key, at: 0, effectiveRange: nil) as? String == "press")
    #expect(active.attribute(.link, at: 0, effectiveRange: nil) as? String == "original")
    #expect(active.attribute(key, at: 5, effectiveRange: nil) == nil)
    let normal = twNativeParagraphStyledLinks(styled, declarations: declarations,
                                             focused: nil, hovered: nil, pressed: nil)
    #expect(normal.attribute(key, at: 0, effectiveRange: nil) as? String == "normal")
    #expect(styled.attribute(key, at: 0, effectiveRange: nil) == nil)
}

@Test func paragraphLinkStylesSnapshotMutableNativeParagraphAttributes() throws {
    let paragraph = NSMutableParagraphStyle()
    paragraph.firstLineHeadIndent = 7
    let styles = TW.LinkStyles(hovered: [.paragraphStyle: paragraph])
    let source = NSMutableAttributedString(string: "link")
    source.addAttribute(.link, value: "destination", range: NSRange(location: 0, length: 4))
    let attached = source.linkStyles(styles)
    paragraph.firstLineHeadIndent = 90
    let value = try #require(attached.attribute(twNativeParagraphLinkStylesKey, at: 0, effectiveRange: nil) as? TWNativeParagraphLinkStylesValue)
    let snapshot = try #require(value.styles.hovered[.paragraphStyle] as? NSParagraphStyle)
    #expect(snapshot.firstLineHeadIndent == 7)
    #expect(!(snapshot is NSMutableParagraphStyle))
    let declarations = twNativeParagraphLinkDeclarations(attached)
    let key = try #require(declarations.first?.key)
    let active = twNativeParagraphStyledLinks(attached, declarations: declarations,
                                             focused: nil, hovered: key, pressed: nil)
    #expect((active.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.firstLineHeadIndent == 7)
}

#if os(macOS)
@MainActor @Test func paragraphLinkPaintOnlyOverridesResolvedExplicitAttributes() throws {
    _ = NSApplication.shared
    let range = NSRange(location: 0, length: 4)
    let raw = NSMutableAttributedString(string: "link other", attributes: [.foregroundColor: NSColor.black])
    raw.addAttribute(.link, value: "destination", range: range)
    let styled = raw.linkStyles(TW.LinkStyles(style: [.foregroundColor: NSColor.red],
                                            hovered: [.font: NSFont.systemFont(ofSize: 30)]), in: range)
    let declarations = twNativeParagraphLinkDeclarations(styled)
    let rendered = twNativeParagraphStyledLinks(styled, declarations: declarations,
                                               focused: nil, hovered: declarations.first?.key, pressed: nil)
    let storage = NSTextStorage(attributedString: rendered), manager = NSLayoutManager()
    storage.addLayoutManager(manager)
    let container = NSTextContainer(size: CGSize(width: 200, height: 100)); manager.addTextContainer(container)
    let view = NSTextView(frame: .zero, textContainer: container)
    view.setSelectedRange(NSRange(location: 0, length: 0))
    let selection = TWNativeParagraphLinkSelection(manager)
    let native: [NSAttributedString.Key: Any] = [.foregroundColor: NSColor.blue, .cursor: NSCursor.pointingHand]
    var effective = NSRange(location: 0, length: raw.length)
    let active = try #require(twNativeParagraphLinkTemporaryAttributes(manager, attributes: native,
        drawingToScreen: true, character: 0, effectiveRange: &effective, selection: selection))
    #expect((active[.foregroundColor] as? NSColor)?.isEqual(NSColor.red) == true)
    #expect(active[.font] == nil)
    #expect(active[.cursor] as? NSCursor === NSCursor.pointingHand)
    #expect(effective == range)
    view.selectedTextAttributes = [.foregroundColor: NSColor.green]
    view.setSelectedRange(range)
    let selected = try #require(twNativeParagraphLinkTemporaryAttributes(manager, attributes: native,
        drawingToScreen: true, character: 0, effectiveRange: nil, selection: selection))
    #expect((selected[.foregroundColor] as? NSColor)?.isEqual(NSColor.blue) == true)
    #expect(twNativeParagraphLinkTemporaryAttributes(manager, attributes: native,
        drawingToScreen: false, character: 0, effectiveRange: nil) == nil)
    let fontOnly = raw.linkStyles(TW.LinkStyles(hovered: [.font: NSFont.systemFont(ofSize: 30)]), in: range)
    let fontDeclarations = twNativeParagraphLinkDeclarations(fontOnly)
    let fontRendered = twNativeParagraphStyledLinks(fontOnly, declarations: fontDeclarations,
        focused: nil, hovered: fontDeclarations.first?.key, pressed: nil)
    #expect(fontRendered.attribute(twNativeParagraphLinkPaintKey, at: 0, effectiveRange: nil) == nil)
}
#endif

#endif
