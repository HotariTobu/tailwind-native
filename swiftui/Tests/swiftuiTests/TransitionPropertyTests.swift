import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

private final class TransitionSamples: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Double] = []
    func append(_ value: Double) { lock.withLock { values.append(value) } }
    func reset() { lock.withLock { values.removeAll() } }
    var snapshot: [Double] { lock.withLock { values } }
}

private final class TransitionAnimationRecords: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Animation] = []
    func append(_ value: Animation?) {
        if let value { lock.withLock { values.append(value) } }
    }
    func reset() { lock.withLock { values.removeAll() } }
    var snapshot: [Animation] { lock.withLock { values } }
}

nonisolated private struct TransitionOpacitySample: AnimatableModifier {
    var opacity: Double
    let samples: TransitionSamples
    var animatableData: Double {
        get { opacity }
        set { opacity = newValue }
    }
    func body(content: Content) -> some View {
        samples.append(opacity)
        return content.opacity(opacity)
    }
}

@MainActor private final class ScopedTransitionState: ObservableObject {
    @Published var active = false
    @Published var enabled = true
    @Published var text = "漢字"
    let selected = TransitionSamples()
    let upstream = TransitionSamples()
    let downstream = TransitionSamples()
}

private struct ScopedTransitionScene: View {
    @ObservedObject var state: ScopedTransitionState
    @FocusState private var focused: Bool
    var body: some View {
        TextField("Native", text: $state.text)
            .focused($focused)
            .frame(width: state.active ? 100 : 60)
            .modifier(TransitionOpacitySample(opacity: state.active ? 0.6 : 1, samples: state.upstream))
            .transition(duration: 300, ease: .linear, enabled: state.enabled) { view in
                view.modifier(TransitionOpacitySample(opacity: state.active ? 0.2 : 1, samples: state.selected))
            }
            .modifier(TransitionOpacitySample(opacity: state.active ? 0.7 : 1, samples: state.downstream))
            .frame(width: 120, height: 32)
    }
}

private struct ReusedTransitionScene: View {
    @ObservedObject var state: ScopedTransitionState
    let records: TransitionAnimationRecords
    var body: some View {
        let shared = Color.red.frame(width: 20, height: 20)
            .transition(duration: 300, ease: .linear) { view in
                view.modifier(TransitionOpacitySample(opacity: state.active ? 0.2 : 1, samples: state.selected))
                    .transaction { records.append($0.animation) }
            }
        HStack(spacing: 0) { shared; shared }
    }
}

private struct RetargetTransitionScene: View {
    @ObservedObject var state: ScopedTransitionState
    let nativeReference: Bool
    var body: some View {
        let rectangle = Color.red.frame(width: 20, height: 20)
        if nativeReference {
            rectangle.animation(TW.transition(duration: 600)) { view in
                view.modifier(TransitionOpacitySample(opacity: state.active ? 0.2 : 1, samples: state.selected))
            }
        } else {
            rectangle.transition(duration: 600) { view in
                view.modifier(TransitionOpacitySample(opacity: state.active ? 0.2 : 1, samples: state.selected))
            }
        }
    }
}

private struct ScopedTransitionEditorScene: View {
    @ObservedObject var state: ScopedTransitionState
    @FocusState private var focused: Bool
    var body: some View {
        TextEditor(text: $state.text).focused($focused)
            .transition(duration: 300, enabled: state.enabled) { view in
                view.opacity(state.active ? 0.4 : 1)
            }.frame(width: 120, height: 80)
    }
}

@MainActor private func scopedTransitionEditor(_ view: NSView) -> NSTextView? {
    (view as? NSTextView) ?? view.subviews.lazy.compactMap(scopedTransitionEditor).first
}

@MainActor private func scopedTransitionField(_ view: NSView) -> NSTextField? {
    (view as? NSTextField) ?? view.subviews.lazy.compactMap(scopedTransitionField).first
}

