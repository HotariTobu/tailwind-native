import SwiftUI
import Testing
import Synchronization
@testable import swiftui

@Test func gridIntrinsicGrowthRedistributesAtFitCapsWithoutDependingOnItemOrder() {
    let contributions: [(Range<Int>, CGFloat)] = [(0..<3, 150), (1..<3, 110)]
    for values in [contributions, contributions.reversed().map { $0 }] {
        var bases: [CGFloat] = [10, 10, 10]
        twGridGrowIntrinsic(bases: &bases, eligible: [true, true, true], contributions: values,
                            gap: 8, caps: [20, 30, .infinity])
        #expect(bases == [20, 30, 84])
    }
    var allCapped: [CGFloat] = [0, 0]
    twGridGrowIntrinsic(bases: &allCapped, eligible: [true, true], contributions: [(0..<2, 100)],
                        gap: 0, caps: [20, 30])
    #expect(allCapped == [20, 30])
}

@Test func gridFitCapsDoNotReduceMinimumContributions() {
    var single: [CGFloat] = [0]
    twGridGrowIntrinsic(bases: &single, eligible: [true], contributions: [(0..<1, 80)], gap: 0)
    twGridGrowIntrinsic(bases: &single, eligible: [true], contributions: [(0..<1, 120)], gap: 0, caps: [20])
    #expect(single == [80])
    for caps: [CGFloat] in [[20, .infinity], [20, 30]] {
        var spanning: [CGFloat] = [0, 0]
        twGridGrowIntrinsic(bases: &spanning, eligible: [true, true], contributions: [(0..<2, 100)], gap: 0)
        twGridGrowIntrinsic(bases: &spanning, eligible: [true, true], contributions: [(0..<2, 100)], gap: 0, caps: caps)
        #expect(spanning == [50, 50])
    }
}

@Test func subgridMinimumContributionKeepsItsGapAndWritingDirectionMapping() {
    let context = TWSubgridTracksContext()
    context.configure(sizes: [0, 0, 0], gap: 8, rtl: true, intrinsic: true)
    context.report([TWSubgridContribution(range: 0..<1, minimum: 20, maximum: 120, minimumContribution: 0)], gap: 0)
    #expect(context.contributions.first?.range == 2..<3)
    #expect(context.contributions.first?.minimum == 16)
    #expect(context.contributions.first?.maximum == 116)
    #expect(context.contributions.first?.minimumContribution == -4)
}

#if os(macOS)
private final class GridIntrinsicSamples: Sendable {
    let values = Mutex([String: CGSize]())
    func record(_ name: String, _ size: CGSize) { values.withLock { $0[name] = size } }
    func size(_ name: String) -> CGSize? { values.withLock { $0[name] } }
}
private struct GridIntrinsicProbe: Layout {
    let name: String
    let samples: GridIntrinsicSamples
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { subviews[0].sizeThatFits(proposal) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        samples.record(name, bounds.size)
        subviews[0].place(at: bounds.origin, proposal: proposal)
    }
}
/// A native Layout with an explicit public min/ideal width contract; no Text-intrinsic approximation.
private struct GridNativeIntrinsicContract: Layout {
    var minimum: CGFloat = 20
    var maximum: CGFloat = 120
    var minimumHeight: CGFloat = 20
    var maximumHeight: CGFloat = 20
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: max(minimum, min(maximum, proposal.width ?? maximum)),
               height: max(minimumHeight, min(maximumHeight, proposal.height ?? maximumHeight)))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
