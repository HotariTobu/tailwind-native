import SwiftUI
import Testing
@testable import swiftui
#if os(macOS)
import AppKit
import CoreText

@MainActor private final class NativeEditorStyleEntry: ObservableObject {
    @Published var text: String
    init(_ text: String) { self.text = text }
}
@MainActor private final class NativeEditorStyleState: ObservableObject {
    let entries = ["first": NativeEditorStyleEntry("Kott"), "second": NativeEditorStyleEntry("Sott"), "extra": NativeEditorStyleEntry("Eott")]
    @Published var order = ["first", "second"]
    @Published var styled = false
    @Published var extra = false
    @Published var large = false
    @Published var tick = 0
}
private struct NativeEditorStyleRow: View {
    @ObservedObject var entry: NativeEditorStyleEntry
    let styled: Bool
    var body: some View {
        TextEditor(text: $entry.text)
            .preflight()
            .font(.system(size: styled ? 24 : 20, weight: .semibold, design: .serif).italic().monospacedDigit())
            .foregroundStyle(styled ? Color.blue : .red)
    }
}
private struct NativeEditorStyleScene: View {
    @ObservedObject var state: NativeEditorStyleState
    var body: some View {
        ZStack {
            if state.extra { NativeEditorStyleRow(entry: state.entries["extra"]!, styled: false) }
            ForEach(state.order, id: \.self) { id in
                NativeEditorStyleRow(entry: state.entries[id]!, styled: state.styled && id == "first")
            }
            Text("\(state.tick)").allowsHitTesting(false)
        }.frame(width: 240, height: 140).environment(\.dynamicTypeSize, state.large ? .accessibility3 : .large)
    }
}
extension NativeControlTests {
    @Test func preflightEditorScopePreservesMultipleOriginalControlsAndComposition() async throws {
        _ = NSApplication.shared
        let state = NativeEditorStyleState()
        let host = NSHostingView(rootView: NativeEditorStyleScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 240, height: 140)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        func settle() async throws {
            for _ in 0..<5 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
        }
        @MainActor func editors(_ view: NSView) -> [NSTextView] {
            ((view as? NSTextView).map { [$0] } ?? []) + view.subviews.flatMap(editors)
        }
        try await settle()
        let first = try #require(editors(host).first { $0.string == "Kott" })
        try #require(editors(host).contains { $0.string == "Sott" })
        let storage = first.textStorage
        try #require(window.makeFirstResponder(first))
        first.setSelectedRange(NSRange(location: 1, length: 2))
        first.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: first.selectedRange())
        try await settle()
        try #require(first.hasMarkedText())
        let marked = first.markedRange(), selected = first.selectedRange(), text = first.string
        let selectionAttributes = NSDictionary(dictionary: first.selectedTextAttributes)
        for phase in ["style", "reorder", "extra", "redraw", "dynamicType", "removePeer", "restorePeer", "reset"] {
            switch phase {
            case "style": state.styled = true
            case "reorder": state.order.reverse()
            case "extra": state.extra = true
            case "redraw": state.tick += 1
            case "dynamicType": state.large = true
            case "removePeer": state.order = ["first"]
            case "restorePeer": state.order = ["second", "first"]
            case "reset": state.styled = false
            default: break
            }
            try await settle()
            #expect(editors(host).contains { $0 === first })
            #expect(first.textStorage === storage)
            #expect(first.hasMarkedText() && first.markedRange() == marked)
            #expect(first.selectedRange() == selected && first.string == text)
            #expect(window.firstResponder === first)
            #expect(state.entries["first"]!.text == "Kott")
            #expect(NSDictionary(dictionary: first.selectedTextAttributes) == selectionAttributes)
            #expect(first.font?.pointSize == (phase == "reset" ? 20 : 24))
            let font = try #require(first.font)
            let ax = try #require(first.accessibilityAttributedString(for: NSRange(location: 0, length: 1)))
            let axFont = try #require(ax.attribute(NSAttributedString.Key("AXFont"), at: 0, effectiveRange: nil) as? NSDictionary)
            #expect((axFont["AXFontSize"] as? NSNumber)?.doubleValue == Double(font.pointSize))
            #expect(axFont["AXFontName"] as? String == font.fontName)
            let stored = try #require(first.textStorage?.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
            #expect(stored == font)
            do {
                let traits = CTFontGetSymbolicTraits(font as CTFont)
                #expect(traits.contains(.traitItalic) && traits.contains(.traitBold))
                let features = CTFontDescriptorCopyAttribute(CTFontCopyFontDescriptor(font as CTFont), kCTFontFeatureSettingsAttribute) as? [[String: Any]]
                #expect(features?.contains { ($0[kCTFontFeatureTypeIdentifierKey as String] as? NSNumber)?.intValue == 6 && ($0[kCTFontFeatureSelectorIdentifierKey as String] as? NSNumber)?.intValue == 0 } == true)
            }
            let others = editors(host).filter { $0 !== first }
            #expect(others.allSatisfy { $0.font?.pointSize == 20 })

        }
        try #require(first.hasMarkedText())
        do {
            first.insertText("確", replacementRange: first.markedRange()); try await settle()
            #expect(first.string == "K確t" && state.entries["first"]!.text == "K確t")
        }
    }
}
#endif

