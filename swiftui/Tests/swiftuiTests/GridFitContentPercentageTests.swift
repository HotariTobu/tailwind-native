import SwiftUI
import Testing
import Synchronization
@testable import swiftui

#if os(macOS)
private final class FitPercentageSamples: Sendable {
    private let placements = Mutex([String: [(bounds: CGRect, proposal: ProposedViewSize)]]())
    func record(_ key: String, bounds: CGRect, proposal: ProposedViewSize) {
        placements.withLock { $0[key, default: []].append((bounds, proposal)) }
    }
    func bounds(_ key: String) -> CGRect? {
        placements.withLock { $0[key]?.last?.bounds }
    }
    func containsPlacement(_ key: String, in bounds: CGRect) -> Bool {
        placements.withLock { $0[key]?.contains {
            $0.bounds == bounds && $0.proposal == ProposedViewSize(bounds.size)
        } == true }
    }
}
private struct FitPercentageProbe: Layout {
    let name: String
    let samples: FitPercentageSamples
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { subviews[0].sizeThatFits(proposal) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        samples.record(name, bounds: bounds, proposal: proposal)
        subviews[0].place(at: bounds.origin, proposal: proposal)
    }
}
private struct FitPercentageContract: Layout {
    var idealHeight: CGFloat = 20
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: max(20, min(120, proposal.width ?? 120)), height: idealHeight)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

