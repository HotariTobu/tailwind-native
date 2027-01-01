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
    let normalized =
        hasFull
        ? corners.map { $0 == .full ? CGFloat(1) : 0 }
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
    return [
        CGSize(width: max(0, radii[0] - insets.left), height: max(0, radii[0] - insets.top)),
        CGSize(width: max(0, radii[1] - insets.right), height: max(0, radii[1] - insets.top)),
        CGSize(width: max(0, radii[2] - insets.right), height: max(0, radii[2] - insets.bottom)),
        CGSize(width: max(0, radii[3] - insets.left), height: max(0, radii[3] - insets.bottom)),
    ]
}

/// A contour uses physical corners TL, TR, BR, BL. Insets contract each axis
/// independently, retaining the elliptical inner corners of asymmetric borders.
func twElementDecorationContour(_ rect: CGRect, corners: [TW.Radius], insets: TWBoxInsets = TWBoxInsets()) -> Path {
    guard rect.width > 0 && rect.height > 0 else { return Path() }
    let radii = twElementCornerAxes(corners, size: rect.size, insets: insets)
    let box = CGRect(
        x: rect.minX + insets.left, y: rect.minY + insets.top,
        width: max(0, rect.width - insets.horizontal), height: max(0, rect.height - insets.vertical))
    guard box.width > 0 && box.height > 0 else { return Path() }
    let x = radii.map(\.width)
    let y = radii.map(\.height)
    let path = CGMutablePath()
    func corner(_ index: Int, center: CGPoint, start: CGFloat, end: CGFloat, endpoint: CGPoint) {
        guard x[index] > 0 && y[index] > 0 else {
            path.addLine(to: endpoint)
            return
        }
        let transform = CGAffineTransform(a: x[index], b: 0, c: 0, d: y[index], tx: center.x, ty: center.y)
        path.addArc(center: .zero, radius: 1, startAngle: start, endAngle: end, clockwise: false, transform: transform)
    }
    path.move(to: CGPoint(x: box.minX + x[0], y: box.minY))
    path.addLine(to: CGPoint(x: box.maxX - x[1], y: box.minY))
    corner(
        1, center: CGPoint(x: box.maxX - x[1], y: box.minY + y[1]), start: -.pi / 2, end: 0,
        endpoint: CGPoint(x: box.maxX, y: box.minY))
    path.addLine(to: CGPoint(x: box.maxX, y: box.maxY - y[2]))
    corner(
        2, center: CGPoint(x: box.maxX - x[2], y: box.maxY - y[2]), start: 0, end: .pi / 2,
        endpoint: CGPoint(x: box.maxX, y: box.maxY))
    path.addLine(to: CGPoint(x: box.minX + x[3], y: box.maxY))
    corner(
        3, center: CGPoint(x: box.minX + x[3], y: box.maxY - y[3]), start: .pi / 2, end: .pi,
        endpoint: CGPoint(x: box.minX, y: box.maxY))
    path.addLine(to: CGPoint(x: box.minX, y: box.minY + y[0]))
    corner(
        0, center: CGPoint(x: box.minX + x[0], y: box.minY + y[0]), start: .pi, end: .pi * 1.5,
        endpoint: CGPoint(x: box.minX, y: box.minY))
    path.closeSubpath()
    return Path(path)
}

/// Overflow clips the foreground at the padding edge. The element's own
/// decoration is painted separately, so an outer shadow can extend past it.
struct TWElementOverflowShape: Shape {
    let corners: [TW.Radius]
    let border: TWBoxInsets
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }

    func path(in rect: CGRect) -> Path {
        twElementDecorationContour(rect, corners: corners, insets: border)
    }
}

private func twElementBorderInsets(_ insets: TWBoxInsets, fraction: CGFloat) -> TWBoxInsets {
    TWBoxInsets(
        top: insets.top * fraction, right: insets.right * fraction,
        bottom: insets.bottom * fraction, left: insets.left * fraction)
}

private struct TWElementBorderPaint: Equatable {
    let color: Color
    let style: TW.LineStyle
    let strokeWidth: CGFloat

