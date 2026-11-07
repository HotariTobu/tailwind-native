#if os(macOS) || os(iOS)
import SwiftUI
#if os(iOS)
import UIKit
#endif

@MainActor public extension ProgressView {
    /// Selects the built-in linear style and sets the color of its filled portion.
    func linearAccent(_ color: Color, _ active: Bool = true) -> TWLinearProgressAccent<Label, CurrentValueLabel> {
        TWLinearProgressAccent(progress: self, value: active ? .color(color) : .automatic)
    }

    func linearAccent(_ token: TW.ThemeColor, _ active: Bool = true) -> TWLinearProgressAccent<Label, CurrentValueLabel> {
        TWLinearProgressAccent(progress: self, value: active ? .token(token) : .automatic)
    }

    /// Selects the built-in circular style and supplies its tint.
    /// The platform determines whether the style displays determinate progress.
    func circularAccent(_ color: Color, _ active: Bool = true) -> TWCircularProgressAccent<Label, CurrentValueLabel> {
        TWCircularProgressAccent(progress: self, value: active ? .color(color) : .automatic)
    }

    func circularAccent(_ token: TW.ThemeColor, _ active: Bool = true) -> TWCircularProgressAccent<Label, CurrentValueLabel> {
        TWCircularProgressAccent(progress: self, value: active ? .token(token) : .automatic)
    }
}

public struct TWLinearProgressAccent<Label: View, CurrentValueLabel: View>: View {
    private let progress: ProgressView<Label, CurrentValueLabel>
    private var value: TWAccentValue
    @Environment(\.self) private var environment
    @Environment(\.twTheme) private var theme

    fileprivate init(progress: ProgressView<Label, CurrentValueLabel>, value: TWAccentValue) {
        self.progress = progress
        self.value = value
    }

    public func linearAccent(_ color: Color, _ active: Bool = true) -> Self {
        replacing(with: .color(color), active: active)
    }

    public func linearAccent(_ token: TW.ThemeColor, _ active: Bool = true) -> Self {
        replacing(with: .token(token), active: active)
    }

    public func accentAuto(_ active: Bool = true) -> Self {
        replacing(with: .automatic, active: active)
    }

    private func replacing(with value: TWAccentValue, active: Bool) -> Self {
        var result = self
        if active { result.value = value }
        return result
    }

    public var body: some View {
        let tint = twProgressAccentTint(value, in: environment, theme: theme)
        let style = tint.map { LinearProgressViewStyle(tint: $0) } ?? LinearProgressViewStyle()
        progress.progressViewStyle(style)
    }
}

public struct TWCircularProgressAccent<Label: View, CurrentValueLabel: View>: View {
    private let progress: ProgressView<Label, CurrentValueLabel>
    private var value: TWAccentValue
    @Environment(\.self) private var environment
    @Environment(\.twTheme) private var theme

    fileprivate init(progress: ProgressView<Label, CurrentValueLabel>, value: TWAccentValue) {
        self.progress = progress
        self.value = value
    }

    public func circularAccent(_ color: Color, _ active: Bool = true) -> Self {
        replacing(with: .color(color), active: active)
    }

    public func circularAccent(_ token: TW.ThemeColor, _ active: Bool = true) -> Self {
        replacing(with: .token(token), active: active)
    }

    public func accentAuto(_ active: Bool = true) -> Self {
        replacing(with: .automatic, active: active)
    }

    private func replacing(with value: TWAccentValue, active: Bool) -> Self {
        var result = self
        if active { result.value = value }
        return result
    }

    public var body: some View {
        let tint = twProgressAccentTint(value, in: environment, theme: theme)
        let style = tint.map { CircularProgressViewStyle(tint: $0) } ?? CircularProgressViewStyle()
        #if os(macOS)
        TWAppKitCircularProgressTint(content: progress.progressViewStyle(style), tint: tint?.resolve(in: environment))
        #else
        progress.progressViewStyle(style)
        #endif
    }
}

@MainActor private func twProgressAccentTint(_ value: TWAccentValue, in environment: EnvironmentValues,
    theme: TW.Theme) -> Color? {
    guard let resolved = value.resolve(in: environment, theme: theme) else { return nil }
    if resolved.opacity == 1 { return Color(cgColor: resolved.cgColor) }
    #if os(macOS)
    let canvas = twAppKitAccentCanvas(colorScheme: environment.colorScheme, contrast: environment.colorSchemeContrast)
    let mixed = twAccentRGB(resolved, canvas: (canvas.redComponent, canvas.greenComponent, canvas.blueComponent))
    return Color(.sRGB, red: mixed.0, green: mixed.1, blue: mixed.2)
    #else
    let traits = UITraitCollection { traits in
        traits.userInterfaceStyle = environment.colorScheme == .dark ? .dark : .light
        traits.accessibilityContrast = environment.colorSchemeContrast == .increased ? .high : .normal
    }
    return twUIKitAccentColor(resolved, traits: traits).map { Color(uiColor: $0) }
    #endif
}
#endif
