import SwiftUI

private enum TWBackdropEffect: Int {
    case blur, brightness, contrast, grayscale, hueRotate, invert, opacity, saturate, sepia
}

#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    import CoreImage

    private func backdropFilter(_ value: Double, effect: TWBackdropEffect) -> CIFilter? {
        if effect == .blur {
            guard value > 0 else { return nil }
            let filter = CIFilter(name: "CIGaussianBlur")!
            filter.setValue(value, forKey: kCIInputRadiusKey)
            return filter
        }
        let fraction = value / 100
        let limited = min(1, fraction)
        let identity = [1.0, 0, 0, 0, 1, 0, 0, 0, 1]
        var matrix = identity
        var bias = 0.0
        var alpha = 1.0
        switch effect {
        case .blur: return nil
        case .opacity: alpha = limited
        case .invert:
            let factor = 1 - 2 * limited
            matrix = [factor, 0, 0, 0, factor, 0, 0, 0, factor]
            bias = limited
        case .brightness:
            matrix = [fraction, 0, 0, 0, fraction, 0, 0, 0, fraction]
        case .contrast:
            matrix = [fraction, 0, 0, 0, fraction, 0, 0, 0, fraction]
            bias = (1 - fraction) / 2
        case .saturate, .grayscale:
            let saturation = effect == .grayscale ? 1 - limited : fraction
            let weights = effect == .grayscale ? [0.2126, 0.7152, 0.0722] : [0.213, 0.715, 0.072]
            matrix = (0..<9).map { index in
                weights[index % 3] * (1 - saturation) + (index / 3 == index % 3 ? saturation : 0)
            }
        case .sepia:
            let sepia = [0.393, 0.769, 0.189, 0.349, 0.686, 0.168, 0.272, 0.534, 0.131]
            matrix = zip(identity, sepia).map { $0 + ($1 - $0) * limited }
        case .hueRotate:
            let angle = value.truncatingRemainder(dividingBy: 360) * .pi / 180
            let c = cos(angle)
            let s = sin(angle)
            matrix = [
                0.213 + 0.787 * c - 0.213 * s, 0.715 - 0.715 * c - 0.715 * s, 0.072 - 0.072 * c + 0.928 * s,
                0.213 - 0.213 * c + 0.143 * s, 0.715 + 0.285 * c + 0.140 * s, 0.072 - 0.072 * c - 0.283 * s,
                0.213 - 0.213 * c - 0.787 * s, 0.715 - 0.715 * c + 0.715 * s, 0.072 + 0.928 * c + 0.072 * s,
            ]
        }
        guard matrix != identity || bias != 0 || alpha != 1 else { return nil }
        let filter = CIFilter(name: "CIColorMatrix")!
        for (row, key) in ["inputRVector", "inputGVector", "inputBVector"].enumerated() {
            filter.setValue(
                CIVector(x: matrix[row * 3], y: matrix[row * 3 + 1], z: matrix[row * 3 + 2], w: 0), forKey: key)
        }
        filter.setValue(CIVector(x: 0, y: 0, z: 0, w: alpha), forKey: "inputAVector")
        filter.setValue(CIVector(x: bias, y: bias, z: bias, w: 0), forKey: "inputBiasVector")
        return filter
    }
#endif

