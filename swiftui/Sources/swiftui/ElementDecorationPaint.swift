import SwiftUI

/// CSS reduces all four radii by one common factor. A finite single corner is
/// not independently capped at half an edge; Full uses the infinite-radius limit.
func twElementCornerRadii(_ corners: [TW.Radius], size: CGSize) -> [CGFloat] {
    precondition(corners.count == 4)
    guard size.width.isFinite && size.height.isFinite && size.width > 0 && size.height > 0 else {
        return Array(repeating: 0, count: 4)
    }
    let hasFull = corners.contains(.full)
    let maximum = corners.map { CGFloat($0.rawValue) }.max() ?? 0
    guard maximum > 0 else { return Array(repeating: 0, count: 4) }
    let normalized = hasFull ? corners.map { $0 == .full ? CGFloat(1) : 0 }
        : corners.map { CGFloat($0.rawValue) / maximum }
    var factor = hasFull ? CGFloat.infinity : maximum
    let edges = [size.width, size.height, size.width, size.height]
    for index in 0..<4 {
        let sum = normalized[index] + normalized[(index + 1) % 4]
        if sum > 0 { factor = min(factor, edges[index] / sum) }
    }
    return normalized.map { $0 * factor }
}

func twElementCornerAxes(_ corners: [TW.Radius], size: CGSize, insets: TWBoxInsets = TWBoxInsets()) -> [CGSize] {
    let radii = twElementCornerRadii(corners, size: size)
    return [CGSize(width: max(0, radii[0] - insets.left), height: max(0, radii[0] - insets.top)),
        CGSize(width: max(0, radii[1] - insets.right), height: max(0, radii[1] - insets.top)),
        CGSize(width: max(0, radii[2] - insets.right), height: max(0, radii[2] - insets.bottom)),
        CGSize(width: max(0, radii[3] - insets.left), height: max(0, radii[3] - insets.bottom))]
}

/// A contour uses physical corners TL, TR, BR, BL. Insets contract each axis
/// independently, retaining the elliptical inner corners of asymmetric borders.
func twElementDecorationContour(_ rect: CGRect, corners: [TW.Radius], insets: TWBoxInsets = TWBoxInsets()) -> Path {
    guard rect.width > 0 && rect.height > 0 else { return Path() }
    let radii = twElementCornerAxes(corners, size: rect.size, insets: insets)
    let box = CGRect(x: rect.minX + insets.left, y: rect.minY + insets.top,
        width: max(0, rect.width - insets.horizontal), height: max(0, rect.height - insets.vertical))
    guard box.width > 0 && box.height > 0 else { return Path() }
    let x = radii.map(\.width), y = radii.map(\.height)
    let path = CGMutablePath()
    func corner(_ index: Int, center: CGPoint, start: CGFloat, end: CGFloat, endpoint: CGPoint) {
        guard x[index] > 0 && y[index] > 0 else { path.addLine(to: endpoint); return }
        let transform = CGAffineTransform(a: x[index], b: 0, c: 0, d: y[index], tx: center.x, ty: center.y)
        path.addArc(center: .zero, radius: 1, startAngle: start, endAngle: end, clockwise: false, transform: transform)
    }
    path.move(to: CGPoint(x: box.minX + x[0], y: box.minY))
    path.addLine(to: CGPoint(x: box.maxX - x[1], y: box.minY))
    corner(1, center: CGPoint(x: box.maxX - x[1], y: box.minY + y[1]), start: -.pi / 2, end: 0,
        endpoint: CGPoint(x: box.maxX, y: box.minY))
    path.addLine(to: CGPoint(x: box.maxX, y: box.maxY - y[2]))
    corner(2, center: CGPoint(x: box.maxX - x[2], y: box.maxY - y[2]), start: 0, end: .pi / 2,
        endpoint: CGPoint(x: box.maxX, y: box.maxY))
    path.addLine(to: CGPoint(x: box.minX + x[3], y: box.maxY))
    corner(3, center: CGPoint(x: box.minX + x[3], y: box.maxY - y[3]), start: .pi / 2, end: .pi,
        endpoint: CGPoint(x: box.minX, y: box.maxY))
    path.addLine(to: CGPoint(x: box.minX, y: box.minY + y[0]))
    corner(0, center: CGPoint(x: box.minX + x[0], y: box.minY + y[0]), start: .pi, end: .pi * 1.5,
        endpoint: CGPoint(x: box.minX, y: box.minY))
    path.closeSubpath()
    return Path(path)
}

