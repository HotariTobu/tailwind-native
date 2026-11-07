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

    @Test func customPreservedTabsKeepSourceAndReachCSSStops() throws {
        let font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
        let space = ("0" as NSString).size(withAttributes: [.font: font]).width
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left
        paragraph.paragraphSpacing = 7
        paragraph.tabStops = [NSTextTab(textAlignment: .left, location: 25)]
        paragraph.defaultTabInterval = 28
        let source = NSAttributedString(string: "0000\tX", attributes: [.font: font, .paragraphStyle: paragraph.copy()])
        let baseline = NSAttributedString(attributedString: source)
        let cases: [(TW.TabSize, CGFloat)] = [(.default, 8 * space), (.spaces(4.25), 8.5 * space), (.points(40), 80), (.points(0), 4 * space)]
        for (tabSize, expected) in cases {
            let display = twParagraphWhitespace(source, mode: .pre, tabSize: tabSize, font: font)
            #expect(display.string == source.string && source.isEqual(to: baseline))
            let style = try #require(display.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
            #expect(style.paragraphSpacing == 7 && style.lineBreakMode == .byClipping)
            #expect(positions(display, width: 500, whitespace: .pre)[5].x == expected)
            let mapping = TWParagraphWhitespaceMapping(source: source, mode: .pre)
            #expect(mapping.boundaries == Array(0...source.length))
        }
        let native = twParagraphWhitespace(source, mode: .pre)
        let nativeStyle = try #require(native.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        #expect(nativeStyle.tabStops == paragraph.tabStops && nativeStyle.defaultTabInterval == 28)
        let collapsed = twParagraphWhitespace(source, mode: .normal, tabSize: .points(0), font: font)
        #expect(collapsed.string == "0000 X" && collapsed.attribute(TWParagraphTabGrid.key, at: 0, effectiveRange: nil) == nil)
    }

    @Test func tabGridUsesBlockKernAcrossColorRunsAndIgnoresInlineKern() {
        let font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
        let space = ("0" as NSString).size(withAttributes: [.font: font]).width
        let source = NSMutableAttributedString(string: "000\tX", attributes: [.font: font])
        let whole = NSRange(location: 0, length: source.length)
        let inline = NSRange(location: 4, length: 1)
        source.addAttribute(.foregroundColor, value: NSColor.red, range: inline)
        source.addAttribute(.kern, value: 2, range: whole)
        var short = NSRange(), longest = NSRange()
        let kern = source.attribute(.kern, at: 0, effectiveRange: &short) as? NSNumber
        _ = source.attribute(.kern, at: 0, longestEffectiveRange: &longest, in: whole)
        #expect(kern?.doubleValue == 2 && longest == whole)
        print("TAB_BLOCK_KERN_RANGES", short, longest)
        let block = twParagraphWhitespace(source, mode: .pre, tabSize: .default, font: font)
        #expect(positions(block, width: 500, whitespace: .pre)[4].x == 8 * (space + 2))

        source.removeAttribute(.kern, range: whole)
        source.addAttribute(.kern, value: 15, range: inline)
        source.addAttribute(.font, value: NSFont.monospacedSystemFont(ofSize: 24, weight: .bold), range: inline)
        let styled = twParagraphWhitespace(source, mode: .pre, tabSize: .default, font: font)
        #expect(positions(styled, width: 500, whitespace: .pre)[4].x == 8 * space)
        #expect(styled.string == source.string)
    }

    @Test func normalAndPreLineKeepRichSourceMappingsAndNativeWordWrapping() throws {
        let raw = "  A \t \r\n  B   C \r D  "
        let original = NSMutableAttributedString(string: raw, attributes: [.font: NSFont.systemFont(ofSize: 20)])
        let b = (raw as NSString).range(of: "B")
        original.addAttributes([.foregroundColor: NSColor.red, .link: URL(string: "https://example.invalid/b")!], range: b)
        let snapshot = NSAttributedString(attributedString: original)
        let rawMapping = TWParagraphWhitespaceMapping(source: original, mode: .pre)
        for (mode, expected) in [(TW.ParagraphWhitespace.normal, "A B C D"), (.preLine, "A\nB C\nD")] {
            let display = twParagraphWhitespace(original, mode: mode)
            #expect(display.string == expected)
            let mapped = try #require(rawMapping.remap(b, to: TWParagraphWhitespaceMapping(source: original, mode: mode)))
            #expect((display.string as NSString).substring(with: mapped) == "B")
            #expect(display.attribute(.foregroundColor, at: mapped.location, effectiveRange: nil) as? NSColor == .red)
            #expect(display.attribute(.link, at: mapped.location, effectiveRange: nil) as? URL == URL(string: "https://example.invalid/b"))
            #expect((display.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.lineBreakMode == .byWordWrapping)
            let (storage, manager, box) = layout(display, width: 35)
            var rowCount = 0
            manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: box)) { _, _, _, _, _ in rowCount += 1 }
            #expect(rowCount > 1 && storage.string == expected)
            #expect(TWParagraphWhitespaceMapping(source: original, mode: mode).remap(mapped, to: rawMapping) == b)
            #expect(original.isEqual(to: snapshot))
        }
    }

    @Test func physicalWhitespaceContainersKeepNativeAlignmentTabsAndColumnFlow() throws {
        for name in ["Menlo-Regular", "Menlo-Italic"] { for size: CGFloat in [20, 30] { for tabs in 0...2 {
            let font = try #require(NSFont(name: name, size: size))
            for direction: NSWritingDirection in [.leftToRight, .rightToLeft] {
                for alignment: NSTextAlignment in [.left, .center, .right] {
                    let paragraph = NSMutableParagraphStyle()
                    paragraph.lineBreakMode = .byClipping; paragraph.alignment = alignment; paragraph.baseWritingDirection = direction
                    if tabs == 1 {
                        paragraph.tabStops = []
                        paragraph.defaultTabInterval = (" " as NSString).size(withAttributes: [.font: font]).width * 4
                    } else if tabs == 2 {
                        paragraph.tabStops = [75, 180, 360].map { NSTextTab(textAlignment: .left, location: $0) }
                        paragraph.defaultTabInterval = 75
                    }
                    let source = NSAttributedString(string: "a\tb\nabcdefghijk\tC\nx\tY  \nאב\tגד\n汉😀\nA B abcdefghijk",
                        attributes: [.font: font, .paragraphStyle: paragraph, .foregroundColor: NSColor.red])
                    let original = NSAttributedString(attributedString: source)
                    var flows: [[String]] = [], nativeSources: [NSAttributedString] = []
                    for physical in [false, true] {
                        let storage = NSTextStorage(attributedString: source), manager = NSLayoutManager()
                        manager.backgroundLayoutEnabled = false; storage.addLayoutManager(manager)
                        let delegate = TWParagraphWhitespaceLayout(source: source); manager.delegate = delegate
                        var containers: [NSTextContainer] = []
                        for _ in 0..<source.length {
                            let container: NSTextContainer
                            if physical {
                                let extended = TWParagraphWhitespaceContainer(size: CGSize(width: 400, height: 48))
                                extended.setLogicalWidth(50); container = extended
                            } else { container = NSTextContainer(size: CGSize(width: 50, height: 48)) }
                            container.lineFragmentPadding = 0; manager.addTextContainer(container); containers.append(container)
                            for installed in containers { manager.ensureLayout(for: installed) }
                            if NSMaxRange(manager.characterRange(forGlyphRange: manager.glyphRange(for: container), actualGlyphRange: nil)) == source.length { break }
                        }
                        let last = try #require(containers.last)
                        #expect(NSMaxRange(manager.characterRange(forGlyphRange: manager.glyphRange(for: last), actualGlyphRange: nil)) == source.length)
                        let measured = TWParagraphWhitespaceBounds(source: source, mode: .pre)
                        for container in containers {
                            let bounds = measured.bounds(in: manager, container: container)
                            var outlines = CGRect.null
                            let range = manager.glyphRange(for: container)
                            for index in range.location..<NSMaxRange(range) where !manager.propertyForGlyph(at: index).contains(.controlCharacter)
                                && !manager.propertyForGlyph(at: index).contains(.null) {
                                let character = manager.characterIndexForGlyph(at: index)
                                let nativeFont = try #require(storage.attribute(.font, at: character, effectiveRange: nil) as? NSFont)
                                let ink = nativeFont.boundingRect(forGlyph: manager.glyph(at: index))
                                let line = manager.lineFragmentRect(forGlyphAt: index, effectiveRange: nil)
                                let point = manager.location(forGlyphAt: index)
                                if !ink.isEmpty { outlines = outlines.union(CGRect(x: line.minX + point.x + ink.minX,
                                    y: line.minY + point.y - ink.maxY, width: ink.width, height: ink.height)) }
                            }
                            #expect(bounds.width.isFinite && bounds.height.isFinite)
                            #expect(outlines.isNull || bounds.contains(outlines))
                        }
                        flows.append(containers.map { container in
                            let range = manager.glyphRange(for: container)
                            return "\(range):" + (range.location..<NSMaxRange(range)).map { index in
                                let rect = manager.lineFragmentRect(forGlyphAt: index, effectiveRange: nil)
                                let point = manager.location(forGlyphAt: index)
                                return "\(rect.minX + point.x),\(rect.minY + point.y)"
                            }.joined(separator: ";")
                        })
                        nativeSources.append(NSAttributedString(attributedString: storage))
                        withExtendedLifetime(delegate) {}
                    }
                    #expect(flows[0] == flows[1])
                    #expect(nativeSources[0].isEqual(to: nativeSources[1]))
                    #expect(source.isEqual(to: original))
                }
            }
        } } }
    }

    @Test func whitespacePointQueriesMatchIndependentNativeUnicodeRows() throws {
        for name in ["Menlo-Regular", "Menlo-Italic"] { for size: CGFloat in [20, 30] { for tabs in 0...2 {
            let font = try #require(NSFont(name: name, size: size))
            for direction: NSWritingDirection in [.leftToRight, .rightToLeft] { for alignment: NSTextAlignment in [.left, .center, .right] {
                let paragraph = NSMutableParagraphStyle(); paragraph.alignment = alignment; paragraph.baseWritingDirection = direction
                if tabs == 1 { paragraph.tabStops = []; paragraph.defaultTabInterval = (" " as NSString).size(withAttributes: [.font: font]).width * 4 }
                if tabs == 2 { paragraph.tabStops = [75, 180, 360].map { NSTextTab(textAlignment: .left, location: $0) }; paragraph.defaultTabInterval = 75 }
                let source = NSAttributedString(string: "\n  a\tb  \n\nabcdefghijk\tC\nאב漢字 👩‍💻 a\u{00A0}b shy\u{00AD}word\nA B abcdefghijk",
                    attributes: [.font: font, .paragraphStyle: paragraph])
                let original = NSAttributedString(attributedString: source)
                for mode in [TW.ParagraphWhitespace.pre, .nowrap] {
                    let display = twParagraphWhitespace(source, mode: mode)
                    let referenceStorage = NSTextStorage(attributedString: display), reference = NSLayoutManager()
                    referenceStorage.addLayoutManager(reference)
                    let ideal = display.boundingRect(with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude), options: [.usesLineFragmentOrigin]).width
                    let referenceBox = NSTextContainer(size: CGSize(width: max(50, ideal), height: 10_000))
                    referenceBox.lineFragmentPadding = 0; reference.addTextContainer(referenceBox)
                    let referenceFormat = mode == .pre ? TWParagraphWhitespaceLayout(source: display) : nil
                    reference.delegate = referenceFormat; reference.ensureLayout(for: referenceBox)
                    let storage = NSTextStorage(attributedString: display), actual = TWParagraphWhitespaceLayoutManager()
                    storage.addLayoutManager(actual)
                    let box = TWParagraphWhitespaceContainer(size: referenceBox.size); box.setLogicalWidth(50)
                    box.lineFragmentPadding = 0; actual.addTextContainer(box)
                    let actualFormat = mode == .pre ? TWParagraphWhitespaceLayout(source: display) : nil
                    actual.delegate = actualFormat; actual.whitespaceBounds = TWParagraphWhitespaceBounds(source: display, mode: mode)
                    actual.ensureLayout(for: box)
                    for glyph in 0..<actual.numberOfGlyphs {
                        let properties = actual.propertyForGlyph(at: glyph)
                        if properties.contains(.null) { continue }
                        let character = actual.characterIndexForGlyph(at: glyph), other = reference.glyphIndexForCharacter(at: character)
                        let rect = reference.boundingRect(forGlyphRange: NSRange(location: other, length: 1), in: referenceBox)
                        let otherLine = reference.lineFragmentRect(forGlyphAt: other, effectiveRange: nil), otherPoint = reference.location(forGlyphAt: other)
                        let referencePoint = rect.isEmpty || rect.isNull
                            ? CGPoint(x: otherLine.minX + otherPoint.x, y: otherLine.midY)
                            : CGPoint(x: rect.minX + rect.width * 0.25, y: rect.midY)
                        var lineGlyphs = NSRange()
                        let line = actual.lineFragmentRect(forGlyphAt: glyph, effectiveRange: &lineGlyphs)
                        // Native control glyph locations can be clamped too. A
                        // line's first glyph gives the actual logical-row origin.
                        let anchor = properties.contains(.controlCharacter) ? lineGlyphs.location : glyph
                        let point = actual.location(forGlyphAt: anchor)
                        let referenceAnchor = reference.glyphIndexForCharacter(at: actual.characterIndexForGlyph(at: anchor))
                        let referenceLine = reference.lineFragmentRect(forGlyphAt: referenceAnchor, effectiveRange: nil)
                        let referenceOrigin = reference.location(forGlyphAt: referenceAnchor)
                        let nativePoint = CGPoint(x: referencePoint.x + line.minX + point.x - referenceLine.minX - referenceOrigin.x,
                            y: referencePoint.y + line.minY + point.y - referenceLine.minY - referenceOrigin.y)
                        let expected = reference.characterIndex(for: referencePoint, in: referenceBox, fractionOfDistanceBetweenInsertionPoints: nil)
                        #expect(actual.characterIndex(for: nativePoint, in: box, fractionOfDistanceBetweenInsertionPoints: nil) == expected,
                            "font=\(name) size=\(size) tabs=\(tabs) direction=\(direction.rawValue) alignment=\(alignment.rawValue) mode=\(mode) glyph=\(glyph) properties=\(properties) actualPoint=\(nativePoint) referencePoint=\(referencePoint)")
                    }
                    #expect(storage.isEqual(to: referenceStorage))
                    withExtendedLifetime((referenceFormat, actualFormat)) {}
                }
                #expect(source.isEqual(to: original))
            } }
        } } }
    }

    @Test func whitespaceAndModernLineGeometryPreserveNativeMetricsTogether() throws {
        let font = NSFont.systemFont(ofSize: 24)
        func nativeRows(_ text: NSAttributedString) -> [[CGFloat]] {
            let content = NSTextContentStorage(), manager = NSTextLayoutManager()
            content.addTextLayoutManager(manager)
            let box = NSTextContainer(size: CGSize(width: 1000, height: 1000)); box.lineFragmentPadding = 0
            manager.textContainer = box; content.textStorage?.setAttributedString(text)
            manager.ensureLayout(for: content.documentRange)
            var rows: [[CGFloat]] = []
            manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
                for line in fragment.textLineFragments { rows.append([line.typographicBounds.height, line.glyphOrigin.y]) }
                return true
            }
            return rows
        }
        for (height, points) in [(AttributedString.LineHeight.exact(points: 64), CGFloat(64)), (.multiple(factor: 1.5), CGFloat(36))] {
            let originalRule = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: height))
            let original = NSAttributedString(string: "abc\ndef", attributes: [.font: font, .paragraphStyle: originalRule])
            let snapshot = NSAttributedString(attributedString: original)
            for mode in [TW.ParagraphWhitespace.pre, .nowrap] {
                let display = twParagraphWhitespace(original, mode: mode)
                let native = NSAttributedString(string: mode == .pre ? "abc\ndef" : "abc def",
                    attributes: [.font: font, .paragraphStyle: originalRule])
                let expected = nativeRows(native)
                #expect(expected.allSatisfy { $0 == [points, 24] })
                #expect(nativeRows(display) == expected)
                #expect(original.isEqual(to: snapshot))
            }
        }
        let rule = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: .exact(points: 64)))
        let source = NSAttributedString(string: "  x\tY  \n漢😀 abcdefghijk",
            attributes: [.font: font, .paragraphStyle: rule, .twNativeModernLineHeight: true])
        let original = NSAttributedString(attributedString: source)
        let native = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: 50, height: 1000))
        native.count = 1; native.gap = 0; native.fill = .auto
        var first: TWNativeParagraphTextView?
        for mode: TW.ParagraphWhitespace? in [.pre, .normal, .preLine, .nowrap, nil, .pre] {
            let prepared = twParagraphWhitespace(source, mode: mode)
            let plan = twNativeParagraphPlan(prepared, proposal: ProposedViewSize(width: 50, height: 1000),
                count: 1, preferredWidth: nil, gap: 0, fill: .auto, whitespace: mode)
            native.committedPlan = plan
            native.update(source: prepared, font: font, whitespaceMapping: TWParagraphWhitespaceMapping(source: source, mode: mode))
            native.layout()
            let text = try #require(native.textViews.first)
            if let first { #expect(text === first) } else { first = text; text.setSelectedRange((prepared.string as NSString).range(of: "Y")) }
            #expect((native.storage.string as NSString).substring(with: text.selectedRange()) == "Y")
            let geometry = try #require((native.manager.delegate as? TWParagraphWhitespaceLayout)?.lineGeometry
                ?? native.manager.delegate as? TWNativeParagraphLineGeometry)
            #expect(geometry.unmatchedLines.isEmpty)
            let content = NSTextContentStorage(), modern = NSTextLayoutManager()
            content.addTextLayoutManager(modern)
            let box = NSTextContainer(size: CGSize(width: 50, height: 1000)); box.lineFragmentPadding = 0
            modern.textContainer = box; content.textStorage?.setAttributedString(prepared)
            modern.ensureLayout(for: content.documentRange)
            #expect(abs(plan.size.height - modern.usageBoundsForTextContainer.maxY) < 0.001)
            #expect(source.isEqual(to: original))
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
@MainActor private final class ParagraphWhitespaceReferenceLinks: NSObject, NSTextViewDelegate {
    var opened = 0
    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool { opened += 1; return true }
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
private struct ParagraphWhitespaceModernScene: View {
    let source: NSAttributedString
    let state: ParagraphWhitespaceState
    var body: some View {
        TW.columns(source, count: 1, columnGap: 0, whitespace: state.mode)
            .leading(16).font(.system(size: 24)).frame(width: 50, height: 140, alignment: .topLeading)
    }
}
extension NativeControlTests {
    @Test func nativeParagraphWhitespacePreservesInheritedModernLineHeight() async throws {
        try await withNativeApplication(testName: "nativeParagraphWhitespacePreservesInheritedModernLineHeight") {
            let font = NSFont.systemFont(ofSize: 24)
            let source = NSAttributedString(string: " A    B\n C", attributes: [.font: font, .foregroundColor: NSColor.red])
            let snapshot = NSAttributedString(attributedString: source), state = ParagraphWhitespaceState()
            let host = NSHostingView(rootView: ParagraphWhitespaceModernScene(source: source, state: state))
            host.frame = CGRect(x: 0, y: 0, width: 300, height: 180)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            let app = NSApplication.shared
            try #require(app.setActivationPolicy(.regular))
            app.activate()
            window.makeKeyAndOrderFront(nil)
            for _ in 0..<100 {
                if app.isActive && window.isKeyWindow { break }
                try await Task.sleep(for: .milliseconds(5))
            }
            try #require(app.isActive, "The fixture application must be active before native text checks")
            try #require(window.isKeyWindow, "The fixture window must be key before native text checks")
            @MainActor func find(_ view: NSView) -> TWNativeParagraphColumnsView? {
                (view as? TWNativeParagraphColumnsView) ?? view.subviews.lazy.compactMap { find($0) }.first
            }
            host.layoutSubtreeIfNeeded()
            let native = try #require(find(host)), text = try #require(native.textViews.first)
            let manager = ObjectIdentifier(native.manager), storage = ObjectIdentifier(native.storage)
            try #require(window.makeFirstResponder(text)); text.setSelectedRange((source.string as NSString).range(of: "B"))
            let originalRule = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: .exact(points: 64)))
            let board = NSPasteboard.withUniqueName(); defer { board.releaseGlobally() }
            for mode in [TW.ParagraphWhitespace.pre, .nowrap, .pre] {
                state.mode = mode
                try await Task.sleep(for: .milliseconds(40)); host.layoutSubtreeIfNeeded()
                try #require(find(host) === native && native.textViews.first === text && window.firstResponder === text)
                try #require(ObjectIdentifier(native.manager) == manager && ObjectIdentifier(native.storage) == storage)
                let expectedText = mode == .nowrap ? "A B C" : source.string
                try #require(native.storage.string == expectedText)
                let content = NSTextContentStorage(), reference = NSTextLayoutManager()
                content.addTextLayoutManager(reference)
                let box = NSTextContainer(size: CGSize(width: 1000, height: 1000)); box.lineFragmentPadding = 0
                reference.textContainer = box
                content.textStorage?.setAttributedString(NSAttributedString(string: expectedText,
                    attributes: [.font: font, .paragraphStyle: originalRule]))
                reference.ensureLayout(for: content.documentRange)
                var expected: [[CGFloat]] = [], actual: [[CGFloat]] = []
                reference.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
                    for line in fragment.textLineFragments { expected.append([line.typographicBounds.height, line.glyphOrigin.y]) }
                    return true
                }
                for container in native.manager.textContainers {
                    native.manager.enumerateLineFragments(forGlyphRange: native.manager.glyphRange(for: container)) { rect, _, _, glyphs, _ in
                        actual.append([rect.height, native.manager.location(forGlyphAt: glyphs.location).y])
                    }
                }
                try #require(!expected.isEmpty && expected.allSatisfy { $0 == [64, 24] })
                try #require(actual == expected, "Inherited native line-height metrics must preserve original rule: actual=\(actual), native=\(expected)")
                try #require((native.storage.string as NSString).substring(with: text.selectedRange()) == "B")
                board.clearContents(); try #require(text.writeSelection(to: board, types: text.writablePasteboardTypes))
                try #require(board.string(forType: .string) == "B" && source.isEqual(to: snapshot))
            }
        }
    }

    @Test func nativeParagraphWhitespaceKeepsOverflowGlyphsAndMappedSelectionAndCopy() async throws {
        try await withNativeApplication(testName: "nativeParagraphWhitespaceKeepsOverflowGlyphsAndMappedSelectionAndCopy") {
            let source = NSMutableAttributedString(string: " A    B  abcdefghijk  ", attributes: [
                .font: NSFont(name: "Menlo-Regular", size: 20)!, .foregroundColor: NSColor.red])
            let b = (source.string as NSString).range(of: "B")
            let link = URL(string: "https://example.invalid/b")!; source.addAttribute(.link, value: link, range: b)
            source.addAttribute(.link, value: link, range: (source.string as NSString).range(of: "e"))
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
            let referenceLinks = ParagraphWhitespaceReferenceLinks(); control.delegate = referenceLinks
            control.textContainerInset = .zero; control.isHorizontallyResizable = false; control.isVerticallyResizable = false
            referenceContainer.widthTracksTextView = false; referenceContainer.heightTracksTextView = false
            root.addSubview(control)
            let window = NSWindow(contentRect: root.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .aqua)
            window.isReleasedWhenClosed = false; window.contentView = root; window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            let app = NSApplication.shared
            try #require(app.setActivationPolicy(.regular)); app.activate(); window.makeKeyAndOrderFront(nil)
            for _ in 0..<100 {
                if app.isActive && window.isKeyWindow { break }
                try await Task.sleep(for: .milliseconds(5))
            }
            try #require(app.isActive && window.isKeyWindow, "Native application/window activation positive before link dispatch")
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
                referenceContainer.size = CGSize(width: mode == nil ? 50 : 300, height: 140)
                referenceManager.ensureLayout(for: referenceContainer)
                control.setSelectedRange(NSRange(location: 0, length: 0))
                if mode != nil {
                    let outsideLink = (native.storage.string as NSString).range(of: "e")
                    let glyphs = referenceManager.glyphRange(forCharacterRange: outsideLink, actualCharacterRange: nil)
                    let linkRect = referenceManager.boundingRect(forGlyphRange: glyphs, in: referenceContainer)
                    try #require(linkRect.midX > 50)
                    for range in [outsideLink, (native.storage.string as NSString).range(of: "k")] {
                        let actualAX = text.convert(window.convertFromScreen(text.accessibilityFrame(for: range)), from: nil)
                        let referenceAX = control.convert(window.convertFromScreen(control.accessibilityFrame(for: range)), from: nil)
                        try #require(referenceAX.width > 0 && actualAX == referenceAX,
                            "Native overflow AX range must retain actual glyph geometry: actual=\(actualAX), reference=\(referenceAX)")
                    }
                    let local = NSPoint(x: linkRect.minX + linkRect.width * 0.25, y: linkRect.midY)
                    let point = text.convert(NSPoint(x: local.x + text.textContainerOrigin.x,
                        y: local.y + text.textContainerOrigin.y), to: nil)
                    let parent = try #require(host.superview)
                    let hit = host.hitTest(parent.convert(point, from: nil))
                    try #require(hit === text || hit?.isDescendant(of: text) == true)
                    @MainActor func click(_ point: NSPoint) throws {
                        for (number, type) in [NSEvent.EventType.leftMouseDown, .leftMouseUp].enumerated() {
                            let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                timestamp: ProcessInfo.processInfo.systemUptime + Double(number) * 0.01,
                                windowNumber: window.windowNumber, context: nil, eventNumber: number, clickCount: 1,
                                pressure: type == .leftMouseUp ? 0 : 1))
                            NSApplication.shared.postEvent(event, atStart: false)
                        }
                    }
                    try #require(control.textContainerOrigin == .zero)
                    let referencePoint = control.convert(local, to: nil)
                    let contentParent = try #require(root.superview)
                    let referenceHit = root.hitTest(contentParent.convert(referencePoint, from: nil))
                    try #require(referenceHit === control || referenceHit?.isDescendant(of: control) == true)
                    try #require(control.characterIndexForInsertion(at: local) == outsideLink.location)
                    let positive = referenceLinks.opened
                    try click(referencePoint)
                    for _ in 0..<100 {
                        if referenceLinks.opened != positive { break }
                        try await Task.sleep(for: .milliseconds(5))
                    }
                    try #require(referenceLinks.opened == positive + 1, "Independent standard native link window-event positive")
                    let actualRootHit = root.hitTest(contentParent.convert(point, from: nil))
                    try #require(actualRootHit === text || actualRootHit?.isDescendant(of: text) == true)
                    let opened = state.opened.count
                    try click(point)
                    for _ in 0..<100 {
                        if state.opened.count != opened { break }
                        try await Task.sleep(for: .milliseconds(5))
                    }
                    try #require(state.opened.count == opened + 1 && state.opened.last == link)
                    try #require(window.makeFirstResponder(text)); text.setSelectedRange(selection)
                    try #require(text.accessibilitySelectedTextRange() == selection && text.accessibilitySelectedText() == "B")
                }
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
