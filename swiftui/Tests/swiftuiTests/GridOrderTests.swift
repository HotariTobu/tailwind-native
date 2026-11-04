import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit
import Observation

@MainActor @Test func gridOrderPlacesStableTiesBeforeDensePackingAcrossBothAxesAndRTL() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1)
    for vertical in [false, true] { for dense in [false, true] { for rtl in [false, true] {
        let flow: TW.GridFlow = vertical ? (dense ? .columnDense : .column) : (dense ? .rowDense : .row)
        let width = vertical ? 40 : 60, height = vertical ? 60 : 40
        let view = TWGridLayout(columns: Array(repeating: .points(20), count: vertical ? 2 : 3),
            rows: Array(repeating: .points(20), count: vertical ? 3 : 2), flow: flow) {
            red.gridItem(rowSpan: vertical ? 2 : 1, columnSpan: vertical ? 1 : 2).order(.max)
            green.gridItem(rowSpan: vertical ? 2 : 1, columnSpan: vertical ? 1 : 2).order(.min)
            blue.order(.max)
        }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == width && image.height == height)
        func sample(_ x: Int, _ y: Int) throws -> [UInt8] { try pixel(image: image, x: rtl ? width - 1 - x : x, y: y) }
        #expect(try sample(5, 5) == [0, 255, 0, 255])
        #expect(try sample(vertical ? 25 : 5, vertical ? 5 : 25) == [255, 0, 0, 255])
        #expect(try sample(vertical ? (dense ? 5 : 25) : 45, vertical ? 45 : (dense ? 5 : 25)) == [0, 0, 255, 255])
    } } }
}

@MainActor @Test func gridOrderStillReservesExplicitCellsAndExcludesAbsoluteItems() throws {
    for rtl in [false, true] {
        let view = TWGridLayout(columns: Array(repeating: .points(20), count: 3), rows: Array(repeating: .points(20), count: 2)) {
            Color(.sRGB, red: 1, green: 0, blue: 0).order(.max)
            Color(.sRGB, red: 0, green: 1, blue: 0).gridItem(row: 1, column: 1)
            Color(.sRGB, red: 0, green: 0, blue: 1).order(.min)
            Color(.sRGB, red: 1, green: 1, blue: 0)
            Color(red: 1, green: 0, blue: 1).frame(width: 4, height: 4).gridItem(row: 100, column: 100)
                .absolute(top: 0, left: 0).order(.min)
        }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == 60 && image.height == 40)
        func sample(_ x: Int, _ y: Int) throws -> [UInt8] { try pixel(image: image, x: rtl ? 59 - x : x, y: y) }
        #expect(try sample(5, 5)[1] > 100)
        #expect(try sample(25, 5)[2] > 240)
        #expect(try sample(45, 5)[0] > 240 && sample(45, 5)[1] > 240)
        #expect(try sample(5, 25)[0] > 240 && sample(5, 25)[1] < 10)
    }
}

@MainActor @Test func gridOrderChangesIntrinsicColumnContributionsWithoutChangingTheSourceViews() throws {
    for rtl in [false, true] {
        let view = TWGridLayout(columns: [.auto, .auto], rows: [.points(10), .points(10)]) {
            Color.red.frame(width: 10, height: 10).order(2)
            Color.green.frame(width: 20, height: 10).order(-2)
            Color.blue.frame(width: 30, height: 10)
            Color.yellow.frame(width: 40, height: 10).order(2)
        }.fixedSize().environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == 60 && image.height == 20)
    }
}

@MainActor @Observable private final class GridOrderInputState {
    var order = 1
    var rtl = false
    var vertical = false
    var dense = false
    var text = "Kept"
}
private struct GridOrderInputScene: View {
    let state: GridOrderInputState
    var body: some View {
        @Bindable var state = state
        let flow: TW.GridFlow = state.vertical ? (state.dense ? .columnDense : .column) : (state.dense ? .rowDense : .row)
        TWGridLayout(columns: [.points(120), .points(120)], rows: [.points(30), .points(30)], flow: flow) {
            TextField("Input", text: $state.text).textFieldStyle(.plain).wFull().frame(height: 30).order(state.order)
            Color.red
            Color.blue
        }.environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
    }
}

extension NativeControlTests {
    @Test func gridOrderKeepsTheStandardFieldEditorSelectionAndCompositionWhileItsCellMoves() async throws {
        _ = NSApplication.shared
        let state = GridOrderInputState()
        let host = NSHostingView(rootView: GridOrderInputScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 240, height: 60)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        @MainActor func fields(_ view: NSView) -> [NSTextField] {
            ((view as? NSTextField).map { [$0] } ?? []) + view.subviews.flatMap(fields)
        }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let field = try #require(fields(host).first)
        let role = field.accessibilityRole()
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 1, length: 2))
        let selection = editor.selectedRange(), marked = editor.markedRange(), text = editor.string
        try #require(editor.hasMarkedText())
        for vertical in [false, true] { for rtl in [false, true] { for dense in [false, true] {
            state.vertical = vertical; state.rtl = rtl; state.dense = dense; state.order = 0
            try await Task.sleep(for: .milliseconds(30))
            host.layoutSubtreeIfNeeded()
            // Native text fields keep their own chrome/insets inside the grid slot.
            // Compare their movement to the same native field at order zero.
            let reference = field.convert(field.bounds, to: host)
            for order in [-1, 1, Int.min, Int.max, 0] {
                state.order = order
                try await Task.sleep(for: .milliseconds(30))
                host.layoutSubtreeIfNeeded()
                #expect(fields(host).first === field && field.currentEditor() === editor)
                #expect(window.firstResponder === editor && editor.hasMarkedText())
                #expect(editor.markedRange() == marked && editor.selectedRange() == selection && editor.string == text)
                #expect(field.accessibilityRole() == role)
                let frame = field.convert(field.bounds, to: host)
                let logicalX: CGFloat = order > 0 && vertical ? 120 : 0
                #expect(abs(frame.minX - reference.minX - (rtl ? -logicalX : logicalX)) < 1,
                    "Native field movement: frame=\(frame), reference=\(reference), vertical=\(vertical), RTL=\(rtl), order=\(order)")
                #expect(abs(frame.minY - reference.minY - (order > 0 && !vertical ? 30 : 0)) < 1,
                    "Native field movement: frame=\(frame), reference=\(reference), vertical=\(vertical), RTL=\(rtl), order=\(order)")
            }
        } } }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.text == expected)
    }
}
#endif
