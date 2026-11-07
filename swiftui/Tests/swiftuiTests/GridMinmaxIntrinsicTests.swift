import SwiftUI
import Testing
import Synchronization
@testable import swiftui

@Test func gridFlexibleIntrinsicFloorsUseCssRatiosAndContinuousSubunitWeights() {
    for (factors, expected) in [([CGFloat(1), 2], [CGFloat(100) / 3, CGFloat(200) / 3]), ([0.2, 0.3], [45, 55]), ([0, 0], [50, 50])] {
        var bases: [CGFloat] = [0, 0]
        twGridGrowFlexibleMinimums(bases: &bases, eligible: [true, true], factors: factors, contributions: [(0..<2, 100)], gap: 0)
        #expect(zip(bases, expected).allSatisfy { abs($0 - $1) < 0.0001 })
    }
    let contributions: [(Range<Int>, CGFloat)] = [(0..<2, 120), (1..<3, 90)]
    for values in [contributions, contributions.reversed().map { $0 }] {
        var bases: [CGFloat] = [0, 0, 0]
        twGridGrowFlexibleMinimums(bases: &bases, eligible: [true, true, true], factors: [1, 2, 1], contributions: values, gap: 0)
        #expect(bases == [40, 80, 30])
    }
}

#if os(macOS)
private final class MinmaxSamples: Sendable {
    let values = Mutex([String: CGRect]())
    func record(_ key: String, _ value: CGRect) { values.withLock { $0[key] = value } }
    func bounds(_ key: String) -> CGRect? { values.withLock { $0[key] } }
}
private struct MinmaxProbe: Layout {
    let name: String
    let samples: MinmaxSamples
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { subviews[0].sizeThatFits(proposal) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        samples.record(name, bounds)
        subviews[0].place(at: bounds.origin, proposal: proposal)
    }
}
private struct MinmaxContract: Layout {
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

@MainActor @Test func intrinsicMinmaxColumnMinimumsRemainDistinctWithFlexibleMaximumsAndExplicitZero() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let exterior: CGFloat = 128
    for width: CGFloat in [40, 200] {
        for (minimum, floor) in [(TW.GridMinimum.auto, 20.0), (.minContent, 20), (.maxContent, 120)] {
            for zero in [false, true] {
                let samples = MinmaxSamples()
                let grid = TWGridLayout(columns: [.minmax(minimum: minimum, fr: 1), .points(40)], rows: [.points(20), .points(20)], gapX: 2) {
                    if zero { MinmaxContract { Color.clear }.minW(0).gridItem(row: 1, column: 1) }
                    else { MinmaxContract { Color.clear }.gridItem(row: 1, column: 1) }
                    MinmaxProbe(name: "track", samples: samples) { red }.gridItem(row: 2, column: 1, stretchWidth: true)
                    blue.gridItem(row: 2, column: 2, stretchWidth: true)
                }.frame(width: width).padding(.horizontal, exterior)
                let expected: CGFloat = width == 200 ? 152 : minimum == .auto && zero ? 0 : CGFloat(floor)
                let reference = VStack(spacing: 0) {
                    Color.clear.frame(width: width, height: 20)
                    HStack(spacing: 8) {
                        red.frame(width: expected, height: 20)
                        blue.frame(width: 40, height: 20)
                    }.frame(width: width, alignment: .leading)
                }.padding(.horizontal, exterior)
                let actual = try renderedImage(grid)
                let native = try renderedImage(reference)
                let label = Comment(rawValue: "width=\(width), minimum=\(minimum), zero=\(zero), expected=\(expected), callback=\(samples.bounds("track") as Any)")
                #expect(native.width == Int(width + 2 * exterior) && native.height == 40, label)
                #expect(actual.width == native.width && actual.height == native.height, label)
                let split = Int(exterior + expected)
                #expect(try pixel(image: native, x: split, y: 20)[3] == 0, label)
                #expect(try pixel(image: native, x: split + 8, y: 20) == [0, 0, 255, 255], label)
                #expect(try pixel(image: native, x: split + 47, y: 20) == [0, 0, 255, 255], label)
                if expected > 0 {
                    #expect(try pixel(image: native, x: Int(exterior), y: 20) == [255, 0, 0, 255], label)
                    #expect(try pixel(image: native, x: split - 1, y: 20) == [255, 0, 0, 255], label)
                }
                let actualPixels = try #require(actual.dataProvider?.data) as Data
                let nativePixels = try #require(native.dataProvider?.data) as Data
                #expect(actualPixels == nativePixels, label)
            }
        }
    }
}

