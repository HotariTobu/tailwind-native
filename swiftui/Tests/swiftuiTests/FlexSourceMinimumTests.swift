#if os(macOS)
import AppKit
import CoreText
import SwiftUI
import Synchronization
import Testing
@testable import swiftui

private final class FlexSourceMeasurement: Sendable { let size = Mutex(CGSize.zero) }
private struct FlexSourceNativeMeasure: Layout {
    let capture: FlexSourceMeasurement
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews[0].sizeThatFits(.unspecified)
        capture.size.withLock { $0 = size }
        return size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
}
@MainActor private func flexSourceWordMinimum() throws -> CGFloat {
    try ["Alpha", "beta"].map { word in
        let capture = FlexSourceMeasurement()
        _ = try #require(ImageRenderer(content: FlexSourceNativeMeasure(capture: capture) {
            Text(word).font(.system(size: 24))
        }).cgImage)
        return capture.size.withLock { $0.width }
    }.max() ?? 0
}
@MainActor private func flexSource() -> AttributedString {
    var source = AttributedString("Alpha beta")
    source.font = .system(size: 24)
    return source
}
@MainActor private func flexSourceWidth<V: View>(_ content: V, width: CGFloat = 20) throws -> CGFloat {
    let capture = FlexSourceMeasurement()
    let layout = TWFlex(items: .start) {
        content.onGeometryChange(for: CGSize.self, of: { $0.size }) { value in capture.size.withLock { $0 = value } }
    }.frame(width: width, height: 120)
    _ = try #require(ImageRenderer(content: layout).cgImage)
    return capture.size.withLock { $0.width }
}

@MainActor @Test func flexAutomaticSourceMinimumIsCappedByDefinitePreferredWidth() throws {
    let source = flexSource(), minimum = try flexSourceWordMinimum()
    try #require(minimum > 20 && minimum < 100)
    // CSS Flexbox 4.5: definite preferred width caps the content minimum;
    // it does not disable that minimum or become the content contribution.
    #expect(try flexSourceWidth(Text(source).textIntrinsic(source).w(25).basis(0)) == minimum)
    #expect(try flexSourceWidth(Text(source).w(25).textIntrinsic(source).basis(0)) == minimum)
    #expect(try flexSourceWidth(Text(source).textIntrinsic(source).w(2.5).basis(0)) == 10)
    #expect(try flexSourceWidth(Text(source).textIntrinsic(source).w(0).basis(0)) == 0)
    #expect(try flexSourceWidth(Text(source).textIntrinsic(source).w(25).minW(0).basis(0)) == 0)
    #expect(try flexSourceWidth(Text(source).textIntrinsic(source).w(25).maxW(5).basis(0)) == 20)
}

@MainActor @Test func flexAutomaticSourceMinimumUsesOnlyDefinitePercentageSuggestions() throws {
    let source = flexSource()
    #expect(try flexSourceWidth(Text(source).textIntrinsic(source).wFraction(0.5).basis(0)) == 10)
    #expect(try flexSourceWidth(Text(source).textIntrinsic(source).wFraction(0).basis(0)) == 0)
    #expect(try flexSourceWidth(Text(source).textIntrinsic(source).wFraction(1).basis(0)) == 20)
}

private struct FlexSourceTraceSnapshot: Sendable {
    var content: CGFloat?; var envelope: CGFloat?; var preferred: CGFloat?; var helper: CGFloat?
}
private final class FlexSourceTraceCapture: Sendable { let value = Mutex<FlexSourceTraceSnapshot?>(nil) }
private struct FlexSourceTraceLayout: Layout {
    let capture: FlexSourceTraceCapture
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let helper = twTextIntrinsicContentMinimum(subviews[0])
        let traits = TWSizingTraits(subviews[0])
        capture.value.withLock { $0 = FlexSourceTraceSnapshot(content: traits.intrinsicContentMinimum, envelope: traits.intrinsicEnvelopeMinimum, preferred: traits.width, helper: helper) }
        return subviews[0].sizeThatFits(proposal)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: proposal)
    }
}
@MainActor private func flexSourceTrace<Content: View>(_ content: Content) throws -> FlexSourceTraceSnapshot {
    let capture = FlexSourceTraceCapture()
    _ = try #require(ImageRenderer(content: FlexSourceTraceLayout(capture: capture) {
        TWLayoutSizingContent(content: TWLayoutSourceRoot(content: content))
    }).cgImage)
    let snapshot = try #require(capture.value.withLock { $0 })
    return snapshot
}

