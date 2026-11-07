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
        (AnyView(text.maxW(2.5).gridItem(stretchWidth: true).px(2.5)), AnyView(native.frame(maxWidth: 10).padding(.horizontal, 10))),
        (AnyView(text.gridItem(stretchWidth: true).maxW(2.5).px(2.5)), AnyView(native.frame(maxWidth: 10).padding(.horizontal, 10))),
        (AnyView(text.gridItem(stretchWidth: true).padding(.horizontal, 10).maxW(7.5)), AnyView(native.padding(.horizontal, 10).frame(maxWidth: 30))),
        (AnyView(text.gridItem(stretchWidth: true).px(2.5).maxW(7.5)), AnyView(native.padding(.horizontal, 10).frame(maxWidth: 30))),
        (AnyView(text.frame(minWidth: 100).gridItem(stretchWidth: true).padding(.horizontal, 10)), AnyView(native.frame(width: 100).padding(.horizontal, 10))),
        (AnyView(text.frame(minWidth: 100, maxWidth: .infinity).gridItem(stretchWidth: true).padding(.horizontal, 10)), AnyView(native.frame(width: 100).padding(.horizontal, 10)))
    ]
    for (index, pair) in cases.enumerated() {
        let actual = try gridPaddingWidth(pair.0)
        let expected = try gridNativeIdealWidth(pair.1)
        #expect(actual == expected, "native cap case \(index)")
    }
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
