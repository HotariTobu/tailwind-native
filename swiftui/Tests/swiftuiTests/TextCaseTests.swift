import SwiftUI
import Testing
import Observation
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor struct TextCaseTests {
    @Test func caseUtilitiesUseTheNativeLocaleAndInactiveVariantsPreserveInheritedCase() throws {
        let source = "istanbul Straße Iİ"
        for language in ["en_US", "tr_TR", "de_DE"] {
            let locale = Locale(identifier: language)
            let upper = source.uppercased(with: locale)
            let lower = source.lowercased(with: locale)
            for active in [false, true] {
                let cases: [(AnyView, String)] = [
                    (AnyView(Text(source).uppercase(active)), active ? upper : source),
                    (AnyView(Text(source).lowercase(active)), active ? lower : source),
                    (AnyView(Text(source).normalCase(active).uppercase()), active ? source : upper),
                    (AnyView(Text(source).uppercase(false).lowercase()), lower),
                    (AnyView(Text(source).lowercase(false).uppercase()), upper),
                    (AnyView(VStack { Text(source) }.uppercase(active)), active ? upper : source)
                ]
                for (view, expected) in cases {
                    let actual = try renderedImage(view.text(.base).environment(\.locale, locale))
                    let reference = try renderedImage(Text(expected).text(.base).environment(\.locale, locale))
                    #expect(actual.width == reference.width && actual.height == reference.height)
                    #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data,
                        "locale \(language), active \(active), expected \(expected)")
                }
            }
        }
    }
    @Test func capitalizationKeepsExistingCaseAndUsesNativeLocaleFontAndVariantInheritance() throws {
        let source = "hELLO wORLD 'quoted' ijssel ßeta AI\u{0301} ǳabc"
        for language in ["en_US", "tr_TR", "nl_NL", "lt_LT", "el_GR", "de_DE"] {
            let locale = Locale(identifier: language)
            let ij = language == "tr_TR" ? "İjssel" : language == "nl_NL" ? "IJssel" : "Ijssel"
            let capitalized = "HELLO WORLD 'Quoted' " + ij + " Sseta AI\u{0301} ǲabc"
            for active in [false, true] { for size in [DynamicTypeSize.large, .accessibility3] {
                let cases: [(AnyView, String)] = [
                    (AnyView(TW.capitalize(source, active)), active ? capitalized : source),
                    (AnyView(TW.capitalize(source, active).uppercase()), active ? capitalized : source.uppercased(with: locale)),
                    (AnyView(TW.capitalize(source, active).lowercase()), active ? capitalized : source.lowercased(with: locale))
                ]
                for (view, expected) in cases {
                    let actual = try renderedImage(view.text(.base).fontWeight(.semibold).foregroundStyle(.blue)
                        .environment(\.locale, locale).dynamicTypeSize(size))
                    let reference = try renderedImage(Text(expected).text(.base).fontWeight(.semibold).foregroundStyle(.blue)
                        .environment(\.locale, locale).dynamicTypeSize(size))
                    #expect(actual.width == reference.width && actual.height == reference.height)
                    #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data,
                        "locale \(language), active \(active), expected \(expected)")
                }
            } }
        }
    }

}
@MainActor @Observable private final class CapitalizationState {
    var active = true
    var locale = Locale(identifier: "en_US")
    var input = "Kept"
    var clicks = 0
    let label = "hELLO ijssel ßeta"
}
private struct CapitalizationControls: View {
    @Bindable var state: CapitalizationState
    var body: some View {
        VStack {
            Button { state.clicks += 1 } label: { TW.capitalize(state.label, state.active) }
                .buttonStyle(.plain).frame(width: 280, height: 40)
            TextField("Input", text: $state.input).textFieldStyle(.plain).frame(width: 280, height: 40)
        }.frame(width: 300, height: 100).text(.base).environment(\.locale, state.locale)
    }
}
@MainActor private func capitalizationField(_ root: NSView) -> NSTextField? {
    if let field = root as? NSTextField, field.isEditable { return field }
    return root.subviews.lazy.compactMap { capitalizationField($0) }.first
}
extension NativeControlTests {
    @Test func capitalizationKeepsTheNativeButtonActionAndAdjacentEditorComposition() async throws {
        _ = NSApplication.shared
        let state = CapitalizationState()
        let host = NSHostingView(rootView: CapitalizationControls(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 300, height: 100)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        let field = try #require(capitalizationField(host))
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 1, length: 2))
        try #require(editor.hasMarkedText())
        let marked = editor.markedRange(), selection = editor.selectedRange(), text = editor.string
        for language in ["en_US", "tr_TR", "nl_NL", "lt_LT"] { for active in [false, true, false] {
            state.locale = Locale(identifier: language); state.active = active
            try await Task.sleep(for: .milliseconds(20))
            host.layoutSubtreeIfNeeded()
            #expect(capitalizationField(host) === field && field.currentEditor() === editor)
            #expect(window.firstResponder === editor)
            #expect(editor.hasMarkedText() && editor.markedRange() == marked)
            #expect(editor.string == text && editor.selectedRange() == selection)
            #expect(state.label == "hELLO ijssel ßeta")
        } }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(20))
        #expect(state.input == expected)
        window.makeKeyAndOrderFront(nil); host.layoutSubtreeIfNeeded()
        let point = host.convert(CGPoint(x: 150, y: 26), to: nil)
        for (type, delta) in [(NSEvent.EventType.leftMouseDown, 0.0), (.leftMouseUp, 0.02)] {
            let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime + delta, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            window.sendEvent(event)
        }
        try await Task.sleep(for: .milliseconds(20))
        #expect(state.clicks == 1)
    }
}
#endif
