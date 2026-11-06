import SwiftUI
import Testing
import Observation
@testable import swiftui
#if os(macOS)
import AppKit
import ApplicationServices

@MainActor @Observable private final class DeclarationInputState {
    var bright = true
    var visible = true
    var restricted = false
    var text = "Kept"
}
private struct DeclarationInputScene: View {
    @Bindable var state: DeclarationInputState
    let utility: Bool
    var outerVariant = false
    var body: some View {
        let original = TextField("Original", text: $state.text).textFieldStyle(.plain).accessibilityIdentifier("visual-declaration-original")
        Group {
            if utility {
                if outerVariant {
                    original.disabled(state.restricted).opacityPercent(50)
                        .dark { view, _ in view.opacityPercent(50) }
                        .opacityPercent(state.bright ? 100 : 25)
                        .invisible(true).dark { view, _ in view.invisible(true) }
                        .invisible(!state.visible)
                } else {
                original.disabled(state.restricted).opacityPercent(50)
                    .variant(state.bright) { view, matches in view.opacityPercent(matches ? 100 : 25) }
                    .invisible(true)
                    .variant(state.visible) { view, matches in view.invisible(!matches) }
                }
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
nonisolated private func declarationAXOriginalCount(_ pid: Int32) -> (status: Int32, count: Int) {
    let application = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(application, 1)
    var windows: CFTypeRef?
    let status = AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &windows)
    guard status == .success else { return (status.rawValue, 0) }
    var count = 0
    func visit(_ node: AXUIElement, depth: Int) {
        guard depth < 20 else { return }
        var identifier: CFTypeRef?
        if AXUIElementCopyAttributeValue(node, kAXIdentifierAttribute as CFString, &identifier) == .success,
           identifier as? String == "visual-declaration-original" { count += 1 }
        var children: CFTypeRef?
        if AXUIElementCopyAttributeValue(node, kAXChildrenAttribute as CFString, &children) == .success {
            for child in children as? [AXUIElement] ?? [] { visit(child, depth: depth + 1) }
        }
    }
    for window in windows as? [AXUIElement] ?? [] { visit(window, depth: 0) }
    return (status.rawValue, count)
}
@MainActor private func declarationInputProof(utility: Bool, outerVariant: Bool = false) async throws -> String {
    let state = DeclarationInputState()
    let host = NSHostingView(rootView: DeclarationInputScene(state: state, utility: utility, outerVariant: outerVariant))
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
    let pid = ProcessInfo.processInfo.processIdentifier
    func requireAX(_ count: Int) async throws {
        let snapshot = await Task.detached { declarationAXOriginalCount(pid) }.value
        try #require(snapshot.status == 0)
        try #require(snapshot.count == count)
    }
    try await requireAX(1)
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
    try await requireAX(0)
    state.visible = true
    try await settle()
    try #require(declarationFields(host).first === field && field.isEnabled)
    try await requireAX(1)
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
    @Test func outerDeclarationVariantsKeepOriginalNativeInputAndTransformState() async throws {
        try await withNativeApplication(testName: "outerDeclarationVariantsKeepOriginalNativeInputAndTransformState") {
            let native = try await declarationInputProof(utility: false)
            let utility = try await declarationInputProof(utility: true, outerVariant: true)
            #expect(utility == native)
        }
    }
}
#endif
