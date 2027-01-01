import SwiftUI

extension TW {
    public enum MaskMode: Sendable { case alpha, luminance }
    public enum MaskComposite: Sendable { case add, subtract, intersect, exclude }

    public struct MaskLayer {
        fileprivate enum Source {
            case drawing((inout GraphicsContext, CGSize) -> Void)
            case image(Image)
            case linear([Gradient.Stop], Double, GradientInterpolation)
            case radial([Gradient.Stop], UnitPoint, RadialShape, GradientInterpolation)
            case conic([Gradient.Stop], UnitPoint, Double, GradientInterpolation)
        }
        public let mode: MaskMode
        public let composite: MaskComposite
        fileprivate let source: Source

        private init(source: Source, composite: MaskComposite, mode: MaskMode) {
            self.source = source
            self.composite = composite
            self.mode = mode
        }
        public init(
            composite: MaskComposite = .add, mode: MaskMode = .alpha,
            draw: @escaping (inout GraphicsContext, CGSize) -> Void
        ) {
            self.init(source: .drawing(draw), composite: composite, mode: mode)
        }
        public init(_ image: Image, composite: MaskComposite = .add, mode: MaskMode = .alpha) {
            self.init(source: .image(image), composite: composite, mode: mode)
        }
        public init<S: Shape>(_ shape: S, composite: MaskComposite = .add, evenOdd: Bool = false) {
            self.init(composite: composite) { context, size in
                var path = shape.path(in: CGRect(origin: .zero, size: size))
                if case .mirrors(in: let direction) = shape.layoutDirectionBehavior,
                    context.environment.layoutDirection == direction
                {
                    path = path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: size.width, ty: 0))
                }
                context.fill(path, with: .color(.white), style: FillStyle(eoFill: evenOdd))
            }
        }
        public init(_ shading: GraphicsContext.Shading, composite: MaskComposite = .add, mode: MaskMode = .alpha) {
            self.init(composite: composite, mode: mode) { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: shading)
            }
        }
        public static func linear(
            _ stops: [Gradient.Stop], degrees: Double = 180,
            interpolation: GradientInterpolation = .oklab, composite: MaskComposite = .add,
            mode: MaskMode = .alpha
        ) -> Self {
            .init(source: .linear(stops, degrees, interpolation), composite: composite, mode: mode)
        }
        public static func radial(
            _ stops: [Gradient.Stop], center: UnitPoint = .center, shape: RadialShape = .ellipse,
            interpolation: GradientInterpolation = .oklab, composite: MaskComposite = .add,
            mode: MaskMode = .alpha
        ) -> Self {
            .init(source: .radial(stops, center, shape, interpolation), composite: composite, mode: mode)
        }
        public static func conic(
            _ stops: [Gradient.Stop], center: UnitPoint = .center, degrees: Double = 0,
            interpolation: GradientInterpolation = .oklab, composite: MaskComposite = .add,
            mode: MaskMode = .alpha
        ) -> Self {
            .init(source: .conic(stops, center, degrees, interpolation), composite: composite, mode: mode)
        }
    }
}

extension TW.MaskComposite {
    fileprivate var blendMode: CGBlendMode {
        switch self {
        case .add: .normal
        case .subtract: .sourceOut
        case .intersect: .sourceIn
        case .exclude: .xor
        }
    }
}

extension View {
    /// Layers are listed from top to bottom, like CSS mask-image.
    public func maskLayers(_ layers: [TW.MaskLayer]) -> some View {
        mask { TWCompositeMask(layers: layers) }
    }
    /// Removes the mask image from this element. A native mask modifier remains independent.
    public func maskNone(_ active: Bool = true) -> some View {
        self
    }
    public func maskShape<S: Shape>(_ shape: S, evenOdd: Bool = false) -> some View {
        maskLayers([TW.MaskLayer(shape, evenOdd: evenOdd)])
    }
    /// Stretches the mask to the view bounds; luminance also includes source alpha.
    public func maskImage(_ image: Image, mode: TW.MaskMode = .alpha) -> some View {
        maskLayers([TW.MaskLayer(image, mode: mode)])
    }
    public func maskLinear(
        _ stops: [Gradient.Stop], degrees: Double = 180, interpolation: TW.GradientInterpolation = .oklab,
        mode: TW.MaskMode = .alpha
    ) -> some View {
        maskLayers([.linear(stops, degrees: degrees, interpolation: interpolation, mode: mode)])
    }
    public func maskRadial(
        _ stops: [Gradient.Stop], center: UnitPoint = .center,
        shape: TW.RadialShape = .ellipse, interpolation: TW.GradientInterpolation = .oklab, mode: TW.MaskMode = .alpha
    ) -> some View {
        maskLayers([.radial(stops, center: center, shape: shape, interpolation: interpolation, mode: mode)])
    }
    public func maskConic(
        _ stops: [Gradient.Stop], center: UnitPoint = .center, degrees: Double = 0,
        interpolation: TW.GradientInterpolation = .oklab, mode: TW.MaskMode = .alpha
    ) -> some View {
        maskLayers([.conic(stops, center: center, degrees: degrees, interpolation: interpolation, mode: mode)])
    }
}

