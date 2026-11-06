import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit
import Combine

@MainActor private final class CornerInputState: ObservableObject {
    @Published var radius = 0.0
    @Published var text = "Kept"
    var producers = 0
    var appearances = 0
}
@MainActor private final class CornerInputProducer: ObservableObject {
    init(state: CornerInputState) { state.producers += 1 }
}
@MainActor private struct CornerOverlayField: View {
    @ObservedObject var state: CornerInputState
    @StateObject private var producer: CornerInputProducer
    init(state: CornerInputState) {
        self.state = state
        _producer = StateObject(wrappedValue: CornerInputProducer(state: state))
    }
    var body: some View {
        let _ = producer
        TextField("Overlay", text: $state.text).textFieldStyle(.plain)
            .frame(width: 160, height: 28).accessibilityIdentifier("rounded-overlay-field")
            .onAppear { state.appearances += 1 }
    }
}
@MainActor private struct CornerInputScene: View {
    @ObservedObject var state: CornerInputState
    let utility: Bool
    var body: some View {
        Group {
            if utility {
                Color.black.frame(width: 80, height: 60).padding(4)
                    .overlay { CornerOverlayField(state: state) }.w(30).h(20).rounded(state.radius)
            } else {
                Color.black.clipShape(RoundedRectangle(cornerRadius: state.radius, style: .circular))
                    .frame(width: 80, height: 60).padding(4)
                    .overlay { CornerOverlayField(state: state) }.w(30).h(20)
            }
        }.frame(width: 280, height: 140)
    }
}
private func roundedFields(_ view: NSView) -> [NSTextField] {
    if let field = view as? NSTextField, field.isEditable { return [field] }
    return view.subviews.flatMap(roundedFields)
}

@MainActor struct RoundedProjectionInputTests {
    @Test func cornerPaintProjectionKeepsOriginalOverlayFieldAndInputContext() async throws {
        try await withNativeApplication(testName: "cornerPaintProjectionKeepsOriginalOverlayFieldAndInputContext") {
            var nativeFrame: CGRect?
            for utility in [false, true] {
                let state = CornerInputState()
                let host = NSHostingView(rootView: CornerInputScene(state: state, utility: utility))
                let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 280, height: 140),
                    styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = host
                window.makeKeyAndOrderFront(nil)
                defer { window.close() }
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(30))
                let field = try #require(roundedFields(host).first)
                let frame = field.convert(field.bounds, to: nil)
                if let expected = nativeFrame { try #require(frame == expected) } else { nativeFrame = frame }
                try #require(window.makeFirstResponder(field))
                let editor = try #require(field.currentEditor() as? NSTextView)
                let context = try #require(editor.inputContext)
                editor.setSelectedRange(NSRange(location: 1, length: 2))
                editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0),
                    replacementRange: NSRange(location: NSNotFound, length: 0))
                try #require(editor.string == "K仮t")
                let selected = editor.selectedRange()
                let marked = editor.markedRange()
                for radius in [0.0, 30.0, 8.0, 0.0, 20.0] {
                    state.radius = radius
                    host.layoutSubtreeIfNeeded()
                    try await Task.sleep(for: .milliseconds(20))
                    host.layoutSubtreeIfNeeded()
                    try #require(roundedFields(host).first === field)
                    try #require(window.firstResponder === editor)
                    try #require(editor.inputContext === context)
                    try #require(editor.selectedRange() == selected && editor.markedRange() == marked)
                    try #require(editor.string == "K仮t" && editor.hasMarkedText())
                    try #require(state.producers == 1 && state.appearances == 1)
                    try #require(field.convert(field.bounds, to: nil) == frame)
                    try #require(field.accessibilityRole() == .textField)
                    try #require(field.accessibilityIdentifier() == "rounded-overlay-field")
                }
                editor.insertText("確定", replacementRange: NSRange(location: NSNotFound, length: 0))
                try await Task.sleep(for: .milliseconds(20))
                try #require(state.text == "K確定t" && field.stringValue == state.text)
                try #require(field.accessibilityValue() as? String == state.text)
                try #require(roundedFields(host).first === field && state.producers == 1)
            }
        }
    }
}
#endif
