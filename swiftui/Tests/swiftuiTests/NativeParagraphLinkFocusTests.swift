#if os(macOS)
import AppKit
import SwiftUI
import QuartzCore
import ApplicationServices
import Testing
@testable import swiftui

private struct ParagraphFocusAction: Equatable { let generation: Int; let url: URL }
@MainActor private final class ParagraphFocusModel: ObservableObject {
    @Published var source: NSAttributedString
    @Published var generation = 0
    @Published var show = true
    @Published var before = "before-control"
    @Published var after = "after-control"
    var actions: [ParagraphFocusAction] = []
    init(_ source: NSAttributedString) { self.source = source }
}
@MainActor private struct ParagraphFocusScene: View {
    @ObservedObject var model: ParagraphFocusModel
    var body: some View {
        let generation = model.generation
        VStack {
            TextField("before-focus", text: $model.before).textFieldStyle(.plain)
            if model.show { TW.columns(model.source, count: 2, columnGap: 20).frame(width: 400, height: 180) }
            TextField("after-focus", text: $model.after).textFieldStyle(.plain)
        }
        .frame(width: 440, height: 280)
        .background(Color.white)
        .environment(\.openURL, OpenURLAction { url in
            model.actions.append(ParagraphFocusAction(generation: generation, url: url)); return .handled
        })
    }
}

