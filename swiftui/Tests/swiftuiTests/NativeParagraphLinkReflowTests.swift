#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import swiftui

@MainActor private final class ParagraphLinkReflowObservation: ObservableObject {
    @Published var sourceOverride: NSAttributedString?
    var opened: [URL] = []
}

@MainActor private struct ParagraphLinkReflowScene: View {
    let source: NSAttributedString
    @ObservedObject var observation: ParagraphLinkReflowObservation
    var body: some View {
        TW.columns(observation.sourceOverride ?? source, count: 2, columnGap: 20)
            .frame(width: 400, height: 220, alignment: .topLeading)
            .environment(\.openURL, OpenURLAction { url in observation.opened.append(url); return .handled })
    }
}

extension NativeControlTests {
    @Test func nativeParagraphLinkHoverRehitsStationaryPointerAfterSourceReflow() async throws {
        try await withNativeApplication(testName: "nativeParagraphLinkHoverRehitsStationaryPointerAfterSourceReflow") {
            try? FileManager.default.removeItem(atPath: "/tmp/tailwind-native-link-reflow-observation.txt")
            let observation = ParagraphLinkReflowObservation()
            let link = NSRange(location: 6, length: 5)
            let raw = NSMutableAttributedString(string: "alpha bravo omega delta epsilon zeta eta theta",
                attributes: [.font: NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)])
            raw.addAttribute(.link, value: URL(string: "https://example.invalid/reflow")!, range: link)
            let styles = TW.LinkStyles(hovered: [.font: NSFont.monospacedSystemFont(ofSize: 24, weight: .regular)])
            let source = raw.linkStyles(styles, in: link)
            let host = NSHostingView(rootView: ParagraphLinkReflowScene(source: source, observation: observation))
            host.frame = CGRect(x: 0, y: 0, width: 400, height: 220)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.close() }
            try #require(NSApp.setActivationPolicy(.regular))
            NSApp.activate(); window.makeKeyAndOrderFront(nil)
            for _ in 0..<20 {
                if NSApp.isActive && window.isKeyWindow { break }
                try await Task.sleep(for: .milliseconds(20))
            }
            try #require(NSApp.isActive && window.isKeyWindow)
            try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
            @MainActor func find(_ node: NSView) -> TWNativeParagraphColumnsView? {
                (node as? TWNativeParagraphColumnsView) ?? node.subviews.lazy.compactMap { find($0) }.first
            }
            let native = try #require(find(host)), view = try #require(native.textViews.first)
            let container = try #require(view.textContainer)
            let storage = native.storage; let manager = native.manager
            try #require(window.makeFirstResponder(view))
            view.setSelectedRange(NSRange(location: 12, length: 5))
            manager.ensureLayout(for: container)
            let rect = manager.boundingRect(forGlyphRange: manager.glyphRange(forCharacterRange: link, actualCharacterRange: nil), in: container)
            let local = CGPoint(x: rect.midX + view.textContainerOrigin.x, y: rect.midY + view.textContainerOrigin.y)
            let point = view.convert(local, to: nil)
            let hover = try #require(NSEvent.mouseEvent(with: .mouseMoved, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 0, pressure: 0))
            view.mouseMoved(with: hover)
            try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
            try #require((storage.attribute(.font, at: link.location, effectiveRange: nil) as? NSFont)?.pointSize == 24)
            manager.ensureLayout(for: container)
            let oldGlyphs = manager.boundingRect(forGlyphRange: manager.glyphRange(forCharacterRange: link, actualCharacterRange: nil), in: container)
                .offsetBy(dx: view.textContainerOrigin.x, dy: view.textContainerOrigin.y)
            let oldWindowGlyphs = view.convert(oldGlyphs, to: nil)
            let replacement = NSMutableAttributedString(attributedString: raw)
            replacement.addAttribute(.font, value: NSFont.monospacedSystemFont(ofSize: 40, weight: .regular),
                                     range: NSRange(location: 0, length: 6))
            observation.sourceOverride = replacement.linkStyles(styles, in: link)
            try await Task.sleep(for: .milliseconds(120)); host.layoutSubtreeIfNeeded()
            manager.ensureLayout(for: container)
            let glyphs = manager.glyphRange(forCharacterRange: link, actualCharacterRange: nil)
            let liveContainer = try #require(manager.textContainer(forGlyphAt: glyphs.location, effectiveRange: nil))
            let liveView = try #require(liveContainer.textView)
            try #require(native.textViews.contains { $0 === liveView })
            let reflowed = manager.boundingRect(forGlyphRange: glyphs, in: liveContainer)
                .offsetBy(dx: liveView.textContainerOrigin.x, dy: liveView.textContainerOrigin.y)
            let windowGlyphs = liveView.convert(reflowed, to: nil)
            let actualFont = (storage.attribute(.font, at: link.location, effectiveRange: nil) as? NSFont)?.pointSize
            let result = "oldGlyph=\(oldWindowGlyphs) pointer=\(point) newGlyph=\(windowGlyphs) font=\(String(describing: actualFont)) selected=\(view.selectedRanges) sameStorage=\(native.storage === storage) sameManager=\(native.manager === manager) sameResponder=\(window.firstResponder === view) sourceLength=\(storage.length)"
            try result.write(toFile: "/tmp/tailwind-native-link-reflow-observation.txt", atomically: true, encoding: .utf8)
            try #require(!windowGlyphs.contains(point), "Independent current native glyph geometry must actually leave the stationary window point")
            try #require((storage.attribute(.font, at: link.location, effectiveRange: nil) as? NSFont)?.pointSize == 16,
                         "Hover must be recomputed from current native glyphs after same-key source reflow")
            try #require(view.selectedRange() == NSRange(location: 12, length: 5))
            try #require(window.firstResponder === view)
            try #require(native.storage === storage && native.manager === manager && native.textViews.contains { $0 === view })
        }
    }
}
#endif
