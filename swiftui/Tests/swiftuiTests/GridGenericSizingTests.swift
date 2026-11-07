import SwiftUI
import Testing
import Synchronization
@testable import swiftui
#if os(macOS)
import AppKit
import Observation
private final class GenericGridSize: Sendable { let value = Mutex<CGSize>(.zero) }
@MainActor private func genericGridSource(_ value: String = "Alpha beta", size: CGFloat = 20) -> AttributedString {
    var source = AttributedString(value)
    source.font = .system(size: size, design: .monospaced)
    return source
}
@MainActor private func genericGridSize<V: View>(_ content: V, width: CGFloat = 20, firstTrack: TW.GridTrack = .auto) throws -> CGSize {
    let capture = GenericGridSize()
    let grid = TWGridLayout(columns: [firstTrack, .fr(1)], rows: [.points(80)]) {
        content.background {
            GeometryReader { geometry in
                Color.clear.onGeometryChange(for: CGSize.self, of: { _ in geometry.size }) { size in capture.value.withLock { $0 = size } }
            }
        }
        Color.clear
    }.frame(width: width, height: 80)
    _ = try #require(ImageRenderer(content: grid).cgImage)
    return capture.value.withLock { $0 }
}
@MainActor @Test func rawTextGridMaximumKeepsNativePaddingAroundItsSizingReceiver() throws {
    let source = genericGridSource()
    let expected = CGFloat(try #require(ImageRenderer(content: Text(source).frame(maxWidth: 10).padding(.horizontal, 10)).cgImage).width)
    try #require(expected == 30)
    let utilityPaddingFloor: CGFloat = 20
    #expect(try genericGridSize(Text(source).maxW(2.5).gridItem(stretchWidth: true).padding(.horizontal, 10)).width == expected)
    #expect(try genericGridSize(Text(source).maxW(2.5).gridItem(stretchWidth: true).px(2.5)).width == utilityPaddingFloor)
    #expect(try genericGridSize(Text(source).maxW(2.5).padding(.horizontal, 10).gridItem(stretchWidth: true)).width == expected)
    #expect(try genericGridSize(Text(source).maxW(2.5).px(2.5).gridItem(stretchWidth: true)).width == utilityPaddingFloor)
    #expect(try genericGridSize(Text(source).gridItem(stretchWidth: true).maxW(2.5).padding(.horizontal, 10)).width == expected)
}
@MainActor @Test func rawShortTextGridMaximumStillBoundsItsStretchedBox() throws {
    let source = genericGridSource("i", size: 10)
    let natural = try #require(ImageRenderer(content: Text(source)).cgImage)
    try #require(natural.width < 10)
    let before = try genericGridSize(Text(source).maxW(2.5).gridItem(stretchWidth: true), width: 100, firstTrack: .fr(1)).width
    let padded = try genericGridSize(Text(source).maxW(2.5).gridItem(stretchWidth: true).padding(.horizontal, 10), width: 100, firstTrack: .fr(1)).width
    let after = try genericGridSize(Text(source).gridItem(stretchWidth: true).maxW(2.5), width: 100, firstTrack: .fr(1)).width
    #expect(before == 10)
    #expect(padded == 30)
    #expect(after == 10)
}

@MainActor private func compareGridMaximumExterior<Content: View, Reference: View>(
    _ content: Content, reference: Reference, containerWidth: CGFloat, firstTrack: TW.GridTrack,
    expectedWidth: CGFloat, caseName: String
) throws {
    let marker = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1).frame(width: 2, height: 3)
    let candidate = TWGridLayout(columns: [firstTrack, .fr(1)], rows: [.points(80)]) {
        content.overlay(alignment: .topTrailing) { marker }
        Color.clear
    }.frame(width: containerWidth, height: 80).padding(.horizontal, 40)
    let native = Color.clear.frame(width: containerWidth, height: 80)
        .overlay(alignment: .topLeading) { reference.overlay(alignment: .topTrailing) { marker } }
        .padding(.horizontal, 40)
    func blueColumns(_ image: CGImage) throws -> [Int] {
        let data = try #require(image.dataProvider?.data) as Data
        let start = image.bytesPerRow
        try #require(start + image.width * 4 <= data.count)
        return (0..<image.width).filter { x in
            let index = start + 4 * x
            return data[index] == 0 && data[index + 1] == 0 && data[index + 2] == 255 && data[index + 3] == 255
        }
    }
    for rtl in [false, true] {
        let direction: LayoutDirection = rtl ? .rightToLeft : .leftToRight
        let actual = try renderedImage(candidate.environment(\.layoutDirection, direction))
        let expected = try renderedImage(native.environment(\.layoutDirection, direction))
        let observedColumns = try blueColumns(actual)
        let referenceColumns = try blueColumns(expected)
        let firstColumn = 40 + Int(rtl ? containerWidth - expectedWidth : expectedWidth - 2)
        let label = Comment(rawValue: "\(caseName), rtl=\(rtl), actual marker=\(observedColumns), native marker=\(referenceColumns)")
        #expect(actual.width == expected.width && actual.height == expected.height, label)
        #expect(referenceColumns == [firstColumn, firstColumn + 1], label)
        #expect(observedColumns == referenceColumns, label)
    }
}