@MainActor @Test func gridMinAndFitContentHonorTheNativeContractUnderIndefiniteWidth() throws {
    for (track, expected) in [(TW.GridTrack.minContent, 20), (.fitContent(0), 20), (.fitContent(50), 50), (.fitContent(200), 120), (.maxContent, 120)] {
        let grid = TWGridLayout(columns: [track], rows: [.points(20)]) {
            GridNativeIntrinsicContract { Color.red }.gridItem(stretchWidth: true)
        }
        #expect(try #require(ImageRenderer(content: grid).cgImage).width == expected)
    }
}
@MainActor @Test func gridFitContentUsesAvailableSpaceWithoutStretchingPastItsLimitOrBelowItsMinimum() throws {
    for (offered, expected) in [(10.0, 20.0), (30, 30), (80, 50), (200, 50)] {
        let samples = GridIntrinsicSamples()
        let grid = TWGridLayout(columns: [.fitContent(50)], rows: [.points(20)]) {
            GridIntrinsicProbe(name: "item", samples: samples) { GridNativeIntrinsicContract { Color.red } }
                .gridItem(stretchWidth: true)
        }.frame(width: offered)
        _ = try #require(ImageRenderer(content: grid).cgImage)
        #expect(samples.size("item")?.width == CGFloat(expected))
    }
    let minimum = TWGridLayout(columns: [.fitContent(20)], rows: [.points(20)]) {
        GridNativeIntrinsicContract(minimum: 80) { Color.red }.gridItem(stretchWidth: true)
    }
    #expect(try #require(ImageRenderer(content: minimum).cgImage).width == 80)
}
@MainActor @Test func gridFitContentSeparatesExplicitAutoMinimumFromInlineMinContent() throws {
    for nested in [false, true] {
        for (track, expected) in [(TW.GridTrack.fitContent(10), 10.0), (.minContent, 20.0)] {
            let samples = GridIntrinsicSamples()
            let grid = TWGridLayout(columns: [track], rows: [.points(20), .points(20)]) {
                if nested {
                    TWGridLayout(columns: 1, rows: [.points(20)]) {
                        GridNativeIntrinsicContract { Color.clear }.minW(0)
                    }.subgridColumns().gridItem(row: 1, column: 1)
                } else {
                    GridNativeIntrinsicContract { Color.clear }.minW(0).gridItem(row: 1, column: 1)
                }
                GridIntrinsicProbe(name: "track", samples: samples) { Color.red }.gridItem(row: 2, column: 1, stretchWidth: true)
            }
            _ = try #require(ImageRenderer(content: grid).cgImage)
            #expect(samples.size("track")?.width == CGFloat(expected))
        }
    }
    let fixed = TWGridLayout(columns: [.fitContent(10)], rows: [.points(20)]) {
        GridNativeIntrinsicContract { Color.clear }.w(15).minW(0)
    }
    #expect(try #require(ImageRenderer(content: fixed).cgImage).width == 60)
}
@MainActor @Test func gridSpanningMinimumAndMaximumRedistributeAroundFitContentCaps() throws {
    for offered: CGFloat? in [100, nil] {
        for minimum in [20.0, 100.0] {
        let samples = GridIntrinsicSamples()
        let grid = TWGridLayout(columns: [.fitContent(20), .auto], rows: [.points(20), .points(20)], justifyContent: .start) {
            GridNativeIntrinsicContract(minimum: minimum, maximum: 100) { Color.clear }
                .gridItem(row: 1, column: 1, columnSpan: 2)
            GridIntrinsicProbe(name: "fit", samples: samples) { Color.red }.gridItem(row: 2, column: 1, stretchWidth: true)
            GridIntrinsicProbe(name: "auto", samples: samples) { Color.blue }.gridItem(row: 2, column: 2, stretchWidth: true)
        }.frame(width: offered)
        _ = try #require(ImageRenderer(content: grid).cgImage)
        #expect(samples.size("fit")?.width == (minimum == 100 ? 50 : 20))
        #expect(samples.size("auto")?.width == (minimum == 100 ? 50 : 80))
        }
    }
}

