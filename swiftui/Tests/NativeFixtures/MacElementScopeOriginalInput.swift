// Standalone original producer/input proof. Modes: native, static, variant, reuse, group.
// Native app/window/editor/AX driver is ported from committed e9744bc's
// MacSoftLightLiveMeasurement.swift; no displayed producer or body is replayed.
// Build and run only with separate compiler/native resource grants.
import AppKit
import SwiftUI
@testable import swiftui

private enum Mode: String { case native, nativeFlex, `static`, variant, reuse, independent, group, groupFraction, opaqueScopes }
private struct Failure: Error { let message: String }
private func require(_ value: Bool, _ message: String) throws {
    print("ELEMENT_INPUT_CHECK", message, value); fflush(stdout)
    if !value { throw Failure(message: message) }
}

@MainActor private final class Ledger {
    var objects: [String: Set<UUID>] = [:]
    var factories: [String: Int] = [:]
    var sources: [String: [OriginalControls]] = [:]
    var counters: [String: Int] = [:]
    var texts: [String: String] = [:]
    var countersByIdentity: [UUID: Int] = [:]
    var textsByIdentity: [UUID: String] = [:]
    var bodies: [String: Int] = [:]
    var callbacks = 0
    var widths: [String: CGFloat] = [:]
    var parentWidths: [String: CGFloat] = [:]
    let projectionToken = UUID()
    var allocationValues: [TWForEachSizingValue] = []
    var geometrySamples: [TWElementGeometrySample] = []
}
@MainActor private func allocationTagged<V: View>(_ view: V, token: UUID) -> V {
    print("ELEMENT_TAG_CAPABILITY", String(reflecting: V.self), view is any TWForEachSizingRoot)
    guard let source = view as? any TWForEachSizingRoot else { return view }
    return source.twProjectForEachSizing(token) as! V
}
@MainActor private func allocationObserved<V: View>(_ view: V, label: String) -> V {
    print("ELEMENT_OBSERVER_CAPABILITY", label, String(reflecting: V.self),
        "sizing", view is any TWSizingSource,
        "fraction", (view as? any TWSizingSource)?.twSizeOptions.widthFraction as Any,
        "scope", (view as? any TWElementDeclarationSource)?.twHasElementScope as Any)
    return view
}
@MainActor private final class OriginalState: ObservableObject {
    let identity = UUID()
    @Published var counter = 17
    init(_ ledger: Ledger, key: String) { ledger.objects[key, default: []].insert(identity) }
}
@MainActor private final class Model: ObservableObject {
    @Published var phase = 0
    @Published var extra = false
    let ledger = Ledger()
    var width: Double { phase.isMultiple(of: 2) ? 40 : 48 }
    var padding: Double { phase.isMultiple(of: 2) ? 2 : 4 }
    var active: Bool { !phase.isMultiple(of: 2) }
}
@MainActor private final class OriginalControls: NSView, NSTextFieldDelegate {
    let identity: UUID
    let field = NSTextField(frame: CGRect(x: 4, y: 4, width: 120, height: 24))
    let button = NSButton(frame: CGRect(x: 4, y: 32, width: 120, height: 24))
    var onText: ((String) -> Void)?
    var onPress: (() -> Void)?
    init(identity: UUID) {
        self.identity = identity
        super.init(frame: CGRect(x: 0, y: 0, width: 128, height: 60))
        field.stringValue = "abcdef"; field.delegate = self
        field.isEditable = true; field.isSelectable = true
        field.font = .systemFont(ofSize: 13); field.focusRingType = .none
        field.setAccessibilityIdentifier("original-scope-field-\(identity)")
        button.title = "Increment"; button.bezelStyle = .rounded
        button.target = self; button.action = #selector(press(_:))
        button.setAccessibilityIdentifier("original-scope-button-\(identity)")
        addSubview(field); addSubview(button)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func press(_ sender: Any?) { onPress?() }
    func controlTextDidChange(_ notification: Notification) { onText?(field.stringValue) }
    func controlTextDidEndEditing(_ notification: Notification) { onText?(field.stringValue) }
}
private struct NativeControls: NSViewRepresentable {
    let ledger: Ledger
    let key: String
    let identity: UUID
    @Binding var text: String
    @Binding var counter: Int
    func makeNSView(context: Context) -> OriginalControls {
        let source = OriginalControls(identity: identity)
        ledger.factories[key, default: 0] += 1
        ledger.sources[key, default: []].append(source)
        return source
    }
    func updateNSView(_ source: OriginalControls, context: Context) {
        source.onText = { text = $0 }; source.onPress = { counter += 1 }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: OriginalControls, context: Context) -> CGSize? {
        CGSize(width: 128, height: 60)
    }
}
private struct OriginalProducer: View {
    let ledger: Ledger
    let key: String
    @StateObject private var object: OriginalState
    @State private var text = "abcdef"
    init(_ ledger: Ledger, key: String) {
        self.ledger = ledger; self.key = key
        _object = StateObject(wrappedValue: OriginalState(ledger, key: key))
    }
    var body: some View {
        let _ = {
            ledger.bodies[key, default: 0] += 1
            ledger.counters[key] = object.counter; ledger.texts[key] = text
            ledger.countersByIdentity[object.identity] = object.counter
            ledger.textsByIdentity[object.identity] = text
        }()
        NativeControls(ledger: ledger, key: key, identity: object.identity,
            text: $text, counter: $object.counter).frame(width: 128, height: 60)
    }
}
/// The parent receiver must stop at the outer owned element. These two original
/// controls are descendants of an opaque user component, each with a new scope.
private struct OpaqueNestedScopes: View {
    let ledger: Ledger
    var body: some View {
        HStack(spacing:0) {
            OriginalProducer(ledger,key:"first").w(20).h(22)
            OriginalProducer(ledger,key:"other").w(20).h(22)
        }.frame(width:200,height:88)
    }
}
private struct Scene: View {
    @ObservedObject var model: Model
    let mode: Mode
    private func styledInput() -> some View {
        allocationTagged(OriginalProducer(model.ledger, key: "reuse")
            .wFraction(0.5).h(22).p(model.padding), token: model.ledger.projectionToken)
    }
    private func fractionalGroup(_ label: String) -> some View {
        allocationTagged(Group {
            OriginalProducer(model.ledger, key: label == "a" ? "first" : "other").id("first-\(label)")
            if model.extra { OriginalProducer(model.ledger, key: "extra-\(label)").id("extra-\(label)") }
        }.wFraction(0.5).h(22).p(model.padding), token: model.ledger.projectionToken)
    }
    @ViewBuilder var original: some View {
        switch mode {
        case .opaqueScopes:
            TWFlex(items:.start) {
                allocationTagged(OpaqueNestedScopes(ledger:model.ledger).w(20).h(22).p(model.padding),
                    token:model.ledger.projectionToken)
            }.frame(width:320,height:120)
        case .native:
            OriginalProducer(model.ledger, key: "first")
                .frame(width: model.width * 4, height: 88).padding(model.padding * 4)
        case .nativeFlex:
            let reused = OriginalProducer(model.ledger, key: "reuse")
            HStack(spacing: 30) {
                TWFlex(items: .start) {
                    allocationObserved(reused.frame(width: 160, height: 88).padding(8)
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { model.ledger.widths["a"] = $0 }, label: "native-a")
                }.frame(width: 320, height: 120)
                TWFlex(items: .start) {
                    allocationObserved(reused.frame(width: 240, height: 88).padding(8)
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { model.ledger.widths["b"] = $0 }, label: "native-b")
                }.frame(width: 480, height: 120)
            }
        case .static:
            OriginalProducer(model.ledger, key: "first")
                .w(model.width).h(22).p(model.padding)
                .boxSizing(model.active ? .content : .border)
        case .variant:
            OriginalProducer(model.ledger, key: "first")
                .dark { view, on in
                    let _ = { model.ledger.callbacks += 1 }()
                    return view.w(on ? 48 : 40).p(on ? 4 : 2)
                }.h(22)
        case .reuse, .independent:
            let reused = styledInput()
            let second = mode == .reuse ? reused : styledInput()
            HStack(spacing: 30) {
                TWFlex(items: .start) {
                    allocationObserved(reused.onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { model.ledger.widths["a"] = $0 }, label: "a")
                }.frame(width: 320, height: 120)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { model.ledger.parentWidths["a"] = $0 }
                TWFlex(items: .start) {
                    allocationObserved(second.onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { model.ledger.widths["b"] = $0 }, label: "b")
                }.frame(width: 480, height: 120)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { model.ledger.parentWidths["b"] = $0 }
            }
        case .group:
            HStack(spacing: 30) {
                Group {
                    OriginalProducer(model.ledger, key: "first").id("first")
                    if model.extra { OriginalProducer(model.ledger, key: "second").id("second") }
                }.w(model.width).h(22).p(model.padding)
            }
        case .groupFraction:
            HStack(spacing: 30) {
                TWFlex(items: .start) {
                    fractionalGroup("a").onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { model.ledger.widths["a"] = $0 }
                }.frame(width: 320, height: 120)
                TWFlex(items: .start) {
                    fractionalGroup("b").onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { model.ledger.widths["b"] = $0 }
                }.frame(width: 480, height: 120)
            }
        }
    }
    var body: some View {
        original.frame(width: 900, height: 180, alignment: .topLeading).padding(20)
            .environment(\.colorScheme, model.active ? .dark : .light)
            .onPreferenceChange(TWForEachSizingPreference.self) { values in
                Task { @MainActor in model.ledger.allocationValues = values }
            }
            .onPreferenceChange(TWElementGeometryPreference.self) { values in
                Task { @MainActor in model.ledger.geometrySamples = values }
            }
    }
}

@MainActor private func settle(_ host: NSView, _ window: NSWindow) async {
    for _ in 0..<8 {
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded(); window.displayIfNeeded()
        try? await Task.sleep(for: .milliseconds(25))
    }
}
@MainActor private func run(_ mode: Mode) async throws {
    let model = Model(), reusedMode = mode == .reuse || mode == .independent || mode == .nativeFlex
    let key = reusedMode ? "reuse" : "first"
    let host = NSHostingView(rootView: Scene(model: model, mode: mode))
    host.frame = CGRect(x: 0, y: 0, width: 960, height: 240)
    host.sizingOptions = []; host.safeAreaRegions = []
    let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 960, height: 240),
        styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = host
    window.title = "Tailwind Native Original Element Input Proof"
    window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    defer { window.close() }
    await settle(host, window)
    let expected = reusedMode ? 2 : 1
    try require(model.ledger.factories[key] == expected && model.ledger.objects[key]?.count == expected,
        "initial-original-producer-StateObject-factories-\(mode.rawValue)")
    guard let source = model.ledger.sources[key]?.first else { throw Failure(message: "Original source absent") }
    let initialSources = model.ledger.sources[key]!.map(ObjectIdentifier.init)
    let initialObjects = model.ledger.objects[key]!
    let initialOtherObjects = model.ledger.objects["other"]
    let initialOtherSources = model.ledger.sources["other"]?.map(ObjectIdentifier.init)
    source.field.selectText(nil); await settle(host, window)
    guard let editor = source.field.currentEditor() as? NSTextView, let inputContext = editor.inputContext else {
        throw Failure(message: "Original native editor/context absent")
    }
    try require(NSApp.isRunning && NSApp.isActive && window.isKeyWindow && window.firstResponder === editor,
        "independent-native-active-key-editor-positive")
    editor.setMarkedText("日本", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: 1, length: 2))
    await settle(host, window)
    let text = editor.string, selected = editor.selectedRange(), marked = editor.markedRange()
    let font = source.field.font
    let fieldAX = NSAccessibility.unignoredDescendant(of: source.field)
    let buttonAX = NSAccessibility.unignoredDescendant(of: source.button)
    let fieldAXID = fieldAX.map { ObjectIdentifier($0 as AnyObject) }
    let buttonAXID = buttonAX.map { ObjectIdentifier($0 as AnyObject) }
    try require(editor.hasMarkedText() && marked.location != NSNotFound && marked.length > 0,
        "independent-native-marked-CJK-positive")
    try require(editor.isAccessibilityElement() && editor.accessibilityRole() == .textArea
        && editor.accessibilityValue() == text && editor.accessibilitySelectedTextRange() == selected,
        "independent-native-editor-AX-positive")
    try require((fieldAX as? NSAccessibilityProtocol)?.accessibilityRole() == .textField
        && (buttonAX as? NSAccessibilityProtocol)?.accessibilityRole() == .button,
        "independent-native-field-button-AX-positive")
    func retained(_ phase: String) throws {
        try require(model.ledger.factories[key] == expected && model.ledger.objects[key] == initialObjects
            && model.ledger.sources[key]!.map(ObjectIdentifier.init) == initialSources,
            "original-producer-StateObject-native-source-\(phase)")
        try require(source.window === window && source.field.superview === source && source.button.superview === source
            && source.field.font == font && source.field.isEditable && source.field.isSelectable,
            "original-native-hierarchy-attributes-font-\(phase)")
        try require(source.field.currentEditor() === editor && window.firstResponder === editor
            && editor.inputContext === inputContext && window.isKeyWindow && NSApp.isActive,
            "original-editor-inputContext-focus-\(phase)")
        try require(editor.string == text && editor.hasMarkedText() && editor.markedRange() == marked
            && editor.selectedRange() == selected, "original-marked-CJK-selection-\(phase)")
        try require(editor.accessibilityValue() == text && editor.accessibilitySelectedTextRange() == selected,
            "original-native-editor-AX-\(phase)")
        try require(NSAccessibility.unignoredDescendant(of: source.field).map { ObjectIdentifier($0 as AnyObject) } == fieldAXID
            && NSAccessibility.unignoredDescendant(of: source.button).map { ObjectIdentifier($0 as AnyObject) } == buttonAXID,
            "original-unignored-field-button-AX-identity-\(phase)")
        if reusedMode {
            let contexts = model.ledger.allocationValues.map { value in
                "id=\(ObjectIdentifier(value.context)),axes=\(value.context.configuration.axes),reference=\(String(describing:value.context.configuration.width)),fraction=\(String(describing:value.options.widthFraction))"
            }
            print("ELEMENT_REUSED_ACTUAL", mode.rawValue, phase, "parents", model.ledger.parentWidths,
                "borders", model.ledger.widths, "contexts", contexts)
            let nativeOnly = mode == .nativeFlex
            try require(model.ledger.widths["a"] == (nativeOnly ? 176 : 160)
                && model.ledger.widths["b"] == (nativeOnly ? 256 : 240),
                "reused-view-independent-parent-reference-\(phase)")
        }
        if mode == .groupFraction {
            print("ELEMENT_GROUP_FRACTION_ACTUAL", phase, model.ledger.widths)
            try require(model.ledger.widths["a"] == 160 && model.ledger.widths["b"] == 240,
                "group-per-leaf-parent-reference-\(phase)")
            let leaves = model.ledger.geometrySamples.filter { $0.projectionToken == model.ledger.projectionToken }
            let actual = leaves.map { sample in
                "geometry=\(ObjectIdentifier(sample.geometry)),context=\(ObjectIdentifier(sample.allocation)),axes=\(sample.allocation.configuration.axes),reference=\(String(describing: sample.allocation.configuration.width)),border=\(String(describing: sample.geometry.geometry?.borderBox))"
            }
            print("ELEMENT_GROUP_ALL_LEAVES_ACTUAL", phase, actual)
            try require(leaves.count == (model.extra ? 4 : 2), "group-all-mounted-leaves-count-\(phase)")
            try require(Set(leaves.map { ObjectIdentifier($0.allocation) }).count == leaves.count,
                "group-all-mounted-leaves-independent-contexts-\(phase)")
            for sample in leaves {
                let reference = sample.allocation.configuration.width
                try require(reference == 320 || reference == 480,
                    "group-each-leaf-containing-reference-\(phase)")
                try require(sample.allocation.configuration.axes.contains(.horizontal)
                    && sample.geometry.geometry?.borderBox.width == (reference == 320 ? 160 : 240),
                    "group-each-leaf-actual-border-and-allocation-\(phase)")
            }
        }
        if mode == .opaqueScopes {
            let outer = model.ledger.geometrySamples.filter { $0.projectionToken == model.ledger.projectionToken }
            let inner = model.ledger.geometrySamples.filter { $0.projectionToken == nil }
            print("ELEMENT_OPAQUE_SCOPES_ACTUAL",phase,model.ledger.geometrySamples.map {
                "context=\(ObjectIdentifier($0.allocation)),axes=\($0.allocation.configuration.axes),reference=\(String(describing:$0.allocation.configuration.width)),border=\(String(describing:$0.geometry.geometry?.borderBox))"
            })
            try require(outer.count == 1 && inner.count == 2,
                "opaque-original-component-retains-three-distinct-elements-\(phase)")
            try require(outer.first?.geometry.geometry?.borderBox.width == 80,
                "opaque-outer-owned-border-is-eighty-\(phase)")
            try require(inner.allSatisfy { $0.allocation.configuration.axes.isEmpty
                && $0.allocation.configuration.width == nil && $0.geometry.geometry?.borderBox.width == 80 },
                "opaque-descendant-scopes-do-not-inherit-parent-allocation-\(phase)")
            try require(Set(model.ledger.geometrySamples.map { ObjectIdentifier($0.allocation) }).count == 3,
                "opaque-descendant-scopes-have-independent-mounted-contexts-\(phase)")
            try require(model.ledger.objects["other"] == initialOtherObjects
                && model.ledger.sources["other"]?.map(ObjectIdentifier.init) == initialOtherSources,
                "opaque-second-original-StateObject-and-control-retained-\(phase)")
        }
        print("ELEMENT_INPUT_STATE", mode.rawValue, phase, "objects", initialObjects,
            "bodies", model.ledger.bodies, "callbacks", model.ledger.callbacks, "widths", model.ledger.widths)
    }
    try retained("initial")
    for phase in 1...4 {
        model.phase = phase
        if mode == .group || mode == .groupFraction { model.extra = phase.isMultiple(of: 2) }
        await settle(host, window)
        try retained("phase-\(phase)")
    }
    editor.insertText("確定", replacementRange: marked); editor.unmarkText()
    window.makeFirstResponder(nil); await settle(host, window)
    try require(source.field.stringValue == "a確定def" && model.ledger.textsByIdentity[source.identity] == "a確定def",
        "original-native-binding-commit")
    source.button.performClick(nil); await settle(host, window)
    try require(model.ledger.countersByIdentity[source.identity] == 18 && model.ledger.factories[key] == expected
        && model.ledger.objects[key] == initialObjects, "original-native-action-model-StateObject")
    print("PASS_ELEMENT_ORIGINAL_INPUT", mode.rawValue)
}

@main private struct ElementScopeOriginalInput {
    @MainActor static func main() {
        let mode = Mode(rawValue: CommandLine.arguments.dropFirst().first ?? "native") ?? .native
        let app = NSApplication.shared; app.setActivationPolicy(.regular); app.finishLaunching()
        DispatchQueue.global().asyncAfter(deadline: .now() + 30) { print("ELEMENT_INPUT_WATCHDOG"); exit(124) }
        Task { @MainActor in
            do { try await run(mode); exit(0) }
            catch { print("FAIL_ELEMENT_ORIGINAL_INPUT", mode.rawValue, error); exit(1) }
        }
        app.run()
    }
}
