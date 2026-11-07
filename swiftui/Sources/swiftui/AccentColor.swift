#if os(macOS) || os(iOS)
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

enum TWAccentValue {
    case color(Color)
    case token(TW.ThemeColor)
    case automatic

    func resolve(in environment: EnvironmentValues, theme: TW.Theme? = nil) -> Color.Resolved? {
        switch self {
        case let .color(color): color.resolve(in: environment)
        case let .token(token): (theme ?? environment.twTheme).color(token).resolve(in: environment)
        case .automatic: nil
        }
    }
}

func twAccentRGB(_ color: Color.Resolved, canvas: (CGFloat, CGFloat, CGFloat)) -> (CGFloat, CGFloat, CGFloat) {
    let alpha = CGFloat(color.opacity)
    let remaining = 1 - alpha
    return (CGFloat(color.red) * alpha + canvas.0 * remaining,
            CGFloat(color.green) * alpha + canvas.1 * remaining,
            CGFloat(color.blue) * alpha + canvas.2 * remaining)
}

#if os(macOS)
@MainActor func twAppKitAccentCanvas(in environment: EnvironmentValues) -> NSColor {
    let dark = environment.colorScheme == .dark
    let increased = environment.colorSchemeContrast == .increased
    let appearance: NSAppearance.Name = switch (dark, increased) {
    case (false, false): .aqua
    case (true, false): .darkAqua
    case (false, true): .accessibilityHighContrastAqua
    case (true, true): .accessibilityHighContrastDarkAqua
    }
    var canvas = dark ? NSColor.black : NSColor.white
    NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
        if let background = NSColor.textBackgroundColor.usingColorSpace(.extendedSRGB) {
            canvas = background
        }
    }
    return canvas
}
#else
@MainActor func twUIKitAccentColor(_ color: Color.Resolved, traits: UITraitCollection) -> UIColor? {
    let canvas = UIColor.systemBackground.resolvedColor(with: traits)
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
    guard canvas.getRed(&red, green: &green, blue: &blue, alpha: nil) else { return nil }
    let mixed = twAccentRGB(color, canvas: (red, green, blue))
    return UIColor(red: mixed.0, green: mixed.1, blue: mixed.2, alpha: 1)
}
#endif
#endif