@MainActor @Test func gridMaximumPaintKeepsNativeExteriorPaddingInItsAuthoredOrder() throws {
    let short = Text(genericGridSource("i", size: 10))
    try compareGridMaximumExterior(short.maxW(2.5).gridItem(stretchWidth: true).padding(.horizontal, 10),
        reference: short.frame(width: 10).padding(.horizontal, 10), containerWidth: 100, firstTrack: .fr(1),
        expectedWidth: 30, caseName: "short native exterior")
    try compareGridMaximumExterior(short.maxW(2.5).gridItem(stretchWidth: true),
        reference: short.frame(width: 10), containerWidth: 100, firstTrack: .fr(1),
        expectedWidth: 10, caseName: "short unpadded")
    try compareGridMaximumExterior(short.gridItem(stretchWidth: true).maxW(2.5),
        reference: short.frame(width: 10), containerWidth: 100, firstTrack: .fr(1),
        expectedWidth: 10, caseName: "short reverse unpadded")

    let long = Text(genericGridSource())
    let padded = long.frame(width: 10).padding(.horizontal, 10)
    try compareGridMaximumExterior(long.maxW(2.5).gridItem(stretchWidth: true).padding(.horizontal, 10),
        reference: padded, containerWidth: 20, firstTrack: .auto, expectedWidth: 30, caseName: "long native exterior")
    try compareGridMaximumExterior(long.maxW(2.5).padding(.horizontal, 10).gridItem(stretchWidth: true),
        reference: padded, containerWidth: 20, firstTrack: .auto, expectedWidth: 30, caseName: "long native interior to Grid")
    try compareGridMaximumExterior(long.gridItem(stretchWidth: true).maxW(2.5).padding(.horizontal, 10),
        reference: padded, containerWidth: 20, firstTrack: .auto, expectedWidth: 30, caseName: "long reverse native exterior")

    // A utility max-width caps the same border box as utility padding.
    // The padding itself occupies 20 points, leaving zero content width.
    let paddingFloor = long.frame(width: 0).padding(.horizontal, 10)
    try compareGridMaximumExterior(long.maxW(2.5).gridItem(stretchWidth: true).px(2.5),
        reference: paddingFloor, containerWidth: 20, firstTrack: .auto, expectedWidth: 20, caseName: "long utility exterior")
    try compareGridMaximumExterior(long.maxW(2.5).px(2.5).gridItem(stretchWidth: true),
        reference: paddingFloor, containerWidth: 20, firstTrack: .auto, expectedWidth: 20, caseName: "long utility interior to Grid")
}

