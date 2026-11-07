import SwiftUI
import Testing
import Synchronization
import Observation
@testable import swiftui

#if os(macOS)
import AppKit

private final class MultipleSizingRecords: Sendable {
    let sizes = Mutex([String: CGSize]())
    func record(_ name: String, _ value: CGSize) { sizes.withLock { $0[name] = value } }
}
private struct MultipleSizingProbe: Layout {
    let name: String
    let records: MultipleSizingRecords
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 10, height: 10))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        records.record(name, bounds.size)
        for child in subviews { child.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}
@MainActor private func multipleSizingLeaf(_ name: String, _ records: MultipleSizingRecords) -> some View {
    MultipleSizingProbe(name: name, records: records) { Color.red }
}
@MainActor private func multipleSizingSizes<V: View>(_ content: V, _ records: MultipleSizingRecords) throws -> [String: CGSize] {
    _ = try #require(ImageRenderer(content: content).cgImage)
    return records.sizes.withLock { $0 }
}

@MainActor @Test func sizingNativeGroupsRetainsEveryLeafAndItsNativeSpacing() throws {
    let native = HStack(spacing: 8) { Group { Color.red; Color.green }.frame(width: 20, height: 20) }
    let sized = HStack(spacing: 8) { Group { Color.red; Color.green }.w(5).h(5) }
    let expected = try #require(ImageRenderer(content: native).cgImage)
    let actual = try #require(ImageRenderer(content: sized).cgImage)
    #expect(expected.width == 48 && expected.height == 20)
    #expect(actual.width == expected.width && actual.height == expected.height)
}

@MainActor @Test func groupedSizingKeepsUnequalFlexGrowContextsIndependent() throws {
    let records = MultipleSizingRecords()
    let sizes = try multipleSizingSizes(TWFlex(items: .start) {
        Group { multipleSizingLeaf("one", records).grow(1); multipleSizingLeaf("two", records).grow(3) }.w(10).h(10)
    }.frame(width: 200, height: 40), records)
    #expect(sizes == ["one": CGSize(width: 70, height: 40), "two": CGSize(width: 130, height: 40)])
}

@MainActor @Test func groupedSizingKeepsFixedFractionAndViewportShrinkContextsIndependent() throws {
    let fixed = MultipleSizingRecords(), fraction = MultipleSizingRecords(), viewport = MultipleSizingRecords()
    let fixedSizes = try multipleSizingSizes(TWFlex(items: .start) {
        Group { multipleSizingLeaf("one", fixed).shrink(1); multipleSizingLeaf("two", fixed).shrink(3) }.w(25).h(10)
    }.frame(width: 160, height: 40), fixed)
    #expect(fixedSizes == ["one": CGSize(width: 90, height: 40), "two": CGSize(width: 70, height: 40)])
    let fractionSizes = try multipleSizingSizes(TWFlex(items: .start) {
        Group { multipleSizingLeaf("one", fraction).shrink(1); multipleSizingLeaf("two", fraction).shrink(3) }.wFraction(0.75).h(10)
    }.frame(width: 200, height: 40), fraction)
    #expect(fractionSizes == ["one": CGSize(width: 125, height: 40), "two": CGSize(width: 75, height: 40)])
    let viewportSizes = try multipleSizingSizes(TWFlex(items: .start) {
        Group { multipleSizingLeaf("one", viewport).shrink(1); multipleSizingLeaf("two", viewport).shrink(3) }.wViewport(0.5).h(10)
    }.frame(width: 160, height: 40).frame(width: 200, height: 80).queryViewport(), viewport)
    #expect(viewportSizes == ["one": CGSize(width: 90, height: 40), "two": CGSize(width: 70, height: 40)])
}

@MainActor private func requireCollectionFlexRaster<Content: View>(_ content: Content,
    width: Int, leaves: [(Color, Int, [UInt8])], rtl: Bool) throws {
    let direction: LayoutDirection = rtl ? .rightToLeft : .leftToRight
    let native = Color.clear.frame(width: CGFloat(width), height: 40).overlay(alignment: .topLeading) {
        HStack(spacing: 0) {
            ForEach(leaves.indices, id: \.self) { index in
                leaves[index].0.frame(width: CGFloat(leaves[index].1), height: 40)
            }
        }
    }.environment(\.layoutDirection, direction)
    let reference = try renderedImage(native)
    let actual = try renderedImage(content.environment(\.layoutDirection, direction))
    #expect(reference.width == width && reference.height == 40)
    #expect(actual.width == width && actual.height == 40)
    var start = 0
    for (_, length, color) in leaves {
        for x in [start, start + length - 1] {
            #expect(try pixel(image: reference, x: rtl ? width - 1 - x : x, y: 20) == color)
        }
        start += length
    }
    if start < width {
        #expect(try pixel(image: reference, x: rtl ? width - 1 - start : start, y: 20)[3] == 0)
    }
    let expectedPixels = try #require(reference.dataProvider?.data) as Data
    let actualPixels = try #require(actual.dataProvider?.data) as Data
    #expect(actualPixels == expectedPixels, "rtl=\(rtl), native widths=\(leaves.map { $0.1 })")
}

