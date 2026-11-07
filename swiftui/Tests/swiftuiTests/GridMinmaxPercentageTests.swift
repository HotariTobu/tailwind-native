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
    let samples: PercentMinmaxSamples?
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { subviews[0].sizeThatFits(proposal) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        samples?.record(name, bounds)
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
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let redPixel: [UInt8] = [255, 0, 0, 255], bluePixel: [UInt8] = [0, 0, 255, 255]
    let exterior: CGFloat = 160
    for (track, definite, cyclic, _, _) in percentMinmaxCases {
        for offer: CGFloat? in [200, nil] {
            for rtl in [false, true] {
                let direction: LayoutDirection = rtl ? .rightToLeft : .leftToRight
                let first = offer == nil ? cyclic : definite
                let container = offer ?? (track == .minmax(minimum: .percent(25), maximum: .points(20)) ? 68 : 168)
                let samples = PercentMinmaxSamples()
                let candidate = TWGridLayout(columns: [track, .points(40)], rows: [.points(20), .points(20)], gapX: 2) {
                    PercentMinmaxContract { Color.clear }.minW(0).gridItem(row: 1, column: 1)
                    PercentMinmaxProbe(name: "track", samples: samples) { red }.gridItem(row: 2, column: 1, stretchWidth: true)
                    PercentMinmaxProbe(name: "next", samples: samples) { blue }.gridItem(row: 2, column: 2, stretchWidth: true)
                }.frame(width: offer).padding(.horizontal, exterior).environment(\.layoutDirection, direction)
                let native = VStack(spacing: 0) {
                    Color.clear.frame(width: container, height: 20)
                    HStack(spacing: 8) {
                        red.frame(width: first, height: 20)
                        blue.frame(width: 40, height: 20)
                    }.frame(width: container, alignment: .leading)
                }.padding(.horizontal, exterior).environment(\.layoutDirection, direction)
                let rendered = try renderedImage(candidate)
                let reference = try renderedImage(native)
                let firstStart = Int(exterior + (rtl ? container - first : 0))
                let nextStart = Int(exterior + (rtl ? container - first - 48 : first + 8))
                let label = Comment(rawValue: "offer=\(offer as Any), track=\(track), rtl=\(rtl), native x/width=\(firstStart)/\(first), \(nextStart)/40, callbacks=\(samples.bounds("track") as Any), \(samples.bounds("next") as Any)")
                #expect(reference.width == Int(container + 2 * exterior) && reference.height == 40, label)
                #expect(rendered.width == reference.width && rendered.height == reference.height, label)
                if first > 0 {
                    for x in [firstStart, firstStart + Int(first) - 1] {
                        #expect(try pixel(image: reference, x: x, y: 20) == redPixel, label)
                    }
                }
                for x in [nextStart, nextStart + 39] {
                    #expect(try pixel(image: reference, x: x, y: 20) == bluePixel, label)
                }
                let gapStart = rtl ? nextStart + 40 : firstStart + Int(first)
                for x in [gapStart, gapStart + 7] {
                    #expect(try pixel(image: reference, x: x, y: 20)[3] == 0, label)
                }
                let actualPixels = try #require(rendered.dataProvider?.data) as Data
                let nativePixels = try #require(reference.dataProvider?.data) as Data
                if actualPixels != nativePixels, rendered.height > 20 {
                    func span(_ rgba: [UInt8]) -> String {
                        let row = 20 * rendered.bytesPerRow
                        let indices = (0..<rendered.width).filter { x in
                            let start = row + 4 * x
                            return start + 4 <= actualPixels.count
                                && actualPixels[start..<(start + 4)].elementsEqual(rgba)
                        }
                        return "\(indices.first as Any)...\(indices.last as Any) (\(indices.count))"
                    }
                    print("GRID_PERCENT_MINMAX_PAINTED", label.rawValue, "red", span(redPixel), "blue", span(bluePixel))
                }
                #expect(actualPixels == nativePixels, label)
            }
        }
    }
}

