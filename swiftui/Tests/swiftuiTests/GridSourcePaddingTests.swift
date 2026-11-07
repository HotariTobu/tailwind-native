import SwiftUI
import Testing
import Synchronization
@testable import swiftui
#if os(macOS)
private final class GridPaddingSize: Sendable { let value = Mutex<CGSize>(.zero) }
@MainActor private func gridPaddingSource() -> AttributedString {
    var source = AttributedString("Alpha beta")
    source.font = .system(size: 20, design: .monospaced)
    return source
}
@MainActor private func gridPaddingWidth<V: View>(_ view: V) throws -> CGFloat {
    let capture = GridPaddingSize()
    let grid = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
        view.background {
            GeometryReader { geometry in
                Color.clear.onGeometryChange(for: CGSize.self, of: { _ in geometry.size }) { size in capture.value.withLock { $0 = size } }
            }
        }
        Color.clear
    }.frame(width: 20, height: 80)
    _ = try #require(ImageRenderer(content: grid).cgImage)
    return capture.value.withLock { $0.width }
}
@MainActor private func gridNativeIdealWidth<V: View>(_ view: V) throws -> CGFloat {
    CGFloat(try #require(ImageRenderer(content: view).cgImage).width)
}

@MainActor private func expectGridSourceMinimumPaint<V: View, R: View>(
    _ item: V, native reference: R, width: CGFloat, label: Comment
) throws {
    // Keep the narrow Grid proposal while reserving pixels for visible overflow.
    let viewport: CGFloat = 20
    let exterior: CGFloat = 600
    let grid = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
        item
        Color.clear
    }.frame(width: viewport, height: 80).padding(.trailing, exterior)
    let native = reference.frame(width: viewport, height: 80, alignment: .topLeading)
        .padding(.trailing, exterior)
    let actualImage = try renderedImage(grid)
    let nativeImage = try renderedImage(native)
    #expect(actualImage.width == nativeImage.width && actualImage.height == nativeImage.height, label)
    let actualPixels = try #require(actualImage.dataProvider?.data) as Data
    let nativePixels = try #require(nativeImage.dataProvider?.data) as Data
    #expect(nativePixels.contains { $0 != 0 }, label)
    #expect(actualPixels == nativePixels, label)
    let measured = try gridPaddingWidth(item)
    #expect(measured == width, label)
}

@MainActor @Test func gridAuthoredSourcePaddingMatchesNativeTextAtTheIndependentWordWidth() throws {
    let source = gridPaddingSource()
    let wordWidth = try gridNativeIdealWidth(Text("Alpha").font(.system(size: 20, design: .monospaced)))
    let text = Text(source)
    for inset: CGFloat in [10, 100] {
        let length = Double(inset / 4)
        let native = text.frame(width: wordWidth).padding(.horizontal, inset)
        let width = try gridNativeIdealWidth(native)
        func check<V: View>(_ item: V, _ order: String) throws {
            try expectGridSourceMinimumPaint(item, native: native, width: width,
                label: Comment(rawValue: "\(order), inset=\(inset), word=\(wordWidth)"))
        }
        try check(text.gridItem(stretchWidth: true).padding(.horizontal, inset), "automatic native outer")
        try check(text.gridItem(stretchWidth: true).px(length), "automatic utility outer")
        try check(text.textIntrinsic(source).padding(.horizontal, inset).gridItem(stretchWidth: true), "authored native inner")
        try check(text.textIntrinsic(source).gridItem(stretchWidth: true).padding(.horizontal, inset), "authored native outer")
        try check(text.textIntrinsic(source).px(length).gridItem(stretchWidth: true), "authored utility inner")
        try check(text.textIntrinsic(source).gridItem(stretchWidth: true).px(length), "authored utility outer")
    }
}

