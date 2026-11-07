#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import swiftui

@MainActor private final class ModernFloatContinuationReference {
    struct Row {
        let characters: NSRange
        let height: CGFloat
        let baseline: CGFloat
        let bottom: CGFloat
    }
    let content = NSTextContentStorage()
    let manager = NSTextLayoutManager()
    let box = NSTextContainer(size: CGSize(width: 120, height: CGFloat.greatestFiniteMagnitude))
    var rows: [Row] = []

    init(source: NSAttributedString, floatHeight: CGFloat, floatWidth: CGFloat = 60) {
        content.addTextLayoutManager(manager)
        box.lineFragmentPadding = 0
        if floatHeight > 0 {
            box.exclusionPaths = [NSBezierPath(rect: CGRect(x: 0, y: 0, width: floatWidth, height: floatHeight))]
        }
        manager.textContainer = box
        content.textStorage?.setAttributedString(source)
        manager.ensureLayout(for: content.documentRange)
        manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
            guard let element = fragment.textElement, let range = element.elementRange else { return false }
            let start = self.content.offset(from: self.content.documentRange.location, to: range.location)
            for line in fragment.textLineFragments where line.characterRange.length > 0 {
                self.rows.append(Row(characters: NSRange(location: start + line.characterRange.location,
                    length: line.characterRange.length), height: line.typographicBounds.height,
                    baseline: line.glyphOrigin.y,
                    bottom: fragment.layoutFragmentFrame.minY + line.typographicBounds.maxY))
            }
            return true
        }
    }
}

@MainActor @Test(arguments: [false, true])
func paragraphModernFloatPolicyUsesNativeContinuation(keep: Bool) throws {
    _ = NSApplication.shared
    let font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
    for height in [AttributedString.LineHeight.exact(points: 36), .multiple(factor: 1.5)] {
        let style = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: height))
        let source = twParagraphFragmentationSource(NSAttributedString(string: "aa bb cc dd ee ff gg hh ii jj",
            attributes: [.font: font, .paragraphStyle: style, .twNativeModernLineHeight: true,
                         .link: URL(string: "https://example.com/modern-policy")!]),
            policy: .init(avoidInside: keep), ranges: [])
        let wide = ModernFloatContinuationReference(source: source, floatHeight: 0)
        try #require(wide.rows.count == 3)
        let cap = try #require(wide.rows.last).bottom
        let narrow = ModernFloatContinuationReference(source: source, floatHeight: cap * 2)
        try #require(narrow.rows.count == 5)
        let cut = keep ? cap : narrow.rows[1].bottom
        let reference = ModernFloatContinuationReference(source: source, floatHeight: cut,
            floatWidth: keep ? 120 : 60)
        #expect(reference.rows.count == (keep ? 3 : 4))
        #expect(reference.rows.map(\.characters).reduce(0) { $0 + $1.length } == source.length)
        let plan = twNativeParagraphPlan(source, proposal: .init(width: 250, height: cap), count: 2,
            preferredWidth: nil, gap: 10, fill: .auto,
            exclusionRects: [CGRect(x: 0, y: 0, width: 60, height: cap * 2)])
        #expect(plan.columnCount == 2)
        #expect(plan.reservedColumns == (keep ? [0] : []))
        #expect(plan.columnHeights.first == cut)
        let native = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: 250, height: cap))
        native.count = 2; native.gap = 10; native.fill = .auto
        native.floatExclusionRects = [CGRect(x: 0, y: 0, width: 60, height: cap * 2)]
        native.committedPlan = plan
        native.update(source: source, font: font)
        native.layout()
        let geometry = try #require(native.manager.delegate as? TWNativeParagraphLineGeometry)
        #expect(geometry.unmatchedLines.isEmpty)
        var actual: [NSRange] = []
        var columns: [Int] = []
        for (index, box) in native.manager.textContainers.enumerated() {
            native.manager.enumerateLineFragments(forGlyphRange: native.manager.glyphRange(for: box)) { rect, _, _, row, _ in
                let characters = native.manager.characterRange(forGlyphRange: row, actualGlyphRange: nil)
                actual.append(characters); columns.append(index)
                guard let expected = reference.rows.first(where: { $0.characters == characters }) else {
                    Issue.record("No independent modern native policy row at \(characters)"); return
                }
                #expect(rect.height == expected.height)
                #expect(native.manager.location(forGlyphAt: row.location).y == expected.baseline)
                #expect(geometry.line(at: characters.location, manager: native.manager, container: box)?.characters == characters)
            }
        }
        #expect(columns == (keep ? [1, 1, 1] : [0, 0, 1, 1]))
        #expect(actual == reference.rows.map(\.characters))
        #expect(native.storage.string == source.string)
    }
}

