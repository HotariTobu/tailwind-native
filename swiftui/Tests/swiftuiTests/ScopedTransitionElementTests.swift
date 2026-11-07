#if os(macOS)
import SwiftUI
import AppKit
import Combine
import Testing
@testable import swiftui

@MainActor private final class ElementAnimationTrace {
    var stateObjects = 0
    var appearances = 0
    var identities: Set<UUID> = []
    var model: ElementAnimationModel?
    var focused = false
}
@MainActor private final class ElementAnimationModel: ObservableObject {
    @Published var text = "Original transition input"
    init(_ trace: ElementAnimationTrace) { trace.stateObjects += 1 }
}
@MainActor private final class ElementAnimationPhase: ObservableObject {
    @Published var enabled = false
}
private struct ElementAnimationOriginalInput: View {
    let trace: ElementAnimationTrace
    @StateObject private var model: ElementAnimationModel
    @State private var identity = UUID()
    @FocusState private var focused: Bool
    init(trace: ElementAnimationTrace) {
        self.trace = trace; _model = StateObject(wrappedValue: ElementAnimationModel(trace))
    }
    var body: some View {
        HStack(spacing: 0) {
            TextField("", text: $model.text).textFieldStyle(.plain).frame(width: 120).focused($focused)
            Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 80)
        }.frame(width: 200, height: 40).background(Color(.sRGB, red: 1, green: 0, blue: 0))
            .onAppear { trace.appearances += 1; trace.identities.insert(identity); trace.model = model }
            .onChange(of: focused, initial: true) { _, value in trace.focused = value }
    }
}
private enum ElementAnimationMode: String, CaseIterable { case native, scopedTransition, compoundScopedTransition }
private struct ElementAnimationScene: View {
    @ObservedObject var phase: ElementAnimationPhase
    let trace: ElementAnimationTrace
    let mode: ElementAnimationMode
    private var input: some View { ElementAnimationOriginalInput(trace: trace).w(50).h(10) }
    var body: some View {
        switch mode {
        case .native:
            ElementAnimationOriginalInput(trace: trace).frame(width: 200, height: 40)
        case .scopedTransition:
            input.transition(duration: 80, enabled: phase.enabled) { original in original.p(4) }.p(0)
        case .compoundScopedTransition:
            input.transition(duration: 80, enabled: phase.enabled) { $0.p(4) }
                .p(2).opacity(1).px(0).py(0)
        }
    }
}
@MainActor private func assertScopedTransitionElementProjection() async throws {
    @MainActor func fields(_ view: NSView) -> [NSTextField] {
        (view as? NSTextField).map { $0.isEditable ? [$0] : [] } ?? view.subviews.flatMap(fields)
    }
    for mode in ElementAnimationMode.allCases {
        let phase = ElementAnimationPhase(), trace = ElementAnimationTrace()
        let host = NSHostingView(rootView: ElementAnimationScene(phase: phase, trace: trace, mode: mode))
        let window = NSWindow(contentRect: CGRect(x: 90, y: 90, width: 200, height: 40),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        defer { window.close() }
        @MainActor func settle() async throws {
            host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(80))
            host.layoutSubtreeIfNeeded(); window.update()
        }
        try await settle()
        for _ in 0..<20 {
            if NSApp.isActive && window.isKeyWindow { break }
            try await Task.sleep(for: .milliseconds(40))
        }
        print("ANIMATION_NATIVE_WINDOW", mode.rawValue, "active", NSApp.isActive, "key", window.isKeyWindow)
        try #require(NSApp.isActive && window.isKeyWindow)
        let found = fields(host)
        try #require(found.count == 1 && trace.stateObjects == 1 && trace.appearances == 1)
        let field = try #require(found.first), model = try #require(trace.model)
        try #require(window.makeFirstResponder(field)); try await settle()
        let editor = try #require(field.currentEditor() as? NSTextView), storage = try #require(editor.textStorage)
        let inputContext = try #require(editor.inputContext)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("日本語", selectedRange: NSRange(location: 1, length: 1), replacementRange: editor.selectedRange())
        try #require(editor.hasMarkedText() && trace.focused)
        let text = editor.string, selected = editor.selectedRange(), marked = editor.markedRange()
        let role = try #require(editor.accessibilityRole()), ax = editor.accessibilitySelectedTextRange()
        for step in 0..<6 {
            phase.enabled = step != 0 && step != 5
            try await settle()
            print("ANIMATION_NATIVE_PHASE", mode.rawValue, step, "enabled", phase.enabled)
            let size = host.fittingSize
            print("ANIMATION_NATIVE_SIZE", mode.rawValue, step, size)
            try #require(size == CGSize(width: 200, height: 40))
            let currentFields = fields(host)
            print("ANIMATION_NATIVE_IDENTITY", mode.rawValue, step,
                "states", trace.stateObjects, "appear", trace.appearances, "uuids", trace.identities.count,
                "sameModel", trace.model === model, "fields", currentFields.count,
                "sameField", currentFields.first === field)
            try #require(trace.stateObjects == 1 && trace.appearances == 1 && trace.identities.count == 1)
            try #require(trace.model === model && currentFields.count == 1 && currentFields.first === field)
            try #require(field.currentEditor() === editor && editor.textStorage === storage && window.firstResponder === editor)
            try #require(editor.inputContext === inputContext)
            try #require(trace.focused && editor.hasMarkedText() && editor.string == text)
            try #require(editor.selectedRange() == selected && editor.markedRange() == marked)
            try #require(editor.accessibilityRole() == role && editor.accessibilitySelectedTextRange() == ax)
        }
    }
}

extension NativeControlTests {
    @Test func scopedTransitionPlaceholderPreservesLateElementGeometryAndOriginalNativeInput() async throws {
        try await withNativeApplication(testName: "scopedTransitionPlaceholderPreservesLateElementGeometryAndOriginalNativeInput") {
            try await assertScopedTransitionElementProjection()
        }
    }
}
#endif