    init?(_ edge: TWElementBorderEdge, displayScale: CGFloat) {
        guard edge.effectiveWidth > 0 else { return nil }
        color = edge.color
        // Two lines and their gap need three device pixels.
        let effectiveStyle: TW.LineStyle =
            edge.style == .double && edge.width * displayScale < 3
            ? .solid : edge.style
        style = effectiveStyle
        strokeWidth = effectiveStyle == .dashed || effectiveStyle == .dotted ? edge.width : 0
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.color == rhs.color && lhs.style == rhs.style && lhs.strokeWidth == rhs.strokeWidth
    }
}

private func twElementBorderRegions(
    _ paints: [TWElementBorderPaint?], outerBox: CGRect,
    widths: TWBoxInsets, radii: [CGFloat]
) -> [(paint: TWElementBorderPaint, path: Path)] {
    let scaleX = widths.horizontal > outerBox.width ? outerBox.width / widths.horizontal : 1
    let scaleY = widths.vertical > outerBox.height ? outerBox.height / widths.vertical : 1
    let innerBox = CGRect(
        x: outerBox.minX + widths.left * scaleX, y: outerBox.minY + widths.top * scaleY,
        width: max(0, outerBox.width - widths.horizontal), height: max(0, outerBox.height - widths.vertical))
    func corners(_ box: CGRect) -> [CGPoint] {
        [
            CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
            CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY),
        ]
    }
    let outside = corners(outerBox)
    let inside = corners(innerBox)
    let center = CGPoint(x: innerBox.midX, y: innerBox.midY)
    let edgeLengths: [CGFloat] = [outerBox.width, outerBox.height, outerBox.width, outerBox.height]
    let tangents: [CGVector] = [
        CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: 1),
        CGVector(dx: -1, dy: 0), CGVector(dx: 0, dy: -1),
    ]
    let startInsets: [CGFloat] = [
        widths.left * scaleX, widths.top * scaleY,
        widths.right * scaleX, widths.bottom * scaleY,
    ]
    let endInsets: [CGFloat] = [
        widths.right * scaleX, widths.bottom * scaleY,
        widths.left * scaleX, widths.top * scaleY,
    ]
    var regions: [(paint: TWElementBorderPaint, path: Path)] = []
    func append(_ points: [CGPoint], to index: Int) {
        guard let paint = paints[index] else { return }
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        if let region = regions.firstIndex(where: { $0.paint == paint }) {
            regions[region].path.addPath(path)
        } else {
            regions.append((paint, path))
        }
    }

    for index in 0..<4 {
        let next = (index + 1) % 4
        if paints[index] != nil {
            // Extend past the nominal inner rectangle. Its corners can still
            // contain paint outside the rounded padding edge.
            append([outside[index], outside[next], inside[next], center, inside[index]], to: index)
        } else {
            // A zero-width side has no outer band. Only corners adjoining an
            // active side own an interior sector; corners where both adjoining
            // sides have zero width are excluded so coincident outer/inner arcs
            // cannot produce antialiased hairline bleed.
            let prev = (index + 3) % 4
            let hasPrev = paints[prev] != nil
            let hasNext = paints[next] != nil
            if hasPrev && hasNext {
                let midpoint = CGPoint(
                    x: (inside[index].x + inside[next].x) / 2,
                    y: (inside[index].y + inside[next].y) / 2)
                append([inside[index], midpoint, center], to: prev)
                append([midpoint, inside[next], center], to: next)
            } else if hasPrev || hasNext {
                let length = edgeLengths[index]
                let startD = max(startInsets[index], radii[index])
                let endD = length - max(endInsets[index], radii[next])
                let d =
                    hasPrev
                    ? min(length, max(startD, (startD + endD) / 2))
                    : max(0, min(endD, (startD + endD) / 2))
                let tangent = tangents[index]
                let split = CGPoint(
                    x: outside[index].x + tangent.dx * d,
                    y: outside[index].y + tangent.dy * d)
                if hasPrev {
                    append([inside[index], split, center], to: prev)
                } else {
                    append([split, inside[next], center], to: next)
                }
            }
        }
    }

    return regions
}

