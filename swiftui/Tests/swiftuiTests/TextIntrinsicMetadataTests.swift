import SwiftUI
import Testing
import Synchronization
@testable import swiftui
#if os(macOS)
import AppKit
private final class SourceMetadataCapture: Sendable {
    let values = Mutex<[(sizes: [CGSize], minimum: CGFloat)]>([])
}
private struct SourceMetadataQuery: Layout {
    let capture: SourceMetadataCapture
    var automatic = false
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = subviews.map { child in
            ([ProposedViewSize(width: 0, height: nil), .unspecified, ProposedViewSize(width: 200, height: nil)].map { child.sizeThatFits($0) },
             twTextIntrinsicMinimum(child, includeAutomatic: automatic) ?? child.sizeThatFits(ProposedViewSize(width: 0, height: nil)).width)
        }
        capture.values.withLock { $0 = result }
        return CGSize(width: 300, height: 100)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
}
@MainActor private func sourceMetadataMeasure<V: View>(_ view: V, automatic: Bool = false) -> [(sizes: [CGSize], minimum: CGFloat)] {
    let capture = SourceMetadataCapture()
    let host = NSHostingView(rootView: SourceMetadataQuery(capture: capture, automatic: automatic) { view })
    _ = host.fittingSize
    return capture.values.withLock { $0 }
}
@MainActor private func metadataSource() -> AttributedString {
    var value = AttributedString("Alpha beta")
    value.font = .system(size: 20)
    return value
}
@MainActor @Test func explicitSourceMetadataPreservesNativeProposalsAcrossFrameAndPadding() throws {
    let source = metadataSource()
    let native = Text(source)
    let metadata = native.textIntrinsic(source)
    let cases: [(AnyView, AnyView)] = [
        (AnyView(native), AnyView(metadata)),
        (AnyView(native.frame(width: 0)), AnyView(metadata.frame(width: 0))),
        (AnyView(native.frame(width: 10)), AnyView(metadata.frame(width: 10))),
        (AnyView(native.frame(maxWidth: 10)), AnyView(metadata.frame(maxWidth: 10))),
        (AnyView(native.padding(.horizontal, 7)), AnyView(metadata.padding(.horizontal, 7))),
        (AnyView(native.padding(.horizontal, 7).frame(maxWidth: 100)), AnyView(metadata.padding(.horizontal, 7).frame(maxWidth: 100))),
        (AnyView(native.frame(maxWidth: 100).padding(.horizontal, 7)), AnyView(metadata.frame(maxWidth: 100).padding(.horizontal, 7))),
        (AnyView(native.w(2.5)), AnyView(metadata.w(2.5))),
        (AnyView(native.w(2.5)), AnyView(native.w(2.5).textIntrinsic(source))),
        (AnyView(native.wFraction(0.5)), AnyView(metadata.wFraction(0.5))),
        (AnyView(native.wFraction(0.5)), AnyView(native.wFraction(0.5).textIntrinsic(source)))
    ]
    for (original, supplied) in cases {
        let expected = try #require(sourceMetadataMeasure(original).first)
        let actual = try #require(sourceMetadataMeasure(supplied).first)
        #expect(actual.sizes == expected.sizes)
    }
}
@MainActor @Test func explicitSourceMinimumUsesActualNativePaddingAndFrameResponses() throws {
    let source = metadataSource()
    let metrics = try #require(twTextIntrinsicMetrics(twTextIntrinsicAttributedString(source, environment: EnvironmentValues()), locale: .current, wrapping: .normal, hyphens: .manual))
    let capture = SourceMetadataCapture()
    struct NativeWord: Layout {
        let width: CGFloat
        let capture: SourceMetadataCapture
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let size = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
            capture.values.withLock { $0 = [([size], size.width)] }
            return size
        }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
    }
    let host = NSHostingView(rootView: NativeWord(width: metrics.minimum, capture: capture) { Text(source) })
    _ = host.fittingSize
    let nativeWord = try #require(capture.values.withLock { $0.first?.minimum })
    let text = Text(source).textIntrinsic(source)
    #expect(sourceMetadataMeasure(text).first?.minimum == nativeWord)
    #expect(sourceMetadataMeasure(text.padding(.horizontal, 7)).first?.minimum == nativeWord + 14)
    #expect(sourceMetadataMeasure(text.padding(.horizontal, 7).frame(maxWidth: 100)).first?.minimum == nativeWord + 14)
    #expect(sourceMetadataMeasure(text.frame(maxWidth: 100).padding(.horizontal, 7)).first?.minimum == nativeWord + 14)
    #expect(sourceMetadataMeasure(text.frame(width: 0)).first?.minimum == 0)
    #expect(sourceMetadataMeasure(text.frame(width: 10)).first?.minimum == 10)
    #expect(sourceMetadataMeasure(text.frame(maxWidth: 10)).first?.minimum == 10)
}
@MainActor @Test func explicitSourceMetadataPreservesEmptyAndMultipleNativeLeaves() throws {
    let source = metadataSource()
    #expect(sourceMetadataMeasure(EmptyView().textIntrinsic(source)).isEmpty)
    let original = sourceMetadataMeasure(Group { Text(source); Text(source).frame(width: 10) })
    let supplied = sourceMetadataMeasure(Group { Text(source); Text(source).frame(width: 10) }.textIntrinsic(source))
    #expect(original.count == 2)
    #expect(supplied.count == 2)
    #expect(supplied.map(\.sizes) == original.map(\.sizes))
}
@MainActor @Test func explicitSourceMetadataPreservesNativeSpacingAndBaselinePixels() throws {
    let source = metadataSource()
    for alignment in [VerticalAlignment.firstTextBaseline, .lastTextBaseline, .center] {
        let original = HStack(alignment: alignment) {
            Text(source).alignmentGuide(.firstTextBaseline) { $0[.firstTextBaseline] + 3 }
            Text("x").font(.system(size: 11))
        }.padding(8).background(.white)
        let supplied = HStack(alignment: alignment) {
            Text(source).alignmentGuide(.firstTextBaseline) { $0[.firstTextBaseline] + 3 }.textIntrinsic(source)
            Text("x").font(.system(size: 11))
        }.padding(8).background(.white)
        let expected = try #require(ImageRenderer(content: original).cgImage)
        let actual = try #require(ImageRenderer(content: supplied).cgImage)
        #expect(actual.width == expected.width)
        #expect(actual.height == expected.height)
        #expect(actual.dataProvider?.data == expected.dataProvider?.data)
    }
}
private struct SourceMetadataUnknownTransform: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width.map { $0 / 2 }, height: proposal.height))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: proposal.width.map { $0 / 2 }, height: proposal.height))
    }
}
@MainActor @Test func explicitSourceUnknownProposalTransformRetainsTheNativeMinimum() throws {
    let source = metadataSource()
    let original = sourceMetadataMeasure(SourceMetadataUnknownTransform { Text(source) })
    let supplied = sourceMetadataMeasure(SourceMetadataUnknownTransform { Text(source).textIntrinsic(source) })
    #expect(supplied.map(\.sizes) == original.map(\.sizes))
    #expect(supplied.first?.minimum == original.first?.minimum)
}
@MainActor @Test func sourceMinimumDoesNotInferAnExpandingAncestorFromACappedSource() throws {
    let source = metadataSource()
    let capped = Text(source).textIntrinsic(source).frame(maxWidth: 10)
    #expect(sourceMetadataMeasure(capped).first?.minimum == 10)
    let expanded = sourceMetadataMeasure(capped.frame(maxWidth: .infinity))
    // No source-coordinate progress and a changing outer response do not
    // identify the source's outer minimum. Retain native measurement instead.
    #expect(expanded.first?.minimum == expanded.first?.sizes[0].width)
}
#endif
