import SwiftUI

struct TWElementBackgroundGeometry {
    var origin = TW.BackgroundBox.padding
    var clip = TW.BackgroundBox.border
    var border: EdgeInsets?
    var padding: EdgeInsets?
    var shape: AnyShape?
    var direction = LayoutDirection.leftToRight
}

func twElementBackgroundConfiguration<S: Shape>(
    origin: TW.BackgroundBox = .padding, clip: TW.BackgroundBox = .border,
    border: EdgeInsets?, padding: EdgeInsets?, shape: S
) -> TWElementBackgroundGeometry {
    let values = [border, padding].compactMap { $0 }.flatMap { [$0.top, $0.leading, $0.bottom, $0.trailing] }
    precondition(values.allSatisfy { $0.isFinite && $0 >= 0 }, "Background box insets must be finite and nonnegative")
    return TWElementBackgroundGeometry(
        origin: origin, clip: clip, border: border, padding: padding, shape: AnyShape(shape))
}

struct TWElementBackgroundGradient {
    enum Kind {
        case linear(Double, CGFloat, CGFloat)
        case radial(UnitPoint, TW.RadialShape)
        case conic(UnitPoint, Double)
    }
    var stops: [Gradient.Stop]
    let kind: Kind
    let interpolation: TW.GradientInterpolation
    func resolved(in environment: EnvironmentValues) -> Self {
        var copy = self
        let clip: Bool
        if case .linear = kind { clip = false } else { clip = true }
        copy.stops = twGradientStops(stops, environment: environment, clipToUnit: clip, interpolation: interpolation)
        return copy
    }
}

struct TWElementBackgroundPaint {
    enum Source {
        case gradient(TWElementBackgroundGradient)
        case image(Image)
        case none
    }
    var source: Source
    var size = TW.BackgroundSize.auto
    var position = TW.ObjectPosition.topLeft
    var repeatX = TW.BackgroundAxisRepeat.repeat
    var repeatY = TW.BackgroundAxisRepeat.repeat
    var attachment = TW.BackgroundAttachment.scroll
    var geometry = TWElementBackgroundGeometry()
    var environment: EnvironmentValues?

    func resolved(in environment: EnvironmentValues, direction: LayoutDirection) -> Self {
        var copy = self
        copy.environment = environment
        copy.geometry.direction = direction
        if case .gradient(let gradient) = source { copy.source = .gradient(gradient.resolved(in: environment)) }
        return copy
    }
}

private func twElementPhysicalBackgroundInsets(_ insets: EdgeInsets, direction: LayoutDirection) -> TWBoxInsets {
    TWBoxInsets(
        top: insets.top, right: direction == .leftToRight ? insets.trailing : insets.leading,
        bottom: insets.bottom, left: direction == .leftToRight ? insets.leading : insets.trailing)
}

struct TWElementBackgroundBoxes {
    let border: CGRect
    let padding: CGRect
    let content: CGRect
    let borderInsets: TWBoxInsets
    let paddingInsets: TWBoxInsets
    func rect(_ box: TW.BackgroundBox) -> CGRect {
        switch box {
        case .border: border
        case .padding: padding
        case .content: content
        }
    }
    func insets(_ box: TW.BackgroundBox) -> TWBoxInsets {
        switch box {
        case .border: return TWBoxInsets()
        case .padding: return borderInsets
        case .content:
            return TWBoxInsets(
                top: borderInsets.top + paddingInsets.top,
                right: borderInsets.right + paddingInsets.right, bottom: borderInsets.bottom + paddingInsets.bottom,
                left: borderInsets.left + paddingInsets.left)
        }
    }
}

func twElementBackgroundBoxes(_ geometry: TWElementGeometry, configuration: TWElementBackgroundGeometry)
    -> TWElementBackgroundBoxes
{
    let border =
        configuration.border.map { twElementPhysicalBackgroundInsets($0, direction: configuration.direction) }
        ?? TWBoxInsets(
            top: geometry.paddingBox.minY - geometry.borderBox.minY,
            right: geometry.borderBox.maxX - geometry.paddingBox.maxX,
            bottom: geometry.borderBox.maxY - geometry.paddingBox.maxY,
            left: geometry.paddingBox.minX - geometry.borderBox.minX)
    let padding =
        configuration.padding.map { twElementPhysicalBackgroundInsets($0, direction: configuration.direction) }
        ?? TWBoxInsets(
            top: geometry.contentBox.minY - geometry.paddingBox.minY,
            right: geometry.paddingBox.maxX - geometry.contentBox.maxX,
            bottom: geometry.paddingBox.maxY - geometry.contentBox.maxY,
            left: geometry.contentBox.minX - geometry.paddingBox.minX)
    func inset(_ rect: CGRect, by values: TWBoxInsets) -> CGRect {
        CGRect(
            x: rect.minX + min(rect.width, values.left), y: rect.minY + min(rect.height, values.top),
            width: max(0, rect.width - values.horizontal), height: max(0, rect.height - values.vertical))
    }
    let paddingBox = inset(geometry.borderBox, by: border)
    return TWElementBackgroundBoxes(
        border: geometry.borderBox, padding: paddingBox,
        content: inset(paddingBox, by: padding), borderInsets: border, paddingInsets: padding)
}

