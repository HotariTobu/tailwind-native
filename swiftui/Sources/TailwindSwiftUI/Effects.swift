import SwiftUI

extension View {
    public func brightnessPercent(_ percent: Double) -> some View {
        precondition(percent.isFinite && percent >= 0, "Brightness must be finite and nonnegative")
        let amount = percent / 100
        return colorMultiply(Color(.sRGB, red: amount, green: amount, blue: amount, opacity: 1))
    }
    public func saturate(_ percent: Double) -> some View {
        precondition(percent.isFinite && percent >= 0, "Saturation must be finite and nonnegative")
        let s = Float(percent / 100)
        let r: Float = 0.213 * (1 - s)
        let g: Float = 0.715 * (1 - s)
        let b: Float = 0.072 * (1 - s)
        return twColorMatrix(
            row0: (r + s, g, b, 0),
            row1: (r, g + s, b, 0),
            row2: (r, g, b + s, 0)
        )
    }
    public func contrastPercent(_ percent: Double) -> some View {
        precondition(percent.isFinite && percent >= 0, "Contrast must be finite and nonnegative")
        // Some native render paths treat zero contrast as an identity filter.
        // Keep the view hierarchy stable while explicitly producing midgray at zero.
        return contrast(percent / 100)
            .colorMultiply(percent == 0 ? .black : .white)
            .brightness(percent == 0 ? 0.5 : 0)
    }
    public func grayscalePercent(_ percent: Double = 100) -> some View {
        precondition(percent.isFinite && percent >= 0, "Grayscale must be finite and nonnegative")
        return grayscale(min(1, percent / 100))
    }
    public func invert(_ percent: Double = 100) -> some View {
        precondition(percent.isFinite && percent >= 0, "Invert amount must be finite and nonnegative")
        let amount = min(1, percent / 100)
        return contrast(1 - 2 * amount)
            .colorMultiply(amount == 0.5 ? .black : .white)
            .brightness(amount == 0.5 ? 0.5 : 0)
    }
    public func sepia(_ percent: Double = 100) -> some View {
        precondition(percent.isFinite && percent >= 0, "Sepia amount must be finite and nonnegative")
        let amount = Float(min(1, percent / 100))
        return twColorMatrix(
            row0: (1 - 0.607 * amount, 0.769 * amount, 0.189 * amount, 0),
            row1: (0.349 * amount, 1 - 0.314 * amount, 0.168 * amount, 0),
            row2: (0.272 * amount, 0.534 * amount, 1 - 0.869 * amount, 0)
        )
    }
    public func hueRotate(_ degrees: Double) -> some View {
        hueRotation(.degrees(TW.finite(degrees).truncatingRemainder(dividingBy: 360)))
    }

    private func twColorMatrix(
        row0: (Float, Float, Float, Float),
        row1: (Float, Float, Float, Float),
        row2: (Float, Float, Float, Float)
    ) -> some View {
        var matrix = ColorMatrix()
        matrix.r1 = row0.0
        matrix.r2 = row0.1
        matrix.r3 = row0.2
        matrix.r5 = row0.3
        matrix.g1 = row1.0
        matrix.g2 = row1.1
        matrix.g3 = row1.2
        matrix.g5 = row1.3
        matrix.b1 = row2.0
        matrix.b2 = row2.1
        matrix.b3 = row2.2
        matrix.b5 = row2.3
        return modifier(TWColorMatrixModifier(matrix: matrix))
    }
}

private struct TWColorMatrixModifier: ViewModifier {
    let matrix: ColorMatrix

    func body(content: Content) -> some View {
        content
            .opacity(0)
            .overlay {
                Canvas { context, size in
                    guard let symbol = context.resolveSymbol(id: 0) else { return }
                    context.addFilter(.colorMatrix(matrix))
                    context.draw(symbol, at: CGPoint(x: size.width / 2, y: size.height / 2))
                } symbols: {
                    content.tag(0)
                }
                .allowsHitTesting(false)
            }
    }
}
