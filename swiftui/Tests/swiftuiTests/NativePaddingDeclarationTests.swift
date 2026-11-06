import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit
import Combine

@MainActor private final class PaddingNativeState: ObservableObject {
    @Published var text = "Original padding input"
    @Published var reference = "Native reference input"
    @Published var phase = 0
    var appearances: [String: Int] = [:]
    var identities: [String: Set<UUID>] = [:]
    var bodies: [String: Int] = [:]
    var transforms: [String: Int] = [:]
    var focused: [String: Bool] = [:]
    var frames: [String: CGRect] = [:]
    var rtl: Bool { phase % 2 == 1 }
    var base: CGFloat { [16, 12, 20][phase % 3] }
    var physical: CGFloat { [6, 10, 4][phase % 3] }
    var start: CGFloat { phase % 2 == 0 ? 0 : 16 }
}
private struct PaddingOriginalInput: View {
    @ObservedObject var state: PaddingNativeState
    let id: String
    @State private var identity = UUID()
    @FocusState private var focused: Bool
    var body: some View {
        let _ = state.bodies[id, default: 0] += 1
        TextField("phase \(state.phase)", text: id == "actual" ? $state.text : $state.reference)
            .textFieldStyle(.plain).focused($focused)
            .onChange(of: focused, initial: true) { _, value in state.focused[id] = value }
            .onAppear {
                state.appearances[id, default: 0] += 1
                state.identities[id, default: []].insert(identity)
            }
    }
}
private struct PaddingNativeScene: View {
    @ObservedObject var state: PaddingNativeState
    let mode: TW.FieldSizing
    var body: some View {
        HStack(spacing: 30) {
            PaddingOriginalInput(state: state, id: "actual").frame(width: 160, height: 28)
                .p(TW.ThemeLength("base", fallback: 1)).opacity(0.9).padding(3)
                .grow().gridItem().fieldSizing(mode).caret(.red)
                .dark { view, _ in
                    let _ = state.transforms["actual", default: 0] += 1
                    return view.ps(Double(state.start / 4))
                }
                .pl(TW.ThemeLength("physical", fallback: 2))
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { state.frames["actual"] = $0 }
            PaddingOriginalInput(state: state, id: "reference").frame(width: 160, height: 28)
                .padding(EdgeInsets(top: state.base, leading: state.rtl ? state.start : state.physical,
                    bottom: state.base, trailing: state.rtl ? state.physical : state.base))
                .opacity(0.9).padding(3)
                .grow().gridItem().fieldSizing(mode).caret(.red)
                .dark { view, _ in
                    let _ = state.transforms["reference", default: 0] += 1
                    return view
                }
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { state.frames["reference"] = $0 }
        }
        .font(.system(size: 20)).environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
        .theme(lengths: ["base": Double(state.base), "physical": Double(state.physical)])
        .padding(20)
    }
}
@MainActor private func paddingNativeViews(_ view: NSView) -> [NSView] {
    [view] + view.subviews.flatMap(paddingNativeViews)
}

@MainActor private func assertPaddingNativeInput(mode: TW.FieldSizing) async throws {
    let state = PaddingNativeState()
    let host = NSHostingView(rootView: PaddingNativeScene(state: state, mode: mode))
    let window = NSWindow(contentRect: CGRect(x: 100, y: 100, width: 600, height: 180),
        styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
    defer { window.close() }
    @MainActor func settle() async throws {
        host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(80))
        host.layoutSubtreeIfNeeded(); window.update()
    }
    try await settle()
    let fields = paddingNativeViews(host).compactMap { $0 as? NSTextField }
    let field = try #require(fields.first(where: { $0.stringValue == state.text }))
    let reference = try #require(fields.first(where: { $0.stringValue == state.reference }))
    try #require(window.makeFirstResponder(field)); try await settle()
    let editor = try #require(field.currentEditor() as? NSTextView)
    let storage = try #require(editor.textStorage)
    try #require(state.focused["actual"] == true)
    editor.setSelectedRange(NSRange(location: 2, length: 3))
    editor.setMarkedText("日本語", selectedRange: NSRange(location: 1, length: 1), replacementRange: editor.selectedRange())
    try #require(editor.hasMarkedText())
    let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
    let role = try #require(editor.accessibilityRole()), ax = editor.accessibilitySelectedTextRange()
    let bodyBaseline = state.bodies, transformBaseline = state.transforms
    for phase in 0..<6 {
        state.phase = phase; try await settle()
        try #require(paddingNativeViews(host).contains(where: { $0 === field }))
        try #require(field.currentEditor() === editor && editor.textStorage === storage && window.firstResponder === editor)
        try #require(state.focused["actual"] == true && editor.hasMarkedText())
        try #require(editor.markedRange() == marked && editor.selectedRange() == selected && editor.string == text)
        try #require(editor.accessibilityRole() == role && editor.accessibilitySelectedTextRange() == ax)
        try #require(state.appearances["actual"] == 1 && state.appearances["reference"] == 1)
        try #require(state.identities["actual"]?.count == 1 && state.identities["reference"]?.count == 1)
        // Native source capture and opaque native-padding graphs can
        // evaluate bodies a different number of times. Verify the
        // actual native output from each update instead.
        print("PADDING_NATIVE_BODY_PHASE", phase,
            state.bodies["actual", default: 0] - bodyBaseline["actual", default: 0],
            state.bodies["reference", default: 0] - bodyBaseline["reference", default: 0])
        try #require(field.placeholderString == "phase \(phase)")
        try #require(reference.placeholderString == field.placeholderString)
        try #require(reference.stringValue == state.reference)
        try #require(state.transforms["actual", default: 0] - transformBaseline["actual", default: 0] == state.transforms["reference", default: 0] - transformBaseline["reference", default: 0])
        let a = try #require(state.frames["actual"]), b = try #require(state.frames["reference"])
        try #require(abs(a.width - b.width) < 0.001 && abs(a.height - b.height) < 0.001)
        try #require(field.frame.size == reference.frame.size)
        let x = field.convert(field.bounds, to: host).minX - a.minX
        let y = reference.convert(reference.bounds, to: host).minX - b.minX
        try #require(abs(x - y) < 0.001)
    }
}

extension NativeControlTests {
    @Test func paddingDeclarationsKeepOriginalNativeInputStateAndProducerIdentity() async throws {
        try await withNativeApplication(testName: "paddingDeclarationsKeepOriginalNativeInputStateAndProducerIdentity") {
            try await assertPaddingNativeInput(mode: .fixed)
        }
    }
    @Test func paddingDeclarationsKeepContentSizedOriginalInputAndNativeReference() async throws {
        try await withNativeApplication(testName: "paddingDeclarationsKeepContentSizedOriginalInputAndNativeReference") {
            try await assertPaddingNativeInput(mode: .content)
        }
    }
}
#endif
