import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor @Observable private final class RevealEditorState {
    @ObservationIgnored weak var oracle: NSView?
    var text = "日本語"
    var margin = 3.0
    let request = TW.BringIntoViewRequester()
}
@MainActor @Observable private final class RevealDirectionState {
    @ObservationIgnored weak var oracle: NSView?
    var rtl = false
    let request = TW.BringIntoViewRequester()
}

private final class RevealProbeView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }
}
private struct RevealTargetProbe: NSViewRepresentable {
    let capture: @MainActor (NSView) -> Void
    func makeNSView(context: Context) -> NSView {
        let view = RevealProbeView(); capture(view); return view
    }
    func updateNSView(_ view: NSView, context: Context) { capture(view) }
}
private struct RevealEditorScene: View {
    let state: RevealEditorState
    var body: some View {
ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 200)
                TextField("", text: Binding(get: { state.text }, set: { state.text = $0 }))
                    .textFieldStyle(.plain).frame(width: 60, height: 40)
                    .background(RevealTargetProbe { state.oracle = $0 })
                    .scrollMargin(TW.scrollMargin(bottom: state.margin), requester: state.request)
                Color.clear.frame(height: 200)
            }
        }.frame(width: 100, height: 100)
    }
}
private struct RevealDirectionScene: View {
    let state: RevealDirectionState
    var body: some View {
ScrollView(.horizontal) {
            HStack(spacing: 0) {
                Color.clear.frame(width: 200)
                Color.red.frame(width: 40, height: 40)
                    .background(RevealTargetProbe { state.oracle = $0 })
                    .scrollMargin(TW.scrollMargin(end: 1, start: 3), requester: state.request)
                    .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
                Color.clear.frame(width: 200)
            }
        }.frame(width: 100, height: 100).environment(\.layoutDirection, .leftToRight)
    }
}

@MainActor @Observable private final class NestedRevealState {
    var useSecond = false
    var visible = true
    @ObservationIgnored weak var oracle: NSView?
    let first = TW.BringIntoViewRequester()
    let second = TW.BringIntoViewRequester()
}
private struct NestedRevealScene: View {
    let state: NestedRevealState
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 200)
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 200)
                        if state.visible {
                            Color.red.frame(width: 40, height: 40)
                                .background(RevealTargetProbe { state.oracle = $0 })
                                .scrollMargin(TW.scrollMargin(bottom: 3), requester: state.useSecond ? state.second : state.first)
                        } else { Color.clear.frame(width: 40, height: 40) }
                        Color.clear.frame(height: 200)
                    }
                }.frame(width: 100, height: 80)
                Color.clear.frame(height: 200)
            }
        }.frame(width: 100, height: 100)
    }
}
@MainActor private final class UnflippedRevealState {
    weak var oracle: NSView?
    let request = TW.BringIntoViewRequester()
}
private struct UnflippedRevealScene: View {
    let state: UnflippedRevealState
    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 100)
            Color.red.frame(width: 20, height: 20)
                .background(RevealTargetProbe { state.oracle = $0 })
                .scrollMargin(TW.scrollMargin(top: 3, end: 1), requester: state.request)
            Color.clear.frame(height: 100)
        }.frame(width: 50, height: 220)
    }
}