@MainActor @Test func intrinsicMinmaxMaximumsGrowIndependentlyAndOnlyAutoStretches() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let exterior: CGFloat = 128
    for offer: CGFloat? in [40, 200, nil] {
        for (maximum, ideal) in [(TW.GridMaximum.minContent, 20.0), (.maxContent, 120), (.auto, 152)] {
            for rtl in [false, true] {
                let direction: LayoutDirection = rtl ? .rightToLeft : .leftToRight
                let firstWidth: CGFloat = offer == 40 ? 20 : offer == nil && maximum == .auto ? 120 : ideal
                let containerWidth = offer ?? firstWidth + 48
                let samples = MinmaxSamples()
                let grid = TWGridLayout(columns: [.minmax(minimum: 20, maximum: maximum), .points(40)],
                    rows: [.points(20), .points(20)], gapX: 2) {
                    MinmaxContract { Color.clear }.gridItem(row: 1, column: 1)
                    MinmaxProbe(name: "track", samples: samples) { red }
                        .gridItem(row: 2, column: 1, stretchWidth: true)
                    MinmaxProbe(name: "next", samples: samples) { blue }
                        .gridItem(row: 2, column: 2, stretchWidth: true)
                }.frame(width: offer)
                    .padding(.horizontal, exterior)
                    .environment(\.layoutDirection, direction)
                let native = VStack(spacing: 0) {
                    Color.clear.frame(width: containerWidth, height: 20)
                    HStack(spacing: 8) {
                        red.frame(width: firstWidth, height: 20)
                        blue.frame(width: 40, height: 20)
                    }.frame(width: containerWidth, alignment: .leading)
                }.padding(.horizontal, exterior)
                    .environment(\.layoutDirection, direction)
                let rendered = try renderedImage(grid)
                let reference = try renderedImage(native)
                let firstStart = Int(exterior + (rtl ? containerWidth - firstWidth : 0))
                let nextStart = Int(exterior + (rtl ? containerWidth - firstWidth - 48 : firstWidth + 8))
                let label = Comment(rawValue: "offer=\(offer as Any), maximum=\(maximum), rtl=\(rtl), native x/width=\(firstStart)/\(firstWidth), \(nextStart)/40, callbacks=\(samples.bounds("track") as Any), \(samples.bounds("next") as Any)")
                #expect(reference.width == Int(containerWidth + 2 * exterior) && reference.height == 40, label)
                #expect(rendered.width == reference.width && rendered.height == reference.height, label)
                for x in [firstStart, firstStart + Int(firstWidth) - 1] {
                    #expect(try pixel(image: reference, x: x, y: 20) == [255, 0, 0, 255], label)
                }
                for x in [nextStart, nextStart + 39] {
                    #expect(try pixel(image: reference, x: x, y: 20) == [0, 0, 255, 255], label)
                }
                let gapStart = rtl ? nextStart + 40 : firstStart + Int(firstWidth)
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
                    print("GRID_MINMAX_PAINTED", label.rawValue, "red", span([255, 0, 0, 255]),
                          "blue", span([0, 0, 255, 255]))
                }
                #expect(actualPixels == nativePixels, label)
            }
        }
    }
}

