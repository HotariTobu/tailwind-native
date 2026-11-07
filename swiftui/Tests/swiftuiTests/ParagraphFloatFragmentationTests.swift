#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import swiftui

@MainActor private final class NativeFloatColumnReference {
    struct Row {
        let column: Int
        let characters: NSRange
        let rect: CGRect
        let glyphOrigin: CGPoint
    }
    let storage: NSTextStorage
    let manager: NSLayoutManager
    let boxes: [NSTextContainer]
    let rows: [Row]

    init(source: NSAttributedString, heights: [CGFloat], floatWidth: CGFloat = 0, floatHeight: CGFloat = 0,
        reserveFirstColumn: Bool = false, reservedColumns: Set<Int> = []) {
        let storage = NSTextStorage(attributedString: source)
        let manager = NSLayoutManager()
        manager.backgroundLayoutEnabled = false
        storage.addLayoutManager(manager)
        let boxes = heights.enumerated().map { index, height in
            let box = NSTextContainer(size: CGSize(width: 120, height: height))
            box.lineFragmentPadding = 0
            if index == 0 && floatWidth > 0 {
                box.flowAround([.init(side: .left, size: CGSize(width: floatWidth, height: floatHeight))])
            }
            if index == 0 && reserveFirstColumn || reservedColumns.contains(index) {
                box.exclusionPaths.append(NSBezierPath(rect: CGRect(x: 0, y: 0, width: 120, height: height)))
            }
            manager.addTextContainer(box)
            return box
        }
        for box in boxes { manager.ensureLayout(for: box) }
        var measured: [Row] = []
        for (column, box) in boxes.enumerated() {
            let glyphs = manager.glyphRange(for: box)
            guard glyphs.length > 0 else { continue }
            manager.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, line, _ in
                measured.append(Row(column: column, characters: manager.characterRange(forGlyphRange: line, actualGlyphRange: nil),
                    rect: rect, glyphOrigin: manager.location(forGlyphAt: line.location)))
            }
        }
        self.storage = storage; self.manager = manager; self.boxes = boxes; self.rows = measured
        #expect(boxes.allSatisfy { $0.layoutManager === manager })
        #expect(manager.textStorage === storage)
    }
}

@MainActor private func variableFloatSource(_ policy: TW.ParagraphFragmentation, modern: Bool = false) throws -> NSAttributedString {
    let font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
    var attributes: [NSAttributedString.Key: Any] = [.font: font,
        .link: URL(string: "https://example.com/float-source")!]
    if modern {
        attributes[.paragraphStyle] = try #require(TWEditorParagraphResolver().resolve(.default,
            font: font, height: .exact(points: 36)))
        attributes[.twNativeModernLineHeight] = true
    }
    let original = NSAttributedString(string: "aa bb cc dd ee ff gg hh ii jj", attributes: attributes)
    return twParagraphFragmentationSource(original, policy: policy, ranges: [])
}

@MainActor @Test func floatContinuationWidowsUseActualFullWidthNativeRows() throws {
    _ = NSApplication.shared
    let source = try variableFloatSource(.init())
    let fullWidth = NativeFloatColumnReference(source: source, heights: [CGFloat.greatestFiniteMagnitude])
    #expect(fullWidth.rows.count == 3)
    let height = try #require(fullWidth.rows.last).rect.maxY
    let narrow = NativeFloatColumnReference(source: source, heights: [CGFloat.greatestFiniteMagnitude], floatWidth: 60, floatHeight: height * 2)
    #expect(narrow.rows.count == 5)
    let firstHeight = try #require(narrow.rows.dropFirst().first).rect.maxY
    let expected = NativeFloatColumnReference(source: source, heights: [firstHeight, height], floatWidth: 60, floatHeight: height * 2)
    #expect(expected.rows.map(\.column) == [0, 0, 1, 1])
    let plan = twNativeParagraphPlan(source, proposal: .init(width: 250, height: height), count: 2,
        preferredWidth: nil, gap: 10, fill: .auto, exclusionRects: [CGRect(x: 0, y: 0, width: 60, height: height * 2)])
    let actual = NativeFloatColumnReference(source: source, heights: plan.columnHeights, floatWidth: 60,
        floatHeight: height * 2, reservedColumns: plan.reservedColumns)
    #expect(actual.rows.map(\.column) == expected.rows.map(\.column))
    #expect(actual.rows.map(\.characters) == expected.rows.map(\.characters))
    #expect(actual.rows.map(\.rect) == expected.rows.map(\.rect))
    #expect(actual.rows.map(\.glyphOrigin) == expected.rows.map(\.glyphOrigin))
    #expect(actual.rows.map { (source.string as NSString).substring(with: $0.characters) }.joined() == source.string)
    #expect(actual.storage.string == source.string)
}

