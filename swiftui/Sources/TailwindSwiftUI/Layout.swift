import SwiftUI

extension TW {
    public static func columns(_ count: Int, gap: Double = 0) -> [GridItem] {
        precondition(count > 0, "Grid columns must be positive")
        return Array(
            repeating: GridItem(.flexible(minimum: 0), spacing: spacing(gap), alignment: .topLeading), count: count)
    }
}

private struct TWRelativeInset: ViewModifier {
    @Environment(\.layoutDirection) private var direction
    let top, right, bottom, left, start, end: CGFloat?

    func body(content: Content) -> some View {
        let ltr = direction == .leftToRight
        let leading = (ltr ? start : end) ?? left
        let trailing = (ltr ? end : start) ?? right
        let x = ltr ? (leading ?? trailing.map { -$0 } ?? 0) : (trailing.map { -$0 } ?? leading ?? 0)
        content.modifier(TWPhysicalOffset(x: x, y: top ?? bottom.map { -$0 } ?? 0))
    }
}

extension View {
    /// Signed spacing units; keeps the original layout slot. Logical edges override their physical counterparts.
    public func relativeInset(
        top: Double? = nil, right: Double? = nil, bottom: Double? = nil,
        left: Double? = nil, start: Double? = nil, end: Double? = nil
    ) -> some View {
        modifier(
            TWRelativeInset(
                top: top.map(TW.signedSpacing), right: right.map(TW.signedSpacing),
                bottom: bottom.map(TW.signedSpacing), left: left.map(TW.signedSpacing),
                start: start.map(TW.signedSpacing), end: end.map(TW.signedSpacing)))
    }
}
