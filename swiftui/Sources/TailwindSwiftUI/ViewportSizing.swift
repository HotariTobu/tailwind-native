import SwiftUI

extension View {
    /// A fraction of the marked viewport, or the containing AppKit/UIKit window when unmarked.
    public func wViewport(_ fraction: Double = 1) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Viewport fraction must be finite and nonnegative")
        return TWPreferredSize(
            content: self, options: TWSizeOptions(width: .viewport(fraction: fraction, horizontal: true)))
    }
    /// A fraction of the marked viewport, or the containing AppKit/UIKit window when unmarked.
    public func hViewport(_ fraction: Double = 1) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Viewport fraction must be finite and nonnegative")
        return TWPreferredSize(
            content: self, options: TWSizeOptions(height: .viewport(fraction: fraction, horizontal: false)))
    }
    public func wScreen() -> some View { wViewport() }
    public func hScreen() -> some View { hViewport() }
    public func minWViewport(_ fraction: Double = 1) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Viewport fraction must be finite and nonnegative")
        return TWPreferredSize(
            content: self, options: TWSizeOptions(minWidth: .viewport(fraction: fraction, horizontal: true)))
    }
    public func maxWViewport(_ fraction: Double = 1) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Viewport fraction must be finite and nonnegative")
        return TWPreferredSize(
            content: self, options: TWSizeOptions(maxWidth: .viewport(fraction: fraction, horizontal: true)))
    }
    public func minHViewport(_ fraction: Double = 1) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Viewport fraction must be finite and nonnegative")
        return TWPreferredSize(
            content: self, options: TWSizeOptions(minHeight: .viewport(fraction: fraction, horizontal: false)))
    }
    public func maxHViewport(_ fraction: Double = 1) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Viewport fraction must be finite and nonnegative")
        return TWPreferredSize(
            content: self, options: TWSizeOptions(maxHeight: .viewport(fraction: fraction, horizontal: false)))
    }
    public func minWScreen() -> some View { minWViewport() }
    public func maxWScreen() -> some View { maxWViewport() }
    public func minHScreen() -> some View { minHViewport() }
    public func maxHScreen() -> some View { maxHViewport() }

}