#if os(macOS)
    import AppKit
    import QuartzCore

    private final class TWBackdropView: NSView {
        private weak var filteredLayer: CALayer?
        private weak var renderingView: NSView?
        private var originalFilterUsage = false
        private var originalFilters: [Any] = []
        private var originalMask = false
        private var installedFilters: [Any] = []
        private var filters: [CIFilter] = []
        private var values: [TWBackdropEffect: Double] = [:]
        private var scheduled = false
        private var dismantled = false

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func isAccessibilityElement() -> Bool { false }
        override func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            refresh()
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            refresh()
        }
        override func layout() {
            super.layout()
            refresh()
        }

        func setEffects(_ values: [TWBackdropEffect: Double]) {
            if self.values != values {
                restore()
                self.values = values
                let opacity = min(1, (values[.opacity] ?? 100) / 100)
                let operations = values.filter { $0.key != .opacity }.sorted { $0.key.rawValue < $1.key.rawValue }
                    .compactMap {
                        backdropFilter($0.value, effect: $0.key)
                    }
                if operations.isEmpty || opacity == 0 {
                    filters = []
                } else {
                    // Retain the original backdrop so filter opacity composites the
                    // filtered image over it, rather than erasing the native background.
                    let graph = CIFilterGenerator()
                    let original = CIFilter(name: "CILinearToSRGBToneCurve")!
                    graph.exportKey(kCIInputImageKey, from: original, withName: kCIInputImageKey)
                    var previous = original
                    func append(_ operation: CIFilter) {
                        graph.connect(previous, withKey: kCIOutputImageKey, to: operation, withKey: kCIInputImageKey)
                        previous = operation
                    }
                    // CSS functions use encoded sRGB and clamp after each operation.
                    for operation in operations {
                        append(operation)
                        let clamp = CIFilter(name: "CIColorClamp")!
                        clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputMinComponents")
                        clamp.setValue(CIVector(x: 1, y: 1, z: 1, w: 1), forKey: "inputMaxComponents")
                        append(clamp)
                    }
                    if opacity < 1 { append(backdropFilter(opacity * 100, effect: .opacity)!) }
                    let composite = CIFilter(name: "CISourceOverCompositing")!
                    graph.connect(
                        original, withKey: kCIOutputImageKey, to: composite, withKey: kCIInputBackgroundImageKey)
                    append(composite)
                    let linear = CIFilter(name: "CISRGBToneCurveToLinear")!
                    append(linear)
                    graph.exportKey(kCIOutputImageKey, from: linear, withName: kCIOutputImageKey)
                    filters = [graph.filter()]
                }
            }
            refresh()
        }
        private func matchesInstalled(_ layer: CALayer) -> Bool {
            let current = layer.backgroundFilters ?? []
            return current.count == installedFilters.count
                && zip(current, installedFilters).allSatisfy { ($0 as AnyObject) === ($1 as AnyObject) }
        }
        private func restore() {
            if let layer = filteredLayer, matchesInstalled(layer) {
                layer.backgroundFilters = originalFilters
                layer.masksToBounds = originalMask
                renderingView?.layerUsesCoreImageFilters = originalFilterUsage
            }
            filteredLayer = nil
            renderingView = nil
            originalFilters = []
            installedFilters = []
        }
        func dismantle() {
            dismantled = true
            restore()
        }
        private func refresh() {
            guard !dismantled else { return }
            install()
            guard !scheduled, superview != nil else { return }
            scheduled = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                scheduled = false
                if !dismantled { install() }
            }
        }
        private func install() {
            // Begin with the representable's dedicated same-sized wrapper. A
            // SwiftUI modifier may add further empty layers around it; a background
            // filter inside those layers would see transparency instead of the scene.
            guard let parent = superview, parent.subviews.count == 1, parent.subviews.first === self,
                parent.bounds.size == bounds.size, var layer = parent.layer
            else {
                restore()
                return
            }
            while let outer = layer.superlayer, outer.sublayers?.first === layer,
                outer.contents == nil, (outer.backgroundColor?.alpha ?? 0) == 0,
                outer.bounds == layer.convert(layer.bounds, to: outer)
            {
                layer = outer
            }
            if filteredLayer === layer { return }
            restore()
            guard !filters.isEmpty else { return }
            // Mark the native view containing this layer for in-process Core Image
            // rendering, as required by AppKit for filters on custom sublayers.
            var owner: NSView? = parent
            func contains(_ root: CALayer?, _ child: CALayer) -> Bool {
                var current: CALayer? = child
                while let value = current {
                    if value === root { return true }
                    current = value.superlayer
                }
                return false
            }
            while let view = owner, !contains(view.layer, layer) { owner = view.superview }
            guard let owner else { return }
            filteredLayer = layer
            renderingView = owner
            originalFilters = layer.backgroundFilters ?? []
            originalMask = layer.masksToBounds
            originalFilterUsage = owner.layerUsesCoreImageFilters
            installedFilters = originalFilters + filters
            owner.layerUsesCoreImageFilters = true
            layer.backgroundFilters = installedFilters
            layer.masksToBounds = true
        }
    }

    private struct TWBackdropReader: NSViewRepresentable {
        let values: [TWBackdropEffect: Double]
        func makeNSView(context: Context) -> TWBackdropView {
            let view = TWBackdropView()
            view.wantsLayer = true
            view.setEffects(values)
            return view
        }
        func updateNSView(_ view: TWBackdropView, context: Context) { view.setEffects(values) }
        static func dismantleNSView(_ view: TWBackdropView, coordinator: ()) { view.dismantle() }
        func sizeThatFits(_ proposal: ProposedViewSize, nsView: TWBackdropView, context: Context) -> CGSize? {
            proposal.replacingUnspecifiedDimensions()
        }
    }
