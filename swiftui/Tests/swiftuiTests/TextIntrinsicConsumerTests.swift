import SwiftUI
import Testing
import Synchronization
import Observation
import AppKit
@testable import swiftui
#if os(macOS)
private final class SourceConsumerSize: Sendable { let value = Mutex<CGSize>(.zero) }
@MainActor private func consumerSource() -> AttributedString {
    var source = AttributedString("Alpha beta")
    source.font = .system(size: 20)
    return source
}
private struct SourceConsumerNativeProposal: Layout {
    let width: CGFloat
    let capture: SourceConsumerSize
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        capture.value.withLock { $0 = size }
        return size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
}
@MainActor private func sourceNativeProposalSize<V: View>(_ content: V, width: CGFloat) throws -> CGSize {
    let capture = SourceConsumerSize()
    _ = try #require(ImageRenderer(content: SourceConsumerNativeProposal(width: width, capture: capture) { content }).cgImage)
    return capture.value.withLock { $0 }
}
@MainActor private func authoredWordWidth(_ source: AttributedString) throws -> CGFloat {
    let image = try #require(ImageRenderer(content: Text(source).wMin(source)).cgImage)
    return CGFloat(image.width)
}
@MainActor private func sourceFlexSize<V: View>(_ content: V, direction: TW.FlexDirection = .row) throws -> CGSize {
    let capture = SourceConsumerSize()
    let layout = TWFlex(direction: direction, items: .start) {
        content.onGeometryChange(for: CGSize.self, of: { $0.size }) { size in capture.value.withLock { $0 = size } }
    }.frame(width: 20, height: 80)
    _ = try #require(ImageRenderer(content: layout).cgImage)
    return capture.value.withLock { $0 }
}
@MainActor private func sourceTableSize<V: View>(_ content: V, fixed: Bool = false) throws -> CGSize {
    let capture = SourceConsumerSize()
    let layout = TWTableLayout(columns: 1, mode: fixed ? .fixed : .auto, width: 20) {
        content.onGeometryChange(for: CGSize.self, of: { $0.size }) { size in capture.value.withLock { $0 = size } }.tableCell()
    }
    _ = try #require(ImageRenderer(content: layout).cgImage)
    return capture.value.withLock { $0 }
}
@MainActor @Test func explicitSourceFlexMinimumHonorsNativePaddingAndAuthoredBounds() throws {
    let source = consumerSource()
    let minimum = try authoredWordWidth(source)
    #expect(try sourceFlexSize(Text(source).textIntrinsic(source).basis(0)).width == minimum)
    #expect(try sourceFlexSize(Text(source).textIntrinsic(source).padding(.horizontal, 7).basis(0)).width == minimum + 14)
    #expect(try sourceFlexSize(Text(source).textIntrinsic(source).minW(0).basis(0)).width == 0)
    let capped = try sourceFlexSize(Text(source).textIntrinsic(source).maxW(5).basis(0))
    let native = try sourceNativeProposalSize(Text(source), width: 20)
    #expect(capped == CGSize(width: 20, height: native.height))
    #expect(native.height == 168)
    #expect(try sourceFlexSize(Text(source).textIntrinsic(source, false).basis(0)) == sourceFlexSize(Text(source).basis(0)))
}
@MainActor @Test func explicitSourceFlexDoesNotOverridePreferredWidthOrVerticalNativeSizing() throws {
    let source = consumerSource()
    #expect(try sourceFlexSize(Text(source).w(2.5).textIntrinsic(source).basis(0)) == sourceFlexSize(Text(source).w(2.5).basis(0)))
    #expect(try sourceFlexSize(Text(source).textIntrinsic(source).w(2.5).basis(0)) == sourceFlexSize(Text(source).w(2.5).basis(0)))
    #expect(try sourceFlexSize(Text(source).textIntrinsic(source), direction: .column) == sourceFlexSize(Text(source), direction: .column))
}

private struct SourceConsumerNativeStage: Layout {
    let childOffer: ProposedViewSize

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: 20, height: 80)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: childOffer)
    }
}

@MainActor private func sourceConsumerPixels<Content: View>(_ content: Content, rtl: Bool) throws -> Data {
    let image = try renderedImage(content.padding(.horizontal, 100).padding(.bottom, 80)
        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight))
    #expect(image.width == 220 && image.height == 160)
    return try #require(image.dataProvider?.data) as Data
}

