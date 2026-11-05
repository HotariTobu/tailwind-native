import SwiftUI
import Testing
import Synchronization
@testable import swiftui

#if os(macOS)
@MainActor @Observable private final class AbsoluteGridAllocationState {
    var absolute = false
    var grid = true
    var width = 300.0
    var height = 120.0
    var rtl = false
    var text = "Kept"
}

private struct AbsoluteGridAllocationScene<Content: View>: View {
    @Bindable var state: AbsoluteGridAllocationState
    let content: Content
    var body: some View {
        let layout = state.grid ? AnyLayout(TWGridLayout(columns: 2, rows: 2))
            : AnyLayout(TWFlexLayout(direction: .row, wrap: .nowrap, gapX: 0, gapY: 0,
                                    justify: .start, items: .start, contentAlignment: .start))
        layout {
            content.gridItem(row: 1, column: state.absolute ? 2 : 0, rowEnd: 2, columnEnd: state.absolute ? 3 : 0)
                .absolute(top: 5, start: 2.5, enabled: state.absolute).wFraction(0.5).hFraction(1)
            Color.clear.size(5)
        }.frame(width: state.width, height: state.height)
            .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
    }
}

@MainActor private func absoluteGridAllocationField(_ view: NSView) -> NSTextField? {
    if let field = view as? NSTextField, field.isEditable { return field }
    return view.subviews.lazy.compactMap(absoluteGridAllocationField).first
}

private let absoluteGridAllocationCases: [(Bool, Bool, Double, Double)] = [
    (true, false, 300.0, 120.0), (true, true, 300, 120),
    (true, true, 400, 160), (false, true, 400, 160),
    (false, true, 320, 140), (true, true, 320, 140),
    (true, false, 320, 140), (false, false, 320, 140),
    (true, false, 300, 120), (true, true, 300, 120), (true, false, 300, 120)
]

private final class AbsoluteGridAllocationSamples: Sendable {
    let value = Mutex(CGSize.zero)
}
private struct AbsoluteGridAllocationProbe: Layout {
    let samples: AbsoluteGridAllocationSamples
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(proposal)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        samples.value.withLock { $0 = bounds.size }
        subviews[0].place(at: bounds.origin, proposal: proposal)
    }
}

@MainActor @Test func absoluteGridFractionAllocationsMatchTheirSelectedAreaAndNormalFlow() throws {
    let state = AbsoluteGridAllocationState()
    for rtl in [false, true] {
        for (grid, absolute, width, height) in absoluteGridAllocationCases {
            state.rtl = rtl; state.grid = grid; state.absolute = absolute
            state.width = width; state.height = height
            let samples = AbsoluteGridAllocationSamples()
            let view = AbsoluteGridAllocationScene(state: state,
                content: AbsoluteGridAllocationProbe(samples: samples) { Color.red })
            let image = try #require(ImageRenderer(content: view).cgImage)
            #expect(image.width == Int(width) && image.height == Int(height))
            #expect(samples.value.withLock { $0 } == CGSize(width: width * (grid ? 0.25 : 0.5), height: height * (grid ? 0.5 : 1)))
        }
    }
}

extension NativeControlTests {
    @Test func absoluteGridAllocationSettlesAndRefreshesAcrossNativeOwners() async throws {
        _ = NSApplication.shared
        let state = AbsoluteGridAllocationState()
        let host = NSHostingView(rootView: AbsoluteGridAllocationScene(state: state,
            content: TextField("Input", text: Binding(get: { state.text }, set: { state.text = $0 })).textFieldStyle(.plain)))
        let baseline = NSHostingView(rootView: AnyView(TextField("Input", text: .constant("Kept")).textFieldStyle(.plain)))
        baseline.frame.size = CGSize(width: 500, height: 240)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 500, height: 240),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let field = try #require(absoluteGridAllocationField(host))
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0),
                             replacementRange: NSRange(location: 1, length: 2))
        let text = editor.string, marked = editor.markedRange(), selection = editor.selectedRange()
        try #require(marked.location != NSNotFound)
        for rtl in [false, true] {
            for (grid, absolute, width, height) in absoluteGridAllocationCases {
                state.rtl = rtl; state.grid = grid; state.absolute = absolute
                state.width = width; state.height = height
                let expected = CGSize(width: width * (grid ? 0.25 : 0.5), height: height * (grid ? 0.5 : 1))
                baseline.rootView = AnyView(TextField("Input", text: .constant("Kept")).textFieldStyle(.plain)
                    .frame(width: expected.width, height: expected.height))
                try await Task.sleep(for: .milliseconds(30))
                host.layoutSubtreeIfNeeded()
                #expect(absoluteGridAllocationField(host) === field)
                #expect(window.firstResponder === editor)
                #expect(editor.string == text && editor.markedRange() == marked && editor.selectedRange() == selection)
                // AppKit retains native text insets and line height inside the SwiftUI allocation.
                baseline.layoutSubtreeIfNeeded()
                let standardField = try #require(absoluteGridAllocationField(baseline))
                #expect(field.bounds.size == standardField.bounds.size)
                #expect(field.bounds.width > 0 && field.bounds.height > 0)
            }
        }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.text == expected)
        #expect(window.firstResponder === editor)
    }
}
#endif
