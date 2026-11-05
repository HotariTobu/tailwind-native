#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
import Foundation
#if os(macOS)
import AppKit
typealias TWWhitespaceFont = NSFont
#else
import UIKit
typealias TWWhitespaceFont = UIFont
#endif

/// Native glyph formatting only: source characters, fonts and glyph IDs stay intact.
final class TWParagraphWhitespaceLayout: NSObject, NSLayoutManagerDelegate {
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
#endif
