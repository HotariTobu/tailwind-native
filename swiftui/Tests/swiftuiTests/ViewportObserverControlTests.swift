import SwiftUI
import Testing
import Observation
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor @Observable private final class ViewportObserverControlState {
    var viewportWidth: CGFloat = 200
    var allocation: CGFloat = 48
    var size = CGSize.zero
    var viewportReference: CGFloat = 0
    var text = "Kept"
    var identities: [UUID] = []
    var transitions: [(CGSize, CGSize)] = []
}
private struct ViewportObserverLocalField: View {
    let state: ViewportObserverControlState
    @State private var text = "Kept"
    @State private var identity = UUID()
    var body: some View {
        TextField("Viewport field", text: $text).textFieldStyle(.plain)
            .onAppear { state.identities.append(identity) }
            .onChange(of: text, initial: true) { _, text in state.text = text }
    }
}
private struct ViewportObserverControlScene: View {
    let state: ViewportObserverControlState
    private var field: some View {
        ViewportObserverLocalField(state: state).wViewport(0.5).h(8)
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { old, new in
                state.size = new
                state.transitions.append((old, new))
            }
    }
    var body: some View {
        VStack(spacing: 0) {
            TWFlex(items: .start) { field }.frame(width: state.allocation, height: 40)
            Color.clear.wViewport(0.5).h(1)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { state.viewportReference = $0 }
        }.frame(width: state.viewportWidth, height: 100).queryViewport()
    }
}
@MainActor private func viewportObserverFields(_ view: NSView) -> [NSTextField] {
    (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(viewportObserverFields)
}
extension NativeControlTests {
    @Test func outerNativeViewportObserverKeepsTheFieldLocalStateFocusSelectionAndComposition() async throws {
        let state = ViewportObserverControlState()
        let host = NSHostingView(rootView: ViewportObserverControlScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 500, height: 200),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        for _ in 0..<40 {
            host.layoutSubtreeIfNeeded()
            if state.size == CGSize(width: 48, height: 32), state.viewportReference == 100 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(state.size == CGSize(width: 48, height: 32))
        #expect(state.viewportReference == 100)
        let field = try #require(viewportObserverFields(host).first)
        let identity = try #require(state.identities.first)
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
        let viewports: [(CGFloat, CGFloat)] = [(320, 64), (100, 32), (200, 48)]
        for (width, allocation) in viewports {
            let expectedReference = width * 0.5
            state.viewportWidth = width; state.allocation = allocation
            for _ in 0..<40 {
                host.layoutSubtreeIfNeeded()
                if state.size == CGSize(width: allocation, height: 32), state.viewportReference == expectedReference { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(state.size == CGSize(width: allocation, height: 32))
            #expect(state.viewportReference == expectedReference)
            #expect(Double(state.viewportReference).bitPattern == Double(expectedReference).bitPattern)
            #expect(viewportObserverFields(host).first === field)
            #expect(field.currentEditor() === editor)
            #expect(window.firstResponder === editor)
            #expect(editor.markedRange() == marked)
            #expect(editor.selectedRange() == selected)
            #expect(editor.string == text)
            #expect(state.identities.allSatisfy { $0 == identity })
        }
        #expect(state.transitions.contains { $0.0 == CGSize(width: 48, height: 32) && $0.1 == CGSize(width: 64, height: 32) })
        editor.insertText("XX", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.text == "KXXt")
    }
}
#endif