#if os(macOS)
@MainActor private final class NativeRichEditorState: ObservableObject {
    @Published var rich: AttributedString
    @Published var changed = false
    @Published var large = false
    init() {
        var first = AttributedString("A")
        first.font = .system(size: 15, weight: .bold)
        first.foregroundColor = .green
        first.append(AttributedString("B")); rich = first
    }
}
private struct NativeRichEditorScene: View {
    @ObservedObject var state: NativeRichEditorState
    let preflight: Bool
    var body: some View {
        Group {
            if preflight { TextEditor(text: $state.rich).preflight() }
            else { TextEditor(text: $state.rich).textEditorStyle(.plain).scrollContentBackground(.hidden) }
        }.font(.system(size: state.changed ? 24 : 20))
            .foregroundStyle(state.changed ? Color.blue : .red)
            .frame(width: 200, height: 100)
            .environment(\.dynamicTypeSize, state.large ? .accessibility3 : .large)
    }
}
extension NativeControlTests {
    @Test func preflightRichTextEditorKeepsNativeExplicitRunsAndComposition() async throws {
        _ = NSApplication.shared
        for preflight in [false, true] {
            let state = NativeRichEditorState()
            let host = NSHostingView(rootView: NativeRichEditorScene(state: state, preflight: preflight))
            host.frame = CGRect(x: 0, y: 0, width: 200, height: 100)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.close() }
            func settle() async throws {
                for _ in 0..<5 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
            }
            @MainActor func editors(_ view: NSView) -> [NSTextView] {
                ((view as? NSTextView).map { [$0] } ?? []) + view.subviews.flatMap(editors)
            }
            try await settle()
            let editor = try #require(editors(host).first)
            let storage = try #require(editor.textStorage)
            #expect(editor.isRichText)
            let prefixFont = storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
            let prefixColor = storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
            #expect(prefixFont?.pointSize == 15)
            try #require(window.makeFirstResponder(editor))
            editor.setSelectedRange(NSRange(location: 1, length: 1))
            editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: editor.selectedRange())
            try await settle(); try #require(editor.hasMarkedText())
            let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
            for phase in 0..<2 {
                if phase == 0 { state.changed = true } else { state.large = true }
                try await settle()
                #expect(editors(host).first === editor && editor.textStorage === storage)
                #expect(editor.hasMarkedText() && editor.markedRange() == marked)
                #expect(editor.selectedRange() == selected && editor.string == text)
                #expect(window.firstResponder === editor)
                #expect(storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == prefixFont)
                #expect(storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == prefixColor)
                let runFont = storage.attribute(.font, at: 1, effectiveRange: nil) as? NSFont
                #expect(runFont?.pointSize == 24)
            }
            editor.insertText("確", replacementRange: editor.markedRange()); try await settle()
            #expect(editor.string == "A確" && String(state.rich.characters) == "A確")
        }
    }
}
#endif

#if os(macOS)
extension NativeControlTests {
    @Test func nativeEditorScopeRejectsAmbiguityAndTracksPublicReparenting() throws {
        _ = NSApplication.shared
        let root = NSView(frame: CGRect(x: 0, y: 0, width: 220, height: 120))
        let startBox = NSView(), middle = NSView(), endBox = NSView()
        let start = TWNativeTextEditorMarkerView(), end = TWNativeTextEditorMarkerView()
        let editor = NSTextView(frame: root.bounds)
        startBox.addSubview(start); middle.addSubview(editor); endBox.addSubview(end)
        root.addSubview(startBox); root.addSubview(middle); root.addSubview(endBox)
        let window = NSWindow(contentRect: root.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = root
        defer { window.close() }
        #expect(twScopedTextEditor(between: start, and: end) === editor)
        let outside = NSTextView()
        root.addSubview(outside)
        #expect(twScopedTextEditor(between: start, and: end) === editor)
        let other = NSTextView()
        middle.addSubview(other)
        #expect(twScopedTextEditor(between: start, and: end) == nil)
        other.removeFromSuperview()
        editor.isFieldEditor = true
        #expect(twScopedTextEditor(between: start, and: end) == nil)
        editor.isFieldEditor = false
        let foreign = TWNativeTextEditorMarkerView()
        middle.addSubview(foreign)
        #expect(twScopedTextEditor(between: start, and: end) == nil)
        foreign.removeFromSuperview()
        #expect(twScopedTextEditor(between: start, and: end) === editor)
        root.addSubview(startBox, positioned: .above, relativeTo: endBox)
        #expect(twScopedTextEditor(between: start, and: end) == nil)
        root.addSubview(startBox, positioned: .below, relativeTo: middle)
        #expect(twScopedTextEditor(between: start, and: end) === editor)
        startBox.addSubview(end)
        #expect(twScopedTextEditor(between: start, and: end) == nil)
        endBox.addSubview(end)
        #expect(twScopedTextEditor(between: start, and: end) === editor)
        end.removeFromSuperview()
        #expect(twScopedTextEditor(between: start, and: end) == nil)
        endBox.addSubview(end)
        editor.removeFromSuperview()
        #expect(twScopedTextEditor(between: start, and: end) == nil)
        middle.addSubview(editor)
        #expect(twScopedTextEditor(between: start, and: end) === editor)
        let secondRoot = NSView(frame: root.frame)
        let secondWindow = NSWindow(contentRect: root.frame, styleMask: [.titled], backing: .buffered, defer: false)
        secondWindow.isReleasedWhenClosed = false; secondWindow.contentView = secondRoot
        defer { secondWindow.close() }
        secondRoot.addSubview(end)
        #expect(twScopedTextEditor(between: start, and: end) == nil)
        endBox.addSubview(end)
        #expect(twScopedTextEditor(between: start, and: end) === editor)
    }
}
#endif