@MainActor @Test func gridSpanningFitContentCapsKeepNativePaintedTracks() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    for offered: CGFloat? in [100, nil] {
        for minimum in [20.0, 100.0] {
            for rtl in [false, true] {
                let direction: LayoutDirection = rtl ? .rightToLeft : .leftToRight
                let fit: CGFloat = minimum == 100 ? 50 : 20
                let samples = GridIntrinsicSamples()
                let grid = TWGridLayout(columns: [.fitContent(20), .auto], rows: [.points(20), .points(20)], justifyContent: .start) {
                    GridNativeIntrinsicContract(minimum: minimum, maximum: 100) { Color.clear }
                        .gridItem(row: 1, column: 1, columnSpan: 2)
                    GridIntrinsicProbe(name: "fit", samples: samples) { red }.gridItem(row: 2, column: 1, stretchWidth: true)
                    GridIntrinsicProbe(name: "auto", samples: samples) { blue }.gridItem(row: 2, column: 2, stretchWidth: true)
                }.frame(width: offered).environment(\.layoutDirection, direction)
                let reference = VStack(spacing: 0) {
                    Color.clear.frame(width: 100, height: 20)
                    HStack(spacing: 0) {
                        red.frame(width: fit, height: 20)
                        blue.frame(width: 100 - fit, height: 20)
                    }
                }.environment(\.layoutDirection, direction)
                let actual = try renderedImage(grid)
                let native = try renderedImage(reference)
                let label = Comment(rawValue: "offered=\(offered as Any), minimum=\(minimum), rtl=\(rtl), callbacks fit=\(samples.size("fit") as Any) auto=\(samples.size("auto") as Any)")
                #expect(actual.width == native.width && actual.height == native.height, label)
                let split = rtl ? 100 - Int(fit) : Int(fit)
                let expectedRed: [UInt8] = [255, 0, 0, 255]
                let expectedBlue: [UInt8] = [0, 0, 255, 255]
                for x in [0, split - 1, split, 99] {
                    let swatch = x < split ? (rtl ? expectedBlue : expectedRed) : (rtl ? expectedRed : expectedBlue)
                    #expect(try pixel(image: native, x: x, y: 20) == swatch, label)
                    for y in [19, 20, 39] {
                        let painted = try pixel(image: actual, x: x, y: y)
                        let expected = try pixel(image: native, x: x, y: y)
                        #expect(painted == expected, label)
                    }
                }
            }
        }
    }
}

@MainActor @Test func gridSpanningRowsUseTheirDeclaredNativeBlockMinimumAndMaximum() throws {
    for offered: CGFloat? in [100, nil] {
        for minimum in [20.0, 100.0] {
            let samples = GridIntrinsicSamples()
            let grid = TWGridLayout(columns: [.points(20), .points(20)], rows: [.fitContent(20), .auto], alignContent: .start) {
                GridNativeIntrinsicContract(minimumHeight: minimum, maximumHeight: 100) { Color.clear }.minH(minimum / 4)
                    .gridItem(row: 1, column: 1, rowSpan: 2)
                GridIntrinsicProbe(name: "fit", samples: samples) { Color.red }.gridItem(row: 1, column: 2, stretchHeight: true)
                GridIntrinsicProbe(name: "auto", samples: samples) { Color.blue }.gridItem(row: 2, column: 2, stretchHeight: true)
            }.frame(height: offered)
            _ = try #require(ImageRenderer(content: grid).cgImage)
            #expect(samples.size("fit")?.height == (minimum == 100 ? 50 : 20))
            #expect(samples.size("auto")?.height == (minimum == 100 ? 50 : 80))
        }
    }
}
@MainActor @Test func gridIntrinsicTracksRetainLogicalPlacementInRTL() throws {
    for rtl in [false, true] {
        let grid = TWGridLayout(columns: [.fitContent(40), .minContent], rows: [.points(20)], justifyContent: .start) {
            GridNativeIntrinsicContract { Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1) }.gridItem(stretchWidth: true)
            GridNativeIntrinsicContract(minimum: 30, maximum: 90) { Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1) }.gridItem(stretchWidth: true)
        }.frame(width: 160).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let image = try #require(ImageRenderer(content: grid).cgImage)
        #expect(try pixel(image: image, x: rtl ? 140 : 20, y: 10) == [255, 0, 0, 255])
        #expect(try pixel(image: image, x: rtl ? 100 : 55, y: 10) == [0, 0, 255, 255])
    }
}
@MainActor @Test func gridIntrinsicRowLimitsKeepBlockContentAndHonorExplicitMinimums() throws {
    for explicitMinimum in [false, true] {
        for (track, expected) in [(TW.GridTrack.minContent, 80), (.fitContent(50), explicitMinimum ? 50 : 80), (.fitContent(10), explicitMinimum ? 20 : 80), (.maxContent, 80), (.auto, 80)] {
            for outside in [false, true] {
                let grid = TWGridLayout(columns: [.points(20)], rows: [track]) {
                    if explicitMinimum && outside {
                        GridNativeIntrinsicContract(minimumHeight: 20, maximumHeight: 80) { Color.red }.gridItem(stretchHeight: true).minH(5)
                    } else if explicitMinimum {
                        GridNativeIntrinsicContract(minimumHeight: 20, maximumHeight: 80) { Color.red }.minH(5).gridItem(stretchHeight: true)
                    } else {
                        GridNativeIntrinsicContract(minimumHeight: 20, maximumHeight: 80) { Color.red }.gridItem(stretchHeight: true)
                    }
                }
                #expect(try #require(ImageRenderer(content: grid).cgImage).height == expected)
            }
        }
    }
}
@MainActor @Test func gridIntrinsicRowsDoNotTreatNativeTextTruncationAsItsContentMinimum() throws {
    let text = Text("Alpha beta gamma delta").font(.system(size: 20, design: .monospaced))
    let reference = try #require(ImageRenderer(content: text.frame(width: 80).fixedSize(horizontal: false, vertical: true)).cgImage)
    for track in [TW.GridTrack.auto, .minContent, .fitContent(20)] {
        let samples = GridIntrinsicSamples()
        let grid = TWGridLayout(columns: [.points(80), .points(1)], rows: [track], alignContent: .start) {
            text.gridItem(row: 1, column: 1)
            GridIntrinsicProbe(name: "row", samples: samples) { Color.clear }
                .gridItem(row: 1, column: 2, stretchHeight: true)
        }.frame(width: 81, height: 20)
        _ = try #require(ImageRenderer(content: grid).cgImage)
        #expect(samples.size("row")?.height == CGFloat(reference.height))
    }
}
@MainActor @Test func gridIntrinsicRowsKeepTheirNativeContentFloorAndDoNotTakeAutoStretchSpace() throws {
    let samples = GridIntrinsicSamples()
    let grid = TWGridLayout(columns: [.points(20)], rows: [.minContent, .fitContent(10), .fr(1)]) {
        GridIntrinsicProbe(name: "min", samples: samples) { Color.red.frame(height: 20) }
        GridIntrinsicProbe(name: "fit", samples: samples) { Color.blue.frame(height: 30) }
        GridIntrinsicProbe(name: "fr", samples: samples) { Color.green }
    }.frame(width: 20, height: 100)
    _ = try #require(ImageRenderer(content: grid).cgImage)
    #expect(samples.size("min")?.height == 20)
    #expect(samples.size("fit")?.height == 30)
    #expect(samples.size("fr")?.height == 50)
}
#endif