@MainActor @Test func sizedNativeCollectionsPaintUnequalRolesAndHonorExplicitZero() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let redPixel: [UInt8] = [255, 0, 0, 255], bluePixel: [UInt8] = [0, 0, 255, 255]
    for rtl in [false, true] {
        let growing = TWFlex(items: .start) {
            Group { red.grow(1); blue.grow(3) }.w(10).h(10)
        }.frame(width: 200, height: 40)
        try requireCollectionFlexRaster(growing, width: 200,
            leaves: [(red, 70, redPixel), (blue, 130, bluePixel)], rtl: rtl)
        let shrinking = TWFlex(items: .start) {
            Group { red.shrink(1); blue.shrink(3) }.w(25).h(10)
        }.frame(width: 160, height: 40)
        try requireCollectionFlexRaster(shrinking, width: 160,
            leaves: [(red, 90, redPixel), (blue, 70, bluePixel)], rtl: rtl)
        let indexed = TWFlex(items: .start) {
            ForEach([1, 3], id: \.self) { factor in
                (factor == 1 ? red : blue).grow(Double(factor))
            }.w(10).h(10)
        }.frame(width: 200, height: 40)
        try requireCollectionFlexRaster(indexed, width: 200,
            leaves: [(red, 70, redPixel), (blue, 130, bluePixel)], rtl: rtl)
        let disabled = TWFlex(items: .start) {
            Group { red.grow(1); blue.grow(3) }.w(10).h(10).grow(0)
        }.frame(width: 200, height: 40)
        try requireCollectionFlexRaster(disabled, width: 200,
            leaves: [(red, 40, redPixel), (blue, 40, bluePixel)], rtl: rtl)
    }
}

@MainActor @Test func opaqueNativeStackDoesNotExportItsChildFlexRoles() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    for rtl in [false, true] {
        let opaque = TWFlex(items: .start) {
            HStack(spacing: 0) { red.grow(1); blue.grow(3) }.w(25).h(10)
            green.w(5).h(10)
        }.frame(width: 200, height: 40)
        try requireCollectionFlexRaster(opaque, width: 200, leaves: [
            (red, 50, [255, 0, 0, 255]), (blue, 50, [0, 0, 255, 255]), (green, 20, [0, 255, 0, 255])
        ], rtl: rtl)
    }
}

@MainActor @Test func groupedSizingPreservesNativeContainerBoundariesAndPadding() throws {
    let records = MultipleSizingRecords()
    let sizes = try multipleSizingSizes(TWFlex(items: .start) {
        HStack(spacing: 0) { multipleSizingLeaf("one", records); multipleSizingLeaf("two", records) }.w(25).h(10)
    }.frame(width: 160, height: 40), records)
    #expect(sizes == ["one": CGSize(width: 50, height: 40), "two": CGSize(width: 50, height: 40)])
    let expected = try #require(ImageRenderer(content: HStack(spacing: 8) {
        Group { Color.red; Color.green }.frame(width: 20, height: 20).padding(3)
    }).cgImage)
    let actual = try #require(ImageRenderer(content: HStack(spacing: 8) {
        Group { Color.red; Color.green }.w(5).h(5).padding(3)
    }).cgImage)
    #expect(actual.width == expected.width && actual.height == expected.height)
}

@MainActor @Test func groupedMaxContentSizingFitsEachOriginalNativeText() throws {
    let expected = try #require(ImageRenderer(content: HStack(spacing: 8) {
        Group { Text("A"); Text("Different native width") }.fixedSize(horizontal: true, vertical: false)
    }).cgImage)
    let actual = try #require(ImageRenderer(content: HStack(spacing: 8) {
        Group { Text("A"); Text("Different native width") }.wMax()
    }).cgImage)
    #expect(actual.width == expected.width && actual.height == expected.height)
}