extension NativeControlTests {
    @Test func nativeParagraphPublicFocusKeepsNativeAXSelectionAndExitsKeyScope() async throws {
        try await withNativeApplication(testName: "nativeParagraphPublicFocusKeepsNativeAXSelectionAndExitsKeyScope") {
            let first = NSRange(location: 0, length: 5), second = NSRange(location: 6, length: 5)
            let url = try #require(URL(string: "https://example.invalid/same"))
            let updatedURL = try #require(URL(string: "https://example.invalid/current"))
            let raw = NSMutableAttributedString(string: "bravo alpha charlie delta echo foxtrot golf hotel india juliet kilo lima mike november",
                attributes: [.font: NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)])
            for range in [first, second] { raw.addAttribute(.link, value: url, range: range) }
            let styles = TW.LinkStyles(focused: [.font: NSFont.monospacedSystemFont(ofSize: 24, weight: .regular), .foregroundColor: NSColor.red],
                hovered: [.font: NSFont.monospacedSystemFont(ofSize: 28, weight: .regular), .foregroundColor: NSColor.blue],
                pressed: [.font: NSFont.monospacedSystemFont(ofSize: 32, weight: .regular), .foregroundColor: NSColor.green])
            @MainActor func styled(_ source: NSAttributedString) -> NSAttributedString {
                source.linkStyles(styles, in: first).linkStyles(styles, in: second)
            }
            let model = ParagraphFocusModel(styled(raw))
            let host = NSHostingView(rootView: ParagraphFocusScene(model: model))
            host.frame = CGRect(x: 0, y: 0, width: 440, height: 280); host.wantsLayer = true
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.close() }
            try #require(NSApp.setActivationPolicy(.regular)); NSApp.activate(); window.makeKeyAndOrderFront(nil)
            for _ in 0..<20 {
                if NSApp.isActive && window.isKeyWindow { break }
                try await Task.sleep(for: .milliseconds(20))
            }
            try #require(NSApp.isActive && window.isKeyWindow)
            try await Task.sleep(for: .milliseconds(100)); host.layoutSubtreeIfNeeded()
            @MainActor func all(_ node: NSView) -> [NSView] { [node] + node.subviews.flatMap(all) }
            let native = try #require(all(host).compactMap { $0 as? TWNativeParagraphColumnsView }.first)
            let before = try #require(all(host).compactMap { $0 as? NSTextField }.first { $0.isEditable && $0.stringValue == "before-control" })
            let after = try #require(all(host).compactMap { $0 as? NSTextField }.first { $0.isEditable && $0.stringValue == "after-control" })
            let entry = try #require(native.textViews.first)
            let storage = native.storage; let manager = native.manager
            window.autorecalculatesKeyViewLoop = false
            before.nextKeyView = entry
            for index in native.textViews.indices {
                native.textViews[index].nextKeyView = index + 1 < native.textViews.count ? native.textViews[index + 1] : after
            }
            after.nextKeyView = before
            try #require(window.makeFirstResponder(entry))
            entry.setSelectedRange(NSRange(location: 12, length: 0))
            var observations: [String] = []
            @MainActor func send(_ type: NSEvent.EventType, _ characters: String, code: UInt16, modifiers: NSEvent.ModifierFlags = []) throws {
                let event = try #require(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: modifiers,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                    characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
                NSApp.sendEvent(event)
            }
            @MainActor func key(_ characters: String, code: UInt16, modifiers: NSEvent.ModifierFlags = []) throws {
                try send(.keyDown, characters, code: code, modifiers: modifiers)
                try send(.keyUp, characters, code: code, modifiers: modifiers)
            }
            @MainActor func focus(_ range: NSRange, font: CGFloat, label: String) throws -> TWNativeParagraphTextView {
                let responder = try #require(window.firstResponder as? TWNativeParagraphTextView)
                try #require(native.textViews.contains { $0 === responder })
                let glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                let container = try #require(manager.textContainer(forGlyphAt: glyphs.location, effectiveRange: nil))
                let actualView = try #require(container.textView)
                let original = try #require(actualView.accessibilityAttributedString(for: range)?.attribute(.accessibilityLink, at: 0, effectiveRange: nil))
                let focused = try #require(NSApp.accessibilityFocusedUIElement)
                let equal = CFGetTypeID(focused as CFTypeRef) == AXUIElementGetTypeID() && CFEqual(focused as CFTypeRef, original as CFTypeRef)
                let actualFont = (storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont)?.pointSize
                observations.append("\(label) equalOriginalCF=\(equal) font=\(String(describing: actualFont)) selected=\(responder.selectedRanges) glyph=\(manager.boundingRect(forGlyphRange: glyphs, in: container))")
                try observations.joined(separator: "\n").write(toFile: "/tmp/tailwind-native-production-link-focus.txt", atomically: true, encoding: .utf8)
                try #require(equal && actualFont == font)
                try #require(responder.selectedRange() == NSRange(location: 12, length: 0))
                try #require(native.storage === storage && native.manager === manager)
                return responder
            }
            try key("\t", code: 48)
            try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
            let originalResponder = try focus(first, font: 24, label: "firstTab")
            try send(.keyDown, "\r", code: 36)
            try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
            _ = try focus(first, font: 32, label: "enterHeld")
            try #require(model.actions == [ParagraphFocusAction(generation: 0, url: url)])
            try send(.keyUp, "\r", code: 36)
            try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
            _ = try focus(first, font: 24, label: "enterReleased")
            try key("\t", code: 48)
            try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
            _ = try focus(second, font: 24, label: "secondSameURL")
            try key("\r", code: 36)
            try await Task.sleep(for: .milliseconds(60))
            try #require(model.actions.count == 2)
            try key(" ", code: 49)
            try #require(model.actions.count == 2)
            let replacement = NSMutableAttributedString(attributedString: raw)
            replacement.addAttribute(.link, value: updatedURL, range: second)
            model.generation = 1; model.source = styled(replacement)
            try await Task.sleep(for: .milliseconds(100)); host.layoutSubtreeIfNeeded()
            _ = try focus(second, font: 24, label: "currentDestination")
            try #require(window.firstResponder === originalResponder)
            try key("\r", code: 36)
            try await Task.sleep(for: .milliseconds(60))
            try #require(model.actions.last == ParagraphFocusAction(generation: 1, url: updatedURL) && model.actions.count == 3)
            try key("\t", code: 48)
            try #require(after.currentEditor() === window.firstResponder, "Final forward Tab must use the native outside key view")
            try #require(twNativeParagraphFocusedElement(originalResponder) == nil)
            try #require(window.makeFirstResponder(entry)); entry.setSelectedRange(NSRange(location: 12, length: 0))
            try key("\t", code: 48)
            try await Task.sleep(for: .milliseconds(60))
            try key("\t", code: 48, modifiers: [.shift])
            try #require(before.currentEditor() === window.firstResponder, "First reverse Tab must use the native outside key view")
            try #require(window.makeFirstResponder(entry)); entry.setSelectedRange(NSRange(location: 12, length: 0))
            try key("\t", code: 48); try key("\t", code: 48)
            try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
            _ = try focus(second, font: 24, label: "beforeRemoval")
            let reordered = NSMutableAttributedString(attributedString: raw)
            reordered.removeAttribute(.link, range: NSRange(location: 0, length: reordered.length))
            reordered.addAttribute(.link, value: updatedURL, range: first)
            model.generation = 2; model.source = styled(reordered)
            try await Task.sleep(for: .milliseconds(100)); host.layoutSubtreeIfNeeded()
            try #require(twNativeParagraphFocusedElement(entry) == nil, "Removed raw declaration must not migrate focus by equal URL")
            try #require((storage.attribute(.font, at: first.location, effectiveRange: nil) as? NSFont)?.pointSize == 16)
            try #require(window.firstResponder === entry && entry.selectedRange() == NSRange(location: 12, length: 0))
            try key("\t", code: 48)
            try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded()
            _ = try focus(first, font: 24, label: "newRawDeclaration")
            try key("\r", code: 36)
            try await Task.sleep(for: .milliseconds(60))
            try #require(model.actions.last == ParagraphFocusAction(generation: 2, url: updatedURL) && model.actions.count == 4)
            model.show = false
            try await Task.sleep(for: .milliseconds(100)); host.layoutSubtreeIfNeeded()
            try #require(!all(host).contains { $0 === native })
            try #require(twNativeParagraphFocusedElement(entry) == nil && window.firstResponder !== entry)
            try #require(entry.selectedRange() == NSRange(location: 12, length: 0))
        }
    }
}
#endif
