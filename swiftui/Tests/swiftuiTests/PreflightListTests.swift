import SwiftUI
import Testing
import Observation
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor @Observable private final class PreflightListState {
    var selection: Int? = 0
    var text = "Kept"
    var rowMinimum: CGFloat?
    var headerMinimum: CGFloat?
}
private struct PreflightListScene: View {
    @Bindable var state: PreflightListState
    let nativeReference: Bool
    var explicitRowInsets: EdgeInsets? = nil
    var explicitInsetStyle = false
    @ViewBuilder private func row<V: View>(_ view: V) -> some View {
        if let explicitRowInsets {
            if nativeReference { view.listRowInsets(explicitRowInsets).listRowInsets(.all, 0) }
            else { view.listRowInsets(explicitRowInsets).preflight() }
        } else {
            if nativeReference { view.listRowInsets(EdgeInsets()) }
            else { view.preflight() }
        }
    }
    private var list: some View {
        List(selection: $state.selection) {
            Section {
                row(Color.red.frame(height: 6).tag(0))
                row(TextField("Input", text: $state.text).frame(height: 30).tag(1))
                row(Color.blue.frame(height: 6).tag(2))
            } header: {
                Color.green.frame(height: 4)
            }
        }
            .transformEnvironment(\.defaultMinListRowHeight) { if let value = state.rowMinimum { $0 = value } }
            .transformEnvironment(\.defaultMinListHeaderHeight) { if let value = state.headerMinimum { $0 = value } }
    }
    @ViewBuilder private var styledList: some View {
        if explicitInsetStyle { list.listStyle(.inset) } else { list }
    }
    var body: some View {
        Group {
            if nativeReference {
                styledList.listStyle(.plain).environment(\.defaultMinListRowHeight, 0)
                    .environment(\.defaultMinListHeaderHeight, 0)
            } else {
                styledList.preflight()
            }
        }.frame(width: 240, height: 240)
    }
}
@MainActor private func preflightTables(in view: NSView) -> [NSTableView] {
    if let table = view as? NSTableView { return [table] }
    return view.subviews.flatMap { preflightTables(in: $0) }
}
@MainActor private func preflightListField(in view: NSView) -> NSTextField? {
    if let field = view as? NSTextField, field.isEditable { return field }
    return view.subviews.lazy.compactMap { preflightListField(in: $0) }.first
}

private enum PreflightSeparatorMode { case visible, hidden, preflight }
private struct PreflightSeparatorScene: View {
    let mode: PreflightSeparatorMode
    @ViewBuilder private var row: some View {
        let content = Color.white.frame(height: 28)
            .listRowSeparatorTint(Color(.sRGB, red: 1, green: 0, blue: 1))
        switch mode {
        case .visible: content.listRowSeparator(.visible)
        case .hidden: content.listRowSeparator(.hidden)
        case .preflight: content.preflight()
        }
    }
    private var section: some View {
        Section { row; row; row } header: { Color.white.frame(height: 12) }
    }
    @ViewBuilder private var styledSection: some View {
        switch mode {
        case .visible: section.listSectionSeparator(.visible)
        case .hidden: section.listSectionSeparator(.hidden)
        case .preflight: section.preflight()
        }
    }
    var body: some View {
        List { styledSection; styledSection }
            .listStyle(.plain).scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .environment(\.defaultMinListHeaderHeight, 0)
            .font(.system(size: 16)).lineHeight(.exact(points: 24))
            .frame(width: 240, height: 300).background(Color.white)
    }
}