private struct GenericGridNativeQueries: Layout {
    let record: GenericGridQueryCapture
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = [ProposedViewSize(width: 0, height: nil), .unspecified, ProposedViewSize(width: 100, height: nil)].map { subviews[0].sizeThatFits($0) }
        record.values.withLock { $0 = sizes }
        return CGSize(width: 150, height: 100)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
}
private final class GenericGridQueryCapture: Sendable { let values = Mutex<[CGSize]>([]) }
@MainActor private func genericGridNativeQueries<V: View>(_ content: V) -> [CGSize] {
    let capture = GenericGridQueryCapture()
    let host = NSHostingView(rootView: GenericGridNativeQueries(record: capture) { content })
    _ = host.fittingSize
    return capture.values.withLock { $0 }
}
@MainActor @Test func rawGridSizingReceiverPreservesNativeParentQueriesAndFrameBoundaries() throws {
    let source = genericGridSource()
    #expect(genericGridNativeQueries(Text(source).maxW(2.5).gridItem()) == genericGridNativeQueries(Text(source).maxW(2.5)))
    #expect(genericGridNativeQueries(Text(source).maxW(2.5).padding(.horizontal, 10).gridItem()) == genericGridNativeQueries(Text(source).maxW(2.5).padding(.horizontal, 10)))
    #expect(genericGridNativeQueries(Text(source).w(10).gridItem()) == genericGridNativeQueries(Text(source).w(10)))
    #expect(genericGridNativeQueries(Text(source).wFraction(0.5).gridItem()) == genericGridNativeQueries(Text(source).wFraction(0.5)))
    let fixed = try genericGridSize(Color.clear.frame(width: 80, height: 10).gridItem(stretchWidth: true))
    #expect(fixed.width == 20)
}
private struct GenericGridHalfMap: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width.map { $0 / 2 }, height: proposal.height))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: proposal.width.map { $0 / 2 }, height: proposal.height))
    }
}
@MainActor @Test func typedGridReceiverKeepsTheNativeBudgetThroughAnUnknownHalfMap() throws {
    let source = genericGridSource()
    let original = try genericGridSize(GenericGridHalfMap {
        AnyView(Text(source)).maxW(25).gridItem(stretchWidth: true)
    })
    let captured = try genericGridSize(GenericGridHalfMap {
        Text(source).maxW(25).gridItem(stretchWidth: true)
    })
    #expect(captured == original)
}
@MainActor @Test func typedGridSizingReceiverKeepsNativeParentBaselinePixels() throws {
    let source = genericGridSource()
    let native = HStack(alignment: .firstTextBaseline, spacing: 3) {
        Text(source).maxW(10)
        Text("small").font(.system(size: 9))
    }.padding(8).background(.white)
    let receiver = HStack(alignment: .firstTextBaseline, spacing: 3) {
        Text(source).maxW(10).gridItem(stretchWidth: true)
        Text("small").font(.system(size: 9))
    }.padding(8).background(.white)
    let reference = try #require(ImageRenderer(content: native).cgImage)
    let actual = try #require(ImageRenderer(content: receiver).cgImage)
    #expect(actual.width == reference.width && actual.height == reference.height)
    #expect(actual.dataProvider?.data == reference.dataProvider?.data)
}
@MainActor @Observable private final class GenericGridNativeState {
    var text = "Kept"
    var maximum = 25.0
    var width = 300.0
    var rtl = false
}
private struct GenericGridNativeScene: View {
    @Bindable var state: GenericGridNativeState
    var body: some View {
        let template = TextField("Input", text: $state.text).textFieldStyle(.plain)
            .maxW(state.maximum).gridItem(stretchWidth: true)
        TWGridLayout(columns: [.fr(1), .fr(1)], rows: [.points(40)]) {
            ForEach(0..<2, id: \.self) { _ in template }
        }.frame(width: state.width, height: 40)
            .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
    }
}
@MainActor private func genericGridFields(_ view: NSView) -> [NSTextField] {
    if let field = view as? NSTextField, field.isEditable { return [field] }
    return view.subviews.flatMap(genericGridFields)
}
extension NativeControlTests {
    @Test func typedGridMaximumRetainsReusedNativeFieldsAndMarkedInput() async throws {
        _ = NSApplication.shared
        let state = GenericGridNativeState()
        let host = NSHostingView(rootView: GenericGridNativeScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 120),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let fields = genericGridFields(host)
        try #require(fields.count == 2)
        let field = fields[0]
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0),
                             replacementRange: NSRange(location: 1, length: 2))
        let text = editor.string, marked = editor.markedRange(), selected = editor.selectedRange()
        try #require(marked.location != NSNotFound)
        for rtl in [false, true] {
            for (maximum, width) in [(25.0, 300.0), (15, 160), (30, 400), (25, 300)] {
                state.rtl = rtl; state.maximum = maximum; state.width = width
                try await Task.sleep(for: .milliseconds(30))
                host.layoutSubtreeIfNeeded()
                let current = genericGridFields(host)
                #expect(current.count == fields.count)
                #expect(zip(current, fields).allSatisfy { $0 === $1 })
                #expect(window.firstResponder === editor)
                #expect(editor.string == text && editor.markedRange() == marked && editor.selectedRange() == selected)
                #expect(fields.allSatisfy { $0.bounds.width > 0 && $0.bounds.height > 0 })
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
