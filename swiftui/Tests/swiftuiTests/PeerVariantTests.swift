import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor private final class PeerSceneState: ObservableObject {
    let scope = TWPeerScope()
    let other = TWPeerScope()
    @Published var shown = true
    @Published var index = 0
    @Published var name: String? = "source"
    @Published var checked = true
    @Published var invalid = false
    @Published var ownerChanged = false
    @Published var enabled = true
    @Published var text = "Kept"
    @Published var order = [0, 1]
    var clicks = 0
    var pressSamples: [Bool] = []
    var focusSamples: [Bool] = []
    var consumer = false
}

private struct PeerLifecycleScene: View {
    @ObservedObject var state: PeerSceneState
    var body: some View {
        VStack(spacing: 0) {
            if state.shown {
                Text("Native source").frame(height: 20)
                    .peer(state.ownerChanged ? state.other : state.scope, index: state.index,
                          name: state.name, checked: state.checked, invalid: state.invalid)
            }
            Text("Other source").frame(height: 20)
                .peer(state.scope, index: 0, name: "source", selected: true)
            Color.clear.frame(width: 30, height: 20)
                .peerWhen(.all([.checked, .not(.invalid)]), scope: state.scope, index: 1, name: "source") { view, active in
                    view.bg(active ? .green : .red)
                        .onChange(of: active, initial: true) { state.consumer = active }
                }
        }.frame(width: 180, height: 80)
    }
}

private struct ReusedPeerScene: View {
    @ObservedObject var state: PeerSceneState
    var body: some View {
        let shared = Text("Reused native view").peer(state.scope, index: 0, name: "reused", checked: true)
        VStack {
            if state.shown { shared }
            if state.enabled { shared }
        }
    }
}

private struct NativePeerReorderScene: View {
    @ObservedObject var state: PeerSceneState
    var body: some View {
        VStack {
            ForEach(state.order, id: \.self) { item in
                let index = state.order.firstIndex(of: item)!
                if item == 0 {
                    Toggle("Native source", isOn: $state.checked)
                        .peer(state.scope, index: index, name: "source", checked: state.checked)
                } else {
                    TextEditor(text: $state.text).frame(width: 160, height: 50)
                        .peerChecked(scope: state.scope, index: index, name: "source") { view, active in
                            view.p(active ? 1 : 0)
                                .onChange(of: active, initial: true) { state.consumer = active }
                        }
                }
            }
        }.frame(width: 180, height: 100)
    }
}

private struct NativePeerDisabledScene: View {
    @ObservedObject var state: PeerSceneState
    var body: some View {
        VStack(spacing: 0) {
            Button { state.clicks += 1 } label: { Text("Inner disabled").frame(width: 160, height: 30) }
                .disabled(!state.enabled)
                .peer(state.scope, index: 0, name: "inner", enabled: state.enabled)
            Button { state.clicks += 1 } label: { Text("Outer disabled").frame(width: 160, height: 30) }
                .peer(state.scope, index: 1, name: "outer")
                .disabled(!state.enabled)
            VStack {
                Button { state.clicks += 1 } label: { Text("Ancestor disabled").frame(width: 160, height: 30) }
                    .peer(state.scope, index: 2, name: "ancestor", enabled: true)
            }.disabled(true)
        }.buttonStyle(.plain).frame(width: 160, height: 90)
    }
}

private struct PeerPressStyle: ButtonStyle {
    let state: PeerSceneState
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(width: 130, height: 30)
            .peer(state.scope, index: 1, name: "button", pressed: configuration.isPressed)
            .onChange(of: configuration.isPressed, initial: true) { _, value in state.pressSamples.append(value) }
    }
}

private struct PeerNativeScene: View {
    @ObservedObject var state: PeerSceneState
    @FocusState private var focused: Bool
    var body: some View {
        VStack(spacing: 0) {
            Toggle("Native checked source", isOn: $state.checked).frame(height: 20)
                .peer(state.scope, index: 0, name: "toggle", checked: state.checked)
            Button("Native source") { state.clicks += 1 }
                .buttonStyle(PeerPressStyle(state: state))
                .disabled(!state.enabled)
            TextField("Native input", text: $state.text).focused($focused).frame(height: 30)
                .peer(state.scope, index: 2, name: "input", focused: focused,
                      invalid: state.text.contains("!"), placeholderShown: state.text.isEmpty, readOnly: false, required: true)
            TextEditor(text: $state.text).frame(width: 160, height: 50)
                .peerWhen(.pressed, scope: state.scope, index: 3, name: "button") { view, active in
                    view.bg(active ? .red : .clear)
                        .onChange(of: active, initial: true) { state.pressSamples.append(active) }
                }
                .peerChecked(scope: state.scope, index: 3, name: "toggle") { view, active in
                    view.p(active ? 1 : 0)
                }
                .peerFocus(scope: state.scope, index: 3, name: "input") { view, active in
                    view.text(active ? .blue : .black)
                        .onChange(of: active, initial: true) { state.focusSamples.append(active) }
                }
        }.frame(width: 180, height: 140)
    }
}

