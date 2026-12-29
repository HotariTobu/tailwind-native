import SwiftUI

extension View {
    /// A fraction of the finite width proposed by the parent; intrinsic when unspecified.
    public func wFraction(_ fraction: Double) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Fraction must be finite and nonnegative")
        return TWPreferredSize(content: self, widthFraction: fraction)
    }
    /// A fraction of the finite height proposed by the parent; intrinsic when unspecified.
    public func hFraction(_ fraction: Double) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Fraction must be finite and nonnegative")
        return TWPreferredSize(content: self, heightFraction: fraction)
    }
}

struct TWFractionContextKey: LayoutValueKey {
    static var defaultValue: TWPreferredSizeContext? { nil }
}
struct TWFractionWidthKey: LayoutValueKey { static let defaultValue: Double? = nil }
struct TWFractionHeightKey: LayoutValueKey { static let defaultValue: Double? = nil }