@MainActor @Test func gridSourceMinimumPreservesNativeAndUtilityPaddingAcrossOwnedFrames() throws {
    let source = gridPaddingSource()
    let word = Text("Alpha").font(.system(size: 20, design: .monospaced))
    for inset: CGFloat in [10, 100] {
        let expected = try gridNativeIdealWidth(word.padding(.horizontal, inset))
        #expect(try gridPaddingWidth(Text(source).gridItem(stretchWidth: true).padding(.horizontal, inset)) == expected)
        #expect(try gridPaddingWidth(Text(source).gridItem(stretchWidth: true).px(Double(inset / 4))) == expected)
        #expect(try gridPaddingWidth(Text(source).textIntrinsic(source).padding(.horizontal, inset).gridItem(stretchWidth: true)) == expected)
        #expect(try gridPaddingWidth(Text(source).textIntrinsic(source).gridItem(stretchWidth: true).padding(.horizontal, inset)) == expected)
        #expect(try gridPaddingWidth(Text(source).textIntrinsic(source).px(Double(inset / 4)).gridItem(stretchWidth: true)) == expected)
        #expect(try gridPaddingWidth(Text(source).textIntrinsic(source).gridItem(stretchWidth: true).px(Double(inset / 4))) == expected)
    }
}

@MainActor @Test func gridSourceMinimumPreservesNativeCapsAndFloorsWithOuterPadding() throws {
    let source = gridPaddingSource()
    let text = Text(source).textIntrinsic(source)
    let native = Text(source)
    let cases: [(AnyView, AnyView)] = [
        (AnyView(text.frame(width: 0).gridItem(stretchWidth: true).padding(.horizontal, 10)), AnyView(native.frame(width: 0).padding(.horizontal, 10))),
        (AnyView(text.frame(width: 10).gridItem(stretchWidth: true).padding(.horizontal, 10)), AnyView(native.frame(width: 10).padding(.horizontal, 10))),
        (AnyView(text.frame(maxWidth: 10).gridItem(stretchWidth: true).padding(.horizontal, 10)), AnyView(native.frame(width: 10).padding(.horizontal, 10))),
        (AnyView(text.maxW(2.5).gridItem(stretchWidth: true).padding(.horizontal, 10)), AnyView(native.frame(width: 10).padding(.horizontal, 10))),
        (AnyView(text.gridItem(stretchWidth: true).frame(maxWidth: 10).padding(.horizontal, 10)), AnyView(native.frame(width: 10).padding(.horizontal, 10))),
        (AnyView(text.gridItem(stretchWidth: true).maxW(2.5).padding(.horizontal, 10)), AnyView(native.frame(width: 10).padding(.horizontal, 10))),
        // The selected border box cannot be narrower than its own padding.
        (AnyView(text.maxW(2.5).gridItem(stretchWidth: true).px(2.5)), AnyView(native.frame(width: 0).padding(.horizontal, 10))),
        (AnyView(text.gridItem(stretchWidth: true).maxW(2.5).px(2.5)), AnyView(native.frame(width: 0).padding(.horizontal, 10))),
        // A native wrapper outside the earlier owned box keeps its exterior padding.
        (AnyView(text.gridItem(stretchWidth: true).padding(.horizontal, 10).maxW(7.5)), AnyView(native.frame(width: 30).padding(.horizontal, 10))),
        (AnyView(text.gridItem(stretchWidth: true).px(2.5).maxW(7.5)), AnyView(native.padding(.horizontal, 10).frame(maxWidth: 30))),
        (AnyView(text.frame(minWidth: 100).gridItem(stretchWidth: true).padding(.horizontal, 10)), AnyView(native.frame(width: 100).padding(.horizontal, 10))),
        (AnyView(text.frame(minWidth: 100, maxWidth: .infinity).gridItem(stretchWidth: true).padding(.horizontal, 10)), AnyView(native.frame(width: 100).padding(.horizontal, 10)))
    ]
    let labels = [
        "native fixed zero inside item + native padding", "native fixed ten inside item + native padding",
        "native max ten inside item + native padding", "utility max ten inside item + native padding",
        "native max ten outside item + native padding", "utility max ten outside item + native padding",
        "utility max ten inside item + utility padding", "utility max ten outside item + utility padding",
        "native padding before utility max thirty", "utility padding before utility max thirty",
        "native min one hundred inside item + native padding", "native expanding min one hundred inside item + native padding"
    ]
    for (pair, label) in zip(cases, labels) {
        let actual = try gridPaddingWidth(pair.0)
        let expected = try gridNativeIdealWidth(pair.1)
        #expect(actual == expected, "\(label)")
    }
}