@MainActor @Test func intrinsicMinmaxAutomaticMinimumRespectsFixedMaximumAndAuthorConstraints() throws {
    for preferred in [false, true] {
        for minimum: Double? in [nil, 0, 20] {
            let samples = MinmaxSamples()
            let grid = TWGridLayout(columns: [.minmax(minimum: .auto, maximum: .points(10))], rows: [.points(20), .points(20)]) {
                if let minimum {
                    if preferred { MinmaxContract { Color.clear }.w(15).minW(minimum).gridItem(row: 1, column: 1) }
                    else { MinmaxContract { Color.clear }.minW(minimum).gridItem(row: 1, column: 1) }
                } else {
                    if preferred { MinmaxContract { Color.clear }.w(15).gridItem(row: 1, column: 1) }
                    else { MinmaxContract { Color.clear }.gridItem(row: 1, column: 1) }
                }
                MinmaxProbe(name: "track", samples: samples) { Color.red }.gridItem(row: 2, column: 1, stretchWidth: true)
            }.frame(width: 200)
            let width: CGFloat = minimum == 20 ? 80 : preferred ? 60 : 10
            let reference = VStack(spacing: 0) {
                Color.clear.frame(height: 20)
                Color.red.frame(width: width, height: 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.frame(width: 200)
            let actual = try renderedImage(grid)
            let native = try renderedImage(reference)
            let label = Comment(rawValue: "preferred=\(preferred), minimum=\(minimum as Any), track=\(width), callback=\(samples.bounds("track") as Any)")
            #expect(native.width == 200 && native.height == 40, label)
            #expect(actual.width == native.width && actual.height == native.height, label)
            #expect(try pixel(image: native, x: Int(width) - 1, y: 20)[3] == 255, label)
            #expect(try pixel(image: native, x: Int(width), y: 20)[3] == 0, label)
            let actualPixels = try #require(actual.dataProvider?.data) as Data
            let nativePixels = try #require(native.dataProvider?.data) as Data
            #expect(actualPixels == nativePixels, label)
        }
    }
}

@MainActor @Test func intrinsicMinmaxRowsKeepLaidOutBlockMinimumAndHonorExplicitAutomaticMinimum() throws {
    for height: CGFloat? in [40, 200, nil] {
        for minimum in [TW.GridMinimum.auto, .minContent, .maxContent] {
            for explicit in [false, true] {
                let samples = MinmaxSamples()
                let grid = TWGridLayout(columns: [.points(80), .points(1)], rows: [.minmax(minimum: minimum, fr: 1), .points(40)], gapY: 2) {
                    if explicit { MinmaxContract(height: 80) { Color.clear }.minH(5).gridItem(row: 1, column: 1) }
                    else { MinmaxContract(height: 80) { Color.clear }.gridItem(row: 1, column: 1) }
                    MinmaxProbe(name: "track", samples: samples) { Color.red }.gridItem(row: 1, column: 2, stretchHeight: true)
                }.frame(height: height)
                let image = try #require(ImageRenderer(content: grid).cgImage)
                let expected: CGFloat = height == 200 ? 152 : height == nil ? 80 : explicit && minimum == .auto ? 20 : 80
                #expect(samples.bounds("track")?.height == expected)
                #expect(image.height == Int(height ?? 128))
            }
        }
    }
}

@MainActor @Test func intrinsicMinmaxSpanningFlexibleMinimumsSurviveSubgridAndExplicitZero() throws {
    for nested in [false, true] {
        for minimum in [TW.GridMinimum.auto, .minContent, .maxContent] {
            let samples = MinmaxSamples()
            let mounted = MinmaxSamples()
            let coordinate = "spanning-flexible-native-geometry"
            let remaining: CGFloat = minimum == .auto ? 0 : minimum == .minContent ? 12 : 112
            let grid = TWGridLayout(columns: [.minmax(minimum: minimum, fr: 1), .minmax(minimum: minimum, fr: 2)], rows: [.points(20), .points(20)], gapX: 2) {
                if nested {
                    TWGridLayout(columns: 2, rows: [.points(20)]) {
                        MinmaxContract { Color.clear }.gridItem(columnSpan: 2)
                    }.subgridColumns().gridItem(row: 1, column: 1, columnSpan: 2)
                } else { MinmaxContract { Color.clear }.gridItem(row: 1, column: 1, columnSpan: 2) }
                MinmaxProbe(name: "first", samples: samples) { Color.red }
                    .onGeometryChange(for:CGRect.self,of:{$0.frame(in:.named(coordinate))}) { mounted.record("first",$0) }
                    .gridItem(row: 2, column: 1, stretchWidth: true)
                MinmaxProbe(name: "second", samples: samples) { Color.blue }
                    .onGeometryChange(for:CGRect.self,of:{$0.frame(in:.named(coordinate))}) { mounted.record("second",$0) }
                    .gridItem(row: 2, column: 2, stretchWidth: true)
            }.frame(width: 8).coordinateSpace(name:coordinate)
            _ = try #require(ImageRenderer(content: grid).cgImage)
            if remaining == 0 {
                #expect(samples.bounds("first")?.width == 0)
                #expect(samples.bounds("second")?.width == 0)
            } else {
                // SwiftUI can call placeSubviews again for an unmounted measurement.
                // Compare the displayed geometry when these tracks have positive width.
                let native = MinmaxSamples()
                let reference = VStack(spacing:0) {
                    Color.clear.frame(width:8,height:20)
                    HStack(spacing:8) {
                        Color.red.frame(width:remaining / 3,height:20)
                            .onGeometryChange(for:CGRect.self,of:{$0.frame(in:.named(coordinate))}) { native.record("first",$0) }
                        Color.blue.frame(width:remaining * 2 / 3,height:20)
                            .onGeometryChange(for:CGRect.self,of:{$0.frame(in:.named(coordinate))}) { native.record("second",$0) }
                    }.frame(width:8,alignment:.leading)
                }.coordinateSpace(name:coordinate)
                _ = try #require(ImageRenderer(content:reference).cgImage)
                for key in ["first","second"] {
                    let expected = try #require(native.bounds(key))
                    let actual = try #require(mounted.bounds(key))
                    #expect(abs(actual.minX - expected.minX) < 0.0001 && abs(actual.minY - expected.minY) < 0.0001)
                    #expect(abs(actual.width - expected.width) < 0.0001 && abs(actual.height - expected.height) < 0.0001)
                }
            }
        }
    }
}
@MainActor @Test func intrinsicMinmaxFreezesFiniteGrowthLimitsBeforeLargerColumnAndRowSpans() throws {
    for track in [TW.GridTrack.minmax(minimum: 0, maximum: .maxContent), .auto, .minmax(minimum: .minContent, maximum: .maxContent)] {
        let columns = MinmaxSamples()
        let horizontal = TWGridLayout(columns: [track, track], rows: [.points(10), .points(10)]) {
            MinmaxProbe(name: "first", samples: columns) {
                MinmaxContract(minimum: 10, maximum: 10, height: 10) { Color.red }.frame(minWidth: 10, maxWidth: .infinity)
            }.gridItem(row: 1, column: 1, stretchWidth: true)
            MinmaxContract(minimum: 30, maximum: 100, height: 10) { Color.clear }.gridItem(row: 2, column: 1, columnSpan: 2)
        }.fixedSize()
        #expect(try #require(ImageRenderer(content: horizontal).cgImage).width == 100)
        #expect(columns.bounds("first")?.width == 10)
        let rows = MinmaxSamples()
        let vertical = TWGridLayout(columns: [.points(10), .points(10)], rows: [track, track]) {
            MinmaxProbe(name: "first", samples: rows) {
                MinmaxContract(minimum: 10, maximum: 10, height: 10) { Color.red }.frame(minHeight: 10, maxHeight: .infinity)
            }.gridItem(row: 1, column: 1, stretchHeight: true)
            MinmaxContract(minimum: 10, maximum: 10, height: 100) { Color.clear }.gridItem(row: 1, column: 2, rowSpan: 2)
        }.fixedSize()
        #expect(try #require(ImageRenderer(content: vertical).cgImage).height == 100)
        #expect(rows.bounds("first")?.height == 10)
    }
}

@MainActor @Test func intrinsicMinmaxSubunitFractionsResolveTracksAfterMeasuringTheContainer() throws {
    for width: CGFloat? in [nil, 200, 64] {
        let samples = MinmaxSamples()
        let grid = TWGridLayout(columns: [.minmax(minimum: .minContent, fr: 0.2), .minmax(minimum: .minContent, fr: 0.3)],
                                rows: [.points(20), .points(20)], gapX: 2) {
            MinmaxContract { Color.clear }.gridItem(row: 1, column: 1, columnSpan: 2)
            MinmaxProbe(name: "first", samples: samples) { Color.red }.gridItem(row: 2, column: 1, stretchWidth: true)
            MinmaxProbe(name: "second", samples: samples) { Color.blue }.gridItem(row: 2, column: 2, stretchWidth: true)
        }.frame(width: width).fixedSize()
        #expect(try #require(ImageRenderer(content: grid).cgImage).width == Int(width ?? 64))
        let available = (width ?? 64) - 8
        #expect(abs((samples.bounds("first")?.width ?? -1) - available * 0.2) < 0.0001)
        #expect(abs((samples.bounds("second")?.width ?? -1) - available * 0.3) < 0.0001)
    }
}

#endif

#if os(macOS)
@MainActor @Observable private final class MinmaxGridInputState {
    var width = 200.0
    var minimum: TW.GridMinimum = .auto
    var maximum: TW.GridMaximum = .fr(1)
    var rtl = false
    var text = "Kept"
    var columnWidth = 0.0
}
private struct MinmaxGridInputScene: View {
    @Bindable var state: MinmaxGridInputState
    var body: some View {
        TWGridLayout(columns: [.minmax(minimum: state.minimum, maximum: state.maximum), .fr(1)], rows: [.points(60)], gapX: 2) {
            MinmaxContract { Color.clear }.onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { state.columnWidth = $0 }
            TextField("Input", text: $state.text).textFieldStyle(.plain).wFull().hFull()
        }.frame(width: state.width, height: 60)
            .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
    }
}
@MainActor private func minmaxGridField(in view: NSView) -> NSTextField? {
    if let field = view as? NSTextField, field.isEditable { return field }
    return view.subviews.lazy.compactMap { minmaxGridField(in: $0) }.first
}

extension NativeControlTests {
    @Test func minmaxGridUpdatesKeepTheNativeEditorSelectionAndComposition() async throws {
        _ = NSApplication.shared
        let state = MinmaxGridInputState()
        let host = NSHostingView(rootView: MinmaxGridInputScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 80),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let field = try #require(minmaxGridField(in: host))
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
                for minimum in [TW.GridMinimum.auto, .minContent, .maxContent] {
                    for maximum in [TW.GridMaximum.fr(1), .minContent, .maxContent, .auto] {
                        state.rtl = rtl; state.width = width; state.minimum = minimum; state.maximum = maximum
                        try await Task.sleep(for: .milliseconds(30))
                        host.layoutSubtreeIfNeeded()
                        let expected = minimum == .maxContent ? 120 : maximum == .fr(1) ? (width - 8) / 2 : maximum == .minContent ? 20 : 120
                        #expect(state.columnWidth == expected)
                        nativeWidths.insert(field.bounds.width)
                        #expect(minmaxGridField(in: host) === field)
                        #expect(window.firstResponder.map(ObjectIdentifier.init) == ObjectIdentifier(editor))
                        #expect(editor.markedRange() == marked)
                        #expect(editor.selectedRange() == selection)
                        #expect(editor.string == text)
                    }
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
