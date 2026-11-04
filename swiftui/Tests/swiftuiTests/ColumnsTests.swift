import SwiftUI
import Testing
@testable import swiftui

@Test func columnsResolveWidthAndCountAgainstTheAvailableInlineSize() {
    #expect(twColumnGeometry(width: 320, count: 3, preferredWidth: nil, gap: 10) == TWColumnGeometry(count: 3, width: 100))
    #expect(twColumnGeometry(width: 320, count: nil, preferredWidth: 140, gap: 10) == TWColumnGeometry(count: 2, width: 155))
    #expect(twColumnGeometry(width: 320, count: 4, preferredWidth: 140, gap: 10) == TWColumnGeometry(count: 2, width: 155))
    #expect(twColumnGeometry(width: 50, count: nil, preferredWidth: 140, gap: 10) == TWColumnGeometry(count: 1, width: 50))
    #expect(twColumnGeometry(width: 0, count: nil, preferredWidth: 0, gap: 0) == TWColumnGeometry(count: 1, width: 0))
}

@Test func columnsBalanceContiguousBlocksRatherThanDistributingRowsOrReordering() {
    let heights: [CGFloat] = [20, 30, 10, 40, 20]
    let blocks = heights.map { TWColumnBlock(height: $0, fragment: TWColumnFragment()) }
    let result = twColumnRun(blocks, count: 2, fill: .balance, height: nil)
    #expect(result.columns == 2 && abs(result.height - 60) < 0.0001)
    #expect(result.placements.map(\.column) == [0, 0, 0, 1, 1])
    #expect(result.placements.map(\.y) == [0, 20, 50, 0, 40])
    let sequential = twColumnRun(blocks, count: 2, fill: .auto, height: 50)
    #expect(sequential.columns == 3 && sequential.height == 50)
    #expect(sequential.placements.map(\.column) == [0, 0, 1, 1, 2])
    let unbounded = twColumnRun(blocks, count: 2, fill: .auto, height: nil)
    #expect(unbounded.columns == 1 && unbounded.height == 120)
    var forced = blocks
    forced[1].fragment.before = true
    forced[2].fragment.after = true
    let forcedRun = twColumnRun(forced, count: 2, fill: .balance, height: nil)
    #expect(forcedRun.placements.map(\.column) == [0, 1, 1, 2, 2])
    let oversized = twColumnRun([TWColumnBlock(height: 80, fragment: TWColumnFragment()), TWColumnBlock(height: 20, fragment: TWColumnFragment())],
                                count: 2, fill: .auto, height: 50)
    #expect(oversized.height == 80 && oversized.placements[1].column == 1)
}

#if os(macOS)
import AppKit

@MainActor @Test func columnsRenderAtomicFlowSpannersAndNativeRTLWithoutClippingOverflow() throws {
    for rtl in [false, true] {
        let content = TW.ColumnsLayout(count: 2, columnGap: 10) {
            Color(.sRGB, red: 1, green: 0, blue: 0).frame(height: 20)
            Color(.sRGB, red: 0, green: 1, blue: 0).frame(height: 30)
            Color(.sRGB, red: 0, green: 0, blue: 1).frame(height: 10)
            Color(.sRGB, red: 1, green: 1, blue: 0).frame(height: 40)
            Color(.sRGB, red: 1, green: 0, blue: 1).frame(height: 20)
            Color(.sRGB, red: 1, green: 0.5, blue: 0).frame(height: 10).columnSpanAll()
            Color(.sRGB, red: 0, green: 1, blue: 1).frame(height: 20)
            Color(.sRGB, red: 0, green: 0, blue: 0).frame(height: 20)
        }.frame(width: 210).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: content).cgImage)
        #expect(image.width == 210 && image.height == 90)
        func sample(_ x: Int, _ y: Int) throws -> [UInt8] { try pixel(image: image, x: rtl ? 209 - x : x, y: y) }
        #expect(try sample(5, 5)[0] > 240)
        #expect(try sample(5, 25)[1] > 100)
        #expect(try sample(5, 55)[2] > 240)
        #expect(try sample(115, 5)[0] > 240 && sample(115, 5)[1] > 240)
        #expect(try sample(105, 5)[3] == 0)
        #expect(try sample(105, 65)[0] > 240 && sample(105, 65)[3] == 255)
        #expect(try sample(5, 75)[1] > 240 && sample(5, 75)[2] > 240)
        #expect(try sample(115, 75)[0] == 0 && sample(115, 75)[3] == 255)
    }
}

@MainActor @Observable private final class ColumnInputState {
    var count = 2
    var forced = false
    var rtl = false
    var text = "Kept"
}
private struct ColumnInputScene: View {
    let state: ColumnInputState
    var body: some View {
        @Bindable var state = state
        TW.ColumnsLayout(count: state.count, columnGap: 10) {
            Color(.sRGB, red: 1, green: 0, blue: 0).frame(height: 20)
            TextField("Input", text: $state.text).textFieldStyle(.plain).frame(height: 30).breakBeforeColumn(state.forced)
            Color(.sRGB, red: 0, green: 0, blue: 1).frame(height: 20)
        }.frame(width: 310).environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
    }
}

extension NativeControlTests {
    @Test func columnsKeepTheOriginalNativeInputAndMarkedTextDuringRefragmentation() async throws {
        _ = NSApplication.shared
        let state = ColumnInputState()
        let host = NSHostingView(rootView: ColumnInputScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 310, height: 120)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        @MainActor func field(_ view: NSView) -> NSTextField? {
            if let field = view as? NSTextField { return field }
            return view.subviews.lazy.compactMap { field($0) }.first
        }
        host.layoutSubtreeIfNeeded()
        let original = try #require(field(host))
        try #require(window.makeFirstResponder(original))
        let editor = try #require(original.currentEditor() as? NSTextView)
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 1, length: 2))
        let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
        for columns in [3, 1, 2] { for rtl in [true, false] { for forced in [true, false] {
            state.count = columns; state.rtl = rtl; state.forced = forced
            try await Task.sleep(for: .milliseconds(30))
            host.layoutSubtreeIfNeeded()
            #expect(field(host) === original && original.currentEditor() === editor)
            #expect(window.firstResponder === editor && editor.hasMarkedText())
            #expect(editor.markedRange() == marked && editor.selectedRange() == selected && editor.string == text)
        } } }
        editor.unmarkText()
        editor.insertText("!", replacementRange: editor.selectedRange())
        _ = window.makeFirstResponder(nil)
        #expect(state.text.contains("!"))
    }
}
#endif
