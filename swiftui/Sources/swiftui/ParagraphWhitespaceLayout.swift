#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
import Foundation
import CoreText
import Synchronization
#if os(macOS)
import AppKit
typealias TWWhitespaceFont = NSFont
#else
import UIKit
typealias TWWhitespaceFont = UIFont
#endif

/// Keep native line layout in the logical column while allowing its native
/// text view to paint glyphs that extend beyond that column.
@MainActor
final class TWParagraphWhitespaceContainer: NSTextContainer {
    private nonisolated let widths = Mutex<CGFloat?>(nil)
    nonisolated var logicalWidth: CGFloat? { widths.withLock { $0 } }
    func setLogicalWidth(_ width: CGFloat?) {
        let changed = widths.withLock { value in
            guard value != width else { return false }
            value = width
            return true
        }
        if changed, let manager = layoutManager, let source = manager.textStorage {
            manager.invalidateLayout(forCharacterRange: NSRange(location: 0, length: source.length), actualCharacterRange: nil)
        }
    }
    override func lineFragmentRect(forProposedRect proposedRect: CGRect, at characterIndex: Int,
        writingDirection baseWritingDirection: NSWritingDirection, remaining remainingRect: UnsafeMutablePointer<CGRect>?) -> CGRect {
        var rect = super.lineFragmentRect(forProposedRect: proposedRect, at: characterIndex,
            writingDirection: baseWritingDirection, remaining: remainingRect)
        if let width = widths.withLock({ $0 }) { rect.size.width = min(rect.width, width) }
        return rect
    }
}

/// Native glyph formatting only: source characters, fonts and glyph IDs stay intact.
final class TWParagraphWhitespaceLayout: NSObject, NSLayoutManagerDelegate {
    #if os(macOS)
    var lineGeometry: TWNativeParagraphLineGeometry?
    func layoutManager(_ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
        in container: NSTextContainer, forGlyphRange glyphs: NSRange) -> Bool {
        lineGeometry?.layoutManager(manager, shouldSetLineFragmentRect: rect, lineFragmentUsedRect: used,
            baselineOffset: baselineOffset, in: container, forGlyphRange: glyphs) ?? false
    }
    #endif
    private var tabWidths: [Int: CGFloat]?

    init(source: NSAttributedString) {
        super.init()
        guard source.string.utf16.contains(9) else { return }
        let reference = NSMutableAttributedString(attributedString: source)
        var lastStop: CGFloat = 0, interval: CGFloat = 0
        source.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: source.length)) { value, range, _ in
            let paragraph = NSMutableParagraphStyle()
            paragraph.setParagraphStyle(value as? NSParagraphStyle ?? .default)
            lastStop = max(lastStop, paragraph.tabStops.map(\.location).filter(\.isFinite).max() ?? 0)
            interval = max(interval, paragraph.defaultTabInterval)
            // Whole-line alignment does not change tab advances. Keep native
            // reference coordinates finite even for right-aligned paragraphs.
            paragraph.alignment = .left
            reference.addAttribute(.paragraphStyle, value: paragraph, range: range)
        }
        let unbounded = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        #if os(macOS)
        let natural = reference.boundingRect(with: unbounded, options: [.usesLineFragmentOrigin]).width
        #else
        let natural = reference.boundingRect(with: unbounded, options: [.usesLineFragmentOrigin], context: nil).width
        #endif
        let storage = NSTextStorage(attributedString: reference)
        let manager = NSLayoutManager(); storage.addLayoutManager(manager)
        #if os(macOS)
        manager.backgroundLayoutEnabled = false
        #endif
        let container = NSTextContainer(size: CGSize(width: max(1, max(natural, lastStop)) + max(1, interval), height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0; manager.addTextContainer(container)
        // During this reference pass only space elasticity is changed. Native
        // horizontal-tab layout supplies the caller's actual tab-stop advances.
        manager.delegate = self; manager.ensureLayout(for: container)
        let text = source.string as NSString
        var widths: [Int: CGFloat] = [:]
        for index in 0..<text.length where text.character(at: index) == 9 {
            let glyphs = manager.glyphRange(forCharacterRange: NSRange(location: index, length: 1), actualCharacterRange: nil)
            widths[index] = manager.boundingRect(forGlyphRange: glyphs, in: container).width
        }
        tabWidths = widths
    }

    func layoutManager(_ manager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
        properties: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes: UnsafePointer<Int>,
        font: TWWhitespaceFont, forGlyphRange range: NSRange) -> Int {
        guard let storage = manager.textStorage else { return 0 }
        let text = storage.string as NSString
        var values = Array(UnsafeBufferPointer(start: properties, count: range.length))
        var changed = false
        for offset in values.indices {
            let index = characterIndexes[offset]
            guard index >= 0, index < text.length,
                let scalar = UnicodeScalar(text.character(at: index)), scalar.properties.generalCategory == .spaceSeparator,
                values[offset].contains(.elastic) else { continue }
            values[offset].remove(.elastic); changed = true
        }
        guard changed else { return 0 }
        values.withUnsafeBufferPointer {
            manager.setGlyphs(glyphs, properties: $0.baseAddress!, characterIndexes: characterIndexes, font: font, forGlyphRange: range)
        }
        return range.length
    }

    func layoutManager(_ manager: NSLayoutManager, shouldUse action: NSLayoutManager.ControlCharacterAction,
        forControlCharacterAt index: Int) -> NSLayoutManager.ControlCharacterAction {
        tabWidths?[index] == nil ? action : .whitespace
    }

    func layoutManager(_ manager: NSLayoutManager, boundingBoxForControlGlyphAt index: Int,
        for container: NSTextContainer, proposedLineFragment: CGRect, glyphPosition: CGPoint, characterIndex: Int) -> CGRect {
        CGRect(x: 0, y: 0, width: tabWidths?[characterIndex] ?? 0, height: 0)
    }
}

