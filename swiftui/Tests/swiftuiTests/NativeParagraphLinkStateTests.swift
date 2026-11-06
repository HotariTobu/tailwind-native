#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import swiftui

@MainActor private final class ParagraphLinkStateObservation {
    var opened: [URL] = []
    weak var native: TWNativeParagraphColumnsView?
    var pressedFont: CGFloat?
}

@MainActor private struct ParagraphLinkStateScene: View {
    let source: NSAttributedString
    let observation: ParagraphLinkStateObservation
    var body: some View {
        TW.columns(source, count: 2, columnGap: 20)
            .frame(width: 400, height: 220, alignment: .topLeading)
            .environment(\.openURL, OpenURLAction { url in observation.opened.append(url); return .handled })
    }
}

extension NativeControlTests {
    @Test func nativeParagraphLinkHoverPressRemeasureOriginalPublicFactory() async throws {
        try await withNativeApplication(testName: "nativeParagraphLinkHoverPressRemeasureOriginalPublicFactory") {
            let observation = ParagraphLinkStateObservation()
            let raw = NSMutableAttributedString(string: "bravo alpha charlie delta epsilon zeta eta theta iota kappa lambda mu",
                attributes: [.font: NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)])
            let link = NSRange(location: 0, length: 5)
            let url = try #require(URL(string: "https://example.invalid/link-state"))
            raw.addAttribute(.link, value: url, range: link)
            let source = raw.linkStyles(TW.LinkStyles(
                hovered: [.font: NSFont.monospacedSystemFont(ofSize: 24, weight: .regular)],
                pressed: [.font: NSFont.monospacedSystemFont(ofSize: 30, weight: .regular)]), in: link)
            let host = NSHostingView(rootView: ParagraphLinkStateScene(source: source, observation: observation))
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
            let native = try #require(find(host))
            let view = try #require(native.textViews.first)
            let container = try #require(view.textContainer)
            try #require(window.makeFirstResponder(view))
            let saved = NSRange(location: 6, length: 5)
            view.setSelectedRange(saved)
            let storage = native.storage; let manager = native.manager
            @MainActor func glyphBounds() -> CGRect {
                manager.ensureLayout(for: container)
                return manager.boundingRect(forGlyphRange: manager.glyphRange(forCharacterRange: link, actualCharacterRange: nil), in: container)
            }
            let original = glyphBounds()
            let point = view.convert(CGPoint(x: original.midX + view.textContainerOrigin.x,
                                             y: original.midY + view.textContainerOrigin.y), to: nil)
            @MainActor func event(_ kind: NSEvent.EventType, at location: CGPoint) throws -> NSEvent {
                try #require(NSEvent.mouseEvent(with: kind, location: location, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: kind == .leftMouseDown ? 1 : 0))
            }
            view.mouseMoved(with: try event(.mouseMoved, at: point))
            try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
            try #require((storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize == 24)
            try #require(glyphBounds().width > original.width)
            try #require(view.selectedRange() == saved)
            let blank = view.convert(CGPoint(x: view.bounds.maxX - 1, y: view.bounds.maxY - 1), to: nil)
            view.mouseMoved(with: try event(.mouseMoved, at: blank))
            try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
            try #require((storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize == 16)
            let up = try event(.leftMouseUp, at: point)
            observation.native = native
            let release = Timer(timeInterval: 0.15, repeats: false) { _ in
                MainActor.assumeIsolated {
                    host.layoutSubtreeIfNeeded()
                    observation.pressedFont = (observation.native?.storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize
                    if let released = NSEvent.mouseEvent(with: .leftMouseUp, location: point,
                        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 2, clickCount: 1, pressure: 0) {
                        NSApp.postEvent(released, atStart: false)
                    }
                }
            }
            RunLoop.main.add(release, forMode: .common)
            defer { release.invalidate() }
            view.mouseDown(with: try event(.leftMouseDown, at: point))
            view.mouseUp(with: up)
            while NSApp.nextEvent(matching: .leftMouseUp, until: .distantPast, inMode: .default, dequeue: true) != nil {}
            try #require(observation.pressedFont == 30, "Pressed font must affect actual native storage during native tracking")
            try #require(observation.opened == [url], "Original native link activation must still reach current OpenURLAction")
            try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
            try #require((storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize == 16)
            try #require(native.storage === storage && native.manager === manager && native.textViews.contains { $0 === view })
            try #require(storage.string == source.string)
            try #require(storage.attribute(.link, at: 0, effectiveRange: nil) as? URL == url)
        }
    }
}
#endif