@MainActor private func expectGridNativeFrameTrack<V: View, R: View>(
    _ item: V, native reference: R, label: Comment
) throws {
    let width = try gridNativeIdealWidth(reference)
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    let viewport: CGFloat = 20
    let exterior: CGFloat = 140
    let native = VStack(spacing: 0) {
        Color.clear.frame(width: viewport, height: 80)
        red.frame(width: width, height: 8).frame(width: viewport, alignment: .leading)
    }.padding(.trailing, exterior)
    let expected = try renderedImage(native)
    #expect(expected.width == Int(viewport + exterior) && expected.height == 88, label)
    #expect(try pixel(image: expected, x: Int(width) - 1, y: 84) == [255, 0, 0, 255], label)
    #expect(try pixel(image: expected, x: Int(width), y: 84)[3] == 0, label)

    func check<I: View>(_ child: I, erased: Bool) throws {
        let grid = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80), .points(8)]) {
            child
            Color.clear
            red.gridItem(row: 2, column: 1, stretchWidth: true)
        }.frame(width: viewport, height: 88).padding(.trailing, exterior)
        let actual = try renderedImage(grid)
        let detail = Comment(rawValue: "\(label.rawValue), erased=\(erased), native width=\(width)")
        #expect(actual.width == expected.width && actual.height == expected.height, detail)
        let actualRow = try (0..<actual.width).map { try pixel(image: actual, x: $0, y: 84) }
        let nativeRow = try (0..<expected.width).map { try pixel(image: expected, x: $0, y: 84) }
        #expect(actualRow == nativeRow, detail)
        let measured = try gridPaddingWidth(child)
        #expect(measured == width, detail)
    }
    try check(item, erased: false)
    try check(AnyView(item), erased: true)
}

@MainActor @Test func gridAuthoredNativeFrameBoundsMatchIndependentPaintedTracks() throws {
    let source = gridPaddingSource()
    let native = Text(source)
    let text = native.textIntrinsic(source)
    let wordWidth = try gridNativeIdealWidth(Text("Alpha").font(.system(size: 20, design: .monospaced)))
    let atWordMinimum = native.frame(width: wordWidth)
    func check<V: View, R: View>(_ item: V, native: R, _ order: String) throws {
        try expectGridNativeFrameTrack(item, native: native, label: Comment(rawValue: order))
    }
    try check(text.frame(width: 0).gridItem(stretchWidth: true).padding(.horizontal, 10),
        native: native.frame(width: 0).padding(.horizontal, 10), "native fixed zero inside item")
    try check(text.frame(width: 10).gridItem(stretchWidth: true).padding(.horizontal, 10),
        native: native.frame(width: 10).padding(.horizontal, 10), "native fixed ten inside item")
    try check(text.frame(maxWidth: 10).gridItem(stretchWidth: true).padding(.horizontal, 10),
        native: native.frame(maxWidth: 10).padding(.horizontal, 10), "native max ten inside item")
    try check(text.gridItem(stretchWidth: true).frame(maxWidth: 10).padding(.horizontal, 10),
        native: native.frame(maxWidth: 10).padding(.horizontal, 10), "native max ten outside item")
    try check(text.frame(minWidth: 100).gridItem(stretchWidth: true).padding(.horizontal, 10),
        native: atWordMinimum.frame(minWidth: 100).padding(.horizontal, 10), "native min one hundred inside item")
    try check(text.frame(minWidth: 100, maxWidth: .infinity).gridItem(stretchWidth: true).padding(.horizontal, 10),
        native: atWordMinimum.frame(minWidth: 100, maxWidth: .infinity).padding(.horizontal, 10), "native expanding min one hundred inside item")
}

