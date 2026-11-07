#if os(macOS)
import AppKit
import ApplicationServices
import SwiftUI
import Testing
@testable import swiftui

@MainActor private final class SliderAccentState: ObservableObject {
    @Published var value = 4.0
    @Published var useFirst = false
    @Published var useLater = false
    @Published var useAuto = false
    @Published var alpha = 1.0
}

private struct SliderAccentScene: View {
    @ObservedObject var state: SliderAccentState

    var body: some View {
        HStack(spacing: 20) {
            Slider(value: $state.value, in: 0...10, step: 1) { Text("Styled") }
                .accent(Color(red: 1, green: 0, blue: 0).opacity(state.alpha), state.useFirst)
                .accent(Color(red: 0, green: 1, blue: 0), state.useLater)
                .accentAuto(state.useAuto)
                .accessibilityIdentifier("accent-styled")
                .labelsHidden()
                .frame(width: 180)
            Slider(value: .constant(4.0), in: 0...10, step: 1) { Text("Unstyled") }
                .accessibilityIdentifier("accent-neighbor")
                .labelsHidden()
                .frame(width: 180)
        }
        .frame(width: 380, height: 80)
    }
}

@MainActor private final class SliderLocalAppearanceState: ObservableObject {
    @Published var scheme = ColorScheme.light
}

private struct SliderLocalAppearanceScene: View {
    @ObservedObject var state: SliderLocalAppearanceState

    var body: some View {
        Slider(value: .constant(0.5)) { Text("Local appearance") }
            .accent(Color.primary.opacity(0.5))
            .environment(\.colorScheme, state.scheme)
            .frame(width: 180, height: 80)
    }
}

@MainActor private func scopedAccentSliders(_ view: NSView) -> [NSSlider] {
    (view as? NSSlider).map { [$0] } ?? view.subviews.flatMap(scopedAccentSliders)
}

@MainActor private func sliderAccentColor(_ color: NSColor?) -> [CGFloat]? {
    guard let rgb = color?.usingColorSpace(.extendedSRGB) else { return nil }
    return [rgb.redComponent, rgb.greenComponent, rgb.blueComponent, rgb.alphaComponent]
}

private func scopedAccentAX(_ pid: Int32) -> (Int32, [String: [Double]]) {
    let application = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(application, 1)
    func attribute(_ node: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(node, name as CFString, &result) == .success ? result : nil
    }
    var windows: CFTypeRef?
    let status = AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &windows)
    var values: [String: [Double]] = [:]
    func visit(_ node: AXUIElement, depth: Int) {
        guard depth < 20 else { return }
        if attribute(node, kAXRoleAttribute) as? String == kAXSliderRole,
           let id = attribute(node, kAXIdentifierAttribute) as? String,
           let value = attribute(node, kAXValueAttribute) as? NSNumber {
            values[id, default: []].append(value.doubleValue)
        }
        for child in attribute(node, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
            visit(child, depth: depth + 1)
        }
    }
    for window in windows as? [AXUIElement] ?? [] { visit(window, depth: 0) }
    return (status.rawValue, values)
}

extension NativeControlTests {
    @Test func sliderAccentResolvesDynamicColorInItsLocalAppearance() async throws {
        try await withNativeApplication(testName: "sliderAccentResolvesDynamicColorInItsLocalAppearance") {
            let state = SliderLocalAppearanceState()
            let host = NSHostingView(rootView: SliderLocalAppearanceScene(state: state))
            let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 180, height: 80),
                styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .aqua)
            window.contentView = host
            defer { window.close() }
            NSApplication.shared.activate()
            window.makeKeyAndOrderFront(nil)

            @MainActor func settle() async throws {
                try await Task.sleep(for: .milliseconds(100))
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
                try await Task.sleep(for: .milliseconds(50))
            }
            @MainActor func expected(_ scheme: ColorScheme) throws -> [CGFloat] {
                var environment = EnvironmentValues()
                environment.colorScheme = scheme
                let source = Color.primary.opacity(0.5).resolve(in: environment)
                let appearance = try #require(NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
                var canvas: NSColor?
                appearance.performAsCurrentDrawingAppearance {
                    canvas = NSColor.textBackgroundColor.usingColorSpace(.extendedSRGB)
                }
                let background = try #require(canvas)
                let alpha = CGFloat(source.opacity)
                return [CGFloat(source.red) * alpha + background.redComponent * (1 - alpha),
                    CGFloat(source.green) * alpha + background.greenComponent * (1 - alpha),
                    CGFloat(source.blue) * alpha + background.blueComponent * (1 - alpha), 1]
            }