@MainActor private func peerFields(_ view: NSView) -> [NSTextField] {
    (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(peerFields)
}
@MainActor private func peerEditors(_ view: NSView) -> [NSTextView] {
    (view as? NSTextView).map { [$0] } ?? view.subviews.flatMap(peerEditors)
}
@MainActor private func peerSettle(_ host: NSView) async throws {
    host.layoutSubtreeIfNeeded()
    try await Task.sleep(for: .milliseconds(80))
    host.layoutSubtreeIfNeeded()
}

extension NativeControlTests {
    @Test func peerOwnersTrackNativeRegistrationRemovalRenameReorderAndCompoundConditions() async throws {
        _ = NSApplication.shared
        let state = PeerSceneState()
        let host = NSHostingView(rootView: PeerLifecycleScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 180, height: 80),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderBack(nil)
        defer { window.close() }
        try await peerSettle(host)
        #expect(state.consumer)
        #expect(!state.scope.matches(.all([.checked, .selected]), before: 1, name: "source"))
        #expect(state.scope.matches(.any([.checked, .selected]), before: 1, name: "source"))
        #expect(!state.scope.matches(.checked, before: 0, name: "source"))
        #expect(!state.other.matches(.checked, before: 1, name: "source"))
        #expect(!state.scope.matches(.valid, before: 1))
        state.index = 2
        try await peerSettle(host)
        #expect(!state.consumer)
        #expect(state.scope.matches(.checked, before: 3, name: "source"))
        state.index = 0; state.name = "renamed"
        try await peerSettle(host)
        #expect(!state.consumer)
        #expect(state.scope.matches(.checked, before: 1, name: "renamed"))
        state.name = "source"; state.ownerChanged = true
        try await peerSettle(host)
        #expect(!state.scope.matches(.checked, before: 1, name: "source"))
        #expect(state.other.matches(.checked, before: 1, name: "source"))
        state.shown = false
        try await peerSettle(host)
        #expect(!state.other.matches(.checked, before: 1, name: "source"))
        #expect(state.scope.matches(.selected, before: 1, name: "source"))
        state.ownerChanged = false; state.shown = true
        try await peerSettle(host)
        #expect(state.consumer)
        state.checked = false
        try await peerSettle(host)
        #expect(!state.consumer)
    }

    @Test func peerReusableViewLocationsOwnSeparateNativeRegistrations() async throws {
        _ = NSApplication.shared
        let state = PeerSceneState()
        let host = NSHostingView(rootView: ReusedPeerScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 180, height: 80),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderBack(nil)
        defer { window.close() }
        try await peerSettle(host)
        #expect(state.scope.matches(.checked, before: 1, name: "reused"))
        #expect(!state.scope.matches(.checked, before: 0, name: "reused"))
        state.shown = false
        try await peerSettle(host)
        #expect(state.scope.matches(.checked, before: 1, name: "reused"))
        state.enabled = false
        try await peerSettle(host)
        #expect(!state.scope.matches(.checked, before: 1, name: "reused"))
    }

    @Test func peerActualNativeKeyedReorderPreservesTheFocusedMarkedEditor() async throws {
        _ = NSApplication.shared
        let state = PeerSceneState()
        let host = NSHostingView(rootView: NativePeerReorderScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 180, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderBack(nil)
        defer { window.close() }
        try await peerSettle(host)
        #expect(state.consumer)
        let editor = try #require(peerEditors(host).first)
        #expect(window.makeFirstResponder(editor))
        editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0),
                             replacementRange: NSRange(location: 1, length: 2))
        let marked = editor.markedRange(), selection = editor.selectedRange(), text = editor.string
        state.order = [1, 0]
        try await peerSettle(host)
        #expect(!state.consumer)
        #expect(peerEditors(host).first === editor)
        #expect(window.firstResponder === editor)
        #expect(editor.string == text && editor.selectedRange() == selection)
        #expect(editor.hasMarkedText() && editor.markedRange() == marked)
        state.order = [0, 1]
        try await peerSettle(host)
        #expect(state.consumer)
        #expect(peerEditors(host).first === editor && editor.hasMarkedText())
    }

    @Test func peerDisabledTracksBothNativeModifierOrdersAndAncestorConstraints() async throws {
        _ = NSApplication.shared
        let state = PeerSceneState(); state.enabled = false
        let host = NSHostingView(rootView: NativePeerDisabledScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 160, height: 90),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await peerSettle(host)
        func click(_ index: Int) async throws {
            let point = host.convert(CGPoint(x: 80, y: host.isFlipped ? CGFloat(index * 30 + 15) : CGFloat(75 - index * 30)), to: nil)
            let time = ProcessInfo.processInfo.systemUptime
            for (type, offset) in [(NSEvent.EventType.leftMouseDown, 0.0), (.leftMouseUp, 0.02)] {
                let event = try #require(NSEvent.mouseEvent(with: type, location: point,
                    modifierFlags: [], timestamp: time + offset, windowNumber: window.windowNumber,
                    context: nil, eventNumber: index * 2 + (type == .leftMouseDown ? 1 : 2),
                    clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
                window.sendEvent(event)
                try await Task.sleep(for: .milliseconds(10))
            }
        }
        for name in ["inner", "outer", "ancestor"] { #expect(state.scope.matches(.disabled, before: 3, name: name)) }
        for index in 0..<3 { try await click(index) }
        #expect(state.clicks == 0)
        state.enabled = true
        try await peerSettle(host)
        #expect(!state.scope.matches(.disabled, before: 3, name: "inner"))
        #expect(!state.scope.matches(.disabled, before: 3, name: "outer"))
        #expect(state.scope.matches(.disabled, before: 3, name: "ancestor"))
        for index in 0..<3 { try await click(index) }
        #expect(state.clicks == 2)
    }

    @Test func peerConditionsObserveActualNativePressFocusAndInputWithoutReplacingEditor() async throws {
        _ = NSApplication.shared
        let state = PeerSceneState()
        let host = NSHostingView(rootView: PeerNativeScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 180, height: 140),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await peerSettle(host)
        let targetEditor = try #require(peerEditors(host).first)
        #expect(window.makeFirstResponder(targetEditor))
        targetEditor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0),
                                   replacementRange: NSRange(location: 1, length: 2))
        let marked = targetEditor.markedRange(), selection = targetEditor.selectedRange()
        state.checked = false
        try await peerSettle(host)
        #expect(peerEditors(host).first === targetEditor)
        #expect(window.firstResponder === targetEditor)
        #expect(targetEditor.hasMarkedText() && targetEditor.markedRange() == marked)
        #expect(targetEditor.selectedRange() == selection)
        state.checked = true
        try await peerSettle(host)
        #expect(window.firstResponder === targetEditor && targetEditor.hasMarkedText())
        let point = host.convert(CGPoint(x: 90, y: host.isFlipped ? 35 : 105), to: nil)
        let time = ProcessInfo.processInfo.systemUptime
        let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point,
            modifierFlags: [], timestamp: time, windowNumber: window.windowNumber, context: nil,
            eventNumber: 1, clickCount: 1, pressure: 1))
        let up = try #require(NSEvent.mouseEvent(with: .leftMouseUp, location: point,
            modifierFlags: [], timestamp: time + 0.1, windowNumber: window.windowNumber, context: nil,
            eventNumber: 2, clickCount: 1, pressure: 0))
        window.sendEvent(down)
        try await peerSettle(host)
        #expect(state.scope.matches(.pressed, before: 3, name: "button"))
        #expect(state.pressSamples.contains(true))
        window.sendEvent(up)
        try await peerSettle(host)
        #expect(state.clicks == 1)
        #expect(!state.scope.matches(.pressed, before: 3, name: "button"))
        #expect(peerEditors(host).first === targetEditor)
        // Native button focus behavior is authoritative; the original editor object survives.
        if targetEditor.hasMarkedText() { #expect(targetEditor.markedRange() == marked) }
        if window.firstResponder === targetEditor { #expect(targetEditor.selectedRange() == selection) }
        let field = try #require(peerFields(host).first)
        #expect(window.makeFirstResponder(field))
        try await peerSettle(host)
        #expect(state.scope.matches(.focus, before: 3, name: "input"))
        #expect(state.focusSamples.contains(true))
        let nativeInput = try #require(window.firstResponder as? NSTextView)
        nativeInput.insertText("!", replacementRange: NSRange(location: 0, length: nativeInput.string.utf16.count))
        try await peerSettle(host)
        #expect(state.text == "!")
        #expect(state.scope.matches(.all([.invalid, .required, .not(.placeholderShown)]), before: 3, name: "input"))
        #expect(!state.scope.matches(.valid, before: 3, name: "input"))
        nativeInput.insertText("", replacementRange: NSRange(location: 0, length: nativeInput.string.utf16.count))
        try await peerSettle(host)
        #expect(state.text.isEmpty)
        #expect(state.scope.matches(.placeholderShown, before: 3, name: "input"))
        #expect(!state.scope.matches(.empty, before: 3, name: "input"))
        state.enabled = false
        try await peerSettle(host)
        #expect(state.scope.matches(.disabled, before: 3, name: "button"))
        #expect(peerEditors(host).contains { $0 === targetEditor })
    }
}
#endif