@MainActor @Test func gridAuthoredLongNativeMinimumInsideItemMatchesIndependentTextPaint() throws {
    var source = AttributedString(String(repeating: "W", count: 40))
    source.font = .system(size: 20, design: .monospaced)
    let text = Text(source)
    let wordWidth = try gridNativeIdealWidth(text)
    try #require(wordWidth > 100)
    let native = text.frame(width: wordWidth).padding(.horizontal, 10)
    let expected = try gridNativeIdealWidth(native)
    try expectGridSourceMinimumPaint(
        text.textIntrinsic(source).frame(minWidth: 100).gridItem(stretchWidth: true).padding(.horizontal, 10),
        native: native, width: expected, label: "authored minimum inside item")
}

@MainActor @Test func gridAuthoredLongNativeExpansionOutsideItemMatchesIndependentTextPaint() throws {
    var source = AttributedString(String(repeating: "W", count: 40))
    source.font = .system(size: 20, design: .monospaced)
    let text = Text(source)
    let wordWidth = try gridNativeIdealWidth(text)
    try #require(wordWidth > 100)
    let native = text.frame(width: wordWidth).padding(.horizontal, 10)
    let expected = try gridNativeIdealWidth(native)
    try expectGridSourceMinimumPaint(
        text.textIntrinsic(source).gridItem(stretchWidth: true)
            .frame(minWidth: 100, maxWidth: .infinity).padding(.horizontal, 10),
        native: native, width: expected, label: "authored expanding minimum outside item")
}

@MainActor @Test func gridAuthoredUtilityCapsMatchTheirNativeBoxGeometry() throws {
    let source = gridPaddingSource()
    let native = Text(source)
    let text = native.textIntrinsic(source)
    let paddedCap = native.frame(width: 10).padding(.horizontal, 10)
    let paddingFloor = native.frame(width: 0).padding(.horizontal, 10)
    let outerNativePadding = native.frame(width: 30).padding(.horizontal, 10)
    func check<V: View, R: View>(_ item: V, native: R, _ order: String) throws {
        try expectGridNativeFrameTrack(item, native: native, label: Comment(rawValue: order))
    }
    try check(text.maxW(2.5).gridItem(stretchWidth: true).padding(.horizontal, 10),
        native: paddedCap, "utility cap inside Grid item, exterior native padding")
    try check(text.gridItem(stretchWidth: true).maxW(2.5).padding(.horizontal, 10),
        native: paddedCap, "utility cap outside Grid item, exterior native padding")
    try check(text.maxW(2.5).gridItem(stretchWidth: true).px(2.5),
        native: paddingFloor, "utility cap inside Grid item, owned border-box padding floor")
    try check(text.gridItem(stretchWidth: true).maxW(2.5).px(2.5),
        native: paddingFloor, "utility cap outside Grid item, owned border-box padding floor")
    try check(text.gridItem(stretchWidth: true).padding(.horizontal, 10).maxW(7.5),
        native: outerNativePadding, "later utility cap, exterior native padding")
    try check(text.gridItem(stretchWidth: true).px(2.5).maxW(7.5),
        native: paddedCap, "later utility cap, owned border-box padding")
    try check(text.gridItem(stretchWidth: true).maxW(2.5).px(2.5).boxContent(),
        native: paddedCap, "content-box utility cap, owned padding outside selected width")
}