/// Overflow clips the foreground at the padding edge. The element's own
/// decoration is painted separately, so an outer shadow can extend past it.
struct TWElementOverflowShape: Shape {
    let corners: [TW.Radius]
    let border: TWBoxInsets

    func path(in rect: CGRect) -> Path {
        twElementDecorationContour(rect, corners: corners, insets: border)
    }
}

private func twElementBorderInsets(_ insets: TWBoxInsets, fraction: CGFloat) -> TWBoxInsets {
    TWBoxInsets(top: insets.top * fraction, right: insets.right * fraction,
        bottom: insets.bottom * fraction, left: insets.left * fraction)
}

private func twElementBorderSideRegion(_ side: TWElementBorderSide, outer: CGRect, inner: CGRect) -> Path {
    let points: [CGPoint]
    switch side {
    case .top: points = [CGPoint(x: outer.minX, y: outer.minY), CGPoint(x: outer.maxX, y: outer.minY),
        CGPoint(x: inner.maxX, y: inner.minY), CGPoint(x: inner.minX, y: inner.minY)]
    case .right: points = [CGPoint(x: outer.maxX, y: outer.minY), CGPoint(x: outer.maxX, y: outer.maxY),
        CGPoint(x: inner.maxX, y: inner.maxY), CGPoint(x: inner.maxX, y: inner.minY)]
    case .bottom: points = [CGPoint(x: outer.maxX, y: outer.maxY), CGPoint(x: outer.minX, y: outer.maxY),
        CGPoint(x: inner.minX, y: inner.maxY), CGPoint(x: inner.maxX, y: inner.maxY)]
    case .left: points = [CGPoint(x: outer.minX, y: outer.maxY), CGPoint(x: outer.minX, y: outer.minY),
        CGPoint(x: inner.minX, y: inner.minY), CGPoint(x: inner.minX, y: inner.maxY)]
    }
    var path = Path()
    path.addLines(points)
    path.closeSubpath()
    return path
}

private func twDrawColoredSolidBorder(_ decoration: TWElementDecorationState, outerBox: CGRect,
                                      band: Path, context: inout GraphicsContext) {
    let widths = decoration.effectiveBorderWidths
    let scaleX = widths.horizontal > outerBox.width ? outerBox.width / widths.horizontal : 1
    let scaleY = widths.vertical > outerBox.height ? outerBox.height / widths.vertical : 1
    let innerBox = CGRect(x: outerBox.minX + widths.left * scaleX, y: outerBox.minY + widths.top * scaleY,
        width: max(0, outerBox.width - widths.horizontal), height: max(0, outerBox.height - widths.vertical))
    func corners(_ box: CGRect) -> [CGPoint] {
        [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
            CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY)]
    }
    let outside = corners(outerBox), inside = corners(innerBox)
    let center = CGPoint(x: innerBox.midX, y: innerBox.midY)
    var regions: [(color: Color, path: Path)] = []
    func append(_ points: [CGPoint], to index: Int) {
        let color = decoration.borders[index].color
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        if let region = regions.firstIndex(where: { $0.color == color }) {
            regions[region].path.addPath(path)
        } else {
            regions.append((color, path))
        }
    }

    for index in 0..<4 {
        let next = (index + 1) % 4
        if decoration.borders[index].effectiveWidth > 0 {
            // Extend past the nominal inner rectangle. Its corners can still
            // contain paint outside the rounded padding edge.
            append([outside[index], outside[next], inside[next], center, inside[index]], to: index)
        } else {
            // A zero-width side has no outer band. Its interior sector can
            // still meet a rounded corner, where the adjoining side owns it.
            let midpoint = CGPoint(x: (inside[index].x + inside[next].x) / 2,
                y: (inside[index].y + inside[next].y) / 2)
            let previous = (1...3).map { (index + 4 - $0) % 4 }
                .first { decoration.borders[$0].effectiveWidth > 0 }!
            let following = (1...3).map { (index + $0) % 4 }
                .first { decoration.borders[$0].effectiveWidth > 0 }!
            append([inside[index], midpoint, center], to: previous)
            append([midpoint, inside[next], center], to: following)
        }
    }

    var drawing = context
    drawing.clip(to: band, style: FillStyle(eoFill: true))
    // Select a single color on a side boundary. Keep that ownership inside
    // an isolated layer so copying a side never clears the element's paint.
    drawing.drawLayer { layer in
        layer.blendMode = .copy
        for region in regions {
            layer.fill(region.path, with: .color(region.color), style: FillStyle(antialiased: false))
        }
    }
}