func twClipElementBackground(
    _ context: inout GraphicsContext, geometry: TWElementGeometry,
    configuration: TWElementBackgroundGeometry, corners: [TW.Radius]
) {
    let boxes = twElementBackgroundBoxes(geometry, configuration: configuration)
    let rect = boxes.rect(configuration.clip)
    let nativeCorner = twElementDecorationContour(
        geometry.borderBox, corners: corners, insets: boxes.insets(configuration.clip)
    )
    .intersection(Path(rect))
    context.clip(to: nativeCorner)
    if let shape = configuration.shape {
        context.clip(to: twBackgroundClipPath(shape, in: rect, direction: configuration.direction))
    }
}

private func twDrawElementGradient(
    _ gradient: TWElementBackgroundGradient, tile: CGRect, context: inout GraphicsContext
) {
    guard tile.width > 0 && tile.height > 0 else { return }
    var drawing = context
    drawing.clip(to: Path(tile))
    switch gradient.kind {
    case .linear(let degrees, let lower, let upper):
        let angle = degrees * .pi / 180
        let length = abs(tile.width * sin(angle)) + abs(tile.height * cos(angle))
        let dx = sin(angle) * length / 2
        let dy = -cos(angle) * length / 2
        let start = CGPoint(x: tile.midX + (2 * lower - 1) * dx, y: tile.midY + (2 * lower - 1) * dy)
        let end = CGPoint(x: tile.midX + (2 * upper - 1) * dx, y: tile.midY + (2 * upper - 1) * dy)
        drawing.fill(
            Path(tile), with: .linearGradient(Gradient(stops: gradient.stops), startPoint: start, endPoint: end))
    case .radial(let center, let shape):
        let cx = tile.width * center.x
        let cy = tile.height * center.y
        let x = max(abs(cx), abs(tile.width - cx))
        let y = max(abs(cy), abs(tile.height - cy))
        let circle = hypot(x, y)
        let rx = shape == .circle ? circle : x * sqrt(2)
        let ry = shape == .circle ? circle : y * sqrt(2)
        let radius = max(rx, ry)
        guard radius > 0 && rx > 0 && ry > 0 else { return }
        drawing.translateBy(x: tile.minX + cx, y: tile.minY + cy)
        drawing.scaleBy(x: rx / radius, y: ry / radius)
        let transformed = CGRect(
            x: -cx * radius / rx, y: -cy * radius / ry,
            width: tile.width * radius / rx, height: tile.height * radius / ry)
        drawing.fill(
            Path(transformed),
            with: .radialGradient(
                Gradient(stops: gradient.stops), center: .zero,
                startRadius: 0, endRadius: radius))
    case .conic(let center, let degrees):
        drawing.fill(
            Path(tile),
            with: .conicGradient(
                Gradient(stops: gradient.stops),
                center: CGPoint(x: tile.minX + tile.width * center.x, y: tile.minY + tile.height * center.y),
                angle: .degrees(degrees - 90)))
    }
}

func twDrawElementBackgroundImage(
    _ paint: TWElementBackgroundPaint, geometry: TWElementGeometry,
    corners: [TW.Radius], viewport: CGRect?, symbol: GraphicsContext.ResolvedSymbol?, context: inout GraphicsContext
) {
    let boxes = twElementBackgroundBoxes(geometry, configuration: paint.geometry)
    let painting = boxes.rect(paint.geometry.clip)
    let reference =
        paint.attachment == .fixed ? viewport ?? boxes.rect(paint.geometry.origin) : boxes.rect(paint.geometry.origin)
    // A raster image can retain its intrinsic size even when its positioning box is empty.
    let natural: CGSize
    switch paint.source {
    case .none: return
    case .gradient: natural = reference.size
    case .image(let image):
        guard symbol != nil else { return }
        natural = context.resolve(image).size
    }
    var tile = twBackgroundImageSize(natural: natural, box: reference.size, size: paint.size)
    guard tile.width > 0 && tile.height > 0 else { return }
    let initial = tile
    if paint.repeatX == .round { tile.width = reference.width / max(1, (reference.width / tile.width).rounded()) }
    if paint.repeatY == .round { tile.height = reference.height / max(1, (reference.height / tile.height).rounded()) }
    let automatic = twBackgroundAutoAxes(paint.size)
    if paint.repeatX == .round && paint.repeatY != .round && automatic.height {
        tile.height *= tile.width / initial.width
    }
    if paint.repeatY == .round && paint.repeatX != .round && automatic.width {
        tile.width *= tile.height / initial.height
    }
    guard tile.width > 0 && tile.height > 0 else { return }
    var drawing = context
    twClipElementBackground(&drawing, geometry: geometry, configuration: paint.geometry, corners: corners)
    let visible = drawing.clipBoundingRect.intersection(painting)
    guard !visible.isNull && !visible.isEmpty else { return }
    let xs = twBackgroundTilePositions(
        length: reference.width, tile: tile.width, position: paint.position.x,
        repetition: paint.repeatX, offset: paint.position.offsetX,
        painting: (visible.minX - reference.minX)...(visible.maxX - reference.minX))
    let ys = twBackgroundTilePositions(
        length: reference.height, tile: tile.height, position: paint.position.y,
        repetition: paint.repeatY, offset: paint.position.offsetY,
        painting: (visible.minY - reference.minY)...(visible.maxY - reference.minY))
    for y in ys {
        for x in xs {
            let rect = CGRect(x: reference.minX + x, y: reference.minY + y, width: tile.width, height: tile.height)
            switch paint.source {
            case .gradient(let gradient): twDrawElementGradient(gradient, tile: rect, context: &drawing)
            case .image: if let symbol { drawing.draw(symbol, in: rect) }
            case .none: break
            }
        }
    }
}
