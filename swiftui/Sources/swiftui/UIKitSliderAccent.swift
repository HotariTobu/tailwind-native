#if os(iOS)
import SwiftUI
import UIKit

struct TWUIKitSliderAccent<Content: View>: View {
    let content: Content
    let color: Color.Resolved?
    @StateObject private var scope = TWUIKitSliderAccentScope()

    var body: some View {
        content
            .background(TWUIKitSliderAccentMarker(scope: scope, start: true, color: color))
            .overlay(TWUIKitSliderAccentMarker(scope: scope, start: false, color: color).allowsHitTesting(false))
    }
}

@MainActor private final class TWUIKitSliderAccentScope: ObservableObject {
    weak var start: UIView?
    weak var end: UIView?
    var color: Color.Resolved?
    private weak var slider: UISlider?
    private var requestedTint: UIColor?
    private var installedTint: UIColor?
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

    func detach(_ marker: UIView) {
        if start === marker { start = nil }
        else if end === marker { end = nil }
        else { return }
        restore()
    }

    private func restore() {
        if let slider, let installedTint, slider.tintColor == installedTint {
            slider.tintColor = nil
        }
        slider = nil
        requestedTint = nil
        installedTint = nil
    }

    private func apply() {
        guard let color, let views = twNativeViews(between: start, and: end),
              !views.contains(where: { $0 is TWUIKitSliderAccentMarkerView }) else { restore(); return }
        let sliders = views.compactMap { $0 as? UISlider }
        guard sliders.count == 1, let target = sliders.first,
              let tint = resolvedTint(color, traits: target.traitCollection) else { restore(); return }

        if target !== slider {
            restore()
            slider = target
        }
        if let installedTint, target.tintColor != installedTint {
            self.installedTint = nil
        }
        guard requestedTint != tint else { return }
        requestedTint = tint
        if target.tintColor != tint {
            target.tintColor = tint
            installedTint = target.tintColor
        }
    }

    private func resolvedTint(_ color: Color.Resolved, traits: UITraitCollection) -> UIColor? {
        if color.opacity == 1 { return UIColor(cgColor: color.cgColor) }
        let canvas = UIColor.systemBackground.resolvedColor(with: traits)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        guard canvas.getRed(&red, green: &green, blue: &blue, alpha: nil) else { return nil }
        let mixed = twSliderAccentRGB(color, canvas: (red, green, blue))
        return UIColor(red: mixed.0, green: mixed.1, blue: mixed.2, alpha: 1)
    }

    isolated deinit { restore() }
}

private struct TWUIKitSliderAccentMarker: UIViewRepresentable {
    let scope: TWUIKitSliderAccentScope
    let start: Bool
    let color: Color.Resolved?

    func makeUIView(context: Context) -> TWUIKitSliderAccentMarkerView {
        let marker = TWUIKitSliderAccentMarkerView(frame: .zero)
        marker.connect(scope, start: start)
        return marker
    }

    func updateUIView(_ marker: TWUIKitSliderAccentMarkerView, context: Context) {
        marker.connect(scope, start: start)
        scope.color = color
        scope.schedule()
    }

    static func dismantleUIView(_ marker: TWUIKitSliderAccentMarkerView, coordinator: ()) {
        marker.disconnect()
    }
}

private final class TWUIKitSliderAccentMarkerView: UIView {
    private weak var scope: TWUIKitSliderAccentScope?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) {
            (marker: TWUIKitSliderAccentMarkerView, _) in marker.scope?.schedule()
        }
    }

    required init?(coder: NSCoder) { nil }

    func connect(_ scope: TWUIKitSliderAccentScope, start: Bool) {
        if self.scope !== scope { self.scope?.detach(self) }
        self.scope = scope
        if start { scope.start = self } else { scope.end = self }
    }

    func disconnect() { scope?.detach(self); scope = nil }
    override func didMoveToWindow() { super.didMoveToWindow(); scope?.schedule() }
    override func didMoveToSuperview() { super.didMoveToSuperview(); scope?.schedule() }
    override func layoutSubviews() { super.layoutSubviews(); scope?.schedule() }
}
#endif
