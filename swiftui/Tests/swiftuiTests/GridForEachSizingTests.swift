import SwiftUI
import Synchronization
import Testing
@testable import swiftui
private final class GridForEachRecords: Sendable {
    let values = Mutex([Int: CGSize]())
    func record(_ id: Int, _ size: CGSize) { values.withLock { $0[id] = size } }
}
private struct GridForEachProbe: Layout {
    let id: Int
    let records: GridForEachRecords
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 10, height: 10))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        records.record(id, bounds.size)
        for child in subviews { child.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}
@MainActor private func gridForEachRow(_ id: Int, _ records: GridForEachRecords, _ enabled: Bool) -> some View {
    GridForEachProbe(id: id, records: records) { Color(.sRGB, red: id == 7 ? 1 : 0, green: 0, blue: id == 3 ? 1 : 0) }
        .absolute(right: 0, bottom: 0, enabled: enabled && id == 7)
        .wFraction(id == 7 ? 0.5 : 0.1).hFraction(id == 7 ? 0.5 : 0.25)
}
private func bytes(_ image: CGImage) -> [UInt8] {
    let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return Array(UnsafeBufferPointer(start: context.data!.assumingMemoryBound(to: UInt8.self), count: context.bytesPerRow * context.height))
}

@MainActor @Test func gridObservedForEachPreservesFirstRenderAbsoluteFractionsAndPlacement() throws {
    // Keep each collection directly at the layout entry; a conditional around
    // a collection is a separate native container boundary.
    let plain = GridForEachRecords(), observed = GridForEachRecords()
    let a = ImageRenderer(content: TWGridLayout(columns: [.points(100), .points(100)], rows: [.points(80)]) {
        ForEach([7, 3], id: \.self) { gridForEachRow($0, plain, true) }
    }.frame(width: 200, height: 80))
    let b = ImageRenderer(content: TWGridLayout(columns: [.points(100), .points(100)], rows: [.points(80)]) {
        ForEach([7, 3], id: \.self) { gridForEachRow($0, observed, true).onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in } }
    }.frame(width: 200, height: 80))
    let first = try #require(a.cgImage), second = try #require(b.cgImage)
    #expect(plain.values.withLock { $0[7] } == CGSize(width: 100, height: 40))
    #expect(observed.values.withLock { $0 } == plain.values.withLock { $0 })
    #expect(bytes(first) == bytes(second))
}

@MainActor private func plainGridForEach(_ enabled: Bool, _ records: GridForEachRecords) -> some View {
    TWGridLayout(columns: [.points(100), .points(100)], rows: [.points(80)]) {
        ForEach([7, 3], id: \.self) { gridForEachRow($0, records, enabled) }
    }.frame(width: 200, height: 80)
}
@MainActor private func observedGridForEach(_ enabled: Bool, _ records: GridForEachRecords) -> some View {
    TWGridLayout(columns: [.points(100), .points(100)], rows: [.points(80)]) {
        ForEach([7, 3], id: \.self) {
            gridForEachRow($0, records, enabled).onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in }
        }
    }.frame(width: 200, height: 80)
}
@MainActor @Test func gridObservedForEachCanReturnFromAbsoluteToNativeNormalFlow() throws {
    let plain = GridForEachRecords(), observed = GridForEachRecords()
    let baseline = ImageRenderer(content: plainGridForEach(false, plain))
    let projected = ImageRenderer(content: observedGridForEach(false, observed))
    for enabled in [false, true, false, true, false] {
        baseline.content = plainGridForEach(enabled, plain)
        projected.content = observedGridForEach(enabled, observed)
        let a = try #require(baseline.cgImage), b = try #require(projected.cgImage)
        #expect(observed.values.withLock { $0 } == plain.values.withLock { $0 })
        #expect(bytes(a) == bytes(b))
    }
}

@MainActor private func gridKeepsNativeScope<Content: View>(_ content: Content) throws {
    let layout = TWGridLayout(columns: [.points(80), .points(80)], rows: [.points(60)])
    let baseline = try #require(ImageRenderer(content: AnyLayout(layout) { content }.frame(width: 160, height: 60)).cgImage)
    let projected = try #require(ImageRenderer(content: layout { content }.frame(width: 160, height: 60)).cgImage)
    #expect(bytes(baseline) == bytes(projected))
}
@MainActor @Test func gridSizingProjectionPreservesNativeFramesAndAtomicObserverContainers() throws {
    try gridKeepsNativeScope(Color.red.w(10).h(10)
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in }.frame(width: 30))
    try gridKeepsNativeScope(ForEach([1, 2], id: \.self) { _ in
        Color.red.w(10).h(10).onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in }.frame(width: 30)
    })
    try gridKeepsNativeScope(Group {
        Color.red.w(10).h(10)
        Color.blue.w(20).h(10)
    }.onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in })
}
