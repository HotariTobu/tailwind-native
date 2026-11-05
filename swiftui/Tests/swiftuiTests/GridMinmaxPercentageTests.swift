import SwiftUI
import Testing
import Synchronization
@testable import swiftui

#if os(macOS)
private final class PercentMinmaxSamples: Sendable {
    let values = Mutex([String: CGRect]())
    func record(_ key: String, _ value: CGRect) { values.withLock { $0[key] = value } }
    func bounds(_ key: String) -> CGRect? { values.withLock { $0[key] } }
}
private struct PercentMinmaxProbe: Layout {
    let name: String
    let samples: PercentMinmaxSamples
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { subviews[0].sizeThatFits(proposal) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        samples.record(name, bounds)
        subviews[0].place(at: bounds.origin, proposal: proposal)
    }
}
private struct PercentMinmaxContract: Layout {
    var minimum: CGFloat = 20
    var maximum: CGFloat = 120
    var height: CGFloat = 20
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: max(minimum, min(maximum, proposal.width ?? maximum)), height: height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

private let percentMinmaxCases: [(TW.GridTrack, CGFloat, CGFloat, CGFloat, CGFloat)] = [
    (.minmax(minimum: .percent(25), maximum: .maxContent), 120, 120, 80, 80),
    (.minmax(minimum: .minContent, maximum: .percent(25)), 50, 42, 80, 80),
    (.minmax(minimum: .percent(25), maximum: .percent(50)), 100, 84, 100, 64),
    (.minmax(minimum: .percent(125), maximum: .percent(10)), 250, 210, 250, 160),
    (.minmax(minimum: 0, maximum: .percent(25)), 50, 42, 50, 32),
    (.minmax(minimum: .percent(25), fr: 1), 152, 120, 152, 80),
    (.minmax(minimum: .percent(25), maximum: .auto), 152, 120, 152, 80),
    (.minmax(minimum: .percent(25), maximum: .points(20)), 50, 20, 50, 20),
    (.minmax(minimum: .percent(0), maximum: .percent(0)), 0, 0, 0, 0)
]

@MainActor @Test func percentageMinmaxBoundsResolveIndependentlyWithCyclicColumnsAndRtl() throws {
    for (track, definite, cyclic, _, _) in percentMinmaxCases {
        for width: CGFloat? in [200, nil] { for rtl in [false, true] {
            let samples = PercentMinmaxSamples()
            let grid = TWGridLayout(columns: [track, .points(40)], rows: [.points(20), .points(20)], gapX: 2) {
                PercentMinmaxContract { Color.clear }.minW(0).gridItem(row: 1, column: 1)
                PercentMinmaxProbe(name: "track", samples: samples) { Color.red }.gridItem(row: 2, column: 1, stretchWidth: true)
                PercentMinmaxProbe(name: "next", samples: samples) { Color.blue }.gridItem(row: 2, column: 2, stretchWidth: true)
            }.frame(width: width).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            let image = try #require(ImageRenderer(content: grid).cgImage)
            let cell = try #require(samples.bounds("track")), next = try #require(samples.bounds("next"))
            #expect(abs(cell.width - (width == nil ? cyclic : definite)) < 0.0001)
            #expect(image.width == Int(width ?? (track == .minmax(minimum: .percent(25), maximum: .points(20)) ? 68 : 168)))
            #expect(abs((rtl ? cell.minX-next.maxX : next.minX-cell.maxX) - 8) < 0.0001)
        }}
    }
}

@MainActor @Test func percentageMinmaxRowsRetainBlockMinimumAndIntrinsicContainerBeforeResolution() throws {
    for (track, _, _, definite, cyclic) in percentMinmaxCases { for height: CGFloat? in [200, nil] {
        let samples = PercentMinmaxSamples()
        let grid = TWGridLayout(columns: [.points(120), .points(1)], rows: [track, .points(40)], gapY: 2) {
            PercentMinmaxContract(height: 80) { Color.clear }.gridItem(row: 1, column: 1)
            PercentMinmaxProbe(name: "track", samples: samples) { Color.red }.gridItem(row: 1, column: 2, stretchHeight: true)
        }.frame(height: height)
        let image = try #require(ImageRenderer(content: grid).cgImage)
        #expect(abs((samples.bounds("track")?.height ?? -1) - (height == nil ? cyclic : definite)) < 0.0001)
        #expect(image.height == Int(height ?? (track == .minmax(minimum: .percent(25), maximum: .points(20)) ? 68 : 128)))
    }}
}

@MainActor @Test func percentageMinmaxImplicitTracksAndSubgridPreserveIndependentBounds() throws {
    for nested in [false, true] { for width: CGFloat? in [200, nil] {
        let samples = PercentMinmaxSamples()
        let grid = TWGridLayout(columns: [.points(40)], rows: [.points(20), .points(20)], gapX: 2,
                                autoColumns: [.minmax(minimum: .percent(25), maximum: .percent(50))]) {
            if nested {
                TWGridLayout(columns: 1, rows: [.points(20)]) {
                    PercentMinmaxContract { Color.clear }.minW(0).gridItem(column: 1)
                }.subgridColumns().gridItem(row: 1, column: 2)
            } else { PercentMinmaxContract { Color.clear }.minW(0).gridItem(row: 1, column: 2) }
            PercentMinmaxProbe(name: "track", samples: samples) { Color.red }.gridItem(row: 2, column: 2, stretchWidth: true)
        }.frame(width: width)
        let image = try #require(ImageRenderer(content: grid).cgImage)
        #expect(abs((samples.bounds("track")?.width ?? -1) - (width == nil ? 84 : 100)) < 0.0001)
        #expect(image.width == Int(width ?? 168))
    }}
}
#endif

#if os(macOS)
@MainActor @Observable private final class PercentageMinmaxGridInputState {
    var width = 200.0
    var minimum: TW.GridMinimum = .auto
    var maximum: TW.GridMaximum = .fr(1)
    var rtl = false
    var text = "Kept"
    var columnWidth = 0.0
}
private struct PercentageMinmaxGridInputScene: View {
    @Bindable var state: PercentageMinmaxGridInputState
    var body: some View {
        TWGridLayout(columns: [.minmax(minimum: state.minimum, maximum: state.maximum), .fr(1)], rows: [.points(60)], gapX: 2) {
            PercentMinmaxContract { Color.clear }.frame(minWidth: 0, maxWidth: .infinity).onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { state.columnWidth = $0 }
            TextField("Input", text: $state.text).textFieldStyle(.plain).wFull().hFull()
        }.frame(width: state.width, height: 60)
            .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
    }
}
@MainActor private func percentageMinmaxGridField(in view: NSView) -> NSTextField? {
    if let field = view as? NSTextField, field.isEditable { return field }
    return view.subviews.lazy.compactMap { percentageMinmaxGridField(in: $0) }.first
}

extension NativeControlTests {
    @Test func percentageMinmaxGridUpdatesKeepTheNativeEditorSelectionAndComposition() async throws {
        _ = NSApplication.shared
        let state = PercentageMinmaxGridInputState()
        let host = NSHostingView(rootView: PercentageMinmaxGridInputScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 80),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let field = try #require(percentageMinmaxGridField(in: host))
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0),
            replacementRange: NSRange(location: 1, length: 2))
        let marked = editor.markedRange()
        let selection = editor.selectedRange()
        let text = editor.string
        try #require(marked.location != NSNotFound)
        var nativeWidths = Set<CGFloat>()
        for rtl in [false, true] {
            for width in [200.0, 240.0] {
                for (minimum, maximum, expectedFraction) in [
                    (TW.GridMinimum.percent(25), TW.GridMaximum.percent(50), 0.5),
                    (.percent(25), .maxContent, 0),
                    (.minContent, .percent(25), 0.25),
                    (.percent(125), .percent(10), 1.25),
                    (.percent(25), .fr(1), -1)
                ] {
                        state.rtl = rtl; state.width = width; state.minimum = minimum; state.maximum = maximum
                        try await Task.sleep(for: .milliseconds(30))
                        host.layoutSubtreeIfNeeded()
                        let expected = expectedFraction == -1 ? (width - 8) / 2 : expectedFraction == 0 ? 120 : width * expectedFraction
                        #expect(state.columnWidth == expected)
                        nativeWidths.insert(field.bounds.width)
                        #expect(percentageMinmaxGridField(in: host) === field)
                        #expect(window.firstResponder.map(ObjectIdentifier.init) == ObjectIdentifier(editor))
                        #expect(editor.markedRange() == marked)
                        #expect(editor.selectedRange() == selection)
                        #expect(editor.string == text)
                }
            }
        }
        #expect(nativeWidths.count > 1)
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.text == expected)
        #expect(window.firstResponder.map(ObjectIdentifier.init) == ObjectIdentifier(editor))
    }
}
#endif