@MainActor @Test func percentageMinmaxRowsRetainBlockMinimumAndIntrinsicContainerBeforeResolution() throws {
    for (track, _, _, definite, cyclic) in percentMinmaxCases { for height: CGFloat? in [200, nil] {
        let grid = TWGridLayout(columns: [.points(120), .points(1)], rows: [track, .points(40)], gapY: 2) {
            PercentMinmaxContract(height: 80) { Color.clear }.gridItem(row: 1, column: 1)
            PercentMinmaxProbe(name: "track", samples: nil) { Color.red }.gridItem(row: 1, column: 2, stretchHeight: true)
        }.frame(height: height)
        let image = try #require(ImageRenderer(content: grid).cgImage)
        let rowHeight = height == nil ? cyclic : definite
        let containerHeight = height ?? (track == .minmax(minimum: .percent(25), maximum: .points(20)) ? 68 : 128)
        let label = Comment(rawValue: "track=\(track), offer=\(height as Any), expected row=\(rowHeight)")
        #expect(image.width == 121 && image.height == Int(containerHeight), label)

        // Enlarge the render target outside the grid to capture any overflow,
        // including a transparent pixel immediately after the expected row.
        let captureHeight = max(containerHeight, rowHeight) + 1
        let captured = try #require(ImageRenderer(content: grid.padding(.bottom, captureHeight - containerHeight)).cgImage)
        let native = HStack(alignment: .top, spacing: 0) {
            Color.clear.frame(width: 120, height: captureHeight)
            Color.red.frame(width: 1, height: rowHeight)
        }
        let reference = try #require(ImageRenderer(content: native).cgImage)
        #expect(reference.width == 121 && reference.height == Int(captureHeight), label)
        #expect(try pixel(image: reference, x: 120, y: Int(rowHeight))[3] == 0, label)
        if rowHeight > 0 {
            #expect(try pixel(image: reference, x: 120, y: Int(rowHeight) - 1)[3] == 255, label)
        }
        let actualPixels = try #require(captured.dataProvider?.data) as Data
        let nativePixels = try #require(reference.dataProvider?.data) as Data
        #expect(captured.width == reference.width && captured.height == reference.height, label)
        #expect(actualPixels == nativePixels, label)
        if captured.width > 120, actualPixels != nativePixels {
            let paintedRows = try (0..<captured.height).filter { try pixel(image: captured, x: 120, y: $0)[3] > 0 }
            print("GRID_PERCENT_MINMAX_ROW_PAINTED", label.rawValue,
                "painted y", paintedRows.first as Any, paintedRows.last as Any, "count", paintedRows.count)
        }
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
        let canvasWidth = width ?? 168
        let trackWidth: CGFloat = width == nil ? 84 : 100
        let reference = VStack(spacing: 0) {
            Color.clear.frame(height: 20)
            HStack(spacing: 8) {
                Color.clear.frame(width: 40, height: 20)
                Color.red.frame(width: trackWidth, height: 20)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.frame(width: canvasWidth)
        let actual = try renderedImage(grid)
        let native = try renderedImage(reference)
        let label = Comment(rawValue: "nested=\(nested), width=\(width as Any), track=\(trackWidth), callback=\(samples.bounds("track") as Any)")
        #expect(native.width == Int(canvasWidth) && native.height == 40, label)
        #expect(actual.width == native.width && actual.height == native.height, label)
        #expect(try pixel(image: native, x: 47, y: 20)[3] == 0, label)
        #expect(try pixel(image: native, x: Int(trackWidth) + 47, y: 20)[3] == 255, label)
        #expect(try pixel(image: native, x: Int(trackWidth) + 48, y: 20)[3] == 0, label)
        let actualPixels = try #require(actual.dataProvider?.data) as Data
        let nativePixels = try #require(native.dataProvider?.data) as Data
        #expect(actualPixels == nativePixels, label)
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
