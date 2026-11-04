import SwiftUI
import Testing
import Observation
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor @Test func nativeStackingUsesSignedValuesAndLastAdjacentUtility() throws {
    for value in [-50, -1, 0, 1, 50] {
        let sample = ZStack {
            Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).frame(width: 40, height: 40).z(100).z(value)
            Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1).frame(width: 40, height: 40)
        }
        #expect(try pixel(sample, x: 20, y: 20) == (value > 0 ? [255, 0, 0, 255] : [0, 0, 255, 255]))
    }
    let automatic = ZStack {
        Color.red.frame(width: 40, height: 40).z(100).zAuto()
        Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1).frame(width: 40, height: 40)
    }
    #expect(try pixel(automatic, x: 20, y: 20) == [0, 0, 255, 255])
}

@MainActor @Observable private final class StackingState {
    var z = 1
    var text = "Kept"
}
private struct StackingInput: View {
    @Bindable var state: StackingState
    var body: some View {
        ZStack {
            TextField("Input", text: $state.text).textFieldStyle(.plain).z(state.z)
            Color.clear.frame(width: 1, height: 1).zAuto().allowsHitTesting(false)
        }.frame(width: 200, height: 80)
    }
}
@MainActor private func stackingFields(_ view: NSView) -> [NSTextField] {
    (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(stackingFields)
}
extension NativeControlTests {
    @Test func stackingChangesPreserveTheNativeFieldEditorSelectionAndMarkedText() async throws {
        let state = StackingState()
        let host = NSHostingView(rootView: StackingInput(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 240, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let field = try #require(stackingFields(host).first)
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        let marked = editor.markedRange()
        let selection = editor.selectedRange()
        let text = editor.string
        for z in [-10, 0, 20, -1, 1] {
            state.z = z
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
            #expect(stackingFields(host).first === field)
            #expect(field.currentEditor() === editor)
            #expect(window.firstResponder === editor)
            #expect(editor.markedRange() == marked)
            #expect(editor.selectedRange() == selection)
            #expect(editor.string == text)
        }
        editor.insertText("XX", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await Task.sleep(for: .milliseconds(20))
        #expect(state.text == "KXXt")
    }
}
#endif

#if os(macOS)
@MainActor @Test func fixedViewportOverlayKeepsNativeBaseSizeAndPhysicalLogicalInsets() throws {
    for rtl in [false, true] {
        let sample = Color.white.frame(width: 100, height: 80)
            .fixed(top: 2.5, start: 5) {
                Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).frame(width: 20, height: 20)
            }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let renderer = ImageRenderer(content: sample)
        let image = try #require(renderer.cgImage)
        #expect(image.width == 100)
        #expect(image.height == 80)
        #expect(try pixel(image: image, x: rtl ? 70 : 30, y: 20) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: rtl ? 30 : 70, y: 20) == [255, 255, 255, 255])
    }
}

private struct FixedInputScene: View {
    @Bindable var state: StackingState
    var body: some View {
        ScrollView {
            VStack { ForEach(0..<20) { Text("Row \($0)").frame(height: 30) } }
        }.frame(width: 200, height: 100)
            .fixed(top: 2.5, left: 5) {
                TextField("Fixed", text: $state.text).textFieldStyle(.plain).frame(width: 80, height: 30)
            }
    }
}
extension NativeControlTests {
    @Test func nativeFixedOverlayKeepsItsFieldEditorAndPositionWhileTheViewportScrolls() async throws {
        let state = StackingState()
        let host = NSHostingView(rootView: FixedInputScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let field = try #require(stackingFields(host).first)
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        let initial = field.convert(field.bounds, to: host)
        let marked = editor.markedRange(), selected = editor.selectedRange()
        @MainActor func findScroll(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.compactMap(findScroll).first
        }
        let scroll = try #require(findScroll(host))
        for amount in [30, 80, 150, 0] {
            scroll.contentView.scroll(to: CGPoint(x: 0, y: amount))
            scroll.reflectScrolledClipView(scroll.contentView)
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
            #expect(stackingFields(host).first === field)
            #expect(field.currentEditor() === editor)
            #expect(field.convert(field.bounds, to: host) == initial)
            #expect(window.firstResponder === editor)
            #expect(editor.markedRange() == marked)
            #expect(editor.selectedRange() == selected)
        }
        editor.insertText("XX", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await Task.sleep(for: .milliseconds(20))
        #expect(state.text == "KXXt")
    }
}
#endif