@MainActor @Test func explicitSourceFlexMaximumPaintsTheOriginalTextInTheAllocatedWidth() throws {
    let source = consumerSource()
    let text = Text(source)
    let styled = text.textIntrinsic(source).maxW(5).basis(0)
    let observedSize = try sourceFlexSize(styled)
    let rawSize = try sourceNativeProposalSize(text, width: 20)
    let actual = TWFlex(items: .start) { styled }.frame(width: 20, height: 80)
    let raw = SourceConsumerNativeStage(childOffer: ProposedViewSize(width: 20, height: nil)) { text }
    let framed = SourceConsumerNativeStage(childOffer: .unspecified) { text.frame(width: 20) }
    for rtl in [false, true] {
        let actualPixels = try sourceConsumerPixels(actual, rtl: rtl)
        let rawPixels = try sourceConsumerPixels(raw, rtl: rtl)
        let framedPixels = try sourceConsumerPixels(framed, rtl: rtl)
        let matchesRaw = actualPixels == rawPixels
        let matchesFrame = actualPixels == framedPixels
        print("FLEX_SOURCE_MAX", "rtl", rtl, "actual", observedSize, "native raw", rawSize,
              "raw raster", matchesRaw, "fixed frame raster", matchesFrame)
        #expect(rawPixels.contains { $0 != 0 })
        #expect(matchesFrame, "rtl=\(rtl), actual=\(observedSize), native raw=\(rawSize)")
    }
}

@MainActor @Test func explicitSourceFlexColumnPaintMatchesTheIndependentNativeText() throws {
    let source = consumerSource()
    let text = Text(source)
    let styled = text.textIntrinsic(source)
    let observedSize = try sourceFlexSize(styled, direction: .column)
    let rawSize = try sourceFlexSize(text, direction: .column)
    let actual = TWFlex(direction: .column, items: .start) { styled }.frame(width: 20, height: 80)
    let authoredHeight = TWFlex(direction: .column, items: .start) { styled.h(10) }.frame(width: 20, height: 80)
    let rawFlex = TWFlex(direction: .column, items: .start) { text }.frame(width: 20, height: 80)
    let native = SourceConsumerNativeStage(childOffer: .unspecified) { text }
    let nativeHeight = SourceConsumerNativeStage(childOffer: .unspecified) { text.frame(height: 40) }
    #expect(observedSize == CGSize(width: 95, height: 24))
    #expect(try sourceFlexSize(styled.h(10), direction: .column).height == 40)
    for rtl in [false, true] {
        let actualPixels = try sourceConsumerPixels(actual, rtl: rtl)
        let rawFlexPixels = try sourceConsumerPixels(rawFlex, rtl: rtl)
        let nativePixels = try sourceConsumerPixels(native, rtl: rtl)
        let rawMatchesNative = rawFlexPixels == nativePixels
        let sourceMatchesNative = actualPixels == nativePixels
        print("FLEX_SOURCE_COLUMN", "rtl", rtl, "actual", observedSize, "raw Flex", rawSize,
              "raw raster", rawMatchesNative, "source raster", sourceMatchesNative)
        #expect(nativePixels.contains { $0 != 0 })
        #expect(rawMatchesNative, "independent native control, rtl=\(rtl)")
        #expect(sourceMatchesNative, "rtl=\(rtl), source=\(observedSize), raw Flex=\(rawSize)")
        #expect(try sourceConsumerPixels(authoredHeight, rtl: rtl) == sourceConsumerPixels(nativeHeight, rtl: rtl))
    }
}

