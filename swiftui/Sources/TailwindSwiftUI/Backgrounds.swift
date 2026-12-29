import SwiftUI

extension TW {
    public enum GradientInterpolation: Sendable { case oklab, sRGB, linearRGB }
    public enum RadialShape: Sendable { case ellipse, circle }
}

private func checkedStops(_ stops: [Gradient.Stop]) -> [Gradient.Stop] {
    precondition(stops.count >= 2, "A gradient needs at least two stops")
    var previous: CGFloat = -.infinity
    return stops.map { stop in
        precondition(stop.location.isFinite, "Invalid gradient stop location")
        previous = max(previous, stop.location)
        return Gradient.Stop(color: stop.color, location: previous)
    }
}

extension View {
    /// Omitted insets use the shared element's actual border and padding geometry.
    public func bgLinear(
        _ stops: [Gradient.Stop], degrees: Double = 180, interpolation: TW.GradientInterpolation = .oklab,
        origin: TW.BackgroundBox = .padding, clip: TW.BackgroundBox = .border,
        border: EdgeInsets? = nil, padding: EdgeInsets? = nil, clipShape: some Shape = Rectangle()
    ) -> some View {
        let checked = checkedStops(stops)
        let lower = min(0, checked.first!.location)
        let upper = max(1, checked.last!.location)
        let span = upper - lower
        precondition(span.isFinite, "Gradient stop span must be finite")
        let normalized = checked.map { Gradient.Stop(color: $0.color, location: ($0.location - lower) / span) }
        var paint = TWElementBackgroundPaint(
            source: .gradient(
                TWElementBackgroundGradient(
                    stops: normalized,
                    kind: .linear(TW.finite(degrees).truncatingRemainder(dividingBy: 360), lower, upper),
                    interpolation: interpolation)))
        paint.geometry = twElementBackgroundConfiguration(
            origin: origin, clip: clip, border: border, padding: padding, shape: clipShape)
        return twElementRichBackground(paint)
    }
    public func bgRadial(
        _ stops: [Gradient.Stop], center: UnitPoint = .center,
        shape: TW.RadialShape = .ellipse, interpolation: TW.GradientInterpolation = .oklab,
        origin: TW.BackgroundBox = .padding, clip: TW.BackgroundBox = .border,
        border: EdgeInsets? = nil, padding: EdgeInsets? = nil, clipShape: some Shape = Rectangle()
    ) -> some View {
        precondition(center.x.isFinite && center.y.isFinite, "Gradient center must be finite")
        var paint = TWElementBackgroundPaint(
            source: .gradient(
                TWElementBackgroundGradient(
                    stops: checkedStops(stops),
                    kind: .radial(center, shape), interpolation: interpolation)))
        paint.geometry = twElementBackgroundConfiguration(
            origin: origin, clip: clip, border: border, padding: padding, shape: clipShape)
        return twElementRichBackground(paint)
    }
    public func bgConic(
        _ stops: [Gradient.Stop], center: UnitPoint = .center, degrees: Double = 0,
        interpolation: TW.GradientInterpolation = .oklab,
        origin: TW.BackgroundBox = .padding, clip: TW.BackgroundBox = .border,
        border: EdgeInsets? = nil, padding: EdgeInsets? = nil, clipShape: some Shape = Rectangle()
    ) -> some View {
        precondition(center.x.isFinite && center.y.isFinite, "Gradient center must be finite")
        var paint = TWElementBackgroundPaint(
            source: .gradient(
                TWElementBackgroundGradient(
                    stops: checkedStops(stops),
                    kind: .conic(center, TW.finite(degrees).truncatingRemainder(dividingBy: 360)),
                    interpolation: interpolation)))
        paint.geometry = twElementBackgroundConfiguration(
            origin: origin, clip: clip, border: border, padding: padding, shape: clipShape)
        return twElementRichBackground(paint)
    }
}

extension View {
    func twBgLinear(
        _ stops: [Gradient.Stop], degrees: Double = 180, interpolation: TW.GradientInterpolation = .oklab,
        maskMode: TW.MaskMode
    ) -> some View {
        let stops = checkedStops(stops)
        let lower = min(0, stops.first!.location)
        let upper = max(1, stops.last!.location)
        let span = upper - lower
        precondition(span.isFinite, "Gradient stop span must be finite")
        let normalized = stops.map { Gradient.Stop(color: $0.color, location: ($0.location - lower) / span) }
        let angle = TW.finite(degrees).truncatingRemainder(dividingBy: 360) * .pi / 180
        return background {
            TWGradientColors(stops: normalized, interpolation: interpolation, maskMode: maskMode) { colors in
                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height
                    let length = abs(w * sin(angle)) + abs(h * cos(angle))
                    let dx = sin(angle) * length / 2
                    let dy = -cos(angle) * length / 2
                    LinearGradient(
                        stops: colors,
                        startPoint: UnitPoint(
                            x: w > 0 ? 0.5 + (2 * lower - 1) * dx / w : 0.5,
                            y: h > 0 ? 0.5 + (2 * lower - 1) * dy / h : 0.5),
                        endPoint: UnitPoint(
                            x: w > 0 ? 0.5 + (2 * upper - 1) * dx / w : 0.5,
                            y: h > 0 ? 0.5 + (2 * upper - 1) * dy / h : 0.5))
                }.allowsHitTesting(false).environment(\.layoutDirection, .leftToRight)
            }
        }
    }

    func twBgRadial(
        _ stops: [Gradient.Stop], center: UnitPoint = .center,
        shape: TW.RadialShape = .ellipse, interpolation: TW.GradientInterpolation = .oklab, maskMode: TW.MaskMode
    ) -> some View {
        let stops = checkedStops(stops)
        precondition(center.x.isFinite && center.y.isFinite, "Gradient center must be finite")
        return background {
            TWGradientColors(stops: stops, clipToUnit: true, interpolation: interpolation, maskMode: maskMode) {
                colors in
                GeometryReader { proxy in
                    let cx = proxy.size.width * center.x
                    let cy = proxy.size.height * center.y
                    let x = max(abs(cx), abs(proxy.size.width - cx))
                    let y = max(abs(cy), abs(proxy.size.height - cy))
                    let circle = hypot(x, y)
                    let rx = shape == .circle ? circle : x * sqrt(2)
                    let ry = shape == .circle ? circle : y * sqrt(2)
                    let r = max(rx, ry)
                    if r > 0 {
                        RadialGradient(stops: colors, center: .center, startRadius: 0, endRadius: r)
                            .frame(width: r * 2, height: r * 2)
                            .scaleEffect(x: rx / r, y: ry / r)
                            .position(x: cx, y: cy)
                    }
                }.clipped().allowsHitTesting(false).environment(\.layoutDirection, .leftToRight)
            }
        }
    }

    func twBgConic(
        _ stops: [Gradient.Stop], center: UnitPoint = .center, degrees: Double = 0,
        interpolation: TW.GradientInterpolation = .oklab, maskMode: TW.MaskMode
    ) -> some View {
        let stops = checkedStops(stops)
        precondition(center.x.isFinite && center.y.isFinite, "Gradient center must be finite")
        let angle = TW.finite(degrees).truncatingRemainder(dividingBy: 360) - 90
        return background {
            TWGradientColors(stops: stops, clipToUnit: true, interpolation: interpolation, maskMode: maskMode) {
                colors in
                AngularGradient(stops: colors, center: center, angle: .degrees(angle))
            }.allowsHitTesting(false).environment(\.layoutDirection, .leftToRight)
        }
    }
}
