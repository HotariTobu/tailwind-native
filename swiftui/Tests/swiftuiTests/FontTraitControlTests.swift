import SwiftUI
import CoreText
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor private final class TraitInputState: ObservableObject {
    @Published var italic = false
    @Published var text = "Kept"
    let font: CTFont
    init(_ font: CTFont) { self.font = font }
}
private struct TraitInputScene: View {
    @ObservedObject var state: TraitInputState
    var body: some View {
        TextField("Input", text: $state.text).italicText(state.italic).tabularNums()
            .font(Font(state.font)).textFieldStyle(.plain).frame(width: 230, height: 60)
    }
}

extension NativeControlTests {
    @Test func italicTraitChangesKeepTheStandardFieldEditorAndCompositionWhileRestoringExactAxes() async throws {
        _ = NSApplication.shared
        let source = try fontTraitSource()
        let state = TraitInputState(source)
        let host = NSHostingView(rootView: TraitInputScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 250, height: 80)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        func settle() async throws {
            for _ in 0..<3 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
        }
        @MainActor func fields(_ view: NSView) -> [NSTextField] {
            ((view as? NSTextField).map { [$0] } ?? []) + view.subviews.flatMap(fields)
        }
        try await settle()
        let field = try #require(fields(host).first { $0.isEditable })
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: editor.selectedRange())
        try #require(editor.hasMarkedText())
        let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
        let selectionAttributes = NSDictionary(dictionary: editor.selectedTextAttributes)
        for italic in [false, true, false, true, false] {
            state.italic = italic
            try await settle()
            #expect(fields(host).contains { $0 === field })
            #expect(field.currentEditor() === editor && window.firstResponder === editor)
            #expect(editor.hasMarkedText() && editor.markedRange() == marked)
            #expect(editor.string == text && editor.selectedRange() == selected)
            #expect(NSDictionary(dictionary: editor.selectedTextAttributes) == selectionAttributes)
            let font = try #require(field.font) as CTFont
            #expect(CTFontGetSize(font) == CTFontGetSize(source))
            #expect(CTFontGetSymbolicTraits(font).contains(.traitItalic) == italic)
            #expect(fontTraitEffectiveValues(font)[NSNumber(value: 0x77676874)] == 643)
            #expect(fontTraitFeatures(font)["tnum"] == 1)
            #expect(fontTraitFallbackNames(font) == ["STSongti-SC-Regular"])
            if !italic {
                #expect(fontTraitValues(font)[NSNumber(value: 0x77647468)]?.doubleValue == 82.25)
                #expect(fontTraitValues(font)[NSNumber(value: 0x47524144)]?.doubleValue == 550)
            }
        }
        editor.insertText("確", replacementRange: editor.markedRange())
        try await settle()
        #expect(editor.string == "K確t")
        #expect(state.text == "K確t")
    }
}
#endif