@MainActor @Test func floatKeepMovesWholeParagraphToTheWiderNativeContinuation() throws {
    _ = NSApplication.shared
    let source = try variableFloatSource(.init(avoidInside: true))
    let fullWidth = NativeFloatColumnReference(source: source, heights: [CGFloat.greatestFiniteMagnitude])
    let height = try #require(fullWidth.rows.last).rect.maxY
    let expected = NativeFloatColumnReference(source: source, heights: [height, height], floatWidth: 60,
        floatHeight: height * 2, reserveFirstColumn: true)
    #expect(expected.rows.map(\.column) == [1, 1, 1])
    let plan = twNativeParagraphPlan(source, proposal: .init(width: 250, height: height), count: 2,
        preferredWidth: nil, gap: 10, fill: .auto, exclusionRects: [CGRect(x: 0, y: 0, width: 60, height: height * 2)])
    #expect(plan.reservedColumns == [0])
    let actual = NativeFloatColumnReference(source: source, heights: plan.columnHeights, floatWidth: 60,
        floatHeight: height * 2, reservedColumns: plan.reservedColumns)
    #expect(actual.rows.map(\.column) == expected.rows.map(\.column))
    #expect(actual.rows.map(\.characters) == expected.rows.map(\.characters))
    #expect(actual.rows.map(\.rect) == expected.rows.map(\.rect))
    #expect(actual.rows.map(\.glyphOrigin) == expected.rows.map(\.glyphOrigin))
    #expect(actual.storage.string == source.string)
}

@MainActor @Test(arguments: ["", "\n", "\r\n", "\u{2029}"], [false, true])
func emptyFirstFloatColumnRetainsTheNativeTrailingRow(text: String, modern: Bool) throws {
    _ = NSApplication.shared
    let font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
    var attributes: [NSAttributedString.Key: Any] = [.font: font]
    if modern {
        attributes[.paragraphStyle] = try #require(TWEditorParagraphResolver().resolve(.default,
            font: font, height: .exact(points: 36)))
        attributes[.twNativeModernLineHeight] = true
    }
    let source = twParagraphFragmentationSource(NSAttributedString(string: text, attributes: attributes),
        policy: .init(avoidInside: true), ranges: [])
    if source.length == 0 {
        let plan = twNativeParagraphPlan(source, proposal: .init(width: 250, height: 18), count: 2,
            preferredWidth: nil, gap: 10, fill: .auto, exclusionRects: [CGRect(x: 0, y: 0, width: 120, height: 36)])
        #expect(plan.columnCount == 0 && plan.reservedColumns.isEmpty && plan.size.height == 0)
        return
    }
    let unbounded = NativeFloatColumnReference(source: source, heights: [CGFloat.greatestFiniteMagnitude])
    #expect(unbounded.rows.count == 1)
    let height = try #require(unbounded.rows.first).rect.maxY
    let expected = NativeFloatColumnReference(source: source, heights: [height, height, height],
        floatWidth: 120, floatHeight: height * 2)
    #expect(expected.manager.glyphRange(for: expected.boxes[0]).length == 0)
    #expect(expected.rows.map(\.column) == [1])
    try #require(expected.manager.extraLineFragmentTextContainer === expected.boxes[2])
    let plan = twNativeParagraphPlan(source, proposal: .init(width: 250, height: height), count: 2,
        preferredWidth: nil, gap: 10, fill: .auto,
        exclusionRects: [CGRect(x: 0, y: 0, width: 120, height: height * 2)])
    let actual = NativeFloatColumnReference(source: source, heights: plan.columnHeights,
        floatWidth: 120, floatHeight: height * 2, reservedColumns: plan.reservedColumns)
    #expect(plan.columnCount == 3)
    #expect(actual.rows.map(\.characters) == expected.rows.map(\.characters))
    #expect(actual.manager.extraLineFragmentTextContainer === actual.boxes.last)
    #expect(actual.manager.extraLineFragmentRect == expected.manager.extraLineFragmentRect)
    #expect(actual.storage.string == source.string)
    if modern {
        let native = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: 250, height: height))
        native.count = 2; native.gap = 10; native.fill = .auto
        native.floatExclusionRects = [CGRect(x: 0, y: 0, width: 120, height: height * 2)]
        native.committedPlan = plan; native.update(source: source, font: font); native.layout()
        #expect(native.manager.textContainers.count == 3)
        #expect(native.manager.glyphRange(for: native.manager.textContainers[0]).length == 0)
        #expect(native.manager.extraLineFragmentTextContainer === native.manager.textContainers.last)
        #expect(native.manager.extraLineFragmentRect == expected.manager.extraLineFragmentRect)
        #expect((native.manager.delegate as? TWNativeParagraphLineGeometry)?.unmatchedLines.isEmpty == true)
        #expect(native.storage.string == source.string)
    }
}