/// The independent reference lays out the entire source once: the finite native
/// exclusion narrows its prefix, and the same native layout continues at full
/// width. Restarting the source at full width is not an equivalent reference.
@MainActor @Test(arguments: [2, 3], ["aa bb cc dd ee ff gg hh ii jj kk ll mm nn",
    "a bb ccc d eeee ff g hhh ii jjjj k ll mmm n"])
func paragraphModernFloatContinuationUsesWholeSourceNativeRows(prefixRows: Int, text: String) throws {
    _ = NSApplication.shared
    let font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
    for height in [AttributedString.LineHeight.exact(points: 36), .multiple(factor: 1.5)] {
        let style = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: height))
        let source = NSAttributedString(string: text,
            attributes: [.font: font, .paragraphStyle: style, .twNativeModernLineHeight: true,
                         .link: URL(string: "https://example.com/modern-float")!])
        let narrow = ModernFloatContinuationReference(source: source, floatHeight: .greatestFiniteMagnitude)
        try #require(narrow.rows.count > prefixRows)
        let prefixHeight = narrow.rows[prefixRows - 1].bottom
        let reference = ModernFloatContinuationReference(source: source, floatHeight: prefixHeight)
        #expect(Array(reference.rows.prefix(prefixRows).map(\.characters)) == Array(narrow.rows.prefix(prefixRows).map(\.characters)))
        try #require(reference.rows.count > prefixRows)
        #expect(reference.rows.map(\.characters).reduce(0) { $0 + $1.length } == source.length)
        #expect(reference.rows[prefixRows].characters.location == NSMaxRange(reference.rows[prefixRows - 1].characters))
        if prefixRows == 3 {
            let restarted = ModernFloatContinuationReference(source: source, floatHeight: 0)
            #expect(!restarted.rows.map(\.characters.location).contains(reference.rows[prefixRows].characters.location))
        }

        let storage = NSTextStorage(attributedString: source)
        let linked = TWNativeParagraphLayoutManager()
        linked.backgroundLayoutEnabled = false
        storage.addLayoutManager(linked)
        let geometry = TWNativeParagraphLineGeometry()
        let first = NSTextContainer(size: CGSize(width: 120, height: prefixHeight))
        let next = NSTextContainer(size: CGSize(width: 120, height: CGFloat.greatestFiniteMagnitude))
        for box in [first, next] { box.lineFragmentPadding = 0; linked.addTextContainer(box) }
        first.exclusionPaths = [NSBezierPath(rect: CGRect(x: 0, y: 0, width: 60, height: prefixHeight))]
        let originalPaths = first.exclusionPaths
        geometry.prepare(source: source, storage: storage, width: 120, padding: 0,
            exclusionPaths: [first.exclusionPaths, next.exclusionPaths])
        linked.typesetter = TWNativeParagraphTypesetter(geometry: geometry)
        linked.nativeLineGeometry = geometry
        linked.delegate = geometry
        for box in [first, next] { linked.ensureLayout(for: box) }
        #expect(geometry.prepareContinuation(source: source, storage: storage, manager: linked))
        var ranges: [NSRange] = []
        for box in [first, next] {
            linked.enumerateLineFragments(forGlyphRange: linked.glyphRange(for: box)) { rect, _, _, glyphs, _ in
                let characters = linked.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
                ranges.append(characters)
                guard let expected = reference.rows.first(where: { $0.characters == characters }) else {
                    Issue.record("Linked float continuation has no full-source modern native row at \(characters)")
                    return
                }
                #expect(rect.height == expected.height)
                #expect(linked.location(forGlyphAt: glyphs.location).y == expected.baseline)
                #expect(geometry.line(at: characters.location, manager: linked, container: box)?.characters == characters)
            }
        }
        #expect(ranges == reference.rows.map(\.characters))
        #expect(geometry.unmatchedLines.isEmpty)
        #expect(linked.textStorage === storage && storage.isEqual(to: source))
        #expect(linked.textContainers[0] === first && linked.textContainers[1] === next)
        #expect(first.exclusionPaths.count == originalPaths.count)
        #expect(zip(first.exclusionPaths, originalPaths).allSatisfy { $0.0 === $0.1 })
    }
}

