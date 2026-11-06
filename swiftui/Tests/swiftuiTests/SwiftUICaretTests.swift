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

@MainActor private final class InheritedCaretState: ObservableObject {
    @Published var values = [0: "First input", 1: "Second input", 2: "Inserted input"]
    @Published var ids = [0, 1]
    @Published var editor = "Original editor"
    @Published var parentActive = false
    @Published var childActive = false
    @Published var alternate = false
}
private struct InheritedCaretScene: View {
    @ObservedObject var state: InheritedCaretState
    private func field(_ id: Int) -> some View {
        TextField("", text: Binding(get: { state.values[id]! }, set: { state.values[id] = $0 }))
            .textFieldStyle(.plain).font(.system(size: 24))
    }
    var body: some View {
        VStack {
            ForEach(state.ids, id: \.self) { id in
                if id == 0 { field(id).caret(Color(.sRGB, red: 0, green: 0, blue: 1), state.childActive) }
                else { field(id) }
            }
            TextEditor(text: $state.editor).preflight().fieldSizingFixed().frame(height: 90)
        }.frame(width: 300, height: 240)
            .variant(state.alternate) { content, alternate in
                content.caret(Color(.sRGB, red: alternate ? 0 : 1, green: alternate ? 1 : 0, blue: 0), state.parentActive)
            }
    }
}
@MainActor private func requireCaretColor(_ editor: NSTextView, _ rgb: (CGFloat, CGFloat, CGFloat)) throws {
    let actual = try #require(editor.insertionPointColor.usingColorSpace(.sRGB))
    try #require(abs(actual.redComponent - rgb.0) < 0.001 && abs(actual.greenComponent - rgb.1) < 0.001 && abs(actual.blueComponent - rgb.2) < 0.001)
}
extension NativeControlTests {
    @Test func inheritedSwiftUICaretUsesNearestActiveDeclarationAcrossOriginalInputs() async throws {
        try await withNativeApplication(testName: "inheritedSwiftUICaretUsesNearestActiveDeclarationAcrossOriginalInputs") {
            let state = InheritedCaretState()
            let host = NSHostingView(rootView: InheritedCaretScene(state: state))
            let window = NSWindow(contentRect: CGRect(x: 100, y: 100, width: 320, height: 260), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            @MainActor func settle() async throws {
                host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded(); window.update()
            }
            try await settle()
            let fields = caretDescendants(host).compactMap { $0 as? NSTextField }
            let first = try #require(fields.first(where: { $0.stringValue == state.values[0] }))
            let second = try #require(fields.first(where: { $0.stringValue == state.values[1] }))
            let editor = try #require(caretDescendants(host).compactMap { $0 as? NSTextView }.first(where: { !$0.isFieldEditor }))
            try #require(window.makeFirstResponder(first)); try await settle()
            let shared = try #require(first.currentEditor() as? NSTextView)
            let firstBaseline = shared.insertionPointColor
            try #require(window.makeFirstResponder(second)); try await settle()
            try #require(second.currentEditor() === shared)
            let secondBaseline = shared.insertionPointColor
            let editorBaseline = editor.insertionPointColor
            let editorStorage = editor.textStorage
            for phase in 0..<5 {
                state.parentActive = phase != 2 && phase != 3
                state.childActive = phase == 1 || phase == 2 || phase == 4
                state.alternate = phase == 4
                try await settle()
                try #require(window.makeFirstResponder(first)); try await settle()
                try #require(first.currentEditor() === shared)
                if state.childActive { try requireCaretColor(shared, (0, 0, 1)) }
                else if state.parentActive { try requireCaretColor(shared, (1, 0, 0)) }
                else { try #require(shared.insertionPointColor == firstBaseline) }
                try #require(window.makeFirstResponder(second)); try await settle()
                try #require(second.currentEditor() === shared)
                if state.parentActive { try requireCaretColor(shared, state.alternate ? (0, 1, 0) : (1, 0, 0)) }
                else { try #require(shared.insertionPointColor == secondBaseline) }
                try #require(window.makeFirstResponder(editor)); try await settle()
                if state.parentActive { try requireCaretColor(editor, state.alternate ? (0, 1, 0) : (1, 0, 0)) }
                else { try #require(editor.insertionPointColor == editorBaseline) }
                try #require(editor.textStorage === editorStorage)
                try #require(caretDescendants(host).contains(where: { $0 === first }) && caretDescendants(host).contains(where: { $0 === second }))
            }
            try #require(window.makeFirstResponder(second)); try await settle()
            shared.setSelectedRange(NSRange(location: 2, length: 3))
            shared.setMarkedText("日本語", selectedRange: NSRange(location: 1, length: 1), replacementRange: shared.selectedRange())
            try #require(shared.hasMarkedText())
            let marked = shared.markedRange(), selection = shared.selectedRange(), value = shared.string
            let storage = shared.textStorage, accents = NSDictionary(dictionary: shared.selectedTextAttributes), ax = shared.accessibilitySelectedTextRange()
            for ids in [[1, 0], [1, 0, 2], [1, 2]] {
                state.ids = ids; try await settle()
                try #require(second.currentEditor() === shared && window.firstResponder === shared && shared.textStorage === storage)
                try #require(caretDescendants(host).contains(where: { $0 === second }))
                try #require(shared.hasMarkedText() && shared.markedRange() == marked && shared.selectedRange() == selection && shared.string == value)
                try #require(accents.isEqual(to: shared.selectedTextAttributes) && shared.accessibilitySelectedTextRange() == ax)
                try requireCaretColor(shared, (0, 1, 0))
            }
            try #require(!caretDescendants(host).contains(where: { $0 === first }))
            shared.unmarkText()
            let inserted = try #require(caretDescendants(host).compactMap { $0 as? NSTextField }.first(where: { $0.stringValue == state.values[2] }))
            try #require(window.makeFirstResponder(inserted)); try await settle()
            try #require(inserted.currentEditor() === shared)
            try requireCaretColor(shared, (0, 1, 0))
            state.parentActive = false; try await settle()
            try #require(window.makeFirstResponder(second)); try await settle()
            try #require(second.currentEditor() === shared && shared.insertionPointColor == secondBaseline)
            try #require(editor.insertionPointColor == editorBaseline && editor.textStorage === editorStorage)
        }
    }
}

@MainActor private final class CaretEligibilityState: ObservableObject {
    let label = NSTextField(labelWithString: "Public native label")
    @Published var field = "Styled field"
    @Published var baselineField = "Baseline field"
    @Published var editor = "Styled editor"
    @Published var baselineEditor = "Baseline editor"
    @Published var active = false
    @Published var disabled = false
}
private struct NativeCaretLabel: NSViewRepresentable {
    let label: NSTextField
    func makeNSView(context: Context) -> NSTextField { label }
    func updateNSView(_ view: NSTextField, context: Context) {}
}
private struct CaretEligibilityScene: View {
    @ObservedObject var state: CaretEligibilityState
    var body: some View {
        VStack {
            VStack {
                NativeCaretLabel(label: state.label).frame(height: 20)
                TextField("", text: $state.field).textFieldStyle(.plain).disabled(state.disabled)
                TextEditor(text: $state.editor).disabled(state.disabled).frame(height: 50)
            }.caret(Color(.sRGB, red: 1, green: 0, blue: 0), state.active)
            TextField("", text: $state.baselineField).textFieldStyle(.plain).disabled(state.disabled)
            TextEditor(text: $state.baselineEditor).disabled(state.disabled).frame(height: 50)
        }.font(.system(size: 24)).frame(width: 300, height: 260)
    }
}
extension NativeControlTests {
    @Test func swiftUICaretIgnoresLabelsAndFollowsNativeDisabledInputState() async throws {
        try await withNativeApplication(testName: "swiftUICaretIgnoresLabelsAndFollowsNativeDisabledInputState") {
            let state = CaretEligibilityState()
            let host = NSHostingView(rootView: CaretEligibilityScene(state: state))
            let window = NSWindow(contentRect: CGRect(x: 100, y: 100, width: 320, height: 280), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            @MainActor func settle() async throws {
                host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(80)); host.layoutSubtreeIfNeeded(); window.update()
            }
            try await settle()
            let fields = caretDescendants(host).compactMap { $0 as? NSTextField }
            let field = try #require(fields.first(where: { $0.stringValue == state.field }))
            let baseline = try #require(fields.first(where: { $0.stringValue == state.baselineField }))
            let editors = caretDescendants(host).compactMap { $0 as? NSTextView }.filter { !$0.isFieldEditor }
            let editor = try #require(editors.first(where: { $0.string == state.editor }))
            let baselineEditor = try #require(editors.first(where: { $0.string == state.baselineEditor }))
            try #require(!state.label.isEditable && !state.label.isSelectable)
            let labelValue = NSAttributedString(attributedString: state.label.attributedStringValue)
            let labelFont = state.label.font, labelColor = state.label.textColor, labelFrame = state.label.frame
            let fieldSize = field.frame.size, editorSize = editor.frame.size, editorStorage = editor.textStorage
            let originalEditorColor = editor.insertionPointColor, baselineEditorColor = baselineEditor.insertionPointColor
            try #require(window.makeFirstResponder(field)); try await settle()
            let shared = try #require(field.currentEditor() as? NSTextView)
            let original = shared.insertionPointColor
            state.active = true; try await settle()
            try requireCaretColor(shared, (1, 0, 0)); try requireCaretColor(editor, (1, 0, 0))
            try #require(baselineEditor.insertionPointColor == baselineEditorColor)
            try #require(window.makeFirstResponder(baseline)); try await settle()
            try #require(baseline.currentEditor() === shared && shared.insertionPointColor == original)
            state.disabled = true; try await settle()
            try #require(!field.isEnabled && !baseline.isEnabled)
            try #require(field.isEditable == baseline.isEditable && editor.isEditable == baselineEditor.isEditable)
            try #require(field.isSelectable == baseline.isSelectable && editor.isSelectable == baselineEditor.isSelectable)
            state.disabled = false; try await settle()
            try #require(field.isEnabled && baseline.isEnabled && field.isEditable == baseline.isEditable)
            try #require(editor.isEditable == baselineEditor.isEditable)
            try #require(caretDescendants(host).contains(where: { $0 === field }) && caretDescendants(host).contains(where: { $0 === editor }))
            try #require(window.makeFirstResponder(field)); try await settle()
            try #require(field.currentEditor() === shared)
            try requireCaretColor(shared, (1, 0, 0)); try requireCaretColor(editor, (1, 0, 0))
            shared.setSelectedRange(NSRange(location: 1, length: 2))
            shared.setMarkedText("日本語", selectedRange: NSRange(location: 1, length: 1), replacementRange: shared.selectedRange())
            try #require(shared.hasMarkedText())
            let marked = shared.markedRange(), selection = shared.selectedRange(), text = shared.string
            let attributes = NSDictionary(dictionary: shared.selectedTextAttributes), ax = shared.accessibilitySelectedTextRange()
            for active in [false, true, false] {
                state.active = active; try await settle()
                try #require(field.currentEditor() === shared && window.firstResponder === shared)
                try #require(shared.hasMarkedText() && shared.markedRange() == marked && shared.selectedRange() == selection && shared.string == text)
                try #require(attributes.isEqual(to: shared.selectedTextAttributes) && shared.accessibilitySelectedTextRange() == ax)
                if active { try requireCaretColor(shared, (1, 0, 0)) }
                else { try #require(shared.insertionPointColor == original) }
            }
            try #require(field.frame.size == fieldSize && editor.frame.size == editorSize && editor.textStorage === editorStorage)
            try #require(state.label.attributedStringValue.isEqual(to: labelValue) && state.label.font == labelFont && state.label.textColor == labelColor && state.label.frame == labelFrame)
            try #require(!state.label.isEditable && !state.label.isSelectable && state.label.currentEditor() == nil)
            try #require(editor.insertionPointColor == originalEditorColor && baselineEditor.insertionPointColor == baselineEditorColor)
        }
    }
}
#endif
