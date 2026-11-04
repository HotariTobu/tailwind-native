import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

extension NativeControlTests {
    @Test func nativeCaretColorPreservesSelectionFocusAndComposition() async throws {
        _ = NSApplication.shared
        let view = NSTextView(usingTextLayoutManager: true)
        view.frame = CGRect(x: 0, y: 0, width: 180, height: 80)
        view.string = "Kept"
        view.font = .systemFont(ofSize: 24)
        view.textColor = .black
        view.backgroundColor = .white
        view.drawsBackground = true
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        defer { window.close() }
        try #require(window.makeFirstResponder(view))
        view.setSelectedRange(NSRange(location: 2, length: 0))
        let selectionColor = view.selectedTextAttributes[.backgroundColor] as? NSColor
        view.caret(Color(.sRGB, red: 1, green: 0, blue: 0))
        let color = try #require(view.insertionPointColor.usingColorSpace(.sRGB))
        #expect(color.redComponent == 1 && color.greenComponent == 0 && color.blueComponent == 0)
        #expect(view.string == "Kept" && view.selectedRange() == NSRange(location: 2, length: 0))
        #expect(window.firstResponder === view && view.isEditable && view.isSelectable)
        #expect(view.textColor == .black)
        view.setSelectedRange(NSRange(location: 1, length: 2))
        for color: Color in [.blue, .clear, .red] {
            view.caret(color)
            #expect(view.selectedRange() == NSRange(location: 1, length: 2))
            #expect(view.selectedTextAttributes[.backgroundColor] as? NSColor == selectionColor)
            #expect(window.firstResponder === view && view.string == "Kept")
        }
        view.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 1, length: 2))
        try #require(view.hasMarkedText())
        let marked = view.markedRange(), selected = view.selectedRange(), text = view.string
        view.caret(.blue)
        #expect(view.hasMarkedText() && view.markedRange() == marked)
        #expect(view.selectedRange() == selected && view.string == text && window.firstResponder === view)
        view.unmarkText()
        view.setSelectedRange(NSRange(location: 1, length: 1))
        view.insertText("XX", replacementRange: view.selectedRange())
        #expect(view.string == "KXXt")
    }
    @Test func nativeFieldCaretFollowsFocusAndPreservesSelectionCompositionAndSelectionColors() async throws {
        _ = NSApplication.shared
        let root = NSView(frame: CGRect(x: 0, y: 0, width: 240, height: 120))
        let first = NSTextField(string: "Kept"), second = NSTextField(string: "Other")
        for (index, field) in [first, second].enumerated() {
            field.frame = CGRect(x: 10, y: 70 - index * 40, width: 200, height: 30)
            field.font = .systemFont(ofSize: 20); field.textColor = .black
            root.addSubview(field)
        }
        let window = NSWindow(contentRect: root.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = root
        defer { window.close() }
        try #require(window.makeFirstResponder(second))
        window.update()
        let editor = try #require(second.currentEditor() as? NSTextView)
        let original = editor.insertionPointColor
        let red = Color(.sRGB, red: 1, green: 0, blue: 0)
        first.caret(red)
        #expect(editor.insertionPointColor == original, "inactive fields do not recolor another field's editor")
        try #require(window.makeFirstResponder(first))
        window.update()
        #expect(first.currentEditor() === editor)
        #expect(editor.insertionPointColor == NSColor(red))
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        let selectedAttributes = NSDictionary(dictionary: editor.selectedTextAttributes)
        for color: Color in [.blue, .clear, red] {
            first.caret(color)
            #expect(editor.insertionPointColor == NSColor(color))
            #expect(editor.selectedRange() == NSRange(location: 1, length: 2))
            #expect(selectedAttributes.isEqual(to: editor.selectedTextAttributes))
            #expect(editor.string == "Kept" && editor.textColor == .black && window.firstResponder === editor)
        }
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 1, length: 2))
        try #require(editor.hasMarkedText())
        let marked = editor.markedRange(), selection = editor.selectedRange(), text = editor.string
        for active in [false, true, false, true] {
            first.caret(red, active)
            #expect(editor.insertionPointColor == (active ? NSColor(red) : original))
            #expect(editor.hasMarkedText() && editor.markedRange() == marked)
            #expect(editor.selectedRange() == selection && editor.string == text)
            #expect(window.firstResponder === editor && first.currentEditor() === editor)
            #expect(selectedAttributes.isEqual(to: editor.selectedTextAttributes))
        }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try #require(window.makeFirstResponder(second))
        window.update()
        #expect(second.currentEditor() === editor)
        #expect(editor.insertionPointColor == original)
        #expect(first.stringValue == expected)
        try #require(window.makeFirstResponder(first))
        window.update()
        #expect(first.currentEditor() === editor && editor.insertionPointColor == NSColor(red))
        first.caret(red, false)
        #expect(editor.insertionPointColor == original)
    }

    @Test func nativeFieldCaretDoesNotLeakAcrossStyledAndUnstyledSharedEditors() throws {
        _ = NSApplication.shared
        let root = NSView(frame: CGRect(x: 0, y: 0, width: 240, height: 160))
        let first = NSTextField(string: "First"), second = NSTextField(string: "Second"), third = NSTextField(string: "Third")
        for (index, field) in [first, second, third].enumerated() {
            field.frame = CGRect(x: 10, y: 120 - index * 40, width: 200, height: 30)
            root.addSubview(field)
        }
        let window = NSWindow(contentRect: root.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = root
        defer { window.close() }
        try #require(window.makeFirstResponder(third))
        window.update()
        let shared = try #require(third.currentEditor() as? NSTextView)
        let original = shared.insertionPointColor
        let red = Color(.sRGB, red: 1, green: 0, blue: 0), blue = Color(.sRGB, red: 0, green: 0, blue: 1)
        for secondColor in [blue, red] {
            first.caret(red); second.caret(secondColor)
            for _ in 0..<3 {
                for (field, expected) in [(first, NSColor(red)), (second, NSColor(secondColor)), (third, original)] {
                    try #require(window.makeFirstResponder(field))
                    window.update()
                    #expect(field.currentEditor() === shared)
                    #expect(shared.insertionPointColor == expected)
                }
            }
        }
        first.caret(red, false); second.caret(blue, false)
        for field in [first, second] {
            try #require(window.makeFirstResponder(field))
            window.update()
            #expect(shared.insertionPointColor == original)
        }
    }

    @Test func nativeFieldCaretRestoresNativeColorChangesObservedWhileActive() throws {
        _ = NSApplication.shared
        let field = NSTextField(string: "Kept")
        field.frame = CGRect(x: 0, y: 0, width: 200, height: 40)
        let window = NSWindow(contentRect: field.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = field
        defer { window.close() }
        try #require(window.makeFirstResponder(field))
        window.update()
        let editor = try #require(field.currentEditor() as? NSTextView)
        field.caret(.red)
        editor.insertionPointColor = .purple
        window.update()
        #expect(editor.insertionPointColor == NSColor(Color.red))
        field.caret(.red, false)
        #expect(editor.insertionPointColor == .purple)
    }

    @Test func nativeFieldCaretRemovalKeepsAnExternalCursorColorChange() throws {
        _ = NSApplication.shared
        let field = NSTextField(string: "Kept")
        field.frame = CGRect(x: 0, y: 0, width: 200, height: 40)
        let window = NSWindow(contentRect: field.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = field
        defer { window.close() }
        try #require(window.makeFirstResponder(field))
        window.update()
        let editor = try #require(field.currentEditor() as? NSTextView)
        field.caret(.red)
        editor.insertionPointColor = .purple
        field.caret(.red, false)
        #expect(editor.insertionPointColor == .purple)
        #expect(editor.string == "Kept" && window.firstResponder === editor)
    }
}
#endif