@MainActor @Test func paragraphModernGeometryOnlyMarksInheritedLineHeight() throws {
    let font = NSFont.systemFont(ofSize: 24)
    let inherited = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: .exact(points: 64)))
    let explicit = NSMutableParagraphStyle()
    explicit.lineHeightMultiple = 1.5
    let source = NSMutableAttributedString(string: "inherited\nexplicit")
    source.addAttribute(.paragraphStyle, value: explicit, range: NSRange(location: 10, length: 8))
    let resolved = twNativeParagraphSource(source, font: font, foreground: .black,
        paragraph: inherited, modernLineHeight: true)
    #expect(resolved.attribute(.twNativeModernLineHeight, at: 0, effectiveRange: nil) as? Bool == true)
    #expect(resolved.attribute(.twNativeModernLineHeight, at: 10, effectiveRange: nil) == nil)
    #expect((resolved.attribute(.paragraphStyle, at: 10, effectiveRange: nil) as? NSParagraphStyle) == explicit)
    let ordinary = twNativeParagraphSource(NSAttributedString(string: "ordinary"), font: font,
        foreground: .black, paragraph: .default)
    #expect(ordinary.attribute(.twNativeModernLineHeight, at: 0, effectiveRange: nil) == nil)
}

@MainActor @Test func paragraphLinkedGeometryMatchesModernNativeLineMetrics() throws {
    let font = NSFont.systemFont(ofSize: 24)
    for height in [AttributedString.LineHeight.exact(points: 64), .multiple(factor: 1.5)] {
        let rule = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: height))
        let source = NSMutableAttributedString(string: "A😀日本語 alpha beta gamma\nsecond",
            attributes: [.font: font, .paragraphStyle: rule, .twNativeModernLineHeight: true])
        source.addAttribute(.font, value: NSFont.systemFont(ofSize: 60), range: NSRange(location: 0, length: 1))
        let content = NSTextContentStorage(), modern = NSTextLayoutManager()
        content.addTextLayoutManager(modern)
        let box = NSTextContainer(size: CGSize(width: 180, height: 1000))
        box.lineFragmentPadding = 0
        modern.textContainer = box
        content.textStorage?.setAttributedString(source)
        modern.ensureLayout(for: content.documentRange)
        var expected: [Int: (CGFloat, CGFloat)] = [:]
        modern.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
            let element = fragment.textElement!
            let start = content.offset(from: content.documentRange.location, to: element.elementRange!.location)
            for line in fragment.textLineFragments where line.characterRange.length > 0 {
                expected[start + line.characterRange.location] = (line.typographicBounds.height, line.glyphOrigin.y)
            }
            return true
        }
        #expect(expected.count > 2)
        let storage = NSTextStorage(attributedString: source), linked = NSLayoutManager()
        let geometry = TWNativeParagraphLineGeometry()
        geometry.prepare(source: source, storage: storage, width: 180, padding: 0)
        storage.addLayoutManager(linked)
        linked.typesetter = TWNativeParagraphTypesetter(geometry: geometry)
        linked.delegate = geometry
        let column = NSTextContainer(size: CGSize(width: 180, height: 1000))
        column.lineFragmentPadding = 0
        linked.addTextContainer(column)
        linked.ensureLayout(for: column)
        var visited: Set<Int> = []
        linked.enumerateLineFragments(forGlyphRange: linked.glyphRange(for: column)) { rect, _, _, glyphs, _ in
            let start = linked.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil).location
            guard let reference = expected[start] else { Issue.record("No independent native line at UTF-16 offset \(start)"); return }
            visited.insert(start)
            #expect(abs(rect.height - reference.0) < 0.001)
            #expect(abs(linked.location(forGlyphAt: glyphs.location).y - reference.1) < 0.001)
        }
        #expect(visited == Set(expected.keys))
        #expect(geometry.unmatchedLineStarts.isEmpty)
        let plan = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 180, height: nil),
            count: 1, preferredWidth: nil, gap: 0, fill: .auto)
        let modernHeight = modern.usageBoundsForTextContainer.maxY
        #expect(abs(plan.size.height - modernHeight) < 0.001)
        #expect(plan.columnCount == 1)
    }
}

@MainActor @Test func paragraphModernMultipleFitsExactNativeColumnBoundary() throws {
    let font = NSFont.systemFont(ofSize: 24)
    let rule = try #require(TWEditorParagraphResolver().resolve(.default, font: font, height: .multiple(factor: 1.5)))
    let source = NSAttributedString(string: "one\ntwo\nthree",
        attributes: [.font: font, .paragraphStyle: rule, .twNativeModernLineHeight: true])
    let native = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: 240, height: 108))
    native.count = 1
    native.fill = .auto
    native.committedPlan = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 240, height: 108),
        count: 1, preferredWidth: nil, gap: 0, fill: .auto)
    native.update(source: source, font: font)
    native.layout()
    #expect(native.manager.textContainers.count == 1)
    let box = try #require(native.manager.textContainers.first)
    #expect(native.manager.characterRange(forGlyphRange: native.manager.glyphRange(for: box), actualGlyphRange: nil) == NSRange(location: 0, length: source.length))
    #expect(native.manager.usedRect(for: box).maxY == 108)
    let geometry = try #require(native.manager.delegate as? TWNativeParagraphLineGeometry)
    #expect(geometry.unmatchedLines.isEmpty)
}
#endif
