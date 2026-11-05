import Foundation

public extension TW {
    /// Whitespace modes supported by the explicit read-only native paragraph factory.
    enum ParagraphWhitespace: Sendable { case pre, nowrap }
}

struct TWParagraphWhitespaceMapping {
    let mode: TW.ParagraphWhitespace?
    let original: String
    let boundaries: [Int]

    init(source: NSAttributedString, mode: TW.ParagraphWhitespace?) {
        self.mode = mode
        original = source.string
        let plan = mode == .nowrap ? twWhitespaceDisplayPlan(source, preserveBreaks: false) : nil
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
func twParagraphWhitespace(_ source: NSAttributedString, mode: TW.ParagraphWhitespace?) -> NSAttributedString {
    guard let mode else { return source }
    let display = mode == .nowrap ? source.whitespaceCollapse() : source
    let result = NSMutableAttributedString(attributedString: display)
    display.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: display.length)) { value, range, _ in
        let paragraph = NSMutableParagraphStyle()
        paragraph.setParagraphStyle(value as? NSParagraphStyle ?? .default)
        paragraph.lineBreakMode = .byClipping
        result.addAttribute(.paragraphStyle, value: paragraph.copy() as! NSParagraphStyle, range: range)
    }
    return NSAttributedString(attributedString: result)
}
#endif
