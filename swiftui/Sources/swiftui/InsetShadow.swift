import SwiftUI

public extension TW {
    enum InsetShadow: CaseIterable, Sendable {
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

private struct TWInsetShadow: ViewModifier {
    let layers: [TW.ShadowLayer]
    let color: Color
    let radius: TW.Radius

    func body(content: Content) -> some View {
        content.background {
            GeometryReader { geometry in
                Canvas { context, size in
                    let box = CGRect(origin: .zero, size: size)
                    let outline = TWRoundedShape(radius: radius).path(in: box)
                    for layer in layers.reversed() {
                        var drawing = context
                        drawing.clip(to: outline)
                        drawing.addFilter(.blur(radius: layer.blur / 2))
                        // Fill the complement of the shifted, contracted hole.
                        let padding = abs(layer.x) + abs(layer.y) + abs(layer.spread) + layer.blur * 2 + 1
                        var path = Path(box.insetBy(dx: -padding, dy: -padding))
                        let hole = box.insetBy(dx: layer.spread, dy: layer.spread)
                            .offsetBy(dx: layer.x, dy: layer.y)
                        if hole.width > 0 && hole.height > 0 {
                            let corner = radius == .full ? min(hole.width, hole.height) / 2
                                : twShadowCornerRadius(radius: Double(radius.resolved(in: size)), spread: -layer.spread)
                            path.addRoundedRect(in: hole, cornerSize: CGSize(width: corner, height: corner))
                        }
                        drawing.fill(path, with: .color(color.opacity(layer.opacity)), style: FillStyle(eoFill: true))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

public extension View {
    /// Adds shadow paint behind content. Apply `.bg(...)` after this modifier
    /// to put a background color beneath the shadow as well.
    func insetShadow(_ token: TW.InsetShadow, color: Color = .black,
                     radius: TW.Radius = .none) -> some View {
        insetShadow(layers: token.layers, color: color, radius: radius)
    }
    func insetShadow(layers: [TW.ShadowLayer], color: Color = .black,
                     radius: TW.Radius = .none) -> some View {
        modifier(TWInsetShadow(layers: layers, color: color, radius: radius))
    }
}
