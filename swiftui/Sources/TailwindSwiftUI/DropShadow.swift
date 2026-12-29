import SwiftUI

extension TW {
    public enum DropShadow: CaseIterable, Sendable {
        case none, xs, sm, md, lg, xl, xxl
        var values: (y: Double, blur: Double, opacity: Double) {
            switch self {
            case .none: (0, 0, 0)
            case .xs: (1, 1, 0.05)
            case .sm: (1, 2, 0.15)
            case .md: (3, 3, 0.12)
            case .lg: (4, 4, 0.15)
            case .xl: (9, 7, 0.1)
            case .xxl: (25, 25, 0.15)
            }
        }
    }
}

extension View {
    /// Shadows the rendered alpha silhouette. Blur is a Gaussian standard deviation in points.
    public func dropShadow(color: Color, blur: Double = 0, x: Double = 0, y: Double = 0) -> some View {
        precondition([blur, x, y].allSatisfy { $0.isFinite } && blur >= 0, "Invalid drop shadow")
        return compositingGroup().shadow(color: color, radius: blur, x: x, y: y)
    }
    public func dropShadow(_ token: TW.DropShadow, color: Color? = nil) -> some View {
        let value = token.values
        return dropShadow(
            color: token == .none ? .clear : color ?? .black.opacity(value.opacity),
            blur: value.blur, y: value.y)
    }
}
