#if os(macOS) || os(iOS) || os(visionOS)
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

private struct TWNativeTextEditorContextKey: EnvironmentKey {
    static let defaultValue: TWNativeTextEditorContext? = nil
}
extension EnvironmentValues {
    var twNativeTextEditorContext: TWNativeTextEditorContext? {
        get { self[TWNativeTextEditorContextKey.self] }
        set { self[TWNativeTextEditorContextKey.self] = newValue }
    }
}

@MainActor final class TWNativeTextEditorContext: ObservableObject {
    private(set) weak var editor: TWNativeTextEditorPlatformTextView?
    #if os(macOS)
    private(set) weak var field: NSTextField?
    private var fieldIdentity: ObjectIdentifier?
    #endif
    @Published private(set) var revision = 0
    fileprivate weak var start: TWNativeTextEditorPlatformView?
    fileprivate weak var end: TWNativeTextEditorPlatformView?
    private var generation = 0
    private var editorIdentity: ObjectIdentifier?

    fileprivate func scheduleResolution() {
        generation += 1
        let current = generation
        Task { @MainActor [weak self] in
            guard let self, self.generation == current else { return }
            let target = twScopedTextEditor(between: self.start, and: self.end)
            let identity = target.map(ObjectIdentifier.init)
            #if os(macOS)
            let field = twScopedTextField(between: self.start, and: self.end)
            let fieldIdentity = field.map(ObjectIdentifier.init)
            let changed = self.editor !== target || self.editorIdentity != identity || self.field !== field || self.fieldIdentity != fieldIdentity
            self.field = field
            self.fieldIdentity = fieldIdentity
            #else
            let changed = self.editor !== target || self.editorIdentity != identity
            #endif
            guard changed else { return }
            self.editor = target
            self.editorIdentity = identity
            self.revision += 1
        }
    }
    fileprivate func detach(_ view: TWNativeTextEditorPlatformView) {
        if start === view { start = nil }
        if end === view { end = nil }
        scheduleResolution()
    }
}

struct TWNativeTextEditorContextScope<Content: View>: View {
    let content: Content
    @Environment(\.twNativeTextEditorContext) private var inherited
    @StateObject private var own = TWNativeTextEditorContext()
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        let context = inherited ?? own
        content.environment(\.twNativeTextEditorContext, context)
            .background {
                if inherited == nil { TWNativeTextEditorContextMarker(editorContext: context, start: true) }
            }
            .overlay {
                if inherited == nil {
                    TWNativeTextEditorContextMarker(editorContext: context, start: false).allowsHitTesting(false)
                }
            }
    }
}

@MainActor private struct TWNativeTextEditorContextMarker {
    let editorContext: TWNativeTextEditorContext
    let start: Bool
    func makeMarker() -> TWNativeTextEditorMarkerView {
        let view = TWNativeTextEditorMarkerView()
        #if !os(macOS)
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        #endif
        if start { editorContext.start = view } else { editorContext.end = view }
        view.scopeMayHaveChanged = { [weak editorContext] in editorContext?.scheduleResolution() }
        return view
    }
    func makeCoordinator() -> TWNativeTextEditorContext { editorContext }
    static func dismantleMarker(_ view: TWNativeTextEditorMarkerView, coordinator: TWNativeTextEditorContext) {
        view.scopeMayHaveChanged = nil
        coordinator.detach(view)
    }
}
#if os(macOS)
extension TWNativeTextEditorContextMarker: NSViewRepresentable {
    func makeNSView(context: Context) -> TWNativeTextEditorMarkerView { makeMarker() }
    func updateNSView(_ view: TWNativeTextEditorMarkerView, context: Context) { editorContext.scheduleResolution() }
    static func dismantleNSView(_ view: TWNativeTextEditorMarkerView, coordinator: TWNativeTextEditorContext) {
        dismantleMarker(view, coordinator: coordinator)
    }
}
#else
extension TWNativeTextEditorContextMarker: UIViewRepresentable {
    func makeUIView(context: Context) -> TWNativeTextEditorMarkerView { makeMarker() }
    func updateUIView(_ view: TWNativeTextEditorMarkerView, context: Context) { editorContext.scheduleResolution() }
    static func dismantleUIView(_ view: TWNativeTextEditorMarkerView, coordinator: TWNativeTextEditorContext) {
        dismantleMarker(view, coordinator: coordinator)
    }
}
#endif
#endif
