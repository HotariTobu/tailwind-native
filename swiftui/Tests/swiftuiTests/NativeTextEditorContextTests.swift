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
@MainActor private final class ContextMetricsProgress { var completed = 0 }
private struct ContextMetricReference: View {
    @State var value = AttributedString("one\ntwo\nthree")
    let alignment: TextAlignment
    let height: AttributedString.LineHeight?
    let direction: LayoutDirection
    var body: some View {
        TextEditor(text: $value).font(.system(size: 24))
            .multilineTextAlignment(strategy: .layoutBased).multilineTextAlignment(alignment)
            .lineHeight(height).environment(\.layoutDirection, direction).frame(width: 240, height: 240)
    }
}
@MainActor private func contextNativeMetricsWorkload(_ progress: ContextMetricsProgress) async throws {
    @MainActor func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    @MainActor func metrics(_ text: NSTextView) throws -> (NSTextAlignment, NSWritingDirection, [CGRect], [CGPoint]) {
        let storage = try #require(text.textStorage)
        let paragraph = try #require(storage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        let manager = try #require(text.layoutManager)
        let container = try #require(text.textContainer)
        container.lineFragmentPadding = 0; text.textContainerInset = .zero
        manager.ensureLayout(for: container)
        var lines: [CGRect] = [], glyphs: [CGPoint] = []
        manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { rect, _, _, range, _ in
            lines.append(rect); glyphs.append(manager.location(forGlyphAt: range.location))
        }
        return (paragraph.alignment, paragraph.baseWritingDirection, lines, glyphs)
    }
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for alignment in [TextAlignment.leading, .center, .trailing] {
            for height: AttributedString.LineHeight? in [nil, .exact(points: 64), .multiple(factor: 1.5)] {
                let host = NSHostingView(rootView: TW.columns(NSAttributedString(string: "one\ntwo\nthree"),
                    count: 1, columnGap: 0, fill: .auto).font(.system(size: 24))
                    .multilineTextAlignment(strategy: .layoutBased).multilineTextAlignment(alignment)
                    .lineHeight(height).environment(\.layoutDirection, direction).frame(width: 240, height: 240))
                host.frame = CGRect(x: 0, y: 0, width: 240, height: 240)
                host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(25)); host.layoutSubtreeIfNeeded()
                let native = try #require(descendants(host).compactMap { $0 as? TWNativeParagraphColumnsView }.first)
                let actual = try metrics(try #require(native.textViews.first))
                let reference = NSHostingView(rootView: ContextMetricReference(alignment: alignment, height: height, direction: direction))
                reference.frame = host.frame
                reference.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(25)); reference.layoutSubtreeIfNeeded()
                let expected = try metrics(try #require(descendants(reference).compactMap { $0 as? NSTextView }.first))
                try #require(actual.0 == expected.0 && actual.1 == expected.1)
                try #require(actual.2.count == 3 && expected.2.count == 3)
                for (line, target) in zip(actual.2, expected.2) {
                    try #require(abs(line.minY - target.minY) < 0.001 && abs(line.height - target.height) < 0.001)
                }
                for (glyph, target) in zip(actual.3, expected.3) {
                    try #require(abs(glyph.x - target.x) < 0.001 && abs(glyph.y - target.y) < 0.001)
                }
                progress.completed += 1
            }
        }
    }
}

extension NativeControlTests {
    @Test func nestedNativeEditorFeaturesShareOneContextAndPreserveOriginalControl() async throws {
        try await withNativeApplication(testName: "nestedNativeEditorFeaturesShareOneContextAndPreserveOriginalControl") {
            try await checkNestedNativeEditorContext(concurrentMetrics: false)
        }
    }
    @Test func nestedNativeEditorContextPreservesCompositionDuringConcurrentNativeMetrics() async throws {
        try await withNativeApplication(testName: "nestedNativeEditorContextPreservesCompositionDuringConcurrentNativeMetrics") {
            try await checkNestedNativeEditorContext(concurrentMetrics: true)
        }
    }
}

@MainActor private func checkNestedNativeEditorContext(concurrentMetrics: Bool) async throws {
        let application = NSApplication.shared
        let previousPolicy = application.activationPolicy()
        application.setActivationPolicy(.regular)
        defer { application.setActivationPolicy(previousPolicy) }
        let state = EditorContextState()
        let host = NSHostingView(rootView: EditorContextScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 240, height: 140)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        window.makeKeyAndOrderFront(nil)
        application.activate(ignoringOtherApps: true)
        func settle() async throws {
            for _ in 0..<5 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
        }
        @MainActor func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        try await settle()
        try #require(application.isActive && window.isKeyWindow)
        let firstContext = try #require(state.contexts["first-outer"])
        let peerContext = try #require(state.contexts["peer-outer"])
        try #require(firstContext === state.contexts["first-inner"])
        try #require(peerContext === state.contexts["peer-inner"])
        try #require(firstContext !== peerContext)
        let peerRevision = peerContext.revision
        let editor = try #require(firstContext.editor)
        try #require(editor.string == "Kott" && peerContext.editor?.string == "Sott")
        try #require(descendants(host).filter { $0 is TWNativeTextEditorMarkerView }.count == 4)
        let storage = editor.textStorage
        try #require(window.makeFirstResponder(editor))
        try #require(window.isKeyWindow && window.firstResponder === editor)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: editor.selectedRange())
        try await settle(); try #require(editor.hasMarkedText())
        let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
        let progress = ContextMetricsProgress()
        let metrics = concurrentMetrics ? Task { @MainActor in try await contextNativeMetricsWorkload(progress) } : nil
        defer { metrics?.cancel() }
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
            if concurrentMetrics && phase == "style" { try #require(progress.completed > 0) }
            try #require(state.contexts["first-outer"] === firstContext)
            try #require(state.contexts["first-inner"] === firstContext)
            try #require(firstContext.editor === editor && editor.textStorage === storage)
            try #require(editor.hasMarkedText() && editor.markedRange() == marked)
            try #require(editor.selectedRange() == selected && editor.string == text)
            try #require(window.firstResponder === editor && state.entries["first"]?.text == "Kott")
            try #require(editor.font?.pointSize == 24)
            if phase == "removePeer" {
                try #require(peerContext.editor == nil)
                try #require(peerContext.revision > peerRevision)
                try #require(descendants(host).filter { $0 is TWNativeTextEditorMarkerView }.count == 2)
            } else {
                try #require(descendants(host).filter { $0 is TWNativeTextEditorMarkerView }.count == 4)
            }
        }
        editor.insertText("確", replacementRange: editor.markedRange()); try await settle()
        try #require(editor.string == "K確t" && state.entries["first"]?.text == "K確t")
        if let metrics { try await metrics.value; try #require(progress.completed == 18) }
}
#endif