@MainActor @Observable private final class MultipleSizingControlState {
    var ids = [1]
    var width: CGFloat = 200
    var sizes: [Int: CGSize] = [:]
    var identities: [Int: [UUID]] = [:]
    var texts: [Int: String] = [:]
}
private struct MultipleSizingLocalField: View {
    let id: Int
    let state: MultipleSizingControlState
    @State private var text: String
    @State private var identity = UUID()
    init(id: Int, state: MultipleSizingControlState) {
        self.id = id; self.state = state
        _text = State(initialValue: "Field \(id)")
    }
    var body: some View {
        TextField("Field \(id)", text: $text).textFieldStyle(.plain)
            .onAppear { state.identities[id, default: []].append(identity) }
            .onChange(of: text, initial: true) { _, value in state.texts[id] = value }
    }
}
private struct MultipleSizingControlScene: View {
    let state: MultipleSizingControlState
    var body: some View {
        TWFlex(items: .start) {
            ForEach(state.ids, id: \.self) { id in
                MultipleSizingLocalField(id: id, state: state)
                    .onGeometryChange(for: CGSize.self, of: { $0.size }) { state.sizes[id] = $0 }
                    .grow(Double(id))
            }.w(10).h(8)
        }.frame(width: state.width, height: 32)
    }
}
@MainActor private func multipleSizingFields(_ view: NSView) -> [NSTextField] {
    (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(multipleSizingFields)
}
extension NativeControlTests {
    @Test func groupedSizingKeepsNativeControlStateFocusAndCompositionAcrossCountAndOrderChanges() async throws {
        let state = MultipleSizingControlState()
        let native = NSHostingView(rootView: TextField("Native positive", text: .constant("Field 1"))
            .textFieldStyle(.plain)
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { state.sizes[0] = $0 }
            .frame(width: 200, height: 32))
        for _ in 0..<40 {
            native.layoutSubtreeIfNeeded()
            if state.sizes[0] != nil { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let nativeSize = try #require(state.sizes[0])
        #expect(nativeSize.width == 200 && nativeSize.height > 0 && nativeSize.height < 32)
        let host = NSHostingView(rootView: MultipleSizingControlScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 500, height: 150),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        for _ in 0..<40 {
            host.layoutSubtreeIfNeeded()
            if state.sizes[1] == CGSize(width: 200, height: nativeSize.height), state.identities[1]?.first != nil { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let field = try #require(multipleSizingFields(host).first { $0.placeholderString == "Field 1" })
        let identity = try #require(state.identities[1]?.first)
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        let marked = editor.markedRange(), selected = editor.selectedRange(), text = editor.string
        var liveFields = [1: field]
        let phases: [([Int], CGFloat, [Int: CGFloat])] = [
            ([1, 2], 200, [1: 80, 2: 120]), ([2, 1], 200, [1: 80, 2: 120]),
            ([2, 1, 3], 240, [1: 60, 2: 80, 3: 100]), ([1], 120, [1: 120]),
            ([1, 3], 160, [1: 60, 3: 100])]
        for (ids, width, sizes) in phases {
            state.ids = ids; state.width = width
            for _ in 0..<40 {
                host.layoutSubtreeIfNeeded()
                if sizes.allSatisfy({ state.sizes[$0.key] == CGSize(width: $0.value, height: nativeSize.height) }), multipleSizingFields(host).count == ids.count { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            for (id, width) in sizes { #expect(state.sizes[id] == CGSize(width: width, height: nativeSize.height)) }
            #expect(multipleSizingFields(host).count == ids.count)
            var nextFields: [Int: NSTextField] = [:]
            var positions: [CGFloat] = []
            for id in ids {
                let current = try #require(multipleSizingFields(host).first { $0.placeholderString == "Field \(id)" })
                if let previous = liveFields[id] { #expect(current === previous) }
                nextFields[id] = current
                positions.append(current.convert(current.bounds, to: host).minX)
            }
            for (before, after) in zip(positions, positions.dropFirst()) { #expect(before < after) }
            liveFields = nextFields
            #expect(multipleSizingFields(host).first { $0.placeholderString == "Field 1" } === field)
            #expect(field.currentEditor() === editor)
            #expect(window.firstResponder === editor)
            #expect(editor.markedRange() == marked && editor.selectedRange() == selected && editor.string == text)
            #expect(state.identities[1]?.allSatisfy { $0 == identity } == true)
        }
        editor.insertText("XX", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.texts[1] == "FXXld 1")
    }
}
#endif
