import SwiftUI

public extension TW {
    enum MaskMode: Sendable { case alpha, luminance }
    enum MaskComposite: Sendable { case add, subtract, intersect, exclude }

    struct MaskLayer {
        fileprivate enum Source {
            case drawing((inout GraphicsContext, CGSize) -> Void)
            case image(Image)
        }
        public let mode: MaskMode
        public let composite: MaskComposite
        fileprivate let source: Source

        public init(composite: MaskComposite = .add, mode: MaskMode = .alpha,
                    draw: @escaping (inout GraphicsContext, CGSize) -> Void) {
            self.mode = mode; self.composite = composite; self.source = .drawing(draw)
        }
        public init(_ image: Image, composite: MaskComposite = .add, mode: MaskMode = .alpha) {
            self.mode = mode; self.composite = composite; self.source = .image(image)
        }
        public init<S: Shape>(_ shape: S, composite: MaskComposite = .add) {
            self.init(composite: composite) { context, size in
                var path = shape.path(in: CGRect(origin: .zero, size: size))
                if case .mirrors(in: let direction) = shape.layoutDirectionBehavior,
                   context.environment.layoutDirection == direction {
                    path = path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: size.width, ty: 0))
                }
                context.fill(path, with: .color(.white))
            }
        }
        public init(_ shading: GraphicsContext.Shading, composite: MaskComposite = .add, mode: MaskMode = .alpha) {
            self.init(composite: composite, mode: mode) { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: shading)
            }
        }
    }
}

private extension TW.MaskComposite {
    var blendMode: CGBlendMode {
        switch self {
        case .add: .normal
        case .subtract: .sourceOut
        case .intersect: .sourceIn
        case .exclude: .xor
        }
    }
}

public extension View {
    /// Layers are listed from top to bottom, like CSS mask-image.
    func maskLayers(_ layers: [TW.MaskLayer]) -> some View {
        mask { TWCompositeMask(layers: layers) }
    }
    /// Stretches the mask to the view bounds; luminance also includes source alpha.
    func maskImage(_ image: Image, mode: TW.MaskMode = .alpha) -> some View {
        mask {
            if mode == .alpha {
                image.renderingMode(.template).resizable().foregroundStyle(.white)
            } else {
                image.renderingMode(.original).resizable().modifier(TWMaskLuminance(enabled: true))
            }
        }
    }
    func maskLinear(_ stops: [Gradient.Stop], degrees: Double = 180, interpolation: TW.GradientInterpolation = .oklab, mode: TW.MaskMode = .alpha) -> some View {
        mask { Color.clear.twBgLinear(stops, degrees: degrees, interpolation: interpolation, maskMode: mode) }
    }
    func maskRadial(_ stops: [Gradient.Stop], center: UnitPoint = .center,
                    shape: TW.RadialShape = .ellipse, interpolation: TW.GradientInterpolation = .oklab, mode: TW.MaskMode = .alpha) -> some View {
        mask { Color.clear.twBgRadial(stops, center: center, shape: shape, interpolation: interpolation, maskMode: mode) }
    }
    func maskConic(_ stops: [Gradient.Stop], center: UnitPoint = .center, degrees: Double = 0, interpolation: TW.GradientInterpolation = .oklab, mode: TW.MaskMode = .alpha) -> some View {
        mask { Color.clear.twBgConic(stops, center: center, degrees: degrees, interpolation: interpolation, maskMode: mode) }
    }
}

private struct TWCompositeMask: View {
    @Environment(\.self) private var environment
    let layers: [TW.MaskLayer]

    var body: some View {
        GeometryReader { proxy in
            if let image = render(size: proxy.size) {
                Image(decorative: image, scale: environment.displayScale)
                    .renderingMode(.template).resizable().foregroundStyle(.white)
            }
        }
    }

    private func render(size: CGSize) -> CGImage? {
        let scale = environment.displayScale
        let width = Int(ceil(size.width * scale)), height = Int(ceil(size.height * scale))
        guard width > 0, height > 0, let context = CGContext(data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: scale, y: scale)
        let bounds = CGRect(origin: .zero, size: size)
        if layers.isEmpty {
            context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(bounds)
        }
        // Full-size images include transparent regions in source-in/out operations.
        for (index, layer) in layers.reversed().enumerated() {
            let image: CGImage?
            switch layer.source {
            case .drawing(let draw):
                image = sourceImage(Canvas { graphics, size in draw(&graphics, size) }, size: size, scale: scale, mode: layer.mode)
            case .image(let imageSource):
                image = sourceImage(imageSource.renderingMode(.original).resizable(), size: size, scale: scale, mode: layer.mode)
            }
            guard let image else { return nil }
            context.setBlendMode(index == 0 ? .normal : layer.composite.blendMode)
            context.draw(image, in: bounds)
        }
        return context.makeImage()
    }

    private func sourceImage<Content: View>(_ content: Content, size: CGSize, scale: CGFloat, mode: TW.MaskMode) -> CGImage? {
        let renderer = ImageRenderer(content: content.frame(width: size.width, height: size.height)
            .modifier(TWMaskLuminance(enabled: mode == .luminance))
            .environment(\.self, environment))
        renderer.scale = scale
        return renderer.cgImage
    }
}

private struct TWMaskLuminance: ViewModifier {
    let enabled: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if enabled { content.luminanceToAlpha().mask(content) } else { content }
    }
}