extension NativeControlTests {
    @Test func preflightErasesActuallyRenderedNativeRowSeparators() async throws {
        _ = NSApplication.shared
        var pixelCounts: [Int] = []
        for mode in [PreflightSeparatorMode.visible, .hidden, .preflight] {
            let host = NSHostingView(rootView: PreflightSeparatorScene(mode: mode))
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 240, height: 300),
                styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer { window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(80))
            host.displayIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            var pixels = 0
            for y in 0..<bitmap.pixelsHigh { for x in 0..<bitmap.pixelsWide {
                let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                // AppKit renders native separator tints with vibrancy/alpha. Detect
                // magenta chroma, rather than assuming an opaque CSS RGB pixel.
                if min(color.redComponent, color.blueComponent) - color.greenComponent > 0.1 { pixels += 1 }
            } }
            pixelCounts.append(pixels)
        }
        #expect(pixelCounts[0] > 0, "The visible native control must actually draw separators")
        #expect(pixelCounts[1] == 0, "Native .hidden reference")
        #expect(pixelCounts[2] == 0, "Preflight on native rows")
    }

    @Test func preflightResetsTheDefaultListStyleAndKeepsAnExplicitNativeListStyle() async throws {
        _ = NSApplication.shared
        for explicit in [false, true] {
            let reference = NSHostingView(rootView: PreflightListScene(state: PreflightListState(), nativeReference: true, explicitInsetStyle: explicit))
            let actual = NSHostingView(rootView: PreflightListScene(state: PreflightListState(), nativeReference: false, explicitInsetStyle: explicit))
            let referenceWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 240, height: 240), styleMask: [.titled], backing: .buffered, defer: false)
            let window = NSWindow(contentRect: referenceWindow.frame, styleMask: [.titled], backing: .buffered, defer: false)
            referenceWindow.isReleasedWhenClosed = false; window.isReleasedWhenClosed = false
            referenceWindow.contentView = reference; window.contentView = actual
            defer { referenceWindow.close(); window.close() }
            reference.layoutSubtreeIfNeeded(); actual.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(80))
            let expected = try #require(preflightTables(in: reference).first)
            let table = try #require(preflightTables(in: actual).first)
            #expect(table.style == expected.style)
            #expect(table.numberOfRows == expected.numberOfRows)
            for row in 0..<table.numberOfRows {
                let actualRect = actual.convert(table.rect(ofRow: row), from: table)
                let expectedRect = reference.convert(expected.rect(ofRow: row), from: expected)
                #expect(abs(actualRect.minX - expectedRect.minX) < 0.01)
                #expect(abs(actualRect.width - expectedRect.width) < 0.01)
                #expect(abs(actualRect.height - expectedRect.height) < 0.01)
            }
            let referenceField = try #require(preflightListField(in: reference))
            let field = try #require(preflightListField(in: actual))
            let referenceBounds = reference.convert(referenceField.bounds, from: referenceField)
            let bounds = actual.convert(field.bounds, from: field)
            #expect(abs(bounds.minX - referenceBounds.minX) < 0.01)
            #expect(abs(bounds.maxX - referenceBounds.maxX) < 0.01)
        }
    }

    @Test func explicitRowInsetsKeepNativePrecedenceWhenPreflightWrapsTheRow() async throws {
        _ = NSApplication.shared
        for amount in [CGFloat(3), CGFloat(8)] {
            let insets = EdgeInsets(top: amount, leading: amount * 2, bottom: amount, trailing: amount * 2)
            let reference = NSHostingView(rootView: PreflightListScene(state: PreflightListState(), nativeReference: true, explicitRowInsets: insets))
            let actual = NSHostingView(rootView: PreflightListScene(state: PreflightListState(), nativeReference: false, explicitRowInsets: insets))
            let referenceWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 240, height: 240), styleMask: [.titled], backing: .buffered, defer: false)
            let window = NSWindow(contentRect: referenceWindow.frame, styleMask: [.titled], backing: .buffered, defer: false)
            referenceWindow.isReleasedWhenClosed = false; window.isReleasedWhenClosed = false
            referenceWindow.contentView = reference; window.contentView = actual
            defer { referenceWindow.close(); window.close() }
            reference.layoutSubtreeIfNeeded(); actual.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(60))
            let expected = try #require(preflightTables(in: reference).first)
            let table = try #require(preflightTables(in: actual).first)
            #expect(table.numberOfRows == expected.numberOfRows)
            for row in 0..<table.numberOfRows {
                #expect(abs(table.rect(ofRow: row).height - expected.rect(ofRow: row).height) < 0.01,
                    "Explicit inset \(amount), row \(row): actual \(table.rect(ofRow: row).height), native \(expected.rect(ofRow: row).height)")
            }
            let referenceField = try #require(preflightListField(in: reference))
            let field = try #require(preflightListField(in: actual))
            let referenceBounds = reference.convert(referenceField.bounds, from: referenceField)
            let bounds = actual.convert(field.bounds, from: field)
            #expect(abs(bounds.minX - referenceBounds.minX) < 0.01)
            #expect(abs(bounds.maxX - referenceBounds.maxX) < 0.01)
            #expect(expected.rect(ofRow: 1).height > 6)
        }
    }

    @Test func preflightListsRemoveImplicitMinimumsWhileKeepingExplicitMinimumsAndNativeEditing() async throws {
        _ = NSApplication.shared
        let nativeState = PreflightListState()
        let state = PreflightListState()
        let nativeHost = NSHostingView(rootView: PreflightListScene(state: nativeState, nativeReference: true))
        let host = NSHostingView(rootView: PreflightListScene(state: state, nativeReference: false))
        func window(_ content: NSView) -> NSWindow {
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 240, height: 240), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = content
            return window
        }
        let referenceWindow = window(nativeHost), window = window(host)
        defer { referenceWindow.close(); window.close() }
        nativeHost.layoutSubtreeIfNeeded(); host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        let reference = try #require(preflightTables(in: nativeHost).first)
        let table = try #require(preflightTables(in: host).first)
        try #require(table.numberOfRows == reference.numberOfRows && table.numberOfRows >= 3)
        let role = try #require(table.accessibilityRole())
        for row in 0..<table.numberOfRows {
            #expect(abs(table.rect(ofRow: row).height - reference.rect(ofRow: row).height) < 0.01,
                "Row \(row): actual \(table.rect(ofRow: row).height), native reset \(reference.rect(ofRow: row).height)")
        }
        let field = try #require(preflightListField(in: host))
        let referenceField = try #require(preflightListField(in: nativeHost))
        let referenceBounds = nativeHost.convert(referenceField.bounds, from: referenceField)
        let bounds = host.convert(field.bounds, from: field)
        #expect(abs(bounds.minX - referenceBounds.minX) < 0.01)
        #expect(abs(bounds.maxX - referenceBounds.maxX) < 0.01)
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 1, length: 2))
        let marked = editor.markedRange(), selection = editor.selectedRange(), text = editor.string
        let selectedRows = table.selectedRowIndexes
        let selectedItem = state.selection
        try #require(editor.hasMarkedText())
        for (rowMinimum, headerMinimum) in [(CGFloat(44), CGFloat(36)), (CGFloat(0), CGFloat(0)), (CGFloat(28), CGFloat(20))] {
            state.rowMinimum = rowMinimum; state.headerMinimum = headerMinimum
            nativeState.rowMinimum = rowMinimum; nativeState.headerMinimum = headerMinimum
            try await Task.sleep(for: .milliseconds(60))
            nativeHost.layoutSubtreeIfNeeded(); host.layoutSubtreeIfNeeded()
            #expect(preflightTables(in: host).first === table)
            #expect(table.accessibilityRole() == role)
            #expect(table.selectedRowIndexes == selectedRows)
            #expect(state.selection == selectedItem)
            for row in 0..<table.numberOfRows {
                #expect(abs(table.rect(ofRow: row).height - reference.rect(ofRow: row).height) < 0.01)
            }
            #expect(preflightListField(in: host) === field)
            #expect(field.currentEditor() === editor)
            #expect(window.firstResponder === editor)
            #expect(editor.markedRange() == marked)
            #expect(editor.selectedRange() == selection)
            #expect(editor.string == text)
        }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.text == expected)
        try #require(window.makeFirstResponder(table))
        table.selectRowIndexes(IndexSet(integer: table.numberOfRows - 2), byExtendingSelection: false)
        window.makeKeyAndOrderFront(nil)
        let down = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: "\u{F701}", charactersIgnoringModifiers: "\u{F701}",
            isARepeat: false, keyCode: 125))
        window.sendEvent(down)
        try await Task.sleep(for: .milliseconds(60))
        #expect(table.selectedRow == table.numberOfRows - 1)
        #expect(state.selection == 2)
    }
}
#endif
