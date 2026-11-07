import SwiftUI
import Testing
import Synchronization
import Observation
@testable import swiftui

#if os(macOS)
import AppKit

final class ForEachSizingRecords: Sendable {
    let values = Mutex([String: CGRect]())
    func record(_ id: String, _ bounds: CGRect) { values.withLock { $0[id] = bounds } }
    var frames: [String: CGRect] { values.withLock { $0 } }
}
struct ForEachSizingProbe: Layout {
    let id: String
    let records: ForEachSizingRecords
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 10, height: 10))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        records.record(id, bounds)
        if ProcessInfo.processInfo.environment["TW_ELEMENT_DIAGNOSTIC"] == "1" {
            print("FOREACH_ORIGINAL_PLACEMENT",id,"bounds",bounds,"proposal",proposal)
        }
        for child in subviews { child.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}
struct ForEachSizingBaseline<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        TWFlexLayout(direction: .row, wrap: .nowrap, gapX: 0, gapY: 0, justify: .start,
            items: .start, contentAlignment: .stretch) { content }
    }
}
@MainActor final class ForEachSizingCounts {
    var builder = 0, initialized = 0, bodies = 0
    var value: [Int] { [builder, initialized, bodies] }
}
struct ForEachSizingCountedRow: View {
    let id: Int
    let counts: ForEachSizingCounts
    init(_ id: Int, _ counts: ForEachSizingCounts) { self.id = id; self.counts = counts; counts.initialized += 1 }
    var body: some View { let _ = { counts.bodies += 1 }(); Color.red }
}
@MainActor @Test func observedForEachSizingUsesTheFirstNativeRenderWithoutExtraRowEvaluation() throws {
    let records = ForEachSizingRecords()
    let image = ImageRenderer(content: TWFlex(items: .start) {
        ForEach([7, 3], id: \.self) { id in
            ForEachSizingProbe(id: "\(id)", records: records) { Color.red }.w(25).h(10)
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in }
        }
    }.frame(width: 160, height: 40))
    _ = try #require(image.cgImage)
    #expect(records.frames["7"]?.size == CGSize(width: 80, height: 40))
    #expect(records.frames["3"]?.size == CGSize(width: 80, height: 40))
    let baseline = ForEachSizingCounts(), projected = ForEachSizingCounts()
    _ = try #require(ImageRenderer(content: ForEachSizingBaseline {
        ForEach([7, 3], id: \.self) { id in
            let _ = { baseline.builder += 1 }()
            ForEachSizingCountedRow(id, baseline).w(25).h(10).onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in }
        }
    }.frame(width: 160, height: 40)).cgImage)
    _ = try #require(ImageRenderer(content: TWFlex(items: .start) {
        ForEach([7, 3], id: \.self) { id in
            let _ = { projected.builder += 1 }()
            ForEachSizingCountedRow(id, projected).w(25).h(10).onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in }
        }
    }.frame(width: 160, height: 40)).cgImage)
    #expect(baseline.value == [4, 4, 2])
    #expect(projected.value == baseline.value)
}

@MainActor @Test func observedForEachFirstVisibleRenderUsesTheNativeAllocatedWidth() throws {
    let records = ForEachSizingRecords()
    let red = Color(.sRGB,red:1,green:0,blue:0)
    let blue = Color(.sRGB,red:0,green:0,blue:1)
    let actual = try renderedImage(TWFlex(items:.start) {
        ForEach([7,3],id:\.self) { id in
            ForEachSizingProbe(id:"\(id)",records:records) { id == 7 ? red : blue }.w(25).h(10)
                .onGeometryChange(for:CGSize.self,of:{$0.size}) { _ in }
        }
    }.frame(width:160,height:40).padding(.trailing,40))
    // Keep a native exterior to see any original row that paints beyond the
    // allocated 160 points, instead of cropping the same overflow away.
    let native = try renderedImage(HStack(spacing:0) {
        red.frame(width:80,height:40)
        blue.frame(width:80,height:40)
    }.frame(width:160,height:40).padding(.trailing,40))
    #expect(actual.width == native.width && actual.height == native.height)
    let reference = try (0..<native.width).map { try pixel(image:native,x:$0,y:20) }
    let observed = try (0..<actual.width).map { try pixel(image:actual,x:$0,y:20) }
    #expect(observed == reference)
    #expect(records.frames["7"]?.size == CGSize(width:80,height:40))
    #expect(records.frames["3"]?.size == CGSize(width:80,height:40))
}