@MainActor @Test func flexAutomaticSourceMinimumRetainsKnownNativePadding() throws {
    let source = flexSource(), minimum = try flexSourceWordMinimum()
    let before = try flexSourceWidth(Text(source).textIntrinsic(source).padding(.horizontal, 7).w(25).basis(0))
    let after = try flexSourceWidth(Text(source).textIntrinsic(source).w(25).padding(.horizontal, 7).basis(0))
    let expected = minimum + 14
    let beforeSource = Text(source).textIntrinsic(source).padding(.horizontal, 7).w(25).basis(0)
    let afterSource = Text(source).textIntrinsic(source).w(25).padding(.horizontal, 7).basis(0)
    let nativePaddingTraits = try flexSourceTrace(Text(source).textIntrinsic(source).padding(.horizontal, 7))
    let beforePreferredTraits = try flexSourceTrace(Text(source).textIntrinsic(source).padding(.horizontal, 7).w(25))
    let afterPreferredTraits = try flexSourceTrace(Text(source).textIntrinsic(source).w(25).padding(.horizontal, 7))
    let beforeTraits = try flexSourceTrace(beforeSource)
    let afterTraits = try flexSourceTrace(afterSource)
    let observedBeforeTraits = try flexSourceTrace(beforeSource.onGeometryChange(for: CGSize.self, of: { $0.size }) { _ in })
    #expect(nativePaddingTraits.helper == expected)
    #expect(beforePreferredTraits.helper == expected)
    #expect(afterPreferredTraits.helper == expected)
    #expect(beforeTraits.helper == expected)
    #expect(afterTraits.helper == expected)
    #expect(observedBeforeTraits.helper == expected)
    // textIntrinsic is the first owned scope in both forms. The later native
    // padding stays outside the original width frame, even if w is written
    // after the padding. Measure that envelope with native SwiftUI alone.
    let nativePreferred = try renderedImage(Text(source).frame(width:100).padding(.horizontal,7))
    #expect(nativePreferred.width == 114)
    #expect(beforePreferredTraits.preferred == CGFloat(nativePreferred.width))
    #expect(afterPreferredTraits.preferred == CGFloat(nativePreferred.width))
    #expect(before == expected)
    #expect(after == expected)
}