extension NativeControlTests {
    @Test(arguments: [false, true])
    func floatKeepReservationRetainsTheOriginalNativeViewSelectionAndFocus(modern: Bool) async throws {
        _ = NSApplication.shared
        let source = try variableFloatSource(.init(), modern: modern)
        let kept = try variableFloatSource(.init(avoidInside: true), modern: modern)
        let wide = NativeFloatColumnReference(source: source, heights: [CGFloat.greatestFiniteMagnitude])
        let height = try #require(wide.rows.last).rect.maxY
        let rects = [CGRect(x: 0, y: 0, width: 60, height: height * 2)]
        let native = TWNativeParagraphColumnsView(frame: CGRect(x: 0, y: 0, width: 250, height: height))
        native.count = 2; native.gap = 10; native.fill = .auto; native.floatExclusionRects = rects
        let window = NSWindow(contentRect: native.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = native
        defer { window.close() }
        let font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
        func install(_ source: NSAttributedString) {
            native.committedPlan = twNativeParagraphPlan(source, proposal: .init(width: 250, height: height),
                count: 2, preferredWidth: nil, gap: 10, fill: .auto, exclusionRects: rects)
            native.update(source: source, font: font)
            native.layoutSubtreeIfNeeded(); native.layout()
        }
        install(source)
        try await Task.sleep(for: .milliseconds(30))
        let original = try #require(native.textViews.first)
        let manager = native.manager, storage = native.storage
        try #require(window.makeFirstResponder(original))
        original.setSelectedRange(NSRange(location: 3, length: 17))
        let selection = original.selectedRange()
        let fonts = (0..<storage.length).map { storage.attribute(.font, at: $0, effectiveRange: nil) as? NSFont }
        for next in [kept, source, kept] {
            install(next)
            try await Task.sleep(for: .milliseconds(30))
            native.layoutSubtreeIfNeeded()
            #expect(native.manager === manager && native.storage === storage)
            #expect((manager.delegate as? TWNativeParagraphLineGeometry)?.unmatchedLines.isEmpty == true)
            #expect(native.textViews.first === original && window.firstResponder === original)
            #expect(original.selectedRange() == selection)
            #expect(storage.string == source.string)
            for offset in 0..<storage.length {
                #expect(storage.attribute(.font, at: offset, effectiveRange: nil) as? NSFont == fonts[offset])
            }
            let reserved = native.committedPlan?.reservedColumns.contains(0) == true
            if reserved {
                #expect(manager.glyphRange(for: manager.textContainers[0]).length == 0)
                #expect(manager.textContainers[0].exclusionPaths.contains { $0.bounds == CGRect(x: 0, y: 0, width: 120, height: height) })
            }
            var end = 0
            for container in manager.textContainers {
                let glyphs = manager.glyphRange(for: container)
                guard glyphs.length > 0 else { continue }
                let range = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
                #expect(range.location == end); end = NSMaxRange(range)
            }
            #expect(end == storage.length)
        }
    }
}
#endif