@MainActor private func fitPercentageNativeColumnRow(trackWidth:CGFloat, canvasWidth:CGFloat, rtl:Bool) throws -> [[UInt8]] {
    let native = try renderedImage(VStack(spacing:0) {
        Color.clear.frame(height:20)
        HStack(spacing:8) {
            Color.red.frame(width:trackWidth,height:20)
            Color.blue.frame(width:40,height:20)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }.frame(width:canvasWidth,height:40)
        .environment(\.layoutDirection,rtl ? .rightToLeft:.leftToRight))
    return try (0..<native.width).map { try pixel(image:native,x:$0,y:30) }
}

@MainActor @Test func fitPercentageColumnsUseFullAxisBeforeGapsAndRetainCyclicIntrinsicSize() throws {
    for offered: CGFloat? in [200, nil] {
        for rtl in [false, true] {
            for (percent, expected) in [(0.0,20.0),(25, offered == nil ? 42 : 50),(150,120)] {
                let samples = FitPercentageSamples()
                let grid = TWGridLayout(columns: [.fitContentPercent(percent), .points(40)], rows: [.points(20), .points(20)], gapX: 2) {
                    FitPercentageContract { Color.clear }.gridItem(row: 1, column: 1)
                    FitPercentageProbe(name: "track", samples: samples) { Color.red }.gridItem(row: 2, column: 1, stretchWidth: true)
                    FitPercentageProbe(name: "next", samples: samples) { Color.blue }.gridItem(row: 2, column: 2, stretchWidth: true)
                }.frame(width: offered).environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                let image = try #require(ImageRenderer(content: grid).cgImage)
                #expect(image.width == Int(offered ?? 168))
                let reference = try fitPercentageNativeColumnRow(trackWidth:CGFloat(expected),canvasWidth:offered ?? 168,rtl:rtl)
                let painted = try (0..<image.width).map { try pixel(image:image,x:$0,y:30) }
                #expect(painted == reference, "native raster: offered=\(String(describing:offered)), rtl=\(rtl), percent=\(percent)")
                // A speculative measurement may call placeSubviews after
                // the visible row. Check its exact placement and proposal
                // among the observations; the raster identifies the visible row.
                let trackWidth = CGFloat(expected)
                let trackX = rtl ? (offered ?? 168) - trackWidth : 0
                let nextX = rtl ? trackX - 48 : trackWidth + 8
                #expect(samples.containsPlacement("track", in: CGRect(x: trackX, y: 20, width: trackWidth, height: 20)))
                #expect(samples.containsPlacement("next", in: CGRect(x: nextX, y: 20, width: 40, height: 20)))
            }
        }
    }
}

@MainActor @Test func fitPercentageRowsKeepBlockMinimumAndResolveAfterIntrinsicMeasurement() throws {
    for offered: CGFloat? in [200, nil] {
        for explicitMinimum in [false, true] {
            for percent in [0.0,25,150] {
                let samples = FitPercentageSamples()
                let expected: CGFloat = explicitMinimum ? (percent == 0 ? 20 : percent == 25 ? (offered == nil ? 32 : 50) : 80) : 80
                let grid = TWGridLayout(columns: [.points(80), .points(1)], rows: [.fitContentPercent(percent), .points(40)], gapY: 2) {
                    if explicitMinimum {
                        FitPercentageContract(idealHeight: 80) { Color.clear }.minH(5).gridItem(row: 1, column: 1)
                    } else {
                        FitPercentageContract(idealHeight: 80) { Color.clear }.gridItem(row: 1, column: 1)
                    }
                    FitPercentageProbe(name: "track", samples: samples) { Color.red }.gridItem(row: 1, column: 2, stretchHeight: true)
                }.frame(height: offered)
                let image = try #require(ImageRenderer(content: grid).cgImage)
                #expect(image.height == Int(offered ?? 128))
                #expect(samples.bounds("track")?.height == expected)
            }
        }
    }
}

@MainActor @Test func fitPercentageSubgridCarriesExplicitMinimumWithoutBecomingAStretchTrack() throws {
    for nested in [false,true] {
        for offered: CGFloat? in [200,nil] {
            let samples = FitPercentageSamples()
            let grid = TWGridLayout(columns: [.fitContentPercent(5), .points(40)], rows: [.points(20), .points(20)], gapX: 2) {
                if nested {
                    TWGridLayout(columns: 1, rows: [.points(20)]) {
                        FitPercentageContract { Color.clear }.minW(0)
                    }.subgridColumns().gridItem(row: 1, column: 1)
                } else {
                    FitPercentageContract { Color.clear }.minW(0).gridItem(row: 1, column: 1)
                }
                FitPercentageProbe(name: "track", samples: samples) { Color.red }.gridItem(row: 2, column: 1, stretchWidth: true)
            }.frame(width: offered)
            let canvasWidth = offered ?? 168
            let trackWidth: CGFloat = offered == nil ? 8.4 : 10
            let reference = VStack(spacing: 0) {
                Color.clear.frame(height: 20)
                Color.red.frame(width: trackWidth, height: 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.frame(width: canvasWidth)
            let actual = try renderedImage(grid)
            let native = try renderedImage(reference)
            let label = Comment(rawValue: "nested=\(nested), offered=\(offered as Any), track=\(trackWidth)")
            #expect(native.width == Int(canvasWidth) && native.height == 40, label)
            #expect(actual.width == native.width && actual.height == native.height, label)
            #expect(try pixel(image: native, x: 0, y: 20)[3] == 255, label)
            #expect(try pixel(image: native, x: Int(ceil(trackWidth)), y: 20)[3] == 0, label)
            let actualPixels = try #require(actual.dataProvider?.data) as Data
            let nativePixels = try #require(native.dataProvider?.data) as Data
            #expect(actualPixels == nativePixels, label)
            // Retain the fractional layout assertion alongside the paint.
            #expect(samples.containsPlacement("track", in: CGRect(x: 0, y: 20, width: trackWidth, height: 20)), label)
        }
    }
}
@MainActor @Test func fitPercentageLimitsResolveForImplicitRowsAndColumns() throws {
    let samples = FitPercentageSamples()
    let grid = TWGridLayout(columns: [.points(40)], rows: [.points(40)], gap: 2,
                            autoRows: [.fitContentPercent(25)], autoColumns: [.fitContentPercent(25)]) {
        FitPercentageContract(idealHeight: 80) { Color.clear }.minH(5).gridItem(row: 2, column: 2)
        FitPercentageProbe(name: "track", samples: samples) { Color.red }.gridItem(row: 2, column: 2, stretchWidth: true, stretchHeight: true)
    }.frame(width: 200, height: 200)
    _ = try #require(ImageRenderer(content: grid).cgImage)
    #expect(samples.bounds("track")?.size == CGSize(width: 50, height: 50))
}

#endif

#if os(macOS)
@MainActor @Observable private final class FitCapGridInputState {
    var width = 200.0
    var percentage = 25.0
    var rtl = false
    var text = "Kept"
    var columnWidth = 0.0
}
private struct FitCapGridInputScene: View {
    @Bindable var state: FitCapGridInputState
    var body: some View {
        TWGridLayout(columns: [.fitContentPercent(state.percentage), .fr(1)], rows: [.points(60)], gapX: 2) {
            FitPercentageContract { Color.clear }.onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { state.columnWidth = $0 }
            TextField("Input", text: $state.text).textFieldStyle(.plain).wFull().hFull()
        }.frame(width: state.width, height: 60)
            .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
    }
}
@MainActor private func fitCapGridField(in view: NSView) -> NSTextField? {
    if let field = view as? NSTextField, field.isEditable { return field }
    return view.subviews.lazy.compactMap { fitCapGridField(in: $0) }.first
}

extension NativeControlTests {
    @Test func fitCapGridUpdatesKeepTheNativeEditorSelectionAndComposition() async throws {
        _ = NSApplication.shared
        let state = FitCapGridInputState()
        let host = NSHostingView(rootView: FitCapGridInputScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 80),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let field = try #require(fitCapGridField(in: host))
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
                    #expect(fitCapGridField(in: host) === field)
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
