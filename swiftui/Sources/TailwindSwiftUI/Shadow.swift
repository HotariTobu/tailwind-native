import SwiftUI

extension View {
    /// Declares the element's outer box-shadow layers without changing its native foreground.
    public func shadow(_ token: TW.Shadow, color: Color = .black) -> some View {
        twElementDecoration(.outerShadow(TWElementBoxShadowParameters(layers: token.layers, color: color)))
    }
    public func shadow(_ token: TW.Shadow, color: Color = .black, radius: TW.Radius) -> some View {
        twElementDecoration(
            .outerShadow(TWElementBoxShadowParameters(layers: token.layers, color: color, radiusOverride: radius)))
    }
    public func shadow(layers: [TW.ShadowLayer], color: Color = .black) -> some View {
        twElementDecoration(.outerShadow(TWElementBoxShadowParameters(layers: layers, color: color)))
    }
    public func shadow(layers: [TW.ShadowLayer], color: Color = .black, radius: TW.Radius) -> some View {
        twElementDecoration(
            .outerShadow(TWElementBoxShadowParameters(layers: layers, color: color, radiusOverride: radius)))
    }
}

// CSS Backgrounds 3, Shadow Shape, Spread, and Knockout.
func twShadowCornerRadius(radius: Double, spread: Double) -> Double {
    let ratio = spread > 0 && radius < spread ? radius / spread - 1 : 0
    let adjusted = spread > 0 && radius < spread ? spread * (1 + ratio * ratio * ratio) : spread
    return max(0, radius + adjusted)
}