#elseif os(iOS) || os(tvOS) || os(visionOS)
    import UIKit

    @MainActor
    private final class TWUIKitBackdropView: UIView {
        private struct RenderKey: Equatable {
            let values: [TWBackdropEffect: Double]
            let frameInRoot: CGRect
            let displayScale: CGFloat
            let windowID: ObjectIdentifier
        }

        private static let ciContext = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
        private var values: [TWBackdropEffect: Double] = [:]
        private var lastRenderKey: RenderKey?
        private var renderTask: Task<Void, Never>?
        private var isRendering = false
        private var scheduled = false
        private var dismantled = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            accessibilityElementsHidden = true
            isOpaque = false
            backgroundColor = .clear
            clipsToBounds = true
        }
        required init?(coder: NSCoder) { nil }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            if superview == nil {
                clearRenderedBackdrop()
            } else {
                scheduleRender()
            }
        }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil {
                clearRenderedBackdrop()
            } else {
                scheduleRender()
            }
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            scheduleRender()
        }

        func setEffects(_ newValues: [TWBackdropEffect: Double]) {
            guard values != newValues else { return }
            values = newValues
            lastRenderKey = nil
            scheduleRender()
        }

        func dismantle() {
            dismantled = true
            clearRenderedBackdrop()
        }

        private func clearRenderedBackdrop() {
            renderTask?.cancel()
            renderTask = nil
            scheduled = false
            lastRenderKey = nil
            layer.contents = nil
        }

        private func scheduleRender() {
            guard !dismantled, !scheduled, superview != nil, window != nil else { return }
            scheduled = true
            renderTask = Task { @MainActor [weak self] in
                guard let self else { return }
                scheduled = false
                renderTask = nil
                guard !Task.isCancelled, !dismantled else { return }
                renderBackdrop()
            }
        }

        private func renderBackdrop() {
            guard !dismantled, !isRendering,
                bounds.width.isFinite, bounds.height.isFinite,
                bounds.width > 0, bounds.height > 0,
                let root = window
            else {
                lastRenderKey = nil
                layer.contents = nil
                return
            }
            let opacity = min(1, (values[.opacity] ?? 100) / 100)
            let operations = values.filter { $0.key != .opacity }.sorted { $0.key.rawValue < $1.key.rawValue }
                .compactMap {
                    backdropFilter($0.value, effect: $0.key)
                }
            guard !operations.isEmpty, opacity > 0 else {
                lastRenderKey = nil
                layer.contents = nil
                return
            }

            let blurRadius = CGFloat(values[.blur] ?? 0)
            let scale = max(1, traitCollection.displayScale)
            let padding = ceil(blurRadius * 3)
            let frameInRoot = convert(bounds, to: root)
            guard frameInRoot.width.isFinite, frameInRoot.height.isFinite,
                frameInRoot.width > 0, frameInRoot.height > 0
            else {
                lastRenderKey = nil
                layer.contents = nil
                return
            }

            let renderKey = RenderKey(
                values: values,
                frameInRoot: frameInRoot,
                displayScale: scale,
                windowID: ObjectIdentifier(root)
            )
            if lastRenderKey == renderKey, layer.contents != nil {
                return
            }

            let captureRect = frameInRoot.insetBy(dx: -padding, dy: -padding)
            let clippedCapture = captureRect.intersection(root.bounds)
            guard !clippedCapture.isNull, !clippedCapture.isEmpty,
                clippedCapture.width > 0, clippedCapture.height > 0
            else {
                lastRenderKey = nil
                layer.contents = nil
                return
            }

            isRendering = true
            let targetToHide = superview ?? self
            let wasHidden = targetToHide.isHidden
            targetToHide.isHidden = true
            let format = UIGraphicsImageRendererFormat()
            format.scale = scale
            format.opaque = false
            let captured = UIGraphicsImageRenderer(size: clippedCapture.size, format: format).image { ctx in
                ctx.cgContext.translateBy(x: -clippedCapture.origin.x, y: -clippedCapture.origin.y)
                ctx.cgContext.clip(to: clippedCapture)
                root.layer.render(in: ctx.cgContext)
            }
            targetToHide.isHidden = wasHidden
            isRendering = false

            guard let cgCaptured = captured.cgImage else { return }
            let srgbInput = CIImage(cgImage: cgCaptured)
            let original = srgbInput
            var current = srgbInput
            for operation in operations {
                if operation.name == "CIGaussianBlur" {
                    operation.setValue(blurRadius * scale, forKey: kCIInputRadiusKey)
                }
                operation.setValue(current, forKey: kCIInputImageKey)
                guard let stepped = operation.outputImage else { return }
                let clamp = CIFilter(name: "CIColorClamp")!
                clamp.setValue(stepped, forKey: kCIInputImageKey)
                clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputMinComponents")
                clamp.setValue(CIVector(x: 1, y: 1, z: 1, w: 1), forKey: "inputMaxComponents")
                current = clamp.outputImage ?? stepped
            }
            if opacity < 1, let alphaFilter = backdropFilter(opacity * 100, effect: .opacity) {
                alphaFilter.setValue(current, forKey: kCIInputImageKey)
                if let faded = alphaFilter.outputImage {
                    let composite = CIFilter(name: "CISourceOverCompositing")!
                    composite.setValue(faded, forKey: kCIInputImageKey)
                    composite.setValue(original, forKey: kCIInputBackgroundImageKey)
                    current = composite.outputImage ?? faded
                }
            }
            let cropRect = CGRect(
                x: (frameInRoot.minX - clippedCapture.minX) * scale,
                y: (clippedCapture.maxY - frameInRoot.maxY) * scale,
                width: frameInRoot.width * scale,
                height: frameInRoot.height * scale
            )
            guard let outputCG = Self.ciContext.createCGImage(current, from: cropRect) else { return }
            layer.contentsScale = scale
            layer.contents = outputCG
            lastRenderKey = renderKey
        }
    }

    private struct TWBackdropReader: UIViewRepresentable {
        let values: [TWBackdropEffect: Double]
        func makeUIView(context: Context) -> TWUIKitBackdropView {
            let view = TWUIKitBackdropView()
            view.setEffects(values)
            return view
        }
        func updateUIView(_ view: TWUIKitBackdropView, context: Context) { view.setEffects(values) }
        static func dismantleUIView(_ view: TWUIKitBackdropView, coordinator: ()) { view.dismantle() }
        func sizeThatFits(_ proposal: ProposedViewSize, uiView: TWUIKitBackdropView, context: Context) -> CGSize? {
            proposal.replacingUnspecifiedDimensions()
        }
    }
