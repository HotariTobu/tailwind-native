import Foundation

extension TW {
    /// CSS fragmentation constraints for the native attributed paragraph surface.
    public struct ParagraphFragmentation: Sendable, Hashable {
        public let avoidInside: Bool
        public let widows: Int
        public let orphans: Int
        public init(avoidInside: Bool = false, widows: Int = 2, orphans: Int = 2) {
            precondition(widows > 0 && orphans > 0)
            self.avoidInside = avoidInside
            self.widows = widows
            self.orphans = orphans
        }
    }

    /// Half-open UTF-16 source range. Each intersected paragraph, including its
    /// separator, receives this policy. Empty ranges do nothing; later entries win.
    public struct ParagraphFragmentationRange: Sendable, Hashable {
        public let start: Int
        public let end: Int
        public let policy: ParagraphFragmentation
        public init(start: Int, end: Int, policy: ParagraphFragmentation) {
            precondition(start >= 0 && end >= start)
            self.start = start
            self.end = end
            self.policy = policy
        }
    }
}

func twSourceParagraphRanges(_ text: String) -> [NSRange] {
    let source = text as NSString
    var result: [NSRange] = []
    var start = 0
    var offset = 0
    while offset < source.length {
        let character = source.character(at: offset)
        if character == 13 || character == 10 || character == 0x2029 {
            offset += character == 13 && offset + 1 < source.length && source.character(at: offset + 1) == 10 ? 2 : 1
            result.append(NSRange(location: start, length: offset - start))
            start = offset
        } else {
            offset += 1
        }
    }
    result.append(NSRange(location: start, length: source.length - start))
    return result
}

func twParagraphFragmentationSource(
    _ source: NSAttributedString, policy: TW.ParagraphFragmentation,
    ranges: [TW.ParagraphFragmentationRange]
) -> NSAttributedString {
    let result = NSMutableAttributedString(attributedString: source)
    result.addAttribute(.twParagraphFragmentation, value: policy, range: NSRange(location: 0, length: source.length))
    let paragraphs = twSourceParagraphRanges(source.string)
    for range in ranges {
        precondition(range.end <= source.length)
        guard range.start < range.end else { continue }
        for paragraph in paragraphs where paragraph.location < range.end && NSMaxRange(paragraph) > range.start {
            result.addAttribute(.twParagraphFragmentation, value: range.policy, range: paragraph)
        }
    }
    return result
}

extension NSAttributedString.Key {
    static let twParagraphFragmentation = NSAttributedString.Key(
        "io.github.hotaritobu.tailwind.swiftui.paragraphFragmentation")
}

/// Select a native line boundary, relaxing constraints only when an empty
/// fragment cannot otherwise make progress. Indices always refer to full-source lines.
func twParagraphFragmentEnd(
    start: Int, end: Int, paragraphs: [Int], heights: [CGFloat],
    limit: CGFloat, policy: TW.ParagraphFragmentation, strict: Bool = false
) -> Int {
    guard end < paragraphs.count, end > start, paragraphs[end - 1] == paragraphs[end] else { return end }
    let paragraph = paragraphs[end]
    var first = end - 1
    while first > start && paragraphs[first - 1] == paragraph { first -= 1 }
    var last = end
    while last < paragraphs.count && paragraphs[last] == paragraph { last += 1 }
    if strict && policy.avoidInside { return first }
    if policy.avoidInside && first > start && heights[first..<last].reduce(0, +) <= limit { return first }
    let candidate = min(end, last - policy.widows)
    if candidate - first >= policy.orphans { return candidate }
    return first > start || strict ? first : end
}