@MainActor @Test func observedForEachSizingRetainsNativeGrowOrderOutsideTheObserver() throws {
    let records = ForEachSizingRecords()
    _ = try #require(ImageRenderer(content: TWFlex(items: .start) {
        ForEach([1, 3], id: \.self) { id in
            ForEachSizingProbe(id: "\(id)", records: records) { Color.red }.w(10).h(10)
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in }.grow(Double(id))
        }
    }.frame(width: 200, height: 40)).cgImage)
    #expect(records.frames["1"]?.size == CGSize(width: 70, height: 40))
    #expect(records.frames["3"]?.size == CGSize(width: 130, height: 40))
}

@MainActor @Observable private final class ForEachFractionState {
    var fraction = 0.5
    var parentHeight: CGFloat = 80
}
private struct ForEachFractionScene: View {
    let state: ForEachFractionState
    let records: ForEachSizingRecords
    var body: some View {
        TWFlex(items: .start) {
            ForEach([7], id: \.self) { _ in
                ForEachSizingProbe(id: "root", records: records) { Color.red }
                    .wFraction(state.fraction).hFraction(0.5)
                    .onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in }
            }
        }.frame(width: 200, height: state.parentHeight)
    }
}
@MainActor @Test func observedForEachFractionChangesInvalidateTheNativeParentAllocation() async throws {
    let state = ForEachFractionState(), records = ForEachSizingRecords()
    let host = NSHostingView(rootView: ForEachFractionScene(state: state, records: records))
    host.setFrameSize(CGSize(width: 200, height: 160))
    for (fraction, parentHeight, expected) in [(0.5, 80.0, CGSize(width: 100, height: 40)),
                                               (0.25, 80.0, CGSize(width: 50, height: 40)),
                                               (0.25, 160.0, CGSize(width: 50, height: 80)),
                                               (0.75, 160.0, CGSize(width: 150, height: 80))] {
        state.fraction = fraction; state.parentHeight = parentHeight
        try await Task.sleep(for: .milliseconds(20))
        for _ in 0..<40 {
            host.layoutSubtreeIfNeeded()
            if records.frames["root"]?.size == expected { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(records.frames["root"]?.size == expected)
    }
}

@MainActor @Test func forEachSizingDoesNotZipMixedZeroAndTwoLeafRowsToData() throws {
    let records = ForEachSizingRecords()
    _ = try #require(ImageRenderer(content: TWFlex(items: .start) {
        ForEach([7, 3], id: \.self) { id in
            Group {
                if id == 3 {
                    ForEachSizingProbe(id: "one", records: records) { Color.red }
                    ForEachSizingProbe(id: "two", records: records) { Color.blue }
                }
            }.w(25).h(10)
        }
    }.frame(width: 160, height: 40)).cgImage)
    #expect(records.frames.count == 2)
    #expect(records.frames["one"]?.width == 80)
    #expect(records.frames["two"]?.width == 80)
}