func twDrawElementBorder(_ decoration: TWElementDecorationState, borderBox: CGRect, context: inout GraphicsContext) {
    let widths = decoration.effectiveBorderWidths
    let outer = twElementDecorationContour(borderBox, corners: decoration.corners)
    let inner = twElementDecorationContour(borderBox, corners: decoration.corners, insets: widths)
    let innerBox = CGRect(x: borderBox.minX + widths.left, y: borderBox.minY + widths.top,
        width: max(0, borderBox.width - widths.horizontal), height: max(0, borderBox.height - widths.vertical))
    let sides = TWElementBorderSide.allCases.filter { decoration.borders[$0.rawValue].effectiveWidth > 0 }
    guard !sides.isEmpty else { return }
    if sides.allSatisfy({ decoration.borders[$0.rawValue].style == .solid }) {
        var band = outer
        band.addPath(inner)
        let firstColor = decoration.borders[sides[0].rawValue].color
        if sides.dropFirst().allSatisfy({ decoration.borders[$0.rawValue].color == firstColor }) {
            context.fill(band, with: .color(firstColor), style: FillStyle(eoFill: true))
        } else {
            twDrawColoredSolidBorder(decoration, outerBox: borderBox, band: band, context: &context)
        }
        return
    }

    let ring = outer.subtracting(inner)
    var paints: [(color: Color, path: Path)] = []
    for side in sides {
        let edge = decoration.borders[side.rawValue]
        let sideRegion = twElementBorderSideRegion(side, outer: borderBox, inner: innerBox)
        let path: Path
        switch edge.style {
        case .none: continue
        case .solid: path = ring.intersection(sideRegion)
        case .double:
            let third = twElementDecorationContour(borderBox, corners: decoration.corners,
                insets: twElementBorderInsets(widths, fraction: 1 / 3))
            let twoThirds = twElementDecorationContour(borderBox, corners: decoration.corners,
                insets: twElementBorderInsets(widths, fraction: 2 / 3))
            path = outer.subtracting(third).union(twoThirds.subtracting(inner)).intersection(sideRegion)
        case .dashed, .dotted:
            let center = twElementDecorationContour(borderBox, corners: decoration.corners,
                insets: twElementBorderInsets(widths, fraction: 0.5))
            path = center.strokedPath(StrokeStyle(lineWidth: edge.width, lineCap: edge.style == .dotted ? .round : .butt,
                dash: edge.style == .dashed ? [edge.width * 3, edge.width * 3] : [0, edge.width * 2]))
                .intersection(ring).intersection(sideRegion)
        }
        if let index = paints.firstIndex(where: { $0.color == edge.color }) {
            paints[index].path = paints[index].path.union(path)
        } else { paints.append((edge.color, path)) }
    }
    for paint in paints { context.fill(paint.path, with: .color(paint.color)) }
}

/// The layout and native foreground remain a single original value. This hook
/// supplies only paint beneath it, in the shared owner's canonical coordinates.
@MainActor func twElementPaint<Content: View>(content: Content, state: TWElementState,
    geometryContext: TWElementGeometryContext, fallbackBackground: Color? = nil) -> some View {
    content.background {
        TWElementDecorationCanvas(decoration: state.decoration, geometryContext: geometryContext,
            fallbackBackground: fallbackBackground)
    }
}

