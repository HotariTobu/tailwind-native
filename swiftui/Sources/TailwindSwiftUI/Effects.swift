import SwiftUI

extension View {
    public func brightnessPercent(_ percent: Double) -> some View {
        precondition(percent.isFinite && percent >= 0, "Brightness must be finite and nonnegative")
        let amount = percent / 100
        return colorMultiply(Color(.sRGB, red: amount, green: amount, blue: amount, opacity: 1))
    }
    public func saturate(_ percent: Double) -> some View {
        precondition(percent.isFinite && percent >= 0, "Saturation must be finite and nonnegative")
        let amount = percent / 100
        // Some native render paths treat zero saturation as an identity filter.
        // Keep the view hierarchy stable by using grayscale for desaturation (0...1)
        // and saturation for oversaturation (>1).
        return grayscale(amount < 1 ? 1 - amount : 0)
            .saturation(amount > 1 ? amount : 1)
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
        let amount = min(1, percent / 100)
        return grayscale(amount)
            .colorMultiply(
                Color(
                    .sRGB,
                    red: 1 + 0.351 * amount,
                    green: 1 + 0.203 * amount,
                    blue: 1 - 0.063 * amount,
                    opacity: 1
                )
            )
    }
    public func hueRotate(_ degrees: Double) -> some View {
        hueRotation(.degrees(TW.finite(degrees).truncatingRemainder(dividingBy: 360)))
    }
}
