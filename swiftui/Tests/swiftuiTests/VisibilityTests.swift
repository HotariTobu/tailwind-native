import SwiftUI
import Testing
import Observation
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor @Observable private final class VisibilityState {
    var hidden = false
    var restricted = true
    var text = "Kept"
}
private struct VisibilityScene: View {
    let state: VisibilityState
    var body: some View {
        VStack {
            TextField("First", text: .constant("Kept"))
                .invisible(state.hidden).disabled(state.restricted)
            TextField("Second", text: .constant("Kept"))
                .disabled(state.restricted).invisible(state.hidden)
        }.frame(width: 200, height: 80)
    }
}
private struct VisibilityInputScene: View {
    @Bindable var state: VisibilityState
    var body: some View {
        TextField("Input", text: $state.text).invisible(state.hidden).frame(width: 200, height: 80)
    }
}
private func visibilityFields(in view: NSView) -> [NSTextField] {
    if let field = view as? NSTextField, field.isEditable { return [field] }
    return view.subviews.flatMap { visibilityFields(in: $0) }
}
extension NativeControlTests {
    @Test func hidingAnEditingFieldEndsNativeFocusAndKeepsItsInput() async throws {
        let state = VisibilityState()
        let host = NSHostingView(rootView: VisibilityInputScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 240, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(20))
        let field = try #require(visibilityFields(in: host).first)
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 4, length: 0))
        editor.insertText("!", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await Task.sleep(for: .milliseconds(20))
        #expect(state.text == "Kept!")
        state.hidden = true
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(20))
        #expect(!field.isEnabled)
        #expect(window.firstResponder !== editor)
        #expect(state.text == "Kept!")
        state.hidden = false
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(20))
        #expect(visibilityFields(in: host).first === field)
        #expect(field.isEnabled)
        #expect(state.text == "Kept!")
    }
    @Test func visibilityDoesNotOverrideNativeDisabledState() async throws {
        let state = VisibilityState()
        let host = NSHostingView(rootView: VisibilityScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 240, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(20))
        let fields = visibilityFields(in: host)
        try #require(fields.count == 2)
        let identities = fields.map(ObjectIdentifier.init)
        for (hidden, restricted) in [(false, true), (true, false), (false, true), (false, false)] {
            state.hidden = hidden; state.restricted = restricted
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
            host.layoutSubtreeIfNeeded()
            let current = visibilityFields(in: host)
            #expect(current.map(ObjectIdentifier.init) == identities)
            for field in current { #expect(field.isEnabled == (!hidden && !restricted)) }
        }
    }
}
#endif