private func twDrawElementBorder(
    _ decoration: TWElementDecorationState, borderBox: CGRect,
    displayScale: CGFloat, context: GraphicsContext
) {
    let paints = decoration.borders.map { TWElementBorderPaint($0, displayScale: displayScale) }
    let active = paints.compactMap { $0 }
    guard let first = active.first else { return }
    let widths = decoration.effectiveBorderWidths
    let outer = twElementDecorationContour(borderBox, corners: decoration.corners)
    let inner = twElementDecorationContour(borderBox, corners: decoration.corners, insets: widths)
    let evenOdd = FillStyle(eoFill: true)
    let ownership = FillStyle(antialiased: false)
    var band = outer
    band.addPath(inner)

    func contour(at fraction: CGFloat) -> Path {
        twElementDecorationContour(
            borderBox, corners: decoration.corners,
            insets: twElementBorderInsets(widths, fraction: fraction))
    }

    func draw(_ paint: TWElementBorderPaint, in region: Path?, context: GraphicsContext) {
        var drawing = context
        let color = GraphicsContext.Shading.color(paint.color)
        switch paint.style {
        case .none:
            break
        case .solid:
            if let region {
                drawing.clip(to: band, style: evenOdd)
                drawing.fill(region, with: color, style: ownership)
            } else {
                drawing.fill(band, with: color, style: evenOdd)
            }
        case .double:
            var stripes = band
            stripes.addPath(contour(at: 1 / 3))
            stripes.addPath(contour(at: 2 / 3))
            if let region { drawing.clip(to: region, style: ownership) }
            drawing.fill(stripes, with: color, style: evenOdd)
        case .dashed, .dotted:
            if let region { drawing.clip(to: region, style: ownership) }
            drawing.clip(to: band, style: evenOdd)
            let width = paint.strokeWidth
            let dotted = paint.style == .dotted
            drawing.stroke(
                contour(at: 0.5), with: color,
                style: StrokeStyle(
                    lineWidth: width, lineCap: dotted ? .round : .butt,
                    dash: dotted ? [0, width * 2] : [width * 3, width * 3]))
        }
    }

    let hasZeroWidthSide = paints.contains(where: { $0 == nil })
    if active.dropFirst().allSatisfy({ $0 == first }) {
        if hasZeroWidthSide {
            let radii = twElementCornerRadii(decoration.corners, size: borderBox.size)
            let regions = twElementBorderRegions(paints, outerBox: borderBox, widths: widths, radii: radii)
            draw(first, in: regions.first?.path, context: context)
        } else {
            draw(first, in: nil, context: context)
        }
    } else {
        let radii = twElementCornerRadii(decoration.corners, size: borderBox.size)
        let regions = twElementBorderRegions(paints, outerBox: borderBox, widths: widths, radii: radii)
        // Select a single paint on a side boundary. Copy inside a separate
        // layer so a border side cannot clear the element's other paint.
        context.drawLayer { layer in
            layer.blendMode = .copy
            for region in regions {
                draw(region.paint, in: region.path, context: layer)
            }
        }
    }
}