extension NativeControlTests {
    @Test func nativeRevealUsesSignedMarginsWithoutSnappingOrReplacingTheEditor() async throws {
        try await withNativeApplication(testName: "nativeRevealUsesSignedMarginsWithoutSnappingOrReplacingTheEditor") {
        let state = RevealEditorState()
        let host = NSHostingView(rootView: RevealEditorScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        func find<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
            if let match = view as? T { return match }
            return view.subviews.lazy.compactMap { find(type, in: $0) }.first
        }
        host.layoutSubtreeIfNeeded()
        for _ in 0..<100 {
            if find(NSTextField.self, in: host) != nil { break }
            try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
        }
        let scroll = try #require(find(NSScrollView.self, in: host))
        let document = try #require(scroll.documentView)
        let field = try #require(find(NSTextField.self, in: host))
        let fieldSize = field.bounds.size
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 1))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: editor.selectedRange())
        try #require(editor.hasMarkedText())
        let text = editor.string, selection = editor.selectedRange(), marked = editor.markedRange()
        try #require(abs(document.bounds.height - 440) < 1)
        for value in [3.0, -2.0, 0.0] {
            state.margin = value; host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
            scroll.contentView.scroll(to: .zero); scroll.reflectScrolledClipView(scroll.contentView)
            state.request.bringIntoView()
            host.layoutSubtreeIfNeeded()
            let visible = scroll.contentView.bounds
            let oracle = try #require(state.oracle)
            let target = oracle.convert(oracle.bounds, to: document)
            try #require(abs(target.minY - 200) < 1 && abs(target.height - 40) < 1)
            try #require(abs(target.maxY + value * 4 - visible.maxY) < 1)
            try #require(field.bounds.size == fieldSize)
            try #require(find(NSScrollView.self, in: host) === scroll)
            try #require(find(NSTextField.self, in: host) === field)
            try #require(window.firstResponder === editor)
            try #require(field.currentEditor() === editor)
            try #require(editor.string == text)
            try #require(editor.selectedRange() == selection)
            try #require(editor.markedRange() == marked && editor.hasMarkedText())
        }
        editor.unmarkText()
        let committed = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try #require(state.text == committed)
        }
    }
    @Test func nativeRevealResolvesTheTargetsLogicalMarginsIndependentlyOfItsScroller() async throws {
        let state = RevealDirectionState()
        let host = NSHostingView(rootView: RevealDirectionScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        func findScroll(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScroll($0) }.first
        }
        host.layoutSubtreeIfNeeded()
        for _ in 0..<100 {
            if findScroll(host)?.documentView?.bounds.width == 440 { break }
            try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
        }
        let scroll = try #require(findScroll(host))
        try #require(abs((scroll.documentView?.bounds.width ?? 0) - 440) < 1)
        for rtl in [false, true] {
            state.rtl = rtl; host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
            scroll.contentView.scroll(to: .zero); scroll.reflectScrolledClipView(scroll.contentView)
            state.request.bringIntoView()
            host.layoutSubtreeIfNeeded()
            let oracle = try #require(state.oracle)
            let document = try #require(scroll.documentView)
            let target = oracle.convert(oracle.bounds, to: document)
            #expect(abs(target.minX - 200) < 1 && abs(target.width - 40) < 1)
            #expect(abs(scroll.contentView.bounds.maxX - (target.maxX + (rtl ? 12 : 4))) < 1)
            #expect(findScroll(host) === scroll)
        }
    }

    @Test func nativeRevealRecomputesEachAncestorAndRetiresReboundAndRemovedTargets() async throws {
        let state = NestedRevealState()
        let host = NSHostingView(rootView: NestedRevealScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        func allScrolls(_ view: NSView) -> [NSScrollView] {
            ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap { allScrolls($0) }
        }
        host.layoutSubtreeIfNeeded()
        for _ in 0..<100 {
            if allScrolls(host).count == 2 && state.oracle != nil { break }
            try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
        }
        let views = allScrolls(host)
        try #require(views.count == 2)
        let outer = views[0], inner = views[1]
        let outerDocument = try #require(outer.documentView), innerDocument = try #require(inner.documentView)
        try #require(abs(outerDocument.bounds.height - 480) < 1 && abs(innerDocument.bounds.height - 440) < 1)
        let oracle = try #require(state.oracle)
        state.first.bringIntoView()
        #expect(abs(inner.contentView.bounds.maxY - 252) < 1)
        #expect(abs(outer.contentView.bounds.maxY - 280) < 1)
        #expect(abs(outer.contentView.bounds.maxY - oracle.convert(oracle.bounds, to: outerDocument).maxY - 12) < 1)
        state.useSecond = true; host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
        for view in views { view.contentView.scroll(to: .zero); view.reflectScrolledClipView(view.contentView) }
        state.first.bringIntoView()
        #expect(views.allSatisfy { abs($0.contentView.bounds.minY) < 1 })
        state.second.bringIntoView()
        #expect(abs(inner.contentView.bounds.maxY - 252) < 1)
        #expect(abs(outer.contentView.bounds.maxY - 280) < 1)
        #expect(state.oracle === oracle)
        #expect(allScrolls(host).elementsEqual(views, by: { $0 === $1 }))
        state.visible = false; host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
        for view in views { view.contentView.scroll(to: .zero); view.reflectScrolledClipView(view.contentView) }
        state.second.bringIntoView()
        #expect(views.allSatisfy { abs($0.contentView.bounds.minY) < 1 })
    }

    @Test func nativeRevealAddsPhysicalOutsetsAfterNativeScalingInAnUnflippedDocument() async throws {
        let state = UnflippedRevealState()
        let host = NSHostingView(rootView: UnflippedRevealScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 50, height: 220)
        let wrapper = NSView(frame: CGRect(x: 200, y: 200, width: 100, height: 440))
        wrapper.bounds = CGRect(x: 0, y: 0, width: 50, height: 220)
        wrapper.addSubview(host)
        let document = NSView(frame: CGRect(x: 0, y: 0, width: 800, height: 800))
        document.addSubview(wrapper)
        let scroll = NSScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        scroll.documentView = document
        let window = NSWindow(contentRect: scroll.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = scroll; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        document.layoutSubtreeIfNeeded(); host.layoutSubtreeIfNeeded()
        for _ in 0..<100 {
            if state.oracle != nil { break }
            try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
        }
        let oracle = try #require(state.oracle)
        let target = oracle.convert(oracle.bounds, to: document)
        try #require(!document.isFlipped)
        try #require(abs(target.width - 40) < 1 && abs(target.height - 40) < 1)
        scroll.contentView.scroll(to: .zero)
        state.request.bringIntoView()
        #expect(abs(scroll.contentView.bounds.maxX - target.maxX - 4) < 1)
        #expect(abs(scroll.contentView.bounds.maxY - target.maxY - 12) < 1)
        #expect(scroll.documentView === document && oracle.window === window)
    }

}
#endif
