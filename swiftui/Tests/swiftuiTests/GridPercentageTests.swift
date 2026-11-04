import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor @Test func percentageGridTracksResolveAgainstTheContainerBeforeGapsAndFractions() throws {
    for rtl in [false, true] {
        let content = TWGridLayout(columns: [.percent(25), .fr(1)], rows: [.percent(25), .fr(1)], gap: 2) {
            Color.red; Color.green; Color.blue; Color.yellow
        }.frame(width: 200, height: 120).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: content).cgImage)
        #expect(image.width == 200 && image.height == 120)
        func alpha(_ x: Int, _ y: Int) throws -> UInt8 {
            try pixel(image: image, x: rtl ? 199 - x : x, y: y)[3]
        }
        #expect(try alpha(49, 29) == 255)
        #expect(try alpha(50, 29) == 0)
        #expect(try alpha(57, 29) == 0)
        #expect(try alpha(58, 29) == 255)
        #expect(try alpha(49, 30) == 0)
        #expect(try alpha(49, 37) == 0)
        #expect(try alpha(49, 38) == 255)
    }
}

@MainActor @Test func cyclicPercentageTracksUseIntrinsicContainerSizeThenResolveForPlacement() throws {
    let horizontal = TWGridLayout(columns: [.percent(50), .points(40)], rows: [.points(10)]) {
        Color.red.frame(width: 20, height: 10)
        Color.green.frame(width: 40, height: 10)
    }.fixedSize()
    let x = try #require(ImageRenderer(content: horizontal).cgImage)
    #expect(x.width == 60 && x.height == 10)
    #expect(try pixel(image: x, x: 25, y: 5)[3] == 0)
    #expect(try pixel(image: x, x: 31, y: 5)[3] == 255)
    let vertical = TWGridLayout(columns: [.points(10)], rows: [.percent(50), .points(40)]) {
        Color.red.frame(width: 10, height: 20)
        Color.green.frame(width: 10, height: 40)
    }.fixedSize()
    let y = try #require(ImageRenderer(content: vertical).cgImage)
    #expect(y.width == 10 && y.height == 60)
    #expect(try pixel(image: y, x: 5, y: 25)[3] == 0)
    #expect(try pixel(image: y, x: 5, y: 31)[3] == 255)
}
@MainActor @Test func percentageTracksIncludeImplicitTracksAndPermitOverflow() throws {
    let implicit = TWGridLayout(columns: [.points(10)], rows: [.points(10)],
        autoRows: [.percent(50)], autoColumns: [.percent(25)]) {
        Color.red.gridItem(row: 2, column: 2)
    }.frame(width: 200, height: 120)
    let image = try #require(ImageRenderer(content: implicit).cgImage)
    #expect(try pixel(image: image, x: 59, y: 69)[3] == 255)
    #expect(try pixel(image: image, x: 60, y: 69)[3] == 0)
    #expect(try pixel(image: image, x: 59, y: 70)[3] == 0)
    let overflow = TWGridLayout(columns: [.percent(150), .points(10)], rows: [.points(10)]) {
        Color.red; Color.blue
    }.frame(width: 100, height: 10).padding(.trailing, 70)
    let wide = try #require(ImageRenderer(content: overflow).cgImage)
    #expect(wide.width == 170)
    #expect(try pixel(image: wide, x: 145, y: 5)[0] == 255)
    #expect(try pixel(image: wide, x: 155, y: 5)[2] == 255)
}
#endif

#if os(macOS)
@MainActor @Observable private final class PercentageGridInputState {
    var width = 200.0
    var percentage = 25.0
    var rtl = false
    var text = "Kept"
    var columnWidth = 0.0
}
private struct PercentageGridInputScene: View {
    @Bindable var state: PercentageGridInputState
    var body: some View {
        TWGridLayout(columns: [.percent(state.percentage), .fr(1)], rows: [.points(60)], gapX: 2) {
            Color.clear.onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { state.columnWidth = $0 }
            TextField("Input", text: $state.text).textFieldStyle(.plain).wFull().hFull()
        }.frame(width: state.width, height: 60)
            .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
    }
}
@MainActor private func percentageGridField(in view: NSView) -> NSTextField? {
    if let field = view as? NSTextField, field.isEditable { return field }
    return view.subviews.lazy.compactMap { percentageGridField(in: $0) }.first
}

extension NativeControlTests {
    @Test func percentageGridUpdatesKeepTheNativeEditorSelectionAndComposition() async throws {
        _ = NSApplication.shared
        let state = PercentageGridInputState()
        let host = NSHostingView(rootView: PercentageGridInputScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 80),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let field = try #require(percentageGridField(in: host))
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0),
            replacementRange: NSRange(location: 1, length: 2))
        let marked = editor.markedRange()
        let selection = editor.selectedRange()
        let text = editor.string
        try #require(marked.location != NSNotFound)
        for rtl in [false, true] {
            for width in [200.0, 240.0] {
                for percentage in [25.0, 50.0, 25.0] {
                    state.rtl = rtl; state.width = width; state.percentage = percentage
                    try await Task.sleep(for: .milliseconds(30))
                    host.layoutSubtreeIfNeeded()
                    #expect(abs(state.columnWidth - width * percentage / 100) < 0.01)
                    #expect(percentageGridField(in: host) === field)
                    #expect(window.firstResponder.map(ObjectIdentifier.init) == ObjectIdentifier(editor))
                    #expect(editor.markedRange() == marked)
                    #expect(editor.selectedRange() == selection)
                    #expect(editor.string == text)
                }
            }
        }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.text == expected)
        #expect(window.firstResponder.map(ObjectIdentifier.init) == ObjectIdentifier(editor))
    }
}
#endif
