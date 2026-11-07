#if os(macOS) || os(iOS)
import SwiftUI
#if os(macOS)
import AppKit
#endif

fileprivate enum TWSliderAccentValue {
    case color(Color)
    case token(TW.ThemeColor)
    case automatic
}

@MainActor public extension Slider {
    func accent(_ color: Color, _ active: Bool = true) -> TWSliderAccent<Label, ValueLabel> {
        TWSliderAccent(slider: self, value: active ? .color(color) : .automatic)
    }

    func accent(_ token: TW.ThemeColor, _ active: Bool = true) -> TWSliderAccent<Label, ValueLabel> {
        TWSliderAccent(slider: self, value: active ? .token(token) : .automatic)
    }
}

public struct TWSliderAccent<Label: View, ValueLabel: View>: View {
    private let slider: Slider<Label, ValueLabel>
    private var value: TWSliderAccentValue
    @Environment(\.self) private var environment
    #if os(macOS)
    @StateObject private var scope = TWSliderAccentScope()
    #endif

    fileprivate init(slider: Slider<Label, ValueLabel>, value: TWSliderAccentValue) {
        self.slider = slider
        self.value = value
    }

    public func accent(_ color: Color, _ active: Bool = true) -> Self {
        replacing(with: .color(color), active: active)
    }

    public func accent(_ token: TW.ThemeColor, _ active: Bool = true) -> Self {
        replacing(with: .token(token), active: active)
    }

    public func accentAuto(_ active: Bool = true) -> Self {
        replacing(with: .automatic, active: active)
    }

    private func replacing(with value: TWSliderAccentValue, active: Bool) -> Self {
        var result = self
        if active { result.value = value }
        return result
    }

    private var resolvedColor: Color.Resolved? {
        let source: Color
        switch value {
        case let .color(color): source = color
        case let .token(token): source = environment.twTheme.color(token)
        case .automatic: return nil
        }

        return source.resolve(in: environment)
    }

    #if os(macOS)
    private var color: NSColor? {
        guard let resolved = resolvedColor else { return nil }
        if resolved.opacity == 1 { return NSColor(cgColor: resolved.cgColor) }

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
        let mixed = twSliderAccentRGB(resolved, canvas: (canvas.redComponent, canvas.greenComponent, canvas.blueComponent))
        return NSColor(colorSpace: .extendedSRGB, components: [mixed.0, mixed.1, mixed.2, 1], count: 4)
    }
    #endif

    public var body: some View {
        #if os(macOS)
        let color = color
        slider
            .background(TWSliderAccentMarker(scope: scope, start: true, color: color))
            .overlay(TWSliderAccentMarker(scope: scope, start: false, color: color).allowsHitTesting(false))
        #else
        TWUIKitSliderAccent(content: slider, color: resolvedColor)
        #endif
    }
}

func twSliderAccentRGB(_ color: Color.Resolved, canvas: (CGFloat, CGFloat, CGFloat)) -> (CGFloat, CGFloat, CGFloat) {
    let alpha = CGFloat(color.opacity)
    let remaining = 1 - alpha
    return (CGFloat(color.red) * alpha + canvas.0 * remaining,
            CGFloat(color.green) * alpha + canvas.1 * remaining,
            CGFloat(color.blue) * alpha + canvas.2 * remaining)
}

#if os(macOS)
@MainActor private final class TWSliderAccentScope: ObservableObject {
    weak var start: NSView?
    weak var end: NSView?
    var color: NSColor?
    private weak var slider: NSSlider?
    private var originalColor: NSColor?
    private var installedColor: NSColor?
    private var promotedTicks = false
    private var scheduled = false

    func schedule() {
        guard !scheduled else { return }
        scheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            scheduled = false
            apply()
        }
    }

    func detach(_ marker: NSView) {
        if start === marker { start = nil }
        else if end === marker { end = nil }
        else { return }
        restore()
    }

    private func restore() {
        if let slider {
            if let installedColor, slider.trackFillColor == installedColor {
                slider.trackFillColor = originalColor
            }
            if promotedTicks, slider.tintProminence == .primary {
                slider.tintProminence = .automatic
            }
        }
        slider = nil
        originalColor = nil
        installedColor = nil
        promotedTicks = false
    }

    private func apply() {
        guard let color, let views = twNativeViews(between: start, and: end),
              !views.contains(where: { $0 is TWSliderAccentMarkerView }) else { restore(); return }
        let sliders = views.compactMap { $0 as? NSSlider }
        guard sliders.count == 1, let target = sliders.first else { restore(); return }
        if target !== slider {
            restore()
            slider = target
        }

        if target.trackFillColor != color {
            if installedColor == nil || target.trackFillColor != installedColor {
                originalColor = target.trackFillColor
            }
            target.trackFillColor = color
            installedColor = color
        }

        if target.tintProminence != .primary { promotedTicks = false }
        if target.numberOfTickMarks > 0, target.tintProminence == .automatic {
            target.tintProminence = .primary
            promotedTicks = true
        } else if target.numberOfTickMarks == 0, promotedTicks {
            target.tintProminence = .automatic
            promotedTicks = false
        }
    }

    isolated deinit { restore() }
}

private struct TWSliderAccentMarker: NSViewRepresentable {
    let scope: TWSliderAccentScope
    let start: Bool
    let color: NSColor?

    func makeNSView(context: Context) -> TWSliderAccentMarkerView {
        let marker = TWSliderAccentMarkerView()
        marker.setAccessibilityElement(false)
        marker.connect(scope, start: start)
        return marker
    }

    func updateNSView(_ marker: TWSliderAccentMarkerView, context: Context) {
        marker.connect(scope, start: start)
        scope.color = color
        scope.schedule()
    }

    static func dismantleNSView(_ marker: TWSliderAccentMarkerView, coordinator: ()) {
        marker.disconnect()
    }
}

private final class TWSliderAccentMarkerView: NSView {
    private weak var scope: TWSliderAccentScope?

    func connect(_ scope: TWSliderAccentScope, start: Bool) {
        if self.scope !== scope { self.scope?.detach(self) }
        self.scope = scope
        if start { scope.start = self } else { scope.end = self }
    }

    func disconnect() { scope?.detach(self); scope = nil }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); scope?.schedule() }
    override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview(); scope?.schedule() }
    override func layout() { super.layout(); scope?.schedule() }
    override func viewWillDraw() { super.viewWillDraw(); scope?.schedule() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
#endif
#endif
