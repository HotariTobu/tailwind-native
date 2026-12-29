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
        var matrix = _ColorMatrix()
        matrix.m11 = r + s
        matrix.m12 = g
        matrix.m13 = b
        matrix.m21 = r
        matrix.m22 = g + s
        matrix.m23 = b
        matrix.m31 = r
        matrix.m32 = g
        matrix.m33 = b + s
        return _colorMatrix(matrix)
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
        var matrix = _ColorMatrix()
        matrix.m11 = 1 - 0.607 * amount
        matrix.m12 = 0.769 * amount
        matrix.m13 = 0.189 * amount
        matrix.m21 = 0.349 * amount
        matrix.m22 = 1 - 0.314 * amount
        matrix.m23 = 0.168 * amount
        matrix.m31 = 0.272 * amount
        matrix.m32 = 0.534 * amount
        matrix.m33 = 1 - 0.869 * amount
        return _colorMatrix(matrix)
    }
    public func hueRotate(_ degrees: Double) -> some View {
        hueRotation(.degrees(TW.finite(degrees).truncatingRemainder(dividingBy: 360)))
    }
}
