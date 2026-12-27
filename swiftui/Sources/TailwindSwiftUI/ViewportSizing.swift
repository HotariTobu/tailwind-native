import SwiftUI

public extension View {
    /// A fraction of the marked viewport, or the containing AppKit/UIKit window when unmarked.
    func wViewport(_ fraction: Double = 1) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Viewport fraction must be finite and nonnegative")
        return TWPreferredSize(content: self, options: TWSizeOptions(width: .viewport(fraction: fraction, horizontal: true)))
    }
    /// A fraction of the marked viewport, or the containing AppKit/UIKit window when unmarked.
    func hViewport(_ fraction: Double = 1) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Viewport fraction must be finite and nonnegative")
        return TWPreferredSize(content: self, options: TWSizeOptions(height: .viewport(fraction: fraction, horizontal: false)))
    }
    func wScreen() -> some View { wViewport() }
    func hScreen() -> some View { hViewport() }
    func minWViewport(_ fraction: Double = 1) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Viewport fraction must be finite and nonnegative")
        return TWPreferredSize(content: self, options: TWSizeOptions(minWidth: .viewport(fraction: fraction, horizontal: true)))
    }
    func maxWViewport(_ fraction: Double = 1) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Viewport fraction must be finite and nonnegative")
        return TWPreferredSize(content: self, options: TWSizeOptions(maxWidth: .viewport(fraction: fraction, horizontal: true)))
    }
    func minHViewport(_ fraction: Double = 1) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Viewport fraction must be finite and nonnegative")
        return TWPreferredSize(content: self, options: TWSizeOptions(minHeight: .viewport(fraction: fraction, horizontal: false)))
    }
    func maxHViewport(_ fraction: Double = 1) -> some View {
        precondition(fraction.isFinite && fraction >= 0, "Viewport fraction must be finite and nonnegative")
        return TWPreferredSize(content: self, options: TWSizeOptions(maxHeight: .viewport(fraction: fraction, horizontal: false)))
    }
    func minWScreen() -> some View { minWViewport() }
    func maxWScreen() -> some View { maxWViewport() }
    func minHScreen() -> some View { minHViewport() }
    func maxHScreen() -> some View { maxHViewport() }

}