#else
    private struct TWBackdropReader: View {
        let values: [TWBackdropEffect: Double]
        @ViewBuilder var body: some View {
            let blur = values[.blur] ?? 0
            let opacity = min(1, (values[.opacity] ?? 100) / 100)
            if blur > 0 && opacity > 0 {
                Rectangle().fill(.ultraThinMaterial).opacity(opacity)
            } else {
                Color.clear
            }
        }
    }
#endif

/// Stores the backdrop utilities for one native view in Tailwind's filter order.
public struct TWBackdropModifier: ViewModifier {
    fileprivate var values: [TWBackdropEffect: Double]

    public func body(content: Content) -> some View {
        content.background(TWBackdropReader(values: values))
    }

    fileprivate nonisolated func setting(_ effect: TWBackdropEffect, _ value: Double) -> Self {
        precondition(value.isFinite && (effect == .hueRotate || value >= 0), "Invalid backdrop filter value")
        var result = self
        result.values[effect] = value
        return result
    }
}

extension View {
    public func backdropOpacity(_ percent: Double) -> ModifiedContent<Self, TWBackdropModifier> {
        modifier(TWBackdropModifier(values: [:]).setting(.opacity, percent))
    }

    /// Gaussian standard deviation in points, sampling the backdrop beyond the view's bounds.
    public func backdropBlur(_ points: CGFloat) -> ModifiedContent<Self, TWBackdropModifier> {
        modifier(TWBackdropModifier(values: [:]).setting(.blur, Double(points)))
    }

