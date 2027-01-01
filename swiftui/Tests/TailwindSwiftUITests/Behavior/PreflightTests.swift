import SwiftUI
import Testing

@testable import TailwindSwiftUI

#if os(macOS)
    import AppKit

    @MainActor
    private func collectSubviews(in root: NSView) -> [NSView] {
        var result: [NSView] = [root]
        for child in root.subviews {
            result.append(contentsOf: collectSubviews(in: child))
        }
        return result
    }

    @MainActor
    private func hostInWindow<V: View>(
        _ view: V,
        size: CGSize,
        settleTicks: Int = 6
    ) async throws -> (NSHostingView<V>, NSWindow) {
        let hostingView = NSHostingView(rootView: view)
        hostingView.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = hostingView
        hostingView.layoutSubtreeIfNeeded()
        for _ in 0..<settleTicks {
            try await Task.sleep(for: .milliseconds(20))
            hostingView.layoutSubtreeIfNeeded()
        }
        return (hostingView, window)
    }

    @MainActor
    private func findFirst<T: NSView>(_ type: T.Type, in root: NSView) -> T? {
        collectSubviews(in: root).compactMap { $0 as? T }.first
    }
#endif

@Suite
struct PreflightTests {
    #if os(macOS)
        @Test
        @MainActor
        func preflightAppliesBaseDefaultsAndHostsNativeControlsCleanly() {
            var resolvedFont: Font?
            var resolvedLineHeight: AttributedString.LineHeight?

            let view = VStack(alignment: .leading, spacing: 8) {
                Text("Preflight Text")
                    .background(
                        GeometryReader { _ in
                            Color.clear
                        }
                    )
                Button("Action") {}
                TextField("Name", text: .constant("Alice"))
                PreflightEnvironmentProbe { font, lineHeight in
                    resolvedFont = font
                    resolvedLineHeight = lineHeight
                }
            }
            .preflight()
            .frame(width: 240, height: 140)

            let host = hostAndMeasure(view, size: CGSize(width: 240, height: 140))

            #expect(host.fittingSize.width > 0)
            #expect(host.fittingSize.height > 0)
            #expect(resolvedFont != nil)
            #expect(resolvedLineHeight != nil)
        }

        @Test
        @MainActor
        func preflightPreservesExplicitOuterFont() {
            var innerFont: Font?
            let explicitFont = Font.system(size: 22, weight: .bold)

            let view = PreflightEnvironmentProbe { font, _ in
                innerFont = font
            }
            .preflight()
            .font(explicitFont)
            .frame(width: 160, height: 40)

            let _ = hostAndMeasure(view, size: CGSize(width: 160, height: 40))

            #expect(innerFont == explicitFont)
        }

        @Test
        @MainActor
        func caretColorsEditableTextViewAndRestoresWhenInactive() async throws {
            let activeColor = TW.Palette.rose500
            let activeView = TextEditor(text: .constant("Hello caret"))
                .caret(activeColor)
                .frame(width: 200, height: 80)

            let (host, activeWindow) = try await hostInWindow(activeView, size: CGSize(width: 200, height: 80))
            let textView = findFirst(NSTextView.self, in: host)
            #expect(textView != nil)

            if let textView, let expected = NSColor(activeColor).usingColorSpace(.sRGB),
                let actual = textView.insertionPointColor.usingColorSpace(.sRGB)
            {
                #expect(abs(actual.redComponent - expected.redComponent) < 0.02)
                #expect(abs(actual.greenComponent - expected.greenComponent) < 0.02)
                #expect(abs(actual.blueComponent - expected.blueComponent) < 0.02)
            }
            _ = activeWindow

            let inactiveView = TextEditor(text: .constant("Inactive caret"))
                .caret(activeColor, false)
                .frame(width: 200, height: 80)

            let (inactiveHost, inactiveWindow) = try await hostInWindow(
                inactiveView, size: CGSize(width: 200, height: 80))
            let inactiveTextView = findFirst(NSTextView.self, in: inactiveHost)
            #expect(inactiveTextView != nil)
            if let inactiveTextView, let expected = NSColor(activeColor).usingColorSpace(.sRGB),
                let actual = inactiveTextView.insertionPointColor.usingColorSpace(.sRGB)
            {
                let matchesRose =
                    abs(actual.redComponent - expected.redComponent) < 0.02
                    && abs(actual.greenComponent - expected.greenComponent) < 0.02
                    && abs(actual.blueComponent - expected.blueComponent) < 0.02
                #expect(!matchesRose)
            }
            _ = inactiveWindow
        }

