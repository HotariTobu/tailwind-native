import CoreText
import Foundation

struct TWTextGraphemeAdvance: Equatable, Sendable {
    let characters: NSRange
    let advance: CGFloat
}
struct TWTextAnywhereIntrinsicRecord: Sendable {
    let graphemes: [TWTextGraphemeAdvance]
    let maximum: CGFloat
    var minimum: CGFloat { graphemes.map(\.advance).max() ?? 0 }
}

/// Read carets from complete native paragraphs shaped from one original attributed source.
/// No grapheme, word, or bidi run is independently reshaped. Ambiguous native geometry returns nil.
func twTextAnywhereIntrinsicRecord(_ source: NSAttributedString) -> TWTextAnywhereIntrinsicRecord? {
    let text = source.string
    let utf16 = text as NSString
    guard utf16.length > 0 else { return TWTextAnywhereIntrinsicRecord(graphemes: [], maximum: 0) }
    let typesetter = CTTypesetterCreateWithAttributedString(source as CFAttributedString)
    var records: [TWTextGraphemeAdvance] = []
    var maximum: CGFloat = 0
    var index = 0
    var clusters: [NSRange] = []
    text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: .byComposedCharacterSequences) {
        _, range, _, _ in
        clusters.append(NSRange(range, in: text))
    }
    while index < utf16.length {
        var start = 0
        var end = 0
        var contentsEnd = 0
        utf16.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: index, length: 0))
        guard end > index else { return nil }
        defer { index = end }
        guard contentsEnd > start else { continue }
        // This range is the complete hard paragraph; the typesetter retains the complete original source.
        let line = CTTypesetterCreateLine(typesetter, CFRange(location: start, length: contentsEnd - start))
        maximum = max(maximum, CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)))
        let runs = CTLineGetGlyphRuns(line) as! [CTRun]
        func caret(_ boundary: Int, character: Int) -> CGFloat? {
            var secondary: CGFloat = 0
            let primary = CTLineGetOffsetForStringIndex(line, boundary, &secondary)
            if primary == secondary { return primary }
            guard
                let run = runs.first(where: { run in
                    let range = CTRunGetStringRange(run)
                    return character >= range.location && character < range.location + range.length
                }), !CTRunGetStatus(run).contains(.hasNonIdentityMatrix)
            else { return nil }
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { return nil }
            var positions = [CGPoint](repeating: .zero, count: count)
            var advances = [CGSize](repeating: .zero, count: count)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &positions)
            CTRunGetAdvances(run, CFRange(location: 0, length: 0), &advances)
            let low = zip(positions, advances).map { min($0.0.x, $0.0.x + $0.1.width) }.min()!
            let high = zip(positions, advances).map { max($0.0.x, $0.0.x + $0.1.width) }.max()!
            let range = CTRunGetStringRange(run)
            let rtl = CTRunGetStatus(run).contains(.rightToLeft)
            let preferred: CGFloat?
            if boundary == range.location {
                preferred = rtl ? high : low
            } else if boundary == range.location + range.length {
                preferred = rtl ? low : high
            } else {
                preferred = nil
            }
            if let preferred { return [primary, secondary].first { $0 == preferred } }
            let inside = Array(Set([primary, secondary].filter { $0 >= low && $0 <= high }))
            return inside.count == 1 ? inside[0] : nil
        }
        for cluster in clusters where cluster.location >= start && NSMaxRange(cluster) <= contentsEnd {
            // Collapsible break spaces are trimmed at each hypothetical minimum-content line end.
            if (cluster.location..<NSMaxRange(cluster)).allSatisfy({
                [UInt16(32), 9, 10, 12, 13].contains(utf16.character(at: $0))
            }) {
                continue
            }
            guard let leading = caret(cluster.location, character: cluster.location),
                let trailing = caret(NSMaxRange(cluster), character: NSMaxRange(cluster) - 1),
                leading.isFinite, trailing.isFinite
            else { return nil }
            records.append(TWTextGraphemeAdvance(characters: cluster, advance: abs(trailing - leading)))
        }
    }
    return TWTextAnywhereIntrinsicRecord(graphemes: records, maximum: maximum)
}

func twTextAnywhereIntrinsicMetrics(_ source: NSAttributedString) -> TWTextIntrinsicMetrics? {
    twTextAnywhereIntrinsicRecord(source).map {
        TWTextIntrinsicMetrics(minimum: $0.minimum, maximum: max($0.minimum, $0.maximum))
    }
}