extension NativeControlTests {
    @Test func scopedTransitionRetargetingMatchesTheNativeTimingCurve() async throws {
        let actual = ScopedTransitionState(), reference = ScopedTransitionState()
        let host = NSHostingView(rootView: HStack {
            RetargetTransitionScene(state: actual, nativeReference: false)
            RetargetTransitionScene(state: reference, nativeReference: true)
        })
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 48, height: 20),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderBack(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(60))
        actual.active = true; reference.active = true
        try await Task.sleep(for: .milliseconds(160))
        actual.active = false; reference.active = false
        for _ in 0..<5 {
            try await Task.sleep(for: .milliseconds(50))
            let sample = try #require(actual.selected.snapshot.last)
            let native = try #require(reference.selected.snapshot.last)
            #expect(abs(sample - native) < 0.04)
        }
    }

    @Test func scopedTransitionKeepsNativeFocusSelectionAndMarkedText() async throws {
        let state = ScopedTransitionState(); state.text = "abcdef"
        let host = NSHostingView(rootView: ScopedTransitionEditorScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 120, height: 80),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderBack(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(60))
        let editor = try #require(scopedTransitionEditor(host))
        #expect(window.makeFirstResponder(editor))
        editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0),
            replacementRange: NSRange(location: 1, length: 2))
        try #require(editor.hasMarkedText())
        let text = editor.string, selection = editor.selectedRange(), marked = editor.markedRange()
        state.active = true
        try await Task.sleep(for: .milliseconds(80))
        state.enabled = false
        try await Task.sleep(for: .milliseconds(80))
        #expect(scopedTransitionEditor(host) === editor)
        #expect(window.firstResponder === editor)
        #expect(editor.string == text)
        #expect(editor.selectedRange() == selection)
        #expect(editor.hasMarkedText() && editor.markedRange() == marked)
        editor.unmarkText()
        editor.insertText("X", replacementRange: NSRange(location: 1, length: 2))
        #expect(editor.string == "aXdef")
    }

    @Test func scopedTransitionsOwnTheirCancellationAtEachNativeLocation() async throws {
        let first = ScopedTransitionState(), second = ScopedTransitionState()
        let host = NSHostingView(rootView: HStack {
            ScopedTransitionScene(state: first)
            ScopedTransitionScene(state: second)
        })
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 250, height: 32),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderBack(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(60))
        first.active = true; second.active = true
        try await Task.sleep(for: .milliseconds(80))
        first.enabled = false
        try await Task.sleep(for: .milliseconds(80))
        #expect(abs(try #require(first.selected.snapshot.last) - 0.2) < 0.001)
        let stillMoving = try #require(second.selected.snapshot.last)
        #expect(stillMoving > 0.25 && stillMoving < 0.85)
    }

    @Test func reusedTransitionViewValuesReceiveDistinctNativeCancellationOwners() async throws {
        let state = ScopedTransitionState(), records = TransitionAnimationRecords()
        let host = NSHostingView(rootView: ReusedTransitionScene(state: state, records: records))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 40, height: 20),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderBack(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(60))
        records.reset(); state.active = true
        try await Task.sleep(for: .milliseconds(80))
        #expect(Set(records.snapshot).count == 2)
        #expect(state.selected.snapshot.contains { $0 > 0.3 && $0 < 0.95 })
    }

    @Test func scopedTransitionAnimatesSelectedModifiersAndPreservesAmbientAnimation() async throws {
        let state = ScopedTransitionState()
        let host = NSHostingView(rootView: ScopedTransitionScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 120, height: 32),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(60))
        let field = try #require(scopedTransitionField(host))
        let initialWidth = field.bounds.width

        state.selected.reset(); state.upstream.reset(); state.downstream.reset()
        state.active = true
        try await Task.sleep(for: .milliseconds(120))
        host.layoutSubtreeIfNeeded()
        #expect(state.selected.snapshot.contains { $0 > 0.25 && $0 < 0.95 })
        #expect(!state.upstream.snapshot.isEmpty)
        #expect(!state.downstream.snapshot.isEmpty)
        #expect(state.upstream.snapshot.allSatisfy { abs($0 - 0.6) < 0.001 })
        #expect(state.downstream.snapshot.allSatisfy { abs($0 - 0.7) < 0.001 })
        #expect(abs(field.bounds.width - initialWidth - 40) < 1)
        try await Task.sleep(for: .milliseconds(260))

        state.selected.reset(); state.upstream.reset(); state.downstream.reset()
        withAnimation(.linear(duration: 1)) { state.active = false }
        try await Task.sleep(for: .milliseconds(450))
        host.layoutSubtreeIfNeeded()
        #expect(abs(try #require(state.selected.snapshot.last) - 1) < 0.001)
        #expect(state.upstream.snapshot.contains { $0 > 0.65 && $0 < 0.95 })
        #expect(state.downstream.snapshot.contains { $0 > 0.75 && $0 < 0.95 })
        #expect(scopedTransitionField(host) === field)
        #expect(field.stringValue == "漢字")
    }

    @Test func scopedTransitionDisablingKeepsTheNativeInput() async throws {
        let state = ScopedTransitionState()
        let host = NSHostingView(rootView: ScopedTransitionScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 120, height: 32),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(60))
        let field = try #require(scopedTransitionField(host))
        state.active = true
        try await Task.sleep(for: .milliseconds(80))
        state.enabled = false
        try await Task.sleep(for: .milliseconds(80))
        #expect(abs(try #require(state.selected.snapshot.last) - 0.2) < 0.001)
        for _ in 0..<2 {
            state.selected.reset()
            withAnimation(.linear(duration: 1)) { state.active.toggle() }
            try await Task.sleep(for: .milliseconds(80))
            host.layoutSubtreeIfNeeded()
            let expected = state.active ? 0.2 : 1
            #expect(!state.selected.snapshot.isEmpty)
            #expect(state.selected.snapshot.allSatisfy { abs($0 - expected) < 0.001 })
            #expect(scopedTransitionField(host) === field)
            #expect(field.stringValue == "漢字")
        }
    }
}
#endif
