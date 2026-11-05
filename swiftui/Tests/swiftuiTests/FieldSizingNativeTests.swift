import SwiftUI
import Testing
@testable import swiftui
#if os(macOS)
import AppKit

@MainActor private final class NativeFieldSizingState: ObservableObject {
    @Published var text = "Alpha"
    @Published var mode = TW.FieldSizing.content
    @Published var active = true
    @Published var fontSize: CGFloat = 16
    @Published var maximum: Double = 20000
    var context: TWNativeTextEditorContext?
}
private struct NativeFieldSizingContextReader: NSViewRepresentable {
    let state: NativeFieldSizingState
    @Environment(\.twNativeTextEditorContext) private var editorContext
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) { state.context = editorContext }
}
private struct NativeFieldSizingScene: View {
    @ObservedObject var state: NativeFieldSizingState
    var availableWidth: CGFloat = 600
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextEditor(text: $state.text)
                .preflight().font(.system(size: state.fontSize, design: .monospaced)).foregroundStyle(Color.black)
                .background(NativeFieldSizingContextReader(state: state))
                .fieldSizing(state.mode, state.active)
                .maxW(TW.ThemeLength("field-sizing-maximum", fallback: state.maximum))
        }.frame(width: availableWidth, height: 500, alignment: .topLeading)
            .frame(width: 600, height: 500, alignment: .topLeading)
    }
}
private struct NativeFieldIntrinsicScene: View {
    @ObservedObject var state: NativeFieldSizingState
    let reversed: Bool
    private var editor: some View {
        TextEditor(text: $state.text)
            .preflight().font(.system(size: 16, design: .monospaced)).foregroundStyle(Color.black)
            .background(NativeFieldSizingContextReader(state: state))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if reversed { editor.wMax().fieldSizingContent() }
            else { editor.fieldSizingContent().wMax() }
        }.frame(width: 600, height: 100, alignment: .topLeading)
    }
}
private struct NativeFieldHeightIntrinsicScene: View {
    @ObservedObject var state: NativeFieldSizingState
    let reversed: Bool
    private var editor: some View {
        TextEditor(text: $state.text)
            .preflight().font(.system(size: 16, design: .monospaced)).foregroundStyle(Color.black)
            .background(NativeFieldSizingContextReader(state: state))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if reversed { editor.w(20).hMax().fieldSizingContent() }
            else { editor.fieldSizingContent().w(20).hMax() }
        }.frame(width: 600, height: 500, alignment: .topLeading)
    }
}
private final class NativeFieldLinkPolicy: NSObject, NSTextLayoutManagerDelegate {
    weak var original: NSTextLayoutManager?
    var foreignCalls = 0
    init(original: NSTextLayoutManager) { self.original = original }
    func textLayoutManager(_ manager: NSTextLayoutManager, renderingAttributesForLink link: Any,
                           at location: any NSTextLocation, defaultAttributes: [NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any]? {
        if manager !== original { foreignCalls += 1 }
        return [.font: NSFont.systemFont(ofSize: 80)]
    }
}
private struct NativeFieldManualScene: View {
    @ObservedObject var state: NativeFieldSizingState
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextEditor(text: $state.text).preflight().font(.system(size: 20))
                .background(NativeFieldSizingContextReader(state: state))
                .fieldSizing(state.mode, state.active).w(TW.ThemeLength("manual-field-width", fallback: state.maximum))
        }.frame(width: 600, height: 500, alignment: .topLeading)
    }
}
@MainActor private final class NativeSingleFieldState: ObservableObject {
    @Published var text = "i"
}
private struct NativeSingleFieldScene: View {
    @ObservedObject var state: NativeSingleFieldState
    var body: some View {
        VStack(alignment: .leading) {
            TextField("Prompt", text: $state.text).textFieldStyle(.plain)
                .font(.system(size: 16, design: .monospaced)).fieldSizingContent()
        }.frame(width: 600, height: 80, alignment: .topLeading)
    }
}
@MainActor private func independentNativeEditorSize(_ original: NSTextView, width: CGFloat? = nil) throws -> CGSize {
    let reference = NSTextView(usingTextLayoutManager: true)
    let referenceManager = try #require(reference.textLayoutManager)
    reference.font = original.font
    reference.typingAttributes = original.typingAttributes
    reference.textContainerInset = .zero
    reference.textStorage?.setAttributedString(try #require(original.textStorage))
    let originalContainer = try #require(original.textContainer)
    let horizontalInsets = original.textContainerInset.width * 2 + originalContainer.lineFragmentPadding * 2
    let verticalInsets = original.textContainerInset.height * 2
    reference.textContainer?.lineFragmentPadding = 0
    reference.textContainer?.lineBreakMode = originalContainer.lineBreakMode
    referenceManager.usesFontLeading = try #require(original.textLayoutManager).usesFontLeading
    referenceManager.usesHyphenation = try #require(original.textLayoutManager).usesHyphenation
    reference.isVerticallyResizable = true
    reference.isHorizontallyResizable = width == nil
    reference.minSize = .zero
    reference.maxSize = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    reference.textContainer?.widthTracksTextView = width != nil
    reference.textContainer?.heightTracksTextView = false
    reference.frame = CGRect(x: 0, y: 0, width: width.map { max(0, $0 - horizontalInsets) } ?? 0, height: 0)
    if width == nil { reference.textContainer?.containerSize = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude) }
    reference.sizeToFit()
    try #require(reference.textLayoutManager === referenceManager, "The independent oracle must retain TextKit 2")
    print("FIELD_REFERENCE frame=\(reference.frame) used=\(referenceManager.usageBoundsForTextContainer) padding=\(reference.textContainer?.lineFragmentPadding ?? -1) inset=\(reference.textContainerInset) origin=\(reference.textContainerOrigin)")
    return CGSize(width: reference.frame.width + horizontalInsets, height: reference.frame.height + verticalInsets)
}
extension NativeControlTests {
    @Test func fieldSizingOriginalEditorUsesNativeContentAndKeepsMarkedInput() async throws {
        try await withNativeApplication(testName: "fieldSizingOriginalEditorUsesNativeContentAndKeepsMarkedInput") {
            let state = NativeFieldSizingState()
            let host = NSHostingView(rootView: NativeFieldSizingScene(state: state))
            host.frame = CGRect(x: 0, y: 0, width: 600, height: 500)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.close() }
            @MainActor func settle() async throws {
                for _ in 0..<8 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
            }
            try await settle()
            let context = try #require(state.context)
            let editor = try #require(context.editor)
            let manager = try #require(editor.textLayoutManager)
            let storage = try #require(editor.textStorage)
            let scroll = try #require(editor.enclosingScrollView)
            for text in ["Alpha", "A longer native value", "", "a\n", "漢字"] {
                state.text = text; try await settle()
                let reference = try independentNativeEditorSize(editor)
                print("FIELD_NATIVE_CONTENT text=[\(text)] actual=\(scroll.bounds.size) nativeReference=\(reference) used=\(manager.usageBoundsForTextContainer)")
                try #require(context.editor === editor && editor.textLayoutManager === manager && editor.textStorage === storage)
                try #require(abs(scroll.contentSize.width - reference.width) < 1.01)
                try #require(abs(scroll.contentSize.height - reference.height) < 1.01)
            }
            state.text = "Alpha beta"; try await settle()
            try #require(window.makeFirstResponder(editor))
            print("FIELD_FOCUS key=\(window.isKeyWindow) active=\(NSApplication.shared.isActive) firstResponder=\(window.firstResponder === editor)")
            editor.setSelectedRange(NSRange(location: 1, length: 2))
            editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: editor.selectedRange())
            try await settle()
            try #require(editor.hasMarkedText())
            let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
            for phase in 0..<4 {
                state.mode = phase == 0 ? .fixed : .content
                state.active = phase != 1
                if phase == 3 { state.fontSize = 24 }
                try await settle()
                try #require(context.editor === editor && editor.textLayoutManager === manager && editor.textStorage === storage)
                try #require(window.firstResponder === editor)
                try #require(editor.hasMarkedText() && editor.markedRange() == marked && editor.selectedRange() == selected)
                try #require(editor.string == text && state.text == "Alpha beta")
            }
            editor.insertText("確", replacementRange: editor.markedRange()); try await settle()
            try #require(editor.string == "A確ha beta" && state.text == "A確ha beta")
        }
    }
    @Test func fieldSizingNativeEditorMaxContentUsesUpdatedPreferenceInBothOrders() async throws {
        try await withNativeApplication(testName: "fieldSizingNativeEditorMaxContentUsesUpdatedPreferenceInBothOrders") {
            for reversed in [false, true] {
                let state = NativeFieldSizingState()
                let host = NSHostingView(rootView: NativeFieldIntrinsicScene(state: state, reversed: reversed))
                host.frame = CGRect(x: 0, y: 0, width: 600, height: 100)
                let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.contentView = host
                defer { window.close() }
                for _ in 0..<8 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
                let editor = try #require(state.context?.editor)
                let manager = try #require(editor.textLayoutManager)
                let scroll = try #require(editor.enclosingScrollView)
                for value in ["Alpha", "長い実際の日本語入力", "", "a\nbeta"] {
                    state.text = value
                    for _ in 0..<8 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
                    let reference = try independentNativeEditorSize(editor)
                    print("FIELD_NATIVE_MAX reversed=\(reversed) actual=\(scroll.contentSize) nativeReference=\(reference) text=[\(value)]")
                    try #require(abs(scroll.contentSize.width - reference.width) < 1.01)
                    try #require(editor.textLayoutManager === manager && state.context?.editor === editor)
                }
            }
        }
    }
    @Test func fieldSizingNativeEditorKeepsWordMinimumUntilExplicitMaximum() async throws {
        try await withNativeApplication(testName: "fieldSizingNativeEditorKeepsWordMinimumUntilExplicitMaximum") {
            let state = NativeFieldSizingState()
            state.text = String(repeating: "W", count: 40)
            let host = NSHostingView(rootView: NativeFieldSizingScene(state: state, availableWidth: 100))
            host.frame = CGRect(x: 0, y: 0, width: 600, height: 500)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.close() }
            for _ in 0..<8 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
            let editor = try #require(state.context?.editor)
            let manager = try #require(editor.textLayoutManager)
            let reference = try independentNativeEditorSize(editor)
            let scroll = try #require(editor.enclosingScrollView)
            print("FIELD_NATIVE_MIN actual=\(scroll.contentSize) nativeReference=\(reference)")
            try #require(abs(scroll.contentSize.width - reference.width) < 1.01)
            state.maximum = 80
            for _ in 0..<8 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
            let wrappedReference = try independentNativeEditorSize(editor, width: 80)
            try #require(abs(scroll.contentSize.width - 80) < 0.01)
            try #require(abs(scroll.contentSize.height - wrappedReference.height) < 1.01)
            try #require(editor.textLayoutManager === manager)
        }
    }
    @Test func fieldSizingNativeEditorMaxHeightUsesResolvedWidthInBothOrders() async throws {
        try await withNativeApplication(testName: "fieldSizingNativeEditorMaxHeightUsesResolvedWidthInBothOrders") {
            for reversed in [false, true] {
                let state = NativeFieldSizingState()
                state.text = "Alpha\nbeta gamma delta"
                let host = NSHostingView(rootView: NativeFieldHeightIntrinsicScene(state: state, reversed: reversed))
                host.frame = CGRect(x: 0, y: 0, width: 600, height: 500)
                let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.contentView = host
                defer { window.close() }
                for _ in 0..<8 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
                let editor = try #require(state.context?.editor)
                let manager = try #require(editor.textLayoutManager)
                let reference = try independentNativeEditorSize(editor, width: 80)
                let scroll = try #require(editor.enclosingScrollView)
                print("FIELD_NATIVE_HMAX reversed=\(reversed) actual=\(scroll.contentSize) nativeReference=\(reference)")
                try #require(abs(scroll.contentSize.width - reference.width) < 1.01 && abs(scroll.contentSize.height - reference.height) < 1.01)
                try #require(editor.textLayoutManager === manager)
            }
        }
    }
    @Test func fieldSizingUnsupportedEditorGeometryPreservesOriginalFrame() async throws {
        try await withNativeApplication(testName: "fieldSizingUnsupportedEditorGeometryPreservesOriginalFrame") {
            let state = NativeFieldSizingState()
            state.mode = .fixed
            let host = NSHostingView(rootView: NativeFieldSizingScene(state: state))
            host.frame = CGRect(x: 0, y: 0, width: 600, height: 500)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.close() }
            @MainActor func settle() async throws {
                for _ in 0..<8 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
            }
            try await settle()
            let editor = try #require(state.context?.editor)
            let manager = try #require(editor.textLayoutManager)
            let storage = try #require(editor.textStorage)
            let container = try #require(editor.textContainer)
            container.exclusionPaths = [NSBezierPath(rect: CGRect(x: 0, y: 0, width: 20, height: 40))]
            try await settle()
            let scroll = try #require(editor.enclosingScrollView)
            let original = scroll.contentSize
            try #require(original.width > 0 && original.height > 0 && TWNativeFieldContentSnapshot(editor: editor) == nil)
            state.mode = .content
            try await settle()
            print("FIELD_UNSUPPORTED original=\(original) actual=\(scroll.contentSize)")
            try #require(scroll.contentSize == original)
            try #require(state.context?.editor === editor && editor.textLayoutManager === manager &&
                editor.textStorage === storage && editor.textContainer === container && !container.exclusionPaths.isEmpty)
            container.exclusionPaths = []
            try await settle()
            let restored = try independentNativeEditorSize(editor)
            try #require(abs(scroll.contentSize.width - restored.width) < 1.01 && abs(scroll.contentSize.height - restored.height) < 1.01)
            try #require(state.context?.editor === editor && editor.textStorage === storage && editor.textLayoutManager === manager)
        }
    }
    @Test func fieldSizingManualHyphensMeasuresOriginalNativePolicy() async throws {
        try await withNativeApplication(testName: "fieldSizingManualHyphensMeasuresOriginalNativePolicy") {
            let state = NativeFieldSizingState()
            state.text = "extraordinary con\u{00ad}figuration extraordinary"
            state.maximum = 70
            let host = NSHostingView(rootView: NativeFieldManualScene(state: state))
            host.frame = CGRect(x: 0, y: 0, width: 600, height: 500)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.close() }
            @MainActor func settle() async throws {
                for _ in 0..<8 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
            }
            try await settle()
            let editor = try #require(state.context?.editor)
            let manager = try #require(editor.textLayoutManager)
            let storage = try #require(editor.textStorage)
            let scroll = try #require(editor.enclosingScrollView)
            let paragraph = NSMutableParagraphStyle()
            paragraph.usesDefaultHyphenation = true
            storage.addAttributes([.paragraphStyle: paragraph, NSAttributedString.Key("NSLanguage"): "en_US"], range: NSRange(location: 0, length: storage.length))
            manager.usesHyphenation = true
            var positive = false
            @MainActor func nativeHeight() -> CGFloat {
                manager.ensureLayout(for: manager.textContentManager!.documentRange)
                return ceil(manager.usageBoundsForTextContainer.maxY + editor.textContainerInset.height * 2)
            }
            for width in [50.0, 60, 70, 80, 90, 100] {
                manager.hyphensManual(false); state.maximum = width; try await settle()
                let automatic = nativeHeight()
                manager.hyphensManual(); try await settle()
                let manual = nativeHeight()
                print("FIELD_MANUAL width=\(width) automatic=\(automatic) manual=\(manual) viewport=\(scroll.contentSize)")
                positive = positive || abs(automatic - manual) > 1
                try #require(abs(scroll.contentSize.height - manual) < 1.01)
                try #require(state.context?.editor === editor && editor.textStorage === storage && editor.textLayoutManager === manager)
            }
            try #require(positive, "The original native policy must produce a different height")
            manager.hyphensManual(false)
            let nativeDelegate = manager.delegate
            state.mode = .fixed
            state.text = "漢字 native link"
            try await settle()
            let nativeFrame = scroll.contentSize
            let renderer = NativeFieldLinkPolicy(original: manager)
            manager.delegate = renderer
            storage.addAttribute(.link, value: URL(string: "https://example.com")!, range: NSRange(location: 0, length: storage.length))
            try await settle()
            try #require(TWNativeFieldContentSnapshot(editor: editor) == nil)
            state.mode = .content
            try await settle()
            try #require(scroll.contentSize == nativeFrame && nativeFrame.height > 0)
            storage.removeAttribute(.link, range: NSRange(location: 0, length: storage.length))
            manager.delegate = nativeDelegate
            try await settle()
            try #require(TWNativeFieldContentSnapshot(editor: editor) != nil && scroll.contentSize.height < nativeFrame.height)
            try #require(renderer.foreignCalls == 0)
            try #require(editor.string == "漢字 native link" && state.context?.editor === editor && editor.textStorage === storage && editor.textLayoutManager === manager)
        }
    }
    @Test func fieldSizingSingleLineUsesActualMarkedDisplayBeforeBindingCommit() async throws {
        try await withNativeApplication(testName: "fieldSizingSingleLineUsesActualMarkedDisplayBeforeBindingCommit") {
            let displayed = String(repeating: "漢", count: 20)
            @MainActor func fields(_ view: NSView) -> [NSTextField] {
                (view as? NSTextField).map { $0.isEditable ? [$0] : [] } ?? view.subviews.flatMap(fields)
            }
            @MainActor func settle(_ host: NSView) async throws {
                for _ in 0..<8 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
            }
            // Capture the independent native marked preference before creating the
            // utility control: activating another field commits the current IME.
            let referenceState = NativeSingleFieldState()
            let referenceHost = NSHostingView(rootView:
                TextField("Prompt", text: Binding(get: { referenceState.text }, set: { referenceState.text = $0 }))
                    .textFieldStyle(.plain).font(.system(size: 16, design: .monospaced))
                    .fixedSize(horizontal: true, vertical: true)
                    .frame(width: 600, height: 80, alignment: .topLeading))
            referenceHost.frame = CGRect(x: 0, y: 0, width: 600, height: 80)
            let referenceWindow = NSWindow(contentRect: referenceHost.frame, styleMask: [.titled], backing: .buffered, defer: false)
            referenceWindow.isReleasedWhenClosed = false; referenceWindow.contentView = referenceHost
            try await settle(referenceHost)
            let reference = try #require(fields(referenceHost).first)
            try #require(referenceWindow.makeFirstResponder(reference))
            let referenceEditor = try #require(reference.currentEditor() as? NSTextView)
            referenceEditor.setSelectedRange(NSRange(location: 0, length: 1))
            referenceEditor.setMarkedText(displayed, selectedRange: NSRange(location: 20, length: 0),
                replacementRange: NSRange(location: 0, length: 1))
            try await settle(referenceHost)
            try #require(referenceEditor.hasMarkedText() && referenceEditor.string == displayed && referenceState.text == "i")
            let nativeMarkedSize = reference.frame.size
            referenceWindow.close()

            let state = NativeSingleFieldState()
            let host = NSHostingView(rootView: NativeSingleFieldScene(state: state))
            host.frame = CGRect(x: 0, y: 0, width: 600, height: 80)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.close() }
            try await settle(host)
            let field = try #require(fields(host).first)
            let originalWidth = field.frame.width
            try #require(window.makeFirstResponder(field))
            let editor = try #require(field.currentEditor() as? NSTextView)
            editor.setSelectedRange(NSRange(location: 0, length: 1))
            editor.setMarkedText(displayed, selectedRange: NSRange(location: 20, length: 0),
                replacementRange: NSRange(location: 0, length: 1))
            try await settle(host)
            print("FIELD_MARKED actual=\(field.frame.size) nativeMarkedReference=\(nativeMarkedSize) committed=[\(state.text)] displayed=[\(editor.string)] key=\(window.isKeyWindow)")
            try #require(abs(field.frame.width - nativeMarkedSize.width) < 1.01)
            try #require(field.frame.width > originalWidth && state.text == "i" && editor.string == displayed)
            try #require(fields(host).first === field && editor.hasMarkedText() && window.firstResponder === editor && field.currentEditor() === editor)
        }
    }
}
#endif
