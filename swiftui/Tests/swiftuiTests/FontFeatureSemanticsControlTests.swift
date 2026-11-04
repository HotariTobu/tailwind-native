import SwiftUI
import CoreText
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor private final class FeatureInputState: ObservableObject {
    @Published var mode = 0
    @Published var text = "K1111t8888"
    var baseFont: CTFont?
    var settings: [String: Int] {
        mode == 0 ? [:] : mode == 1 ? ["tnum": 1, "pnum": 0] : ["tnum": 0, "pnum": 1]
    }
}
private struct FeatureInputScene: View {
    @ObservedObject var state: FeatureInputState
    @Environment(\.fontResolutionContext) private var context
    var body: some View {
        let source = Font.body.leading(.loose)
        state.baseFont = source.resolve(in: context).ctFont
        return TextField("Input", text: $state.text).fontFeatures(state.settings)
            .font(source).textFieldStyle(.plain).frame(width: 220, height: 50)
    }
}

extension NativeControlTests {
    @Test func emptyAndNonemptyFeatureSettingsKeepNativeLeadingAndTheActiveInputComposition() async throws {
        _ = NSApplication.shared
        let state = FeatureInputState()
        let host = NSHostingView(rootView: FeatureInputScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 240, height: 70)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        func settle() async throws {
            for _ in 0..<3 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
        }
        @MainActor func fields(_ view: NSView) -> [NSTextField] {
            ((view as? NSTextField).map { [$0] } ?? []) + view.subviews.flatMap(fields)
        }
        func advance(_ text: String, _ font: CTFont) -> Double {
            CTLineGetTypographicBounds(CTLineCreateWithAttributedString(NSAttributedString(string: text,
                attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])), nil, nil, nil)
        }
        try await settle()
        let field = try #require(fields(host).first { $0.isEditable })
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 0, length: 1))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: editor.selectedRange())
        try #require(editor.hasMarkedText())
        let marked = editor.markedRange(), selection = editor.selectedRange(), text = editor.string
        let attributes = NSDictionary(dictionary: editor.selectedTextAttributes)
        for mode in [0, 1, 2, 0, 1] {
            state.mode = mode
            try await settle()
            #expect(fields(host).contains { $0 === field })
            #expect(field.currentEditor() === editor && window.firstResponder === editor)
            #expect(editor.hasMarkedText() && editor.markedRange() == marked)
            #expect(editor.string == text && editor.selectedRange() == selection)
            #expect(NSDictionary(dictionary: editor.selectedTextAttributes) == attributes)
            let font = try #require(field.font) as CTFont
            let base = try #require(state.baseFont)
            #expect(CTFontGetSize(font) == CTFontGetSize(base))
            #expect(CTFontGetLeading(font) == CTFontGetLeading(base))
            if mode == 1 { #expect(advance("1111", font) == advance("8888", font)) }
            else { #expect(advance("1111", font) != advance("8888", font)) }
        }
        editor.insertText("確", replacementRange: editor.markedRange())
        try await settle()
        #expect(editor.string == "確1111t8888" && state.text == "確1111t8888")
    }
}
#endif
