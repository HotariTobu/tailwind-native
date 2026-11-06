import SwiftUI
import Testing
import Observation
@testable import swiftui
#if os(macOS)
import AppKit

@MainActor @Observable private final class DeclarationInputState {
    var bright = true
    var visible = true
    var restricted = false
    var text = "Kept"
}
private struct DeclarationInputScene: View {
    @Bindable var state: DeclarationInputState
    let utility: Bool
    var body: some View {
        let original = TextField("Original", text: $state.text).textFieldStyle(.plain)
        Group {
            if utility {
                original.disabled(state.restricted).opacityPercent(50)
                    .variant(state.bright) { view, matches in view.opacityPercent(matches ? 100 : 25) }
                    .invisible(true)
                    .variant(state.visible) { view, matches in view.invisible(!matches) }
            } else {
                original.disabled(state.restricted).opacity(state.bright ? 1 : 0.25).opacity(state.visible ? 1 : 0)
                    .allowsHitTesting(state.visible).disabled(!state.visible)
                    .accessibilityHidden(true, isEnabled: !state.visible)
            }
        }.frame(width: 220, height: 60)
    }
}
@MainActor private func declarationFields(_ view: NSView) -> [NSTextField] {
    (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(declarationFields)
}
@MainActor private func declarationInputProof(utility: Bool) async throws -> String {
    let state = DeclarationInputState()
    let host = NSHostingView(rootView: DeclarationInputScene(state: state, utility: utility))
    let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 240, height: 80), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = host
    defer { window.close() }
    window.makeKeyAndOrderFront(nil)
    NSApplication.shared.activate()
    func settle() async throws {
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        host.layoutSubtreeIfNeeded()
    }
    try await settle()
    let field = try #require(declarationFields(host).first)
    try #require(field.isEnabled)
    try #require(window.makeFirstResponder(field))
    let editor = try #require(field.currentEditor() as? NSTextView)
    editor.setMarkedText("かな", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
    try #require(editor.hasMarkedText())
    let marked = editor.markedRange(), selection = editor.selectedRange(), originalText = editor.string
    for bright in [false, true, false, true] {
        state.bright = bright
        try await settle()
        try #require(declarationFields(host).first === field)
        try #require(field.currentEditor() === editor)
        try #require(editor.hasMarkedText())
        #expect(editor.markedRange() == marked && editor.selectedRange() == selection && editor.string == originalText)
    }
    editor.unmarkText()
    editor.insertText("済", replacementRange: NSRange(location: NSNotFound, length: 0))
    try await settle()
    let committed = state.text
    state.visible = false
    try await settle()
    try #require(!field.isEnabled && window.firstResponder !== editor)
    state.visible = true
    try await settle()
    try #require(declarationFields(host).first === field && field.isEnabled)
    state.restricted = true
    try await settle()
    try #require(!field.isEnabled)
    state.restricted = false
    try await settle()
    try #require(field.isEnabled)
    #expect(state.text == committed)
    return committed
}
extension NativeControlTests {
    @Test func declarationVariantsKeepOriginalNativeInputStateAndVisibilityFocusSemantics() async throws {
        try await withNativeApplication(testName: "declarationVariantsKeepOriginalNativeInputStateAndVisibilityFocusSemantics") {
            let native = try await declarationInputProof(utility: false)
            let utility = try await declarationInputProof(utility: true)
            #expect(utility == native)
        }
    }
}
#endif
