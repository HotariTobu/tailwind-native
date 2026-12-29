import SwiftUI

extension TW {
    public enum InsetShadow: CaseIterable, Sendable {
        case none, xxs, xs, sm
        public var layers: [ShadowLayer] {
            switch self {
            case .none: []
            case .xxs: [.init(x: 0, y: 1, blur: 0, spread: 0, opacity: 0.05)]
            case .xs: [.init(x: 0, y: 1, blur: 1, spread: 0, opacity: 0.05)]
            case .sm: [.init(x: 0, y: 2, blur: 4, spread: 0, opacity: 0.05)]
            }
        }
    }
}

extension View {
    /// Declares the element's inset shadows above its background and below its native foreground.
    public func insetShadow(_ token: TW.InsetShadow, color: Color = .black) -> some View {
        twElementDecoration(.insetShadow(TWElementBoxShadowParameters(layers: token.layers, color: color)))
    }
    public func insetShadow(_ token: TW.InsetShadow, color: Color = .black, radius: TW.Radius) -> some View {
        twElementDecoration(
            .insetShadow(TWElementBoxShadowParameters(layers: token.layers, color: color, radiusOverride: radius)))
    }
    public func insetShadow(layers: [TW.ShadowLayer], color: Color = .black) -> some View {
        twElementDecoration(.insetShadow(TWElementBoxShadowParameters(layers: layers, color: color)))
    }
    public func insetShadow(layers: [TW.ShadowLayer], color: Color = .black, radius: TW.Radius) -> some View {
        twElementDecoration(
            .insetShadow(TWElementBoxShadowParameters(layers: layers, color: color, radiusOverride: radius)))
    }
}