/// Measure overflow without the narrow layout manager's final-glyph clipping.
/// Only the owned measurement copy changes alignment; native glyph positions
/// from each live logical line place its measured bounds back into that line.
@MainActor
final class TWParagraphWhitespaceBounds {
    private let storage: NSTextStorage
    private let manager = NSLayoutManager()
    private let container = NSTextContainer(size: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
    private let glyphLayout: TWParagraphWhitespaceLayout?
    #if os(macOS)
    private let lineGeometry = TWNativeParagraphLineGeometry()
    #endif

    init(source: NSAttributedString, mode: TW.ParagraphWhitespace) {
        let copy = NSMutableAttributedString(attributedString: source)
        copy.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: copy.length)) { value, range, _ in
            let paragraph = (value as? NSParagraphStyle ?? .default).mutableCopy() as! NSMutableParagraphStyle
            paragraph.alignment = .left
            copy.addAttribute(.paragraphStyle, value: paragraph, range: range)
        }
        storage = NSTextStorage(attributedString: copy)
        glyphLayout = mode == .pre ? TWParagraphWhitespaceLayout(source: copy) : nil
        #if os(macOS)
        manager.backgroundLayoutEnabled = false
        #endif
        storage.addLayoutManager(manager); container.lineFragmentPadding = 0
        manager.addTextContainer(container)
        #if os(macOS)
        manager.typesetter = TWNativeParagraphTypesetter(geometry: lineGeometry)
        glyphLayout?.lineGeometry = lineGeometry
        manager.delegate = glyphLayout ?? lineGeometry
        #else
        manager.delegate = glyphLayout
        #endif
        manager.ensureLayout(for: container)
    }

    func bounds(in logical: NSLayoutManager, container logicalContainer: NSTextContainer) -> CGRect {
        var bounds = logical.usedRect(for: logicalContainer)
        let glyphs = logical.glyphRange(for: logicalContainer)
        logical.enumerateLineFragments(forGlyphRange: glyphs) { line, _, _, range, _ in
            guard range.length > 0 else { return }
            let characters = logical.characterRange(forGlyphRange: range, actualGlyphRange: nil)
            var measured = self.manager.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
            guard measured.length > 0 else { return }
            let point = logical.location(forGlyphAt: range.location)
            let referencePoint = self.manager.location(forGlyphAt: measured.location)
            let referenceLine = self.manager.lineFragmentRect(forGlyphAt: measured.location, effectiveRange: nil)
            let offset = CGPoint(x: line.minX + point.x - referenceLine.minX - referencePoint.x,
                                 y: line.minY + point.y - referenceLine.minY - referencePoint.y)
            // Native newline control boxes can span the unbounded container.
            // They paint no glyph; keep TAB, SHY and space geometry intact.
            while measured.length > 0 {
                let index = NSMaxRange(measured) - 1
                let character = self.manager.characterIndexForGlyph(at: index)
                let scalar = (self.storage.string as NSString).character(at: character)
                guard [UInt16(10), 13, 0x2028, 0x2029].contains(scalar),
                      self.manager.propertyForGlyph(at: index).contains(.controlCharacter) else { break }
                measured.length -= 1
            }
            if measured.length > 0 {
                bounds = bounds.union(self.manager.boundingRect(forGlyphRange: measured, in: self.container)
                    .offsetBy(dx: offset.x, dy: offset.y))
            }
            // Native range boxes can also omit a font's italic overhang.
            for index in range.location..<NSMaxRange(range) {
                let properties = logical.propertyForGlyph(at: index)
                let character = logical.characterIndexForGlyph(at: index)
                guard !properties.contains(.controlCharacter), !properties.contains(.null),
                      logical.textStorage?.attribute(.attachment, at: character, effectiveRange: nil) == nil,
                      let font = logical.textStorage?.attribute(.font, at: character, effectiveRange: nil) as? TWWhitespaceFont else { continue }
                var glyph = CGGlyph(logical.glyph(at: index)), ink = CGRect.zero
                CTFontGetBoundingRectsForGlyphs(font as CTFont, .default, &glyph, &ink, 1)
                guard !ink.isEmpty else { continue }
                let origin = logical.location(forGlyphAt: index)
                bounds = bounds.union(CGRect(x: line.minX + origin.x + ink.minX,
                    y: line.minY + origin.y - ink.maxY, width: ink.width, height: ink.height))
            }
        }
        return bounds
    }
}
#endif