        @Test
        @MainActor
        func nestedCaretOverridesInheritedCaretColor() async throws {
            let innerColor = TW.Palette.indigo500
            let view = VStack {
                TextEditor(text: .constant("Nested caret"))
                    .caret(innerColor)
                    .frame(width: 200, height: 80)
            }
            .caret(TW.Palette.rose500)
            .frame(width: 200, height: 80)

            let (host, window) = try await hostInWindow(view, size: CGSize(width: 200, height: 80))
            let textView = findFirst(NSTextView.self, in: host)
            #expect(textView != nil)

            if let textView, let expected = NSColor(innerColor).usingColorSpace(.sRGB),
                let actual = textView.insertionPointColor.usingColorSpace(.sRGB)
            {
                #expect(abs(actual.redComponent - expected.redComponent) < 0.02)
                #expect(abs(actual.greenComponent - expected.greenComponent) < 0.02)
                #expect(abs(actual.blueComponent - expected.blueComponent) < 0.02)
            }
            _ = window
        }

        @Test
        @MainActor
        func preflightDatePickerRemovesBezelAndMatchesPreflightAndOuterFont() async throws {
            let baseView = DatePicker("Date", selection: .constant(Date(timeIntervalSince1970: 1_700_000_000)))
                .labelsHidden()
                .preflight()
                .frame(width: 240, height: 60)

            let (baseHost, baseWindow) = try await hostInWindow(baseView, size: CGSize(width: 240, height: 60))
            let basePicker = findFirst(NSDatePicker.self, in: baseHost)
            #expect(basePicker != nil)
            if let basePicker {
                #expect(basePicker.isBezeled == false)
                if let font = basePicker.font {
                    #expect(abs(font.pointSize - 16) < 0.5)
                } else {
                    Issue.record("Expected NSDatePicker.font to be set under .preflight()")
                }
            }
            _ = baseWindow

            let largeView = DatePicker("Date", selection: .constant(Date(timeIntervalSince1970: 1_700_000_000)))
                .labelsHidden()
                .preflight()
                .font(.system(size: 22))
                .frame(width: 280, height: 60)

            let (largeHost, largeWindow) = try await hostInWindow(largeView, size: CGSize(width: 280, height: 60))
            let largePicker = findFirst(NSDatePicker.self, in: largeHost)
            #expect(largePicker != nil)
            if let largePicker {
                #expect(largePicker.isBezeled == false)
                if let font = largePicker.font {
                    #expect(abs(font.pointSize - 22) < 0.5)
                } else {
                    Issue.record("Expected NSDatePicker.font to match outer .font(.system(size: 22))")
                }
            }
            _ = largeWindow
        }

        @Test
        @MainActor
        func preflightGroupBoxStripsNativeChromeAndPadding() {
            let contentBox = Color.blue.frame(width: 80, height: 20)

            let nativeHost = hostAndMeasure(
                GroupBox {
                    contentBox
                } label: {
                    Color.red.frame(width: 80, height: 10)
                },
                size: CGSize(width: 200, height: 120)
            )

            let preflightHost = hostAndMeasure(
                GroupBox {
                    contentBox
                } label: {
                    Color.red.frame(width: 80, height: 10)
                }
                .preflight(),
                size: CGSize(width: 200, height: 120)
            )

            #expect(abs(preflightHost.fittingSize.width - 80) < 1)
            #expect(abs(preflightHost.fittingSize.height - 30) < 1)
            #expect(preflightHost.fittingSize.width < nativeHost.fittingSize.width)
            #expect(preflightHost.fittingSize.height < nativeHost.fittingSize.height)
        }
    #endif
}

private struct PreflightEnvironmentProbe: View {
    @Environment(\.font) private var font
    @Environment(\.lineHeight) private var lineHeight
    let onRead: (Font?, AttributedString.LineHeight?) -> Void

    var body: some View {
        let _ = onRead(font, lineHeight)
        Color.clear.frame(width: 1, height: 1)
    }
}
