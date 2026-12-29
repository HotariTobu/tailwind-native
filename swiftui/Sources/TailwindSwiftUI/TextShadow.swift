import SwiftUI

extension TW {
    public struct TextShadow {
        public var color: Color
        public var blur: Double
        public var x: Double
        public var y: Double
        public init(color: Color, blur: Double = 0, x: Double = 0, y: Double = 0) {
            precondition([blur, x, y].allSatisfy { $0.isFinite } && blur >= 0, "Invalid text shadow")
            self.color = color
            self.blur = blur
            self.x = x
            self.y = y
        }
    }
}

struct TWTextShadowGeometry: VectorArithmetic, Animatable {
    var values: [Double]
    static var zero: Self { Self(values: []) }
    static func == (lhs: Self, rhs: Self) -> Bool {
        (0..<max(lhs.values.count, rhs.values.count)).allSatisfy {
            ($0 < lhs.values.count ? lhs.values[$0] : 0) == ($0 < rhs.values.count ? rhs.values[$0] : 0)
        }
    }
    static func + (lhs: Self, rhs: Self) -> Self { combine(lhs, rhs, +) }
    static func - (lhs: Self, rhs: Self) -> Self { combine(lhs, rhs, -) }
    private static func combine(_ lhs: Self, _ rhs: Self, _ operation: (Double, Double) -> Double) -> Self {
        Self(
            values: (0..<max(lhs.values.count, rhs.values.count)).map {
                operation(
                    $0 < lhs.values.count ? lhs.values[$0] : 0,
                    $0 < rhs.values.count ? rhs.values[$0] : 0)
            })
    }
    mutating func scale(by rhs: Double) { values = values.map { $0 * rhs } }
    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }
    var animatableData: Self {
        get { self }
        set { self = newValue }
    }
}

private struct TWWholeTextShadowNoneAttribute: TextAttribute {}

struct TWTextShadowRenderer: TextRenderer {
    var color: Color
    var blur: Double
    var x: Double
    var y: Double

    var additional: [TW.TextShadow] = []

    var animatableData: TWTextShadowGeometry {
        get {
            TWTextShadowGeometry(values: [blur, x, y] + additional.flatMap { [$0.blur, $0.x, $0.y] })
        }
        set {
            let values = newValue.values
            func value(_ index: Int) -> Double { index < values.count ? values[index] : 0 }
            blur = max(0, value(0))
            x = value(1)
            y = value(2)
            for index in additional.indices {
                additional[index].blur = max(0, value((index + 1) * 3))
                additional[index].x = value((index + 1) * 3 + 1)
                additional[index].y = value((index + 1) * 3 + 2)
            }
        }
    }
    var displayPadding: EdgeInsets {
        let extent =
            ([TW.TextShadow(color: color, blur: blur, x: x, y: y)] + additional)
            .map { ceil($0.blur * 2 + max(abs($0.x), abs($0.y)) + 1) }.max() ?? 0
        return EdgeInsets(top: extent, leading: extent, bottom: extent, trailing: extent)
    }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let layers = [TW.TextShadow(color: color, blur: blur, x: x, y: y)] + additional
        for layer in layers.reversed() {
            var shadow = context
            shadow.addFilter(
                .shadow(
                    color: layer.color, radius: layer.blur / 2,
                    x: layer.x, y: layer.y, options: .shadowOnly))
            for line in layout where !line.allSatisfy({ $0[TWWholeTextShadowNoneAttribute.self] != nil }) {
                shadow.draw(line)
            }
        }
        twDrawTextBackgroundForeground(layout: layout, in: &context)
    }
}

private struct TWTextShadowModifier: ViewModifier {
    var color: Color
    var blur: Double
    var x: Double
    var y: Double
    var additional: [TW.TextShadow] = []
    func body(content: Content) -> some View {
        content.textRenderer(TWTextShadowRenderer(color: color, blur: blur, x: x, y: y, additional: additional))
            .environment(\.twTextShadowLayers, [TW.TextShadow(color: color, blur: blur, x: x, y: y)] + additional)
    }
}

extension Text {
    /// Removes inherited Tailwind shadows from this complete Text value, preserving native layout.
    public func textShadowNone() -> some View { customAttribute(TWWholeTextShadowNoneAttribute()) }
}

extension View {
    /// Shadows descendant SwiftUI Text glyphs, without shadowing backgrounds or shapes.
    /// Native text-input controls do not use SwiftUI's TextRenderer.
    public func textShadow(color: Color, blur: Double = 0, x: Double = 0, y: Double = 0) -> some View {
        precondition([blur, x, y].allSatisfy { $0.isFinite } && blur >= 0, "Invalid text shadow")
        return modifier(TWTextShadowModifier(color: color, blur: blur, x: x, y: y))
    }
    /// The first layer is painted above subsequent layers, as in CSS text-shadow.
    public func textShadow(_ layers: [TW.TextShadow]) -> some View {
        let first = layers.first ?? TW.TextShadow(color: .clear)
        return modifier(
            TWTextShadowModifier(
                color: first.color, blur: first.blur, x: first.x, y: first.y,
                additional: Array(layers.dropFirst())))
    }
    public func textShadowNone() -> some View { textShadow(color: .clear) }
}