@MainActor @Test func nativeTextPaddingContributesOnceWithoutChangingTheAuthoredScope() throws {
    let source = flexSource()
    let expected = try flexSourceWordMinimum() + 14
    let outside = try flexSourceTrace(Text(source).textIntrinsic(source).padding(.horizontal,7).w(25))
    let inside = try flexSourceTrace(Text(source).padding(.horizontal,7).textIntrinsic(source).w(25))
    #expect(outside.preferred == 114)
    #expect(inside.preferred == 100)
    #expect(outside.helper == expected)
    #expect(inside.helper == expected)
    for direction in [LayoutDirection.leftToRight,.rightToLeft] {
        let native = try renderedImage(Text(source).padding(.horizontal,7).frame(width:100,height:80)
            .environment(\.layoutDirection,direction))
        let candidate = try renderedImage(Text(source).padding(.horizontal,7).textIntrinsic(source).w(25).h(20)
            .environment(\.layoutDirection,direction))
        #expect(native.width == 100 && native.height == 80)
        #expect(candidate.width == native.width && candidate.height == native.height)
        #expect(try #require(candidate.dataProvider?.data) as Data == #require(native.dataProvider?.data) as Data)
    }
}
@MainActor @Test func flexDeclaredMinContentSizeResolvesPercentageAfterItsIntrinsicContribution() throws {
    let source = flexSource()
    let font = Font.system(size: 24).resolve(in: EnvironmentValues().fontResolutionContext).ctFont
    let advances: [CGFloat] = ["Alpha", "beta"].map { word in
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: word, attributes: [.font: font]))
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }
    let minimum: CGFloat = advances.max() ?? .zero
    let declared = FlexSourceMeasurement()
    _ = try #require(ImageRenderer(content: Color.clear.frame(height: 24).wMin(source)
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in declared.size.withLock { $0 = size } }).cgImage)
    let declaredWidth = declared.size.withLock { $0.width }
    #expect(minimum > 0)
    #expect(declaredWidth == minimum)
    for fraction in [0.0, 0.5, 1.0] {
        let outer = FlexSourceMeasurement(), item = FlexSourceMeasurement()
        let layout = TWFlex(items: .start) {
            Text(source).textIntrinsic(source).wFraction(fraction).basis(0)
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { value in item.size.withLock { $0 = value } }
        }.wMin(source)
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { value in outer.size.withLock { $0 = value } }
        _ = try #require(ImageRenderer(content: layout).cgImage)
        let outerWidth = outer.size.withLock { $0.width }
        let itemWidth = item.size.withLock { $0.width }
        let expected = minimum * fraction
        let native = FlexSourceMeasurement()
        _ = try #require(ImageRenderer(content: Text(source).frame(width: expected).onGeometryChange(for: CGSize.self, of: { $0.size }) { size in native.size.withLock { $0 = size } }.frame(width: max(1, expected), height: 120)).cgImage)
        let nativeWidth = native.size.withLock { $0.width }
        #expect(outerWidth == minimum)
        let itemAgrees: Bool = itemWidth == CGFloat(expected)
        let nativeAgrees: Bool = nativeWidth == CGFloat(expected)
        // Keep each exact comparison, but allow the package to report all rows.
        print("FLEX_MIN_CONTENT_NATIVE_REFERENCE", "fraction", fraction, "outer", outerWidth,
            "minimum", minimum, "item", itemWidth, "native", nativeWidth, "expected", expected)
        #expect(itemAgrees)
        #expect(nativeAgrees)
    }
}

@MainActor @Test func flexPercentageReferenceMatchesIndependentNativeFrameCentering() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0)
    let intrinsic = try #require(ImageRenderer(content: red.frame(width: 20, height: 20)).cgImage)
    let resolved = try #require(ImageRenderer(content:
        red.frame(width: 20, height: 20).frame(width: 10, height: 20)
            .frame(width: 20, height: 20, alignment: .topLeading)).cgImage)
    #expect(intrinsic.width == 20 && intrinsic.height == 20)
    #expect(resolved.width == 20 && resolved.height == 20)
    #expect(try pixel(image: intrinsic, x: 18, y: 18) == [255, 0, 0, 255])
    #expect(try pixel(image: resolved, x: 18, y: 18)[3] == 0)
    #expect(try pixel(image: resolved, x: 1, y: 1) == [255, 0, 0, 255])
}

@MainActor @Test func flexNativeIdealProposalDoesNotInventAPercentageReferenceForText() throws {
    let source = flexSource(), minimum = try flexSourceWordMinimum()
    for fraction in [0.0, 0.5, 1.0] {
        let outer = FlexSourceMeasurement(), item = FlexSourceMeasurement()
        let layout = TWFlex(items: .start) {
            Text(source).textIntrinsic(source).wFraction(fraction).basis(0)
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in item.size.withLock { $0 = size } }
        }.fixedSize(horizontal: true, vertical: false)
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in outer.size.withLock { $0 = size } }
        _ = try #require(ImageRenderer(content: layout).cgImage)
        let outerWidth = outer.size.withLock { $0.width }
        let itemWidth = item.size.withLock { $0.width }
        #expect(outerWidth == minimum)
        #expect(itemWidth == minimum)
    }
}

@MainActor @Test func flexCapturesRawNativeTextAutomaticMinimumWithoutAnAuthoredSourceModifier() throws {
    let minimum = try flexSourceWordMinimum()
    #expect(try flexSourceWidth(Text("Alpha beta").font(.system(size: 24)).basis(0)) == minimum)
}
#endif
