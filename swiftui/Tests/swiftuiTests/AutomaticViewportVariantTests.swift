#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import swiftui

@MainActor private final class WindowVariantMeasurements {
    var widths: [String: CGFloat] = [:]
    var firstMatches: [String: Bool] = [:]
    var text = "Kept"
    var identities: [UUID] = []
}

private struct WindowVariantField: View {
    let measurements: WindowVariantMeasurements
    @State private var text = "Kept"
    @State private var identity = UUID()

    var body: some View {
        TextField("Viewport", text: $text).textFieldStyle(.plain)
            .onAppear { measurements.identities.append(identity) }
            .onChange(of: text, initial: true) { _, value in measurements.text = value }
    }
}

private struct WindowVariantScene: View {
    let measurements: WindowVariantMeasurements
    let explicitViewport: Bool

    private func width<V: View>(_ view: V, _ name: String, _ matches: Bool) -> some View {
        if measurements.firstMatches[name] == nil { measurements.firstMatches[name] = matches }
        return view.w(matches ? 14 : 10)
    }
    private func measure<V: View>(_ view: V, _ name: String) -> some View {
        view.onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { measurements.widths[name] = $0 }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            measure(WindowVariantField(measurements: measurements)
                .at(minWidth: 300, maxWidth: 500, minHeight: 200, maxHeight: 400) {
                    width($0, "range", $1)
                }, "range")
            measure(Color.red.frame(height: 8).at(.md, until: .lg) { width($0, "themed", $1) }, "themed")
            measure(Color.red.frame(height: 8).below(.md) { width($0, "below", $1) }, "below")
            measure(Color.red.frame(height: 8).portrait { width($0, "portrait", $1) }, "portrait")
            measure(Color.red.frame(height: 8).landscape { width($0, "landscape", $1) }, "landscape")
            measure(Color.red.frame(height: 8).atContainer(minWidth: 260, maxWidth: 261, name: "card") {
                width($0, "named", $1)
            }, "named")
        }
    }

    var body: some View {
        Group {
            if explicitViewport {
                content.frame(width: 260, height: 300).queryViewport().queryContainer(name: "card")
            } else {
                content
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .theme(breakpoints: ["md": 300, "lg": 500])
    }
}

@MainActor private func windowVariantDescendants(_ view: NSView) -> [NSView] {
    [view] + view.subviews.flatMap(windowVariantDescendants)
}

@MainActor private func requireWindowVariantWidths(_ host: NSView, _ measurements: WindowVariantMeasurements,
    range: Bool, themed: Bool, below: Bool, portrait: Bool, named: Bool = false) async throws {
    let matches = ["range": range, "themed": themed, "below": below, "portrait": portrait,
                   "landscape": !portrait, "named": named]
    let expected: [String: CGFloat] = matches.mapValues { $0 ? 56 : 40 }
    for _ in 0..<30 {
        host.layoutSubtreeIfNeeded()
        if measurements.widths == expected { break }
        try await Task.sleep(for: .milliseconds(15))
    }
    try #require(measurements.widths == expected)
}

extension NativeControlTests {
    @Test func unmarkedViewportVariantsFollowWindowResizeAndReattachment() async throws {
        try await withNativeApplication(testName: "unmarkedViewportVariantsFollowWindowResizeAndReattachment") {
            let measurements = WindowVariantMeasurements()
            let host = NSHostingView(rootView: WindowVariantScene(measurements: measurements, explicitViewport: false))
            let first = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 280, height: 340),
                styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            let second = NSWindow(contentRect: CGRect(x: 90, y: 90, width: 260, height: 320),
                styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            first.isReleasedWhenClosed = false
            second.isReleasedWhenClosed = false
            first.contentView = host
            defer { first.close(); second.close() }
            NSApplication.shared.activate()
            first.makeKeyAndOrderFront(nil)
            try #require(first.contentView?.bounds.size == CGSize(width: 280, height: 340))
            try await requireWindowVariantWidths(host, measurements, range: false, themed: false, below: true, portrait: true)
            let native = try #require(windowVariantDescendants(host).compactMap { $0 as? NSTextField }.first)
            let identity = try #require(measurements.identities.first)
            try #require(first.isKeyWindow && first.makeFirstResponder(native))
            let editor = try #require(native.currentEditor() as? NSTextView)
            editor.setSelectedRange(NSRange(location: 1, length: 2))
            editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0),
                replacementRange: NSRange(location: NSNotFound, length: 0))
            let marked = editor.markedRange(), selection = editor.selectedRange(), string = editor.string
            try #require(editor.hasMarkedText() && first.firstResponder === editor)

            for (size, range, themed, below, portrait) in [
                (CGSize(width: 360, height: 240), true, true, false, false),
                (CGSize(width: 300, height: 300), true, true, false, true),
                (CGSize(width: 500, height: 200), false, false, false, false),
            ] {
                first.setContentSize(size)
                try #require(first.contentView?.bounds.size == size)
                try await requireWindowVariantWidths(host, measurements, range: range, themed: themed, below: below, portrait: portrait)
                try #require(windowVariantDescendants(host).compactMap { $0 as? NSTextField }.first === native)
                try #require(native.currentEditor() === editor && first.firstResponder === editor)
                try #require(editor.hasMarkedText() && editor.markedRange() == marked && editor.selectedRange() == selection && editor.string == string)
            }
            editor.insertText("XX", replacementRange: NSRange(location: NSNotFound, length: 0))
            for _ in 0..<20 {
                if measurements.text == "KXXt" { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            try #require(measurements.text == "KXXt")

            first.contentView = nil
            second.contentView = host
            try #require(host.window === second && second.contentView?.bounds.size == CGSize(width: 260, height: 320))
            try await requireWindowVariantWidths(host, measurements, range: false, themed: false, below: true, portrait: true)
            first.setContentSize(CGSize(width: 600, height: 220))
            try await Task.sleep(for: .milliseconds(50))
            try await requireWindowVariantWidths(host, measurements, range: false, themed: false, below: true, portrait: true)
            try #require(windowVariantDescendants(host).compactMap { $0 as? NSTextField }.first === native)
            try #require(measurements.text == "KXXt" && measurements.identities.allSatisfy { $0 == identity })
        }
    }

    @Test func explicitViewportVariantsKeepTheirOwnMeasurements() async throws {
        try await withNativeApplication(testName: "explicitViewportVariantsKeepTheirOwnMeasurements") {
            let measurements = WindowVariantMeasurements()
            let host = NSHostingView(rootView: WindowVariantScene(measurements: measurements, explicitViewport: true))
            let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 500, height: 320),
                styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer { window.close() }

            try await requireWindowVariantWidths(host, measurements, range: false, themed: false,
                below: true, portrait: true, named: true)
            // The marked scope is authoritative even during its first unresolved pass.
            try #require(measurements.firstMatches["below"] == false)
            try #require(measurements.firstMatches["portrait"] == false)
            try #require(windowVariantDescendants(host).allSatisfy { !($0 is TWViewportWindowView) })
            window.setContentSize(CGSize(width: 340, height: 500))
            try #require(window.contentView?.bounds.size == CGSize(width: 340, height: 500))
            try await Task.sleep(for: .milliseconds(50))
            try await requireWindowVariantWidths(host, measurements, range: false, themed: false,
                below: true, portrait: true, named: true)
        }
    }
}
#endif
