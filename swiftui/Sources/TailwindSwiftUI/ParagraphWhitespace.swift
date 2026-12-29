import CoreText
import Foundation

extension TW {
    /// Whitespace modes supported by the explicit read-only native paragraph factory.
    public enum ParagraphWhitespace: Sendable { case normal, preLine, pre, nowrap }

    /// Tab stop spacing for an explicit native paragraph in `.pre` mode.
    public enum TabSize: Sendable {
        case spaces(CGFloat)
        case points(CGFloat)

        /// Eight space advances in the paragraph's block font.
        public static let `default`: Self = .spaces(8)

        func validate() {
            switch self {
            case .spaces(let value), .points(let value):
                precondition(value.isFinite && value >= 0, "Tab size must be finite and nonnegative")
            }
        }
    }

}

extension TW.ParagraphWhitespace {
    var collapsesSpaces: Bool { self != .pre }
    var preservesBreaks: Bool { self == .preLine }
    var wraps: Bool { self == .normal || self == .preLine }
}

struct TWParagraphWhitespaceMapping {
    let mode: TW.ParagraphWhitespace?
    let original: String
    let boundaries: [Int]

    init(source: NSAttributedString, mode: TW.ParagraphWhitespace?) {
        self.mode = mode
        original = source.string
        let plan = mode.flatMap {
            $0.collapsesSpaces
                ? twWhitespaceDisplayPlan(source, preserveBreaks: $0.preservesBreaks, normalizeSegmentBreaks: $0.wraps)
                : nil
        }
        var values = [0]
        for index in 0..<source.length { values.append(values.last! + (plan?[index] == 2 ? 0 : 1)) }
        boundaries = values
    }

    func remap(_ range: NSRange, to next: Self) -> NSRange? {
        guard original == next.original else { return nil }
        let start = min(range.location, boundaries.last!)
        let end = min(NSMaxRange(range), boundaries.last!)
        let rawStart = boundaries.lastIndex(of: start) ?? 0
        let rawEnd = range.length == 0 ? rawStart : (boundaries.firstIndex(of: end) ?? rawStart)
        let location = next.boundaries[rawStart]
        return NSRange(location: location, length: max(0, next.boundaries[rawEnd] - location))
    }
}

#if os(macOS)
    import AppKit
#elseif os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
#endif

#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    func twParagraphWhitespace(
        _ source: NSAttributedString, mode: TW.ParagraphWhitespace?,
        tabSize: TW.TabSize? = nil, font: TWWhitespaceFont? = nil
    ) -> NSAttributedString {
        guard let mode else { return source }
        let display =
            mode.collapsesSpaces
            ? twWhitespaceDisplay(source, preserveBreaks: mode.preservesBreaks, normalizeSegmentBreaks: mode.wraps)
            : source
        let result = NSMutableAttributedString(attributedString: display)
        let full = NSRange(location: 0, length: display.length)
        let grid =
            mode == .pre && display.string.utf16.contains(9)
            ? tabSize.flatMap { size in font.map { TWParagraphTabGrid(size, font: $0, source: display) } } : nil
        display.enumerateAttribute(.paragraphStyle, in: full) { value, range, _ in
            let paragraph = (value as? NSParagraphStyle ?? .default).mutableCopy() as! NSMutableParagraphStyle
            paragraph.lineBreakMode = mode.wraps ? .byWordWrapping : .byClipping
            if let grid, grid.interval > 0 {
                paragraph.tabStops = []
                paragraph.defaultTabInterval = grid.interval
            }
            result.addAttribute(.paragraphStyle, value: paragraph.copy() as! NSParagraphStyle, range: range)
        }
        if let grid { result.addAttribute(TWParagraphTabGrid.key, value: grid, range: full) }
        return NSAttributedString(attributedString: result)
    }

    /// Consumed by the native control-glyph layout for preserved tabs.
    final class TWParagraphTabGrid: NSObject, NSCopying {
        static let key = NSAttributedString.Key("io.github.hotaritobu.tailwind.swiftui.paragraphTabGrid")
        let interval: CGFloat
        let minimum: CGFloat

        init(_ size: TW.TabSize, font: TWWhitespaceFont, source: NSAttributedString) {
            func advance(_ value: UInt16) -> CGFloat {
                let native = font as CTFont
                var character = value
                var glyph: CGGlyph = 0
                if CTFontGetGlyphsForCharacters(native, &character, &glyph, 1) {
                    return CTFontGetAdvancesForGlyphs(native, .horizontal, &glyph, nil, 1)
                }
                let text = NSAttributedString(string: String(UnicodeScalar(value)!), attributes: [.font: font])
                return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(text), nil, nil, nil))
            }
            minimum = advance(48) / 2
            switch size {
            case .spaces(let count):
                var effective = NSRange()
                let kern =
                    source.attribute(
                        .kern, at: 0, longestEffectiveRange: &effective,
                        in: NSRange(location: 0, length: source.length)) as? NSNumber
                let blockSpacing = effective.length == source.length ? CGFloat(kern?.doubleValue ?? 0) : 0
                interval = count * max(0, advance(32) + blockSpacing)
            case .points(let points): interval = points
            }
            precondition(interval.isFinite, "Tab interval exceeds the native numeric range")
            super.init()
        }

        override func isEqual(_ object: Any?) -> Bool {
            guard let other = object as? TWParagraphTabGrid else { return false }
            return interval == other.interval && minimum == other.minimum
        }
        override var hash: Int {
            var hasher = Hasher()
            hasher.combine(interval)
            hasher.combine(minimum)
            return hasher.finalize()
        }
        func copy(with zone: NSZone?) -> Any { self }
    }
#endif