private struct TWCompositeMask: View {
    @Environment(\.self) private var environment
    let layers: [TW.MaskLayer]

    var body: some View {
        GeometryReader { proxy in
            let target = proxy.size
            if let image = render(size: target) {
                Image(decorative: image, scale: environment.displayScale)
                    .renderingMode(.template).resizable().foregroundStyle(.white)
                    .frame(width: target.width, height: target.height)
            }
        }
    }

    private func render(size: CGSize) -> CGImage? {
        let scale = environment.displayScale
        let width = Int(ceil(size.width * scale))
        let height = Int(ceil(size.height * scale))
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: scale, y: scale)
        let bounds = CGRect(origin: .zero, size: size)
        if layers.isEmpty {
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(bounds)
        }
        // Full-size images include transparent regions in source-in/out operations.
        for (index, layer) in layers.reversed().enumerated() {
            guard let source = sourceImage(layer, size: size, scale: scale),
                let image = layer.mode == .alpha ? source : twLuminanceMaskImage(source)
            else { return nil }
            context.setBlendMode(index == 0 ? .normal : layer.composite.blendMode)
            context.draw(image, in: bounds)
        }
        return context.makeImage()
    }

    private func sourceImage(_ layer: TW.MaskLayer, size: CGSize, scale: CGFloat) -> CGImage? {
        switch layer.source {
        case .drawing(let draw):
            sourceImage(Canvas { graphics, size in draw(&graphics, size) }, size: size, scale: scale)
        case .image(let image):
            sourceImage(image.renderingMode(.original).resizable(), size: size, scale: scale)
        case .linear(let stops, let degrees, let interpolation):
            sourceImage(
                Color.clear.twBgLinear(stops, degrees: degrees, interpolation: interpolation, maskMode: .alpha),
                size: size, scale: scale)
        case .radial(let stops, let center, let shape, let interpolation):
            sourceImage(
                Color.clear.twBgRadial(
                    stops, center: center, shape: shape, interpolation: interpolation, maskMode: .alpha),
                size: size, scale: scale)
        case .conic(let stops, let center, let degrees, let interpolation):
            sourceImage(
                Color.clear.twBgConic(
                    stops, center: center, degrees: degrees, interpolation: interpolation, maskMode: .alpha),
                size: size, scale: scale)
        }
    }

    private func sourceImage<Content: View>(_ content: Content, size: CGSize, scale: CGFloat) -> CGImage? {
        let renderer = ImageRenderer(
            content: content.frame(width: size.width, height: size.height)
                .environment(\.self, environment))
        renderer.scale = scale
        return renderer.cgImage
    }
}

private func twLuminanceMaskImage(_ source: CGImage) -> CGImage? {
    let width = source.width
    let height = source.height
    guard let space = CGColorSpace(name: CGColorSpace.extendedSRGB),
        let raster = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 32, bytesPerRow: 0,
            space: space,
            bitmapInfo: CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
                | CGImageAlphaInfo.premultipliedLast.rawValue), let data = raster.data
    else { return nil }
    raster.draw(source, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
    let pixels = data.assumingMemoryBound(to: Float.self)
    let stride = raster.bytesPerRow / MemoryLayout<Float>.stride
    for row in 0..<height {
        for column in 0..<width {
            let pixel = pixels + row * stride + column * 4
            // Premultiplied RGB already carries the original alpha exactly once.
            let luminance = 0.2125 * pixel[0] + 0.7154 * pixel[1] + 0.0721 * pixel[2]
            let alpha = max(0, min(pixel[3], luminance))
            pixel[0] = alpha
            pixel[1] = alpha
            pixel[2] = alpha
            pixel[3] = alpha
        }
    }
    return raster.makeImage()
}