@MainActor @Test func explicitSourceTableAutoMinimumHonorsNativePaddingAndClipping() throws {
    let source = consumerSource()
    let minimum = try authoredWordWidth(source)
    #expect(try sourceTableSize(Text(source).textIntrinsic(source)).width == minimum)
    #expect(try sourceTableSize(Text(source).textIntrinsic(source).padding(.horizontal, 7)).width == minimum + 14)
    #expect(try sourceTableSize(Text(source).textIntrinsic(source).frame(maxWidth: 10)).width == 10)
    #expect(try sourceTableSize(Text(source).textIntrinsic(source).frame(width: 0)).width == 0)
    #expect(try sourceTableSize(Text(source).textIntrinsic(source).maxW(5)) == sourceTableSize(Text(source).maxW(5)))
    #expect(try sourceTableSize(Text(source).textIntrinsic(source), fixed: true) == sourceTableSize(Text(source), fixed: true))
}
@MainActor @Test func reusedExplicitSourceTableCellsKeepTheirOwnNativeFontMinimums() throws {
    let source = AttributedString("Alpha beta")
    let template = Text(source).textIntrinsic(source)
    let first = SourceConsumerSize(), second = SourceConsumerSize()
    let table = TWTableLayout(columns: 2, width: 1) {
        template.font(.system(size: 20)).onGeometryChange(for: CGSize.self, of: { $0.size }) { size in first.value.withLock { $0 = size } }.tableCell()
        template.font(.system(size: 30)).onGeometryChange(for: CGSize.self, of: { $0.size }) { size in second.value.withLock { $0 = size } }.tableCell()
    }
    _ = try #require(ImageRenderer(content: table).cgImage)
    let small = try #require(ImageRenderer(content: Text(source).wMin(source).font(.system(size: 20))).cgImage)
    let large = try #require(ImageRenderer(content: Text(source).wMin(source).font(.system(size: 30))).cgImage)
    try #require(small.width < large.width)
    #expect(first.value.withLock { $0.width } == CGFloat(small.width))
    #expect(second.value.withLock { $0.width } == CGFloat(large.width))
}
@MainActor @Observable private final class SourceTableMetadataState {
    var active = true
}
private struct DynamicSourceTableMetadataScene: View {
    let state: SourceTableMetadataState
    let capture: SourceConsumerSize
    var body: some View {
        let source = consumerSource()
        TWTableLayout(columns: 1, width: 20) {
            Text(source).textIntrinsic(source, state.active)
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in capture.value.withLock { $0 = size } }.tableCell()
        }
    }
}
@MainActor @Test func explicitSourceTableMinimumClearsAndRestoresAcrossNativeUpdates() async throws {
    let state = SourceTableMetadataState(), capture = SourceConsumerSize()
    let source = consumerSource()
    let minimum = try authoredWordWidth(source)
    let original = try sourceTableSize(Text(source))
    let host = NSHostingView(rootView: DynamicSourceTableMetadataScene(state: state, capture: capture))
    host.frame = CGRect(x: 0, y: 0, width: 20, height: 200)
    for active in [true, false, true, false] {
        state.active = active
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(20))
        host.layoutSubtreeIfNeeded()
        let actual = capture.value.withLock { $0 }
        if active { #expect(actual.width == minimum) }
        else { #expect(actual == original) }
    }
}

@MainActor @Test func sourceTableFallbackMatchesNativeTextInTheSameRenderingEnvironment() async throws {
    let source = consumerSource()
    let native = try sourceNativeProposalSize(Text(source), width: 20)
    let fixedRaw = try sourceTableSize(Text(source), fixed: true)
    let fixedActive = try sourceTableSize(Text(source).textIntrinsic(source), fixed: true)
    let fixedInactive = try sourceTableSize(Text(source).textIntrinsic(source, false), fixed: true)
    #expect(fixedRaw == native, "fixed table native Text")
    #expect(fixedActive == native, "authored source must not change fixed allocation")
    #expect(fixedInactive == native, "inactive source must preserve fixed native measurement")
    let autoRaw = try sourceTableSize(Text(source))
    let autoInactive = try sourceTableSize(Text(source).textIntrinsic(source, false))
    #expect(autoInactive == autoRaw, "inactive source with ImageRenderer")

    let state = SourceTableMetadataState()
    let actual = SourceConsumerSize(), raw = SourceConsumerSize()
    let subject = NSHostingView(rootView: DynamicSourceTableMetadataScene(state: state, capture: actual))
    let reference = NSHostingView(rootView: TWTableLayout(columns: 1, width: 20) {
        Text(source).onGeometryChange(for: CGSize.self, of: { $0.size }) { size in
            raw.value.withLock { $0 = size }
        }.tableCell()
    })
    let bounds = CGRect(x: 0, y: 0, width: 20, height: 200)
    reference.frame = bounds
    subject.frame = bounds
    let minimum = try authoredWordWidth(source)
    for active in [true, false, true, false] {
        state.active = active
        reference.layoutSubtreeIfNeeded()
        subject.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(20))
        reference.layoutSubtreeIfNeeded()
        subject.layoutSubtreeIfNeeded()
        let measured = actual.value.withLock { $0 }
        let control = raw.value.withLock { $0 }
        try #require(control.width > 0 && control.height > 0)
        if active { #expect(measured.width == minimum) }
        else { #expect(measured == control, "inactive hosted source, ImageRenderer native table: \(autoRaw)") }
    }
}
#endif