            try await settle()
            try #require(window.isKeyWindow)
            let sliders = scopedAccentSliders(host)
            try #require(sliders.count == 1)
            let original = sliders[0]
            let cell = try #require(original.cell)
            let light = try expected(.light), dark = try expected(.dark)
            try #require(light != dark)
            for (scheme, color) in [(ColorScheme.light, light), (.dark, dark), (.light, light)] {
                state.scheme = scheme
                try await settle()
                try #require(window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua)
                try #require(scopedAccentSliders(host).first === original && original.cell === cell)
                try #require(sliderAccentColor(original.trackFillColor) == color)
            }
        }
    }

    @Test func sliderAccentRestoresNativeTintAndDoesNotOwnItsNeighbor() async throws {
        try await withNativeApplication(testName: "sliderAccentRestoresNativeTintAndDoesNotOwnItsNeighbor") {
            let state = SliderAccentState()
            let host = NSHostingView(rootView: SliderAccentScene(state: state))
            let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 380, height: 80),
                styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer { window.close() }
            NSApplication.shared.activate()
            window.makeKeyAndOrderFront(nil)
            @MainActor func settle() async throws {
                try await Task.sleep(for: .milliseconds(100))
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
                try await Task.sleep(for: .milliseconds(50))
            }
            try await settle()
            try #require(window.isKeyWindow)
            let sliders = scopedAccentSliders(host).sorted {
                $0.convert($0.bounds, to: host).midX < $1.convert($1.bounds, to: host).midX
            }
            try #require(sliders.count == 2)
            let slider = sliders[0], neighbor = sliders[1]
            let cell = try #require(slider.cell)
            let originalColor = slider.trackFillColor, originalProminence = slider.tintProminence
            let neighborColor = neighbor.trackFillColor, neighborProminence = neighbor.tintProminence
            let focusAccepted = window.makeFirstResponder(slider)
            try #require(focusAccepted && window.firstResponder === slider)

            @MainActor func requireOriginals() throws {
                let current = scopedAccentSliders(host)
                try #require(current.count == 2 && current.contains { $0 === slider } && current.contains { $0 === neighbor })
                try #require(slider.cell === cell && window.firstResponder === slider && slider.numberOfTickMarks == 11)
                try #require(neighbor.trackFillColor == neighborColor && neighbor.tintProminence == neighborProminence)
            }

            let pid = ProcessInfo.processInfo.processIdentifier
            @MainActor func requireAX() async throws {
                let boundValue = state.value
                let (status, values) = await Task.detached { scopedAccentAX(pid) }.value
                try #require(status == AXError.success.rawValue)
                try #require(values["accent-styled"] == [boundValue] && values["accent-neighbor"] == [4])
            }
            try await requireAX()

            @MainActor func arrowOutcome() async throws -> (Double, Double) {
                let before = state.value, rawBefore = slider.doubleValue
                let character = String(UnicodeScalar(NSRightArrowFunctionKey)!)
                let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero,
                    modifierFlags: [.function, .numericPad], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: character,
                    charactersIgnoringModifiers: character, isARepeat: false, keyCode: 124))
                window.sendEvent(event)
                try await settle()
                let after = state.value, rawAfter = slider.doubleValue
                try #require(after > before && rawAfter > rawBefore)
                try requireOriginals()
                try await requireAX()
                return (after, rawAfter)
            }
            let originalOutcome = try await arrowOutcome()
            state.value = 4
            try await settle()

            state.useFirst = true
            try await settle()
            try #require(sliderAccentColor(slider.trackFillColor) == [1, 0, 0, 1] && slider.tintProminence == .primary)
            try requireOriginals()
            state.useLater = true
            try await settle()
            try #require(sliderAccentColor(slider.trackFillColor) == [0, 1, 0, 1])
            try requireOriginals()
            let tintedOutcome = try await arrowOutcome()
            try #require(tintedOutcome == originalOutcome)
            state.value = 4
            state.useLater = false
            try await settle()
            try #require(sliderAccentColor(slider.trackFillColor) == [1, 0, 0, 1])
            try requireOriginals()

            for dark in [false, true] {
                let appearance = try #require(NSAppearance(named: dark ? .darkAqua : .aqua))
                window.appearance = appearance
                var documentBackground: NSColor?
                appearance.performAsCurrentDrawingAppearance {
                    documentBackground = NSColor.textBackgroundColor.usingColorSpace(.extendedSRGB)
                }
                let canvas = try #require(documentBackground)
                state.alpha = 0.5
                try await settle()
                let half = sliderAccentColor(slider.trackFillColor)
                let expectedHalf = [(1 + canvas.redComponent) / 2, canvas.greenComponent / 2, canvas.blueComponent / 2, 1]
                try #require(half == expectedHalf)
                state.alpha = 0
                try await settle()
                let clear = sliderAccentColor(slider.trackFillColor)
                let expectedClear = sliderAccentColor(canvas)
                try #require(clear == expectedClear)
                try requireOriginals()
            }

            state.useAuto = true
            try await settle()
            try #require(slider.trackFillColor == originalColor && slider.tintProminence == originalProminence)
            try requireOriginals()

            state.useFirst = false
            state.useAuto = false
            try await settle()
            try #require(slider.trackFillColor == originalColor && slider.tintProminence == originalProminence)
            state.useFirst = true

            // A separately authored native prominence stays the caller's while
            // the utility updates its own track color, including on release.
            slider.tintProminence = .secondary
            state.alpha = 1
            state.useAuto = false
            try await settle()
            try #require(slider.tintProminence == .secondary)
            try #require(sliderAccentColor(slider.trackFillColor) == [1, 0, 0, 1])
            let external = NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
            slider.trackFillColor = external
            state.useAuto = true
            try await settle()
            try #require(slider.trackFillColor == external && slider.tintProminence == .secondary)
            try requireOriginals()
            try await requireAX()
        }
    }
}
#endif
