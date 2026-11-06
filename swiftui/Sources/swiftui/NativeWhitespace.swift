import Foundation

func twWhitespaceDisplayPlan(_ source: NSAttributedString, preserveBreaks: Bool, normalizeSegmentBreaks: Bool = false) -> [UInt8] {
    let originalUnits = Array(source.string.utf16)
    let units = normalizeSegmentBreaks ? originalUnits.map { $0 == 13 ? UInt16(10) : $0 } : originalUnits
    var plan = Array(repeating: UInt8(0), count: units.count)
    func bidi(_ value: UInt16) -> Bool {
        value == 0x061c || value == 0x200e || value == 0x200f ||
            (0x202a...0x202e).contains(value) || (0x2066...0x2069).contains(value)
    }
    func space(_ value: UInt16) -> Bool {
        value == 32 || value == 9 || value == 13 || (!preserveBreaks && value == 10)
    }
    var index = 0
    while index < units.count {
        guard space(units[index]) else { index += 1; continue }
        let start = index
        var end = index + 1
        while end < units.count && (space(units[end]) || bidi(units[end])) { end += 1 }
        var before = start - 1
        while before >= 0 && bidi(units[before]) { before -= 1 }
        let boundaryBefore = before < 0 || units[before] == 10
        let boundaryAfter = end == units.count || units[end] == 10
        let segment = !preserveBreaks ? (start..<end).first(where: { units[$0] == 10 }) : nil
        let adjacentZeroWidthSpace = segment != nil &&
            ((before >= 0 && units[before] == 0x200b) || (end < units.count && units[end] == 0x200b))
        for offset in start..<end where space(units[offset]) { plan[offset] = 2 }
        if !boundaryBefore && !boundaryAfter && !adjacentZeroWidthSpace { plan[segment ?? start] = 1 }
        index = end
    }
    if normalizeSegmentBreaks && preserveBreaks {
        for offset in originalUnits.indices where originalUnits[offset] == 13 {
            plan[offset] = offset + 1 < originalUnits.count && originalUnits[offset + 1] == 10 ? 2 : 3
        }
    }
    return plan
}

func twWhitespaceDisplay(_ source: NSAttributedString, preserveBreaks: Bool, normalizeSegmentBreaks: Bool = false) -> NSAttributedString {
    let units = Array(source.string.utf16)
    let plan = twWhitespaceDisplayPlan(source, preserveBreaks: preserveBreaks, normalizeSegmentBreaks: normalizeSegmentBreaks)
    let output = NSMutableAttributedString(string: "")
    var unchangedStart = 0
    for index in units.indices {
        guard plan[index] == 2 || plan[index] == 3 || (plan[index] == 1 && units[index] != 32) else { continue }
        if unchangedStart < index {
            output.append(source.attributedSubstring(from: NSRange(location: unchangedStart, length: index - unchangedStart)))
        }
        if plan[index] == 1 || plan[index] == 3 {
            output.append(NSAttributedString(string: plan[index] == 3 ? "\n" : " ", attributes: source.attributes(at: index, effectiveRange: nil)))
        }
        unchangedStart = index + 1
    }
    guard unchangedStart > 0 else { return source }
    if unchangedStart < source.length {
        output.append(source.attributedSubstring(from: NSRange(location: unchangedStart, length: source.length - unchangedStart)))
    }
    return NSAttributedString(attributedString: output)
}

public extension NSAttributedString {
    /// Collapse whitespace in a native read-only display-data copy.
    /// Preserve LF with `preserveLineBreaks`; spaces, tabs and CR still collapse.
    /// The original attributed source is unchanged. Displayed selection/copy uses
    /// normalized text and mapped attributes. This does not transform editable input
    /// or configure native paragraph wrapping/overflow.
    func whitespaceCollapse(preserveLineBreaks: Bool = false, active: Bool = true) -> NSAttributedString {
        active ? twWhitespaceDisplay(self, preserveBreaks: preserveLineBreaks) : self
    }
}
