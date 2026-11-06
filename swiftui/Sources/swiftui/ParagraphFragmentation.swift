import Foundation

public extension TW {
    /// CSS fragmentation constraints for the native attributed paragraph surface.
    struct ParagraphFragmentation: Sendable, Hashable {
        public let avoidInside: Bool
        public let widows: Int
        public let orphans: Int
        public init(avoidInside: Bool = false, widows: Int = 2, orphans: Int = 2) {
            precondition(widows > 0 && orphans > 0)
            self.avoidInside = avoidInside; self.widows = widows; self.orphans = orphans
        }
    }
}

extension NSAttributedString.Key {
    static let twParagraphFragmentation = NSAttributedString.Key("dev.tailwind.paragraphFragmentation")
}

/// Select a native line boundary, relaxing constraints only when an empty
/// fragment cannot otherwise make progress. Indices always refer to full-source lines.
func twParagraphFragmentEnd(start: Int, end: Int, paragraphs: [Int], heights: [CGFloat],
    limit: CGFloat, policy: TW.ParagraphFragmentation, strict: Bool = false) -> Int {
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
