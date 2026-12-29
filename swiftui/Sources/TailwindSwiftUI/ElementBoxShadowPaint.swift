import SwiftUI

/// Nil inherits the element corner geometry; an explicit radius remains an override.
struct TWElementBoxShadowParameters {
    let layers: [TW.ShadowLayer]
    let color: Color
    let radiusOverride: TW.Radius?
    init(layers: [TW.ShadowLayer], color: Color, radiusOverride: TW.Radius? = nil) {
        self.layers = layers
        self.color = color
        self.radiusOverride = radiusOverride
    }
}

/// All paths use the canonical owner's coordinates. Positive spread expands the
/// contour; negative spread contracts it. The closure is owned shape math only.
struct TWElementShadowGeometry {
    let box: CGRect
    let clipPath: Path
    let contourForSpread: (Double) -> Path
}

/// The caller reserves this background-only drawing extent; it never sizes the foreground.
func twElementOuterShadowPaintBounds(_ parameters: TWElementBoxShadowParameters, borderBox: CGRect) -> CGRect {
    var padding: Double = 0
    for layer in parameters.layers {
        padding = max(padding, max(abs(layer.x), abs(layer.y)) + layer.blur * 2 + abs(layer.spread) + 1)
    }
    return borderBox.insetBy(dx: -padding, dy: -padding)
}

/// Outer shadows knock out the border shape and remain below the own background.
func twDrawElementOuterShadow(
    _ parameters: TWElementBoxShadowParameters,
    geometry: TWElementShadowGeometry, context: inout GraphicsContext
) {
    guard geometry.box.width > 0 && geometry.box.height > 0 else { return }
    for layer in parameters.layers.reversed() {
        let spreadBox = geometry.box.insetBy(dx: -layer.spread, dy: -layer.spread)
        guard spreadBox.width > 0 && spreadBox.height > 0 else { continue }
        var drawing = context
        drawing.clip(to: geometry.clipPath, options: .inverse)
        drawing.addFilter(.blur(radius: layer.blur / 2))
        let path = geometry.contourForSpread(layer.spread)
            .applying(CGAffineTransform(translationX: layer.x, y: layer.y))
        drawing.fill(path, with: .color(parameters.color.opacity(layer.opacity)))
    }
}

/// Inner shadows use the padding-box clip, above the background and below content.
func twDrawElementInsetShadow(
    _ parameters: TWElementBoxShadowParameters,
    geometry: TWElementShadowGeometry, context: inout GraphicsContext
) {
    guard geometry.box.width > 0 && geometry.box.height > 0 else { return }
    for layer in parameters.layers.reversed() {
        var drawing = context
        drawing.clip(to: geometry.clipPath)
        drawing.addFilter(.blur(radius: layer.blur / 2))
        let padding = abs(layer.x) + abs(layer.y) + abs(layer.spread) + layer.blur * 2 + 1
        var path = Path(geometry.box.insetBy(dx: -padding, dy: -padding))
        let hole = geometry.box.insetBy(dx: layer.spread, dy: layer.spread)
        if hole.width > 0 && hole.height > 0 {
            path.addPath(
                geometry.contourForSpread(-layer.spread)
                    .applying(CGAffineTransform(translationX: layer.x, y: layer.y)))
        }
        drawing.fill(path, with: .color(parameters.color.opacity(layer.opacity)), style: FillStyle(eoFill: true))
    }
}

/// Spread starts from the resolved native corner axes. Sharp corners stay sharp;
/// small corners use CSS's cubic adjustment rather than an ordinary border inset.
func twElementShadowContour(_ box: CGRect, cornerRadii: [CGSize], spread: Double) -> Path {
    precondition(cornerRadii.count == 4)
    let rect = box.insetBy(dx: -spread, dy: -spread)
    guard rect.width > 0 && rect.height > 0 else { return Path() }
    let radii = cornerRadii.map {
        CGSize(
            width: CGFloat(twShadowCornerRadius(radius: Double($0.width), spread: spread)),
            height: CGFloat(twShadowCornerRadius(radius: Double($0.height), spread: spread)))
    }
    let path = CGMutablePath()
    func arc(_ index: Int, center: CGPoint, start: CGFloat, end: CGFloat, endpoint: CGPoint) {
        let radius = radii[index]
        guard radius.width > 0 && radius.height > 0 else {
            path.addLine(to: endpoint)
            return
        }
        let transform = CGAffineTransform(a: radius.width, b: 0, c: 0, d: radius.height, tx: center.x, ty: center.y)
        path.addArc(center: .zero, radius: 1, startAngle: start, endAngle: end, clockwise: false, transform: transform)
    }
    path.move(to: CGPoint(x: rect.minX + radii[0].width, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.maxX - radii[1].width, y: rect.minY))
    arc(
        1, center: CGPoint(x: rect.maxX - radii[1].width, y: rect.minY + radii[1].height), start: -.pi / 2, end: 0,
        endpoint: CGPoint(x: rect.maxX, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radii[2].height))
    arc(
        2, center: CGPoint(x: rect.maxX - radii[2].width, y: rect.maxY - radii[2].height), start: 0, end: .pi / 2,
        endpoint: CGPoint(x: rect.maxX, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.minX + radii[3].width, y: rect.maxY))
    arc(
        3, center: CGPoint(x: rect.minX + radii[3].width, y: rect.maxY - radii[3].height), start: .pi / 2, end: .pi,
        endpoint: CGPoint(x: rect.minX, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radii[0].height))
    arc(
        0, center: CGPoint(x: rect.minX + radii[0].width, y: rect.minY + radii[0].height), start: .pi, end: .pi * 1.5,
        endpoint: CGPoint(x: rect.minX, y: rect.minY))
    path.closeSubpath()
    return Path(path)
}