private struct TWElementDecorationCanvas: View, Animatable {
    @Environment(\.twViewportSpace) private var viewport
    @Environment(\.self) private var environment
    let decoration: TWElementDecorationState
    let geometryContext: TWElementGeometryContext
    let fallbackBackground: Color?
    nonisolated var imagePosition: TW.ObjectPosition
    init(decoration: TWElementDecorationState, geometryContext: TWElementGeometryContext, fallbackBackground: Color?) {
        self.decoration = decoration; self.geometryContext = geometryContext; self.fallbackBackground = fallbackBackground
        imagePosition = decoration.backgroundImage?.position ?? .topLeft
    }
    nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { AnimatablePair(AnimatablePair(imagePosition.x, imagePosition.y), AnimatablePair(imagePosition.offsetX, imagePosition.offsetY)) }
        set { imagePosition = TW.ObjectPosition(x: newValue.first.first, y: newValue.first.second,
            offsetX: newValue.second.first, offsetY: newValue.second.second) }
    }
    var body: some View {
        GeometryReader { proxy in
            let padding = decoration.outerShadow.map { -twElementOuterShadowPaintBounds($0, borderBox: .zero).minX } ?? 0
            let viewportBounds = viewport.flatMap { proxy.bounds(of: .named($0)) }
            Canvas { context, _ in
                guard let geometry = geometryContext.geometry else { return }
                context.translateBy(x: padding, y: padding)
                if let shadow = decoration.outerShadow {
                    let corners = shadow.radiusOverride.map { Array(repeating: $0, count: 4) } ?? decoration.corners
                    let clip = twElementDecorationContour(geometry.borderBox, corners: corners)
                    let axes = twElementCornerAxes(corners, size: geometry.borderBox.size)
                    twDrawElementOuterShadow(shadow, geometry: TWElementShadowGeometry(box: geometry.borderBox,
                        clipPath: clip, contourForSpread: { spread in
                            twElementShadowContour(geometry.borderBox, cornerRadii: axes, spread: spread)
                        }), context: &context)
                }
                if let color = decoration.background ?? fallbackBackground {
                    var drawing = context
                    drawing.clip(to: twElementBackgroundClip(geometry, configuration: decoration.backgroundGeometry,
                        corners: decoration.corners))
                    drawing.fill(Path(geometry.borderBox), with: .color(color))
                }
                if var image = decoration.backgroundImage {
                    image.position = imagePosition
                    image.geometry = decoration.backgroundGeometry
                    twDrawElementBackgroundImage(image, geometry: geometry, corners: decoration.corners,
                        viewport: viewportBounds, symbol: context.resolveSymbol(id: 0), context: &context)
                }
                if let shadow = decoration.insetShadow {
                    let corners = shadow.radiusOverride.map { Array(repeating: $0, count: 4) } ?? decoration.corners
                    let widths = decoration.effectiveBorderWidths
                    let clip = twElementDecorationContour(geometry.borderBox, corners: corners, insets: widths)
                    let axes = twElementCornerAxes(corners, size: geometry.borderBox.size, insets: widths)
                    twDrawElementInsetShadow(shadow, geometry: TWElementShadowGeometry(box: geometry.paddingBox,
                        clipPath: clip, contourForSpread: { spread in
                            twElementShadowContour(geometry.paddingBox, cornerRadii: axes, spread: spread)
                        }), context: &context)
                }
                twDrawElementBorder(decoration, borderBox: geometry.borderBox, context: &context)
            } symbols: {
                if let paint = decoration.backgroundImage, case let .image(image) = paint.source {
                    image.environment(\.self, paint.environment ?? environment).tag(0)
                }
            }.frame(width: proxy.size.width + padding * 2, height: proxy.size.height + padding * 2)
                .offset(x: -padding, y: -padding)
                .environment(\.self, decoration.backgroundImage?.environment ?? environment)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