@MainActor @Observable final class ForEachSizingArityState { var count = 1 }
private struct ForEachSizingArityScene: View {
    let state: ForEachSizingArityState
    let records: ForEachSizingRecords
    var body: some View {
        TWFlex(items: .start) {
            ForEach([7], id: \.self) { _ in
                ForEach(0..<state.count, id: \.self) { id in
                    ForEachSizingProbe(id: "\(id)", records: records) { Color.red }
                }.w(25).h(10).onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in }
            }
        }.frame(width: 80, height: 100)
    }
}
@MainActor @Test func forEachSizingRestoresNativeAllocationWhenAnObserverContainsMultipleRoots() async throws {
    let state = ForEachSizingArityState(), records = ForEachSizingRecords()
    let host = NSHostingView(rootView: ForEachSizingArityScene(state: state, records: records))
    host.setFrameSize(CGSize(width: 80, height: 100))
    for count in [1, 2, 1, 0, 1] {
        state.count = count
        try await Task.sleep(for: .milliseconds(20))
        for _ in 0..<40 {
            host.layoutSubtreeIfNeeded()
            if count == 0 || (records.frames["0"]?.width == (count == 1 ? 80 : 100) && (count != 2 || records.frames["1"]?.width == 100)) { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        if count != 0 { #expect(records.frames["0"]?.width == (count == 1 ? 80 : 100)) }
        if count == 2 { #expect(records.frames["1"]?.width == 100) }
    }
}

private struct ForEachSizingStyle: ViewModifier {
    func body(content: Content) -> some View { content.foregroundStyle(.red) }
}
private struct ForEachSizingContainer: ViewModifier {
    func body(content: Content) -> some View { HStack(spacing: 0) { content; Color.green.frame(width: 10, height: 40) } }
}
@MainActor @Test func ineligibleForEachSizingRowsPreserveTheOriginalNativeModifierScope() throws {
    func compare<C: View>(_ make: @escaping (ForEachSizingRecords) -> C) throws {
        let baseline = ForEachSizingRecords(), projected = ForEachSizingRecords()
        _ = try #require(ImageRenderer(content: ForEachSizingBaseline {
            ForEach([7], id: \.self) { _ in make(baseline) }
        }.frame(width: 80, height: 100)).cgImage)
        _ = try #require(ImageRenderer(content: TWFlex(items: .start) {
            ForEach([7], id: \.self) { _ in make(projected) }
        }.frame(width: 80, height: 100)).cgImage)
        #expect(projected.frames == baseline.frames)
    }
    try compare { ForEachSizingProbe(id: "one", records: $0) { Color.red }.w(25).h(10).frame(width: 150) }
    try compare { ForEachSizingProbe(id: "one", records: $0) { Color.red }.w(25).h(10).padding(10) }
    try compare { ForEachSizingProbe(id: "one", records: $0) { Color.red }.w(25).h(10).modifier(ForEachSizingStyle()) }
    try compare { ForEachSizingProbe(id: "one", records: $0) { Color.red }.w(25).h(10).modifier(ForEachSizingContainer()) }
    try compare { records in HStack(spacing: 0) {
        ForEachSizingProbe(id: "one", records: records) { Color.red }.w(25).h(10)
        ForEachSizingProbe(id: "two", records: records) { Color.blue }.w(25).h(10)
    } }
}

@MainActor @Test func reusedForEachSizingTemplatesKeepIndependentCrossAxisReferences() throws {
    let records = ForEachSizingRecords()
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let template = ForEachSizingProbe(id: "template", records: records) { red }.w(5).hFraction(0.5)
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in }
    let actual = try #require(ImageRenderer(content: VStack(spacing: 0) {
        TWFlex(items: .start) { ForEach([7], id: \.self) { _ in template } }.frame(width: 100, height: 80)
        TWFlex(items: .start) { ForEach([3], id: \.self) { _ in template } }.frame(width: 200, height: 160)
    }).cgImage)
    let expected = try #require(ImageRenderer(content: VStack(spacing: 0) {
        TWFlex(items: .start) { ForEach([7], id: \.self) { _ in red.frame(width: 20, height: 40) } }.frame(width: 100, height: 80)
        TWFlex(items: .start) { ForEach([3], id: \.self) { _ in red.frame(width: 20, height: 80) } }.frame(width: 200, height: 160)
    }).cgImage)
    #expect(actual.width == expected.width && actual.height == expected.height)
    let samePixels = try forEachSizingPixels(actual) == forEachSizingPixels(expected)
    #expect(samePixels)
}
@MainActor private func forEachSizingPixels(_ image: CGImage) throws -> Data {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return Data(bytes: try #require(context.data), count: context.bytesPerRow * context.height)
}
#endif