@MainActor @Test func gridAuthoredUtilityCapCellPaintPreservesExteriorNativePadding() throws {
    let source = gridPaddingSource()
    let native = Text(source)
    let text = native.textIntrinsic(source)
    let marker = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1).frame(width: 2, height: 3)
    let viewport: CGFloat = 20
    let exterior: CGFloat = 64

    func markerColumns(_ image: CGImage) throws -> [Int] {
        let data = try #require(image.dataProvider?.data) as Data
        let row = image.bytesPerRow
        try #require(row + image.width * 4 <= data.count)
        return (0..<image.width).filter { x in
            let i = row + 4 * x
            return data[i] == 0 && data[i + 1] == 0 && data[i + 2] == 255 && data[i + 3] == 255
        }
    }

    func check<V: View, R: View>(_ item: V, native reference: R, _ order: String) throws {
        let width = try gridNativeIdealWidth(reference)
        let control = Color.clear.frame(width: viewport, height: 80)
            .overlay(alignment: .topLeading) { reference.overlay(alignment: .topTrailing) { marker } }
            .padding(.trailing, exterior)
        let expected = try renderedImage(control)
        let expectedColumns = try markerColumns(expected)
        #expect(expectedColumns == [Int(width) - 2, Int(width) - 1], "\(order)")

        func compare<I: View>(_ child: I, erased: Bool) throws {
            let history = Mutex<[CGFloat]>([])
            func render<C: View>(_ candidate: C, observesGeometry: Bool) throws {
                let grid = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
                    candidate.overlay(alignment: .topTrailing) { marker }
                    Color.clear
                }.frame(width: viewport, height: 80).padding(.trailing, exterior)
                let actual = try renderedImage(grid)
                let actualColumns = try markerColumns(actual)
                let samples = history.withLock { $0 }
                let label = Comment(rawValue: "\(order), erased=\(erased), observer=\(observesGeometry), callback widths=\(samples), cell marker=\(actualColumns), native=\(expectedColumns)")
                #expect(actual.width == expected.width && actual.height == expected.height, label)
                #expect(actualColumns == expectedColumns, label)
            }
            try render(child, observesGeometry: false)
            try render(child.background {
                GeometryReader { geometry in
                    Color.clear.onGeometryChange(for: CGSize.self, of: { _ in geometry.size }) { size in
                        history.withLock { $0.append(size.width) }
                    }
                }
            }, observesGeometry: true)
        }
        try compare(item, erased: false)
        try compare(AnyView(item), erased: true)
    }

    let paddedTen = native.frame(width: 10).padding(.horizontal, 10)
    try check(text.maxW(2.5).gridItem(stretchWidth: true).padding(.horizontal, 10),
        native: paddedTen, "utility cap before Grid item")
    try check(text.gridItem(stretchWidth: true).maxW(2.5).padding(.horizontal, 10),
        native: paddedTen, "utility cap after Grid item")
    try check(text.gridItem(stretchWidth: true).padding(.horizontal, 10).maxW(7.5),
        native: native.frame(width: 30).padding(.horizontal, 10), "utility cap after exterior padding")
}

@MainActor @Test func gridPaddedSourcePixelsMatchIndependentNativeWordConstraint() throws {
    let source = gridPaddingSource()
    let wordWidth = try gridNativeIdealWidth(Text("Alpha").font(.system(size: 20, design: .monospaced)))
    for inset: CGFloat in [10, 100] {
        let actual = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
            Text(source).gridItem(stretchWidth: true).padding(.horizontal, inset)
            Color.blue
        }.frame(width: 40, height: 80).offset(x: -inset)
        let reference = TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(80)]) {
            Text(source).frame(width: wordWidth).padding(.horizontal, inset).gridItem()
            Color.blue
        }.frame(width: 40, height: 80).offset(x: -inset)
        let actualImage = try #require(ImageRenderer(content: actual).cgImage)
        let referenceImage = try #require(ImageRenderer(content: reference).cgImage)
        let actualBytes = try #require(actualImage.dataProvider?.data) as Data
        let referenceBytes = try #require(referenceImage.dataProvider?.data) as Data
        #expect(referenceBytes.contains { $0 != 0 })
        #expect(actualBytes == referenceBytes)
    }
}

