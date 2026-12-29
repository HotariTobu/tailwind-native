import SwiftUI

/// Resolve dynamic colors in the native environment, then sample premultiplied colors in the requested interpolation space.
/// Native gradient shapes still perform the drawing and geometry.
struct TWGradientColors<Content: View>: View {
    @Environment(\.self) private var environment
    let stops: [Gradient.Stop]
    var clipToUnit: Bool = false
    var interpolation: TW.GradientInterpolation = .oklab
    var maskMode: TW.MaskMode = .alpha
    @ViewBuilder let content: ([Gradient.Stop]) -> Content

    var body: some View {
        let sampled = twGradientStops(
            stops, environment: environment, clipToUnit: clipToUnit, interpolation: interpolation)
        let colors =
            maskMode == .alpha
            ? sampled
            : sampled.map { stop in
                let color = stop.color.resolve(in: environment)
                func encoded(_ linear: Float) -> Double {
                    let value = Double(linear)
                    return min(1, max(0, value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055))
                }
                let alpha =
                    (0.2125 * encoded(color.linearRed) + 0.7154 * encoded(color.linearGreen)
                        + 0.0721 * encoded(color.linearBlue)) * Double(color.opacity)
                return Gradient.Stop(color: .white.opacity(alpha), location: stop.location)
            }
        return content(colors)
    }
}

private struct TWGradientColor {
    var l, a, b, alpha: Double
    var red, green, blue: Double
    init(_ color: Color.Resolved) {
        let r = Double(color.linearRed)
        let g = Double(color.linearGreen)
        let b = Double(color.linearBlue)
        red = r
        green = g
        blue = b
        let x = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let y = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let z = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        l = 0.2104542553 * x + 0.7936177850 * y - 0.0040720468 * z
        a = 1.9779984951 * x - 2.4285922050 * y + 0.4505937099 * z
        self.b = 0.0259040371 * x + 0.7827717662 * y - 0.8086757660 * z
        alpha = Double(color.opacity)
    }
    func mixed(with other: Self, fraction: Double, interpolation: TW.GradientInterpolation) -> Color {
        let opacity = alpha * (1 - fraction) + other.alpha * fraction
        let t = opacity > 0 ? other.alpha * fraction / opacity : fraction
        if interpolation != .oklab {
            func encoded(_ value: Double) -> Double {
                if abs(value) <= 0.0031308 { return 12.92 * value }
                return (value < 0 ? -1 : 1) * (1.055 * pow(abs(value), 1 / 2.4) - 0.055)
            }
            func component(_ first: Double, _ last: Double) -> Double {
                let first = interpolation == .sRGB ? encoded(first) : first
                let last = interpolation == .sRGB ? encoded(last) : last
                return first + (last - first) * t
            }
            return Color(
                interpolation == .sRGB ? .sRGB : .sRGBLinear,
                red: component(red, other.red), green: component(green, other.green),
                blue: component(blue, other.blue), opacity: opacity)
        }
        let l = self.l + (other.l - self.l) * t
        let a = self.a + (other.a - self.a) * t
        let b = self.b + (other.b - self.b) * t
        return twOklabColor(l: l, a: a, b: b, opacity: opacity)
    }
}

func twGradientStops(
    _ source: [Gradient.Stop], environment: EnvironmentValues, clipToUnit: Bool = false,
    interpolation: TW.GradientInterpolation = .oklab
) -> [Gradient.Stop] {
    let stops: [Gradient.Stop]
    if clipToUnit {
        func boundary(_ location: CGFloat) -> Gradient.Stop {
            if location <= source[0].location { return .init(color: source[0].color, location: location) }
            guard let right = source.firstIndex(where: { $0.location > location }) else {
                return .init(color: source.last!.color, location: location)
            }
            let left = source[right - 1]
            let last = source[right]
            let t = (location - left.location) / (last.location - left.location)
            let color = TWGradientColor(left.color.resolve(in: environment))
                .mixed(
                    with: TWGradientColor(last.color.resolve(in: environment)), fraction: t,
                    interpolation: interpolation)
            return .init(color: color, location: location)
        }
        stops = [boundary(0)] + source.filter { (0...1).contains($0.location) } + [boundary(1)]
    } else {
        stops = source
    }
    let resolved = stops.map { TWGradientColor($0.color.resolve(in: environment)) }
    var result = [stops[0]]
    for index in 1..<stops.count {
        let first = stops[index - 1]
        let last = stops[index]
        if first.location == last.location {
            result.append(last)
            continue
        }
        for step in 1...64 {
            let t = Double(step) / 64
            result.append(
                .init(
                    color: resolved[index - 1].mixed(with: resolved[index], fraction: t, interpolation: interpolation),
                    location: first.location + (last.location - first.location) * t))
        }
    }
    return result
}

func twOklabColor(l: Double, a: Double, b: Double, opacity: Double = 1) -> Color {
    let x = pow(l + 0.3963377774 * a + 0.2158037573 * b, 3)
    let y = pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
    let z = pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)
    return Color(
        .sRGBLinear,
        red: 4.0767416621 * x - 3.3077115913 * y + 0.2309699292 * z,
        green: -1.2684380046 * x + 2.6097574011 * y - 0.3413193965 * z,
        blue: -0.0041960863 * x - 0.7034186147 * y + 1.7076147010 * z,
        opacity: opacity)
}