    public func backdropBlur(_ token: TW.Blur) -> ModifiedContent<Self, TWBackdropModifier> {
        backdropBlur(CGFloat(token.rawValue))
    }

    public func backdropSaturate(_ percent: Double) -> ModifiedContent<Self, TWBackdropModifier> {
        modifier(TWBackdropModifier(values: [:]).setting(.saturate, percent))
    }

    public func backdropGrayscalePercent(_ percent: Double = 100) -> ModifiedContent<Self, TWBackdropModifier> {
        modifier(TWBackdropModifier(values: [:]).setting(.grayscale, percent))
    }

    public func backdropSepia(_ percent: Double = 100) -> ModifiedContent<Self, TWBackdropModifier> {
        modifier(TWBackdropModifier(values: [:]).setting(.sepia, percent))
    }

    public func backdropHueRotate(_ degrees: Double) -> ModifiedContent<Self, TWBackdropModifier> {
        modifier(TWBackdropModifier(values: [:]).setting(.hueRotate, degrees))
    }

    public func backdropContrastPercent(_ percent: Double) -> ModifiedContent<Self, TWBackdropModifier> {
        modifier(TWBackdropModifier(values: [:]).setting(.contrast, percent))
    }

    public func backdropBrightnessPercent(_ percent: Double) -> ModifiedContent<Self, TWBackdropModifier> {
        modifier(TWBackdropModifier(values: [:]).setting(.brightness, percent))
    }

    public func backdropInvert(_ percent: Double = 100) -> ModifiedContent<Self, TWBackdropModifier> {
        modifier(TWBackdropModifier(values: [:]).setting(.invert, percent))
    }
}

extension ModifiedContent where Modifier == TWBackdropModifier {
    public func backdropOpacity(_ percent: Double) -> ModifiedContent<Content, TWBackdropModifier> {
        ModifiedContent(content: content, modifier: modifier.setting(.opacity, percent))
    }

    public func backdropBlur(_ points: CGFloat) -> ModifiedContent<Content, TWBackdropModifier> {
        ModifiedContent(content: content, modifier: modifier.setting(.blur, Double(points)))
    }

    public func backdropBlur(_ token: TW.Blur) -> ModifiedContent<Content, TWBackdropModifier> {
        backdropBlur(CGFloat(token.rawValue))
    }

    public func backdropSaturate(_ percent: Double) -> ModifiedContent<Content, TWBackdropModifier> {
        ModifiedContent(content: content, modifier: modifier.setting(.saturate, percent))
    }

    public func backdropGrayscalePercent(_ percent: Double = 100) -> ModifiedContent<Content, TWBackdropModifier> {
        ModifiedContent(content: content, modifier: modifier.setting(.grayscale, percent))
    }

    public func backdropSepia(_ percent: Double = 100) -> ModifiedContent<Content, TWBackdropModifier> {
        ModifiedContent(content: content, modifier: modifier.setting(.sepia, percent))
    }

    public func backdropHueRotate(_ degrees: Double) -> ModifiedContent<Content, TWBackdropModifier> {
        ModifiedContent(content: content, modifier: modifier.setting(.hueRotate, degrees))
    }

    public func backdropContrastPercent(_ percent: Double) -> ModifiedContent<Content, TWBackdropModifier> {
        ModifiedContent(content: content, modifier: modifier.setting(.contrast, percent))
    }

    public func backdropBrightnessPercent(_ percent: Double) -> ModifiedContent<Content, TWBackdropModifier> {
        ModifiedContent(content: content, modifier: modifier.setting(.brightness, percent))
    }

    public func backdropInvert(_ percent: Double = 100) -> ModifiedContent<Content, TWBackdropModifier> {
        ModifiedContent(content: content, modifier: modifier.setting(.invert, percent))
    }
}
