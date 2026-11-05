#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import swiftui

@MainActor private final class SwiftUICaretState: ObservableObject {
    @Published var text = "Original input"
    @Published var peer = "Unstyled peer"
    @Published var active = false
    @Published var alternate = false
}
private struct SwiftUICaretScene: View {
    @ObservedObject var state: SwiftUICaretState
    let editor: Bool
    var body: some View {
        VStack {
            if editor {
                TextEditor(text: $state.text).font(.system(size: 24))
                    .variant(state.alternate) { view, alternate in view.caret(Color(.sRGB, red: alternate ? 0 : 1, green: 0, blue: alternate ? 1 : 0), state.active) }
                    .frame(width: 260, height: 100)
            } else {
                TextField("", text: $state.text).textFieldStyle(.plain).font(.system(size: 24))
                    .variant(state.alternate) { view, alternate in view.caret(Color(.sRGB, red: alternate ? 0 : 1, green: 0, blue: alternate ? 1 : 0), state.active) }
            }
            TextField("", text: $state.peer).textFieldStyle(.plain)
        }.frame(width: 280, height: 160)
    }
}
@MainActor private func caretDescendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(caretDescendants) }

@MainActor private func checkSwiftUICaret(editorMode: Bool) async throws {
    let state = SwiftUICaretState()
    let host = NSHostingView(rootView: SwiftUICaretScene(state: state, editor: editorMode))
    let window = NSWindow(contentRect: CGRect(x: 100, y: 100, width: 280, height: 160), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    window.makeKeyAndOrderFront(nil)
    defer { window.close() }
    @MainActor func settle() async throws {
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(70))
        host.layoutSubtreeIfNeeded(); window.update()
    }
    try await settle()
    let fields = caretDescendants(host).compactMap { $0 as? NSTextField }
    let peer = try #require(fields.first(where: { $0.stringValue == state.peer }))
    try #require(window.makeFirstResponder(peer)); window.update()
    let peerBaseline = try #require(peer.currentEditor() as? NSTextView).insertionPointColor
    let field = editorMode ? nil : fields.first(where: { $0.stringValue == state.text })
    let native: NSTextView
    if let field {
        try #require(window.makeFirstResponder(field))
        native = try #require(field.currentEditor() as? NSTextView)
    } else {
        native = try #require(caretDescendants(host).compactMap { $0 as? NSTextView }.first(where: { !$0.isFieldEditor }))
        try #require(window.makeFirstResponder(native))
    }
    try await settle()
    let original = native.insertionPointColor
    let attributes = NSDictionary(dictionary: native.selectedTextAttributes)
    let storage = try #require(native.textStorage)
    let role = native.accessibilityRole()
    native.setSelectedRange(NSRange(location: 2, length: 3))
    native.setMarkedText("日本語", selectedRange: NSRange(location: 1, length: 1), replacementRange: native.selectedRange())
    try #require(native.hasMarkedText())
    let marked = native.markedRange(), selected = native.selectedRange(), text = native.string
    let axRange = native.accessibilitySelectedTextRange()
    for (active, alternate) in [(true, false), (true, true), (false, true), (true, false), (false, false)] {
        state.active = active; state.alternate = alternate
        try await settle()
        let actual = try #require(native.insertionPointColor.usingColorSpace(.sRGB))
        if active {
            try #require(abs(actual.redComponent - (alternate ? 0 : 1)) < 0.001)
            try #require(abs(actual.blueComponent - (alternate ? 1 : 0)) < 0.001)
            try #require(abs(actual.greenComponent) < 0.001)
        } else { try #require(native.insertionPointColor == original) }
        try #require(native.textStorage === storage && window.firstResponder === native)
        try #require(native.hasMarkedText() && native.markedRange() == marked)
        try #require(native.selectedRange() == selected && native.string == text)
        try #require(attributes.isEqual(to: native.selectedTextAttributes))
        try #require(native.accessibilityRole() == role && native.accessibilitySelectedTextRange() == axRange)
        if let field { try #require(field.currentEditor() === native) }
    }
    native.unmarkText()
    state.active = true; state.alternate = false
    try await settle()
    let committed = native.string
    try #require(window.makeFirstResponder(peer))
    try await settle()
    let peerEditor = try #require(peer.currentEditor() as? NSTextView)
    try #require(peerEditor.insertionPointColor == peerBaseline)
    if field != nil { try #require(peerEditor === native, "Standard fields must keep the original shared editor") }
    if let field { try #require(window.makeFirstResponder(field)) }
    else { try #require(window.makeFirstResponder(native)) }
    try await settle()
    if let field { try #require(field.currentEditor() === native) }
    try #require(native.string == committed && native.textStorage === storage && window.firstResponder === native)
    try #require(attributes.isEqual(to: native.selectedTextAttributes))
    let focusedColor = try #require(native.insertionPointColor.usingColorSpace(.sRGB))
    try #require(abs(focusedColor.redComponent - 1) < 0.001 && abs(focusedColor.greenComponent) < 0.001 && abs(focusedColor.blueComponent) < 0.001)
    state.active = false
    try await settle()
    try #require(native.insertionPointColor == original)

}

extension NativeControlTests {
    @Test func swiftUICaretFieldPreservesOriginalInputCompositionAndSelectionAccents() async throws {
        try await withNativeApplication(testName: "swiftUICaretFieldPreservesOriginalInputCompositionAndSelectionAccents") {
            try await checkSwiftUICaret(editorMode: false)
        }
    }
    @Test func swiftUICaretEditorPreservesOriginalInputCompositionAndSelectionAccents() async throws {
        try await withNativeApplication(testName: "swiftUICaretEditorPreservesOriginalInputCompositionAndSelectionAccents") {
            try await checkSwiftUICaret(editorMode: true)
        }
    }
}
#endif