#if os(macOS)
import AppKit

@MainActor private final class GridIntrinsicInputState: ObservableObject {
    @Published var track = TW.GridTrack.fitContent(80)
    @Published var text = "Kept"
}
private struct GridIntrinsicInputScene: View {
    @ObservedObject var state: GridIntrinsicInputState
    var body: some View {
        TWGridLayout(columns: [state.track, .fr(1)], rows: [.fitContent(8)]) {
            TextField("Input", text: $state.text).textFieldStyle(.plain).minW(5).minH(5)
                .gridItem(stretchWidth: true)
            Color.clear
        }.frame(width: 200, height: 40)
    }
}
@MainActor private func gridIntrinsicNativeFields(_ view: NSView) -> [NSTextField] {
    (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(gridIntrinsicNativeFields)
}
extension NativeControlTests {
    @Test func intrinsicGridTrackChangesKeepTheNativeFieldEditorAndMarkedText() async throws {
        let state = GridIntrinsicInputState()
        let host = NSHostingView(rootView: GridIntrinsicInputScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 220, height: 80),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let field = try #require(gridIntrinsicNativeFields(host).first)
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0),
                             replacementRange: NSRange(location: NSNotFound, length: 0))
        let text = editor.string, marked = editor.markedRange(), selected = editor.selectedRange()
        let height = field.bounds.height
        #expect(editor.hasMarkedText())
        for track in [TW.GridTrack.fitContent(0), .fitContent(40), .minContent, .fitContent(80), .maxContent] {
            state.track = track
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
            let fields = gridIntrinsicNativeFields(host)
            #expect(fields.count == 1 && fields.first === field)
            #expect(field.currentEditor() === editor && window.firstResponder === editor)
            #expect(editor.string == text && editor.markedRange() == marked && editor.selectedRange() == selected)
            #expect(field.bounds.height == height)
        }
    }
}
#endif
