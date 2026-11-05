import SwiftUI
import Testing
@testable import swiftui
#if os(macOS)
import AppKit

@MainActor private final class EditorContextEntry: ObservableObject {
    @Published var text: String
    init(_ text: String) { self.text = text }
}
@MainActor private final class EditorContextState: ObservableObject {
    let entries = ["first": EditorContextEntry("Kott"), "peer": EditorContextEntry("Sott")]
    @Published var order = ["first", "peer"]
    @Published var changed = false
    @Published var large = false
    var contexts: [String: TWNativeTextEditorContext] = [:]
}
private struct EditorContextSnapshot: NSViewRepresentable {
    let id: String
    let state: EditorContextState
    @Environment(\.twNativeTextEditorContext) private var editorContext
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) { state.contexts[id] = editorContext }
}
private struct EditorContextBox<Content: View>: View {
    let id: String
    let state: EditorContextState
    let content: Content
    init(id: String, state: EditorContextState, @ViewBuilder content: () -> Content) {
        self.id = id; self.state = state; self.content = content()
    }
    var body: some View {
        TWNativeTextEditorContextScope {
            content.background(EditorContextSnapshot(id: id, state: state))
        }
    }
}
private struct EditorContextRow: View {
    @ObservedObject var entry: EditorContextEntry
    let changed: Bool
    var body: some View {
        TextEditor(text: $entry.text)
            .preflight().font(.system(size: changed ? 24 : 20))
            .foregroundStyle(changed ? Color.blue : .red)
    }
}
private struct EditorContextScene: View {
    @ObservedObject var state: EditorContextState
    var body: some View {
        ZStack {
            ForEach(state.order, id: \.self) { id in
                EditorContextBox(id: "\(id)-outer", state: state) {
                    EditorContextBox(id: "\(id)-inner", state: state) {
                        EditorContextRow(entry: state.entries[id]!, changed: state.changed)
                    }
                }
            }
        }.frame(width: 240, height: 140)
            .environment(\.dynamicTypeSize, state.large ? .accessibility3 : .large)
    }
}
extension NativeControlTests {
    @Test func nestedNativeEditorFeaturesShareOneContextAndPreserveOriginalControl() async throws {
        _ = NSApplication.shared
        let state = EditorContextState()
        let host = NSHostingView(rootView: EditorContextScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 240, height: 140)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        func settle() async throws {
            for _ in 0..<5 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
        }
        @MainActor func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        try await settle()
        let firstContext = try #require(state.contexts["first-outer"])
        let peerContext = try #require(state.contexts["peer-outer"])
        #expect(firstContext === state.contexts["first-inner"])
        #expect(peerContext === state.contexts["peer-inner"])
        #expect(firstContext !== peerContext)
        let peerRevision = peerContext.revision
        let editor = try #require(firstContext.editor)
        #expect(editor.string == "Kott" && peerContext.editor?.string == "Sott")
        #expect(descendants(host).filter { $0 is TWNativeTextEditorMarkerView }.count == 4)
        let storage = editor.textStorage
        try #require(window.makeFirstResponder(editor))
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: editor.selectedRange())
        try await settle(); try #require(editor.hasMarkedText())
        let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
        for phase in ["style", "reorder", "dynamicType", "removePeer", "restorePeer"] {
            switch phase {
            case "style": state.changed = true
            case "reorder": state.order.reverse()
            case "dynamicType": state.large = true
            case "removePeer": state.order = ["first"]
            case "restorePeer": state.order = ["peer", "first"]
            default: break
            }
            try await settle()
            #expect(state.contexts["first-outer"] === firstContext)
            #expect(state.contexts["first-inner"] === firstContext)
            #expect(firstContext.editor === editor && editor.textStorage === storage)
            #expect(editor.hasMarkedText() && editor.markedRange() == marked)
            #expect(editor.selectedRange() == selected && editor.string == text)
            #expect(window.firstResponder === editor && state.entries["first"]?.text == "Kott")
            #expect(editor.font?.pointSize == 24)
            if phase == "removePeer" {
                #expect(peerContext.editor == nil)
                #expect(peerContext.revision > peerRevision)
                #expect(descendants(host).filter { $0 is TWNativeTextEditorMarkerView }.count == 2)
            } else {
                #expect(descendants(host).filter { $0 is TWNativeTextEditorMarkerView }.count == 4)
            }
        }
        editor.insertText("確", replacementRange: editor.markedRange()); try await settle()
        #expect(editor.string == "K確t" && state.entries["first"]?.text == "K確t")
    }
}
#endif