private struct GridUnknownSourceMap: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width.map { $0 / 2 }, height: proposal.height))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: proposal.width.map { $0 / 2 }, height: proposal.height))
    }
}
@MainActor @Test func gridUnknownSourceMapKeepsTheOriginalNativeMinimum() throws {
    let source = gridPaddingSource()
    let original = try gridPaddingWidth(GridUnknownSourceMap { Text(source) }.gridItem(stretchWidth: true))
    #expect(try gridPaddingWidth(GridUnknownSourceMap { Text(source).textIntrinsic(source) }.gridItem(stretchWidth: true)) == original)
    let originalOutsideMap = try gridPaddingWidth(GridUnknownSourceMap { AnyView(Text(source)).gridItem(stretchWidth: true) })
    let outsideMap = try gridPaddingWidth(GridUnknownSourceMap { Text(source).gridItem(stretchWidth: true) })
    #expect(outsideMap == originalOutsideMap)
}
private struct GridPaddingNativeFloor: TextRenderer {
    let width: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize { CGSize(width: width, height: 80) }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) { for line in layout { context.draw(line) } }
}
@MainActor @Test func gridOwnedFramePreservesPositiveNativeRendererFloorWithOuterPadding() throws {
    let source = gridPaddingSource()
    for floor: CGFloat in [20, 200] {
        let renderer = GridPaddingNativeFloor(width: floor)
        let reference = Text(source).textRenderer(renderer).padding(.horizontal, 10)
        let expected = try gridNativeIdealWidth(reference)
        #expect(try gridPaddingWidth(Text(source).gridItem(stretchWidth: true)
            .padding(.horizontal, 10).textRenderer(renderer)) == expected)
    }
}
@MainActor @Test func gridLongSourceMinimumSurvivesAnOuterPositiveProposal() throws {
    let value = String(repeating: "W", count: 40)
    var source = AttributedString(value)
    source.font = .system(size: 20, design: .monospaced)
    let expected = try gridNativeIdealWidth(Text(source).padding(.horizontal, 10))
    try #require(expected > 120)
    let minOnly = try gridPaddingWidth(Text(source).gridItem(stretchWidth: true)
        .frame(minWidth: 100).padding(.horizontal, 10))
    let minAndExpansion = try gridPaddingWidth(Text(source).gridItem(stretchWidth: true)
        .frame(minWidth: 100, maxWidth: .infinity).padding(.horizontal, 10))
    let utilityMinimum = try gridPaddingWidth(Text(source).gridItem(stretchWidth: true)
        .minW(25).padding(.horizontal, 10))
    let innerMinimum = try gridPaddingWidth(Text(source).textIntrinsic(source).frame(minWidth: 100)
        .gridItem(stretchWidth: true).padding(.horizontal, 10))
    let authoredExpansion = try gridPaddingWidth(Text(source).textIntrinsic(source).gridItem(stretchWidth: true)
        .frame(minWidth: 100, maxWidth: .infinity).padding(.horizontal, 10))
    #expect(minOnly == expected)
    #expect(minAndExpansion == expected)
    #expect(authoredExpansion == expected)
    #expect(utilityMinimum == 120) // Explicit CSS min-width replaces the automatic content minimum.
    #expect(innerMinimum == expected)
}
@MainActor @Test func gridTypedMaximumMatchesNativeReferenceWhileOpaqueContentKeepsItsFallback() throws {
    let source = gridPaddingSource()
    let typed = try gridPaddingWidth(Text(source).maxW(2.5).gridItem(stretchWidth: true).padding(.horizontal, 10))
    let erased = try gridPaddingWidth(AnyView(Text(source)).maxW(2.5).gridItem(stretchWidth: true).padding(.horizontal, 10))
    let reference = try gridNativeIdealWidth(Text(source).frame(maxWidth: 10).padding(.horizontal, 10))
    #expect(typed == reference)
    // Opaque content has no inferred source. Its existing native fallback is
    // distinct from the typed Text contribution, not a CSS min-content claim.
    #expect(erased == 20)
}
#endif