/// The layout and native foreground remain a single original value. This hook
/// supplies paint around it in the shared owner's canonical coordinates.
@MainActor func twElementPaint<Content: View>(
    content: Content, state: TWElementState,
    geometryContext: TWElementGeometryContext, fallbackBackground: Color? = nil
) -> some View {
    content.background {
        let decoration = state.decoration
        let mainLayers: TWElementDecorationLayers = [
            .background,
            decoration.outerRing == nil ? .outerShadow : [],
            decoration.insetRing == nil ? .insetShadowAndBorder : [],
        ]
        ZStack {
            if decoration.outerRing != nil, decoration.outerShadow != nil {
                TWElementDecorationCanvas(
                    decoration: decoration, borderInsets: state.border, paddingInsets: state.padding,
                    geometryContext: geometryContext, fallbackBackground: nil, layers: .outerShadow)
            }
            if let ring = decoration.outerRing { twElementRingPaint(ring, decoration: decoration, inset: false) }
            TWElementDecorationCanvas(
                decoration: decoration, borderInsets: state.border, paddingInsets: state.padding,
                geometryContext: geometryContext, fallbackBackground: fallbackBackground, layers: mainLayers)
            if let ring = decoration.insetRing { twElementRingPaint(ring, decoration: decoration, inset: true) }
            if decoration.insetRing != nil,
                decoration.insetShadow != nil || decoration.borders.contains(where: { $0.effectiveWidth > 0 })
            {
                TWElementDecorationCanvas(
                    decoration: decoration, borderInsets: state.border, paddingInsets: state.padding,
                    geometryContext: geometryContext, fallbackBackground: nil, layers: .insetShadowAndBorder)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }.overlay {
        if let outline = state.decoration.outline {
            let corners = outline.radiusOverride.map { Array(repeating: $0, count: 4) } ?? state.decoration.corners
            TWOutlineShape(corners: corners, width: outline.width, offset: outline.offset, style: outline.style)
                .fill(outline.color).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

@MainActor private func twElementRingPaint(_ ring: TWElementRing, decoration: TWElementDecorationState, inset: Bool)
    -> some View
{
    let corners = ring.radiusOverride.map { Array(repeating: $0, count: 4) } ?? decoration.corners
    return TWElementRingShape(
        corners: corners, border: inset ? decoration.effectiveBorderWidths : TWBoxInsets(),
        width: ring.width, inset: inset
    )
    .fill(ring.color).allowsHitTesting(false).accessibilityHidden(true)
}

private struct TWElementRingShape: Shape {
    let corners: [TW.Radius]
    let border: TWBoxInsets
    var width: CGFloat
    let inset: Bool

    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }

    var animatableData: CGFloat {
        get { width }
        set { width = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard width > 0 else { return Path() }
        let edge = CGRect(
            x: rect.minX + border.left, y: rect.minY + border.top,
            width: max(0, rect.width - border.horizontal), height: max(0, rect.height - border.vertical))
        guard edge.width > 0, edge.height > 0 else { return Path() }
        let axes = twElementCornerAxes(corners, size: rect.size, insets: border)
        let contour = twElementShadowContour(edge, cornerRadii: axes, spread: 0)
        let spread = twElementShadowContour(edge, cornerRadii: axes, spread: inset ? -width : width)
        return inset ? contour.subtracting(spread) : spread.subtracting(contour)
    }
}

private struct TWElementDecorationLayers: OptionSet, Sendable {
    let rawValue: UInt8
    static let outerShadow = Self(rawValue: 1 << 0)
    static let background = Self(rawValue: 1 << 1)
    static let insetShadowAndBorder = Self(rawValue: 1 << 2)
}

private struct TWElementDecorationCanvas: View, Animatable {
    @Environment(\.twViewportSpace) private var viewport
    @Environment(\.displayScale) private var displayScale
    let decoration: TWElementDecorationState
    let borderInsets: TWBoxInsets
    let paddingInsets: TWBoxInsets
    let geometryContext: TWElementGeometryContext
    let fallbackBackground: Color?
    let layers: TWElementDecorationLayers
    nonisolated var imagePosition: TW.ObjectPosition
    init(
        decoration: TWElementDecorationState, borderInsets: TWBoxInsets, paddingInsets: TWBoxInsets,
        geometryContext: TWElementGeometryContext, fallbackBackground: Color?, layers: TWElementDecorationLayers
    ) {
        self.decoration = decoration
        self.borderInsets = borderInsets
        self.paddingInsets = paddingInsets
        self.geometryContext = geometryContext
        self.fallbackBackground = fallbackBackground
        self.layers = layers
        imagePosition = decoration.backgroundImage?.position ?? .topLeft
    }
    nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get {
            AnimatablePair(
                AnimatablePair(imagePosition.x, imagePosition.y),
                AnimatablePair(imagePosition.offsetX, imagePosition.offsetY))
        }
        set {
            imagePosition = TW.ObjectPosition(
                x: newValue.first.first, y: newValue.first.second,
                offsetX: newValue.second.first, offsetY: newValue.second.second)
        }
    }

    @ViewBuilder
    private func decorationCanvas(
        explicitSize: CGSize?,
        viewportBounds: CGRect?,
        shadow: TWElementBoxShadowParameters?,
        padding: CGFloat
    ) -> some View {
        let canvas = Canvas { context, canvasSize in
            let size =
                explicitSize
                ?? CGSize(
                    width: max(0, canvasSize.width - padding * 2),
                    height: max(0, canvasSize.height - padding * 2))
            let geometry: TWElementGeometry
            if let measured = geometryContext.geometry,
                abs(measured.borderBox.size.width - size.width) < 1e-6,
                abs(measured.borderBox.size.height - size.height) < 1e-6
            {
                geometry = measured
            } else {
                let borderBox = CGRect(origin: .zero, size: size)
                let paddingBox = CGRect(
                    x: borderInsets.left, y: borderInsets.top,
                    width: max(0, size.width - borderInsets.horizontal),
                    height: max(0, size.height - borderInsets.vertical))
                let contentBox = CGRect(
                    x: borderInsets.left + paddingInsets.left, y: borderInsets.top + paddingInsets.top,
                    width: max(0, paddingBox.width - paddingInsets.horizontal),
                    height: max(0, paddingBox.height - paddingInsets.vertical))
                geometry = TWElementGeometry(
                    contentBox: contentBox, paddingBox: paddingBox, borderBox: borderBox)
            }
            context.translateBy(x: padding, y: padding)
            if let shadow {
                let corners = shadow.radiusOverride.map { Array(repeating: $0, count: 4) } ?? decoration.corners
                let clip = twElementDecorationContour(geometry.borderBox, corners: corners)
                let axes = twElementCornerAxes(corners, size: geometry.borderBox.size)
                twDrawElementOuterShadow(
                    shadow,
                    geometry: TWElementShadowGeometry(
                        box: geometry.borderBox,
                        clipPath: clip,
                        contourForSpread: { spread in
                            twElementShadowContour(geometry.borderBox, cornerRadii: axes, spread: spread)
                        }), context: &context)
            }
            if layers.contains(.background), let color = decoration.background ?? fallbackBackground {
                var drawing = context
                twClipElementBackground(
                    &drawing, geometry: geometry, configuration: decoration.backgroundGeometry,
                    corners: decoration.corners)
                drawing.fill(Path(geometry.borderBox), with: .color(color))
            }
            if layers.contains(.background), var image = decoration.backgroundImage {
                image.position = imagePosition
                image.geometry = decoration.backgroundGeometry
                twDrawElementBackgroundImage(
                    image, geometry: geometry, corners: decoration.corners,
                    viewport: viewportBounds, symbol: context.resolveSymbol(id: 0), context: &context)
            }
            if layers.contains(.insetShadowAndBorder), let shadow = decoration.insetShadow {
                let corners = shadow.radiusOverride.map { Array(repeating: $0, count: 4) } ?? decoration.corners
                let widths = decoration.effectiveBorderWidths
                let clip = twElementDecorationContour(geometry.borderBox, corners: corners, insets: widths)
                let axes = twElementCornerAxes(corners, size: geometry.borderBox.size, insets: widths)
                twDrawElementInsetShadow(
                    shadow,
                    geometry: TWElementShadowGeometry(
                        box: geometry.paddingBox,
                        clipPath: clip,
                        contourForSpread: { spread in
                            twElementShadowContour(geometry.paddingBox, cornerRadii: axes, spread: spread)
                        }), context: &context)
            }
            if layers.contains(.insetShadowAndBorder) {
                twDrawElementBorder(
                    decoration, borderBox: geometry.borderBox,
                    displayScale: displayScale, context: context)
            }
        } symbols: {
            if layers.contains(.background), let paint = decoration.backgroundImage,
                case .image(let image) = paint.source
            {
                if let paintEnvironment = paint.environment {
                    image.environment(\.self, paintEnvironment).tag(0)
                } else {
                    image.tag(0)
                }
            }
        }
        if let paintEnvironment = decoration.backgroundImage?.environment {
            canvas.environment(\.self, paintEnvironment)
        } else {
            canvas
        }
    }

    var body: some View {
        let shadow = layers.contains(.outerShadow) ? decoration.outerShadow : nil
        let padding = shadow.map { -twElementOuterShadowPaintBounds($0, borderBox: .zero).minX } ?? 0
        Group {
            if layers.contains(.background), decoration.backgroundImage != nil, let viewport {
                GeometryReader { proxy in
                    let viewportBounds = proxy.bounds(of: .named(viewport))
                    decorationCanvas(
                        explicitSize: proxy.size, viewportBounds: viewportBounds, shadow: shadow, padding: padding
                    )
                    .frame(width: proxy.size.width + padding * 2, height: proxy.size.height + padding * 2)
                    .offset(x: -padding, y: -padding)
                }
            } else {
                decorationCanvas(
                    explicitSize: nil, viewportBounds: nil, shadow: shadow, padding: padding
                )
                .padding(-padding)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
