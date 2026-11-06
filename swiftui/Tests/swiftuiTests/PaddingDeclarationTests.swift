import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor private func paddingSize<V: View>(_ view: V) -> CGSize {
    NSHostingView(rootView: view).fittingSize
}

@MainActor struct PaddingDeclarationTests {
    @Test func laterLogicalPaddingReplacesOnlyItsDeclaredEdge() {
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let actual = Color.black.frame(width: 10, height: 6).p(4).ps(0)
                .environment(\.layoutDirection, direction)
            let native = Color.black.frame(width: 10, height: 6)
                .padding(EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 16))
                .environment(\.layoutDirection, direction)
            #expect(paddingSize(actual) == paddingSize(native))
        }
    }
    @Test func laterAxisPaddingDoesNotAccumulateEarlierPadding() {
        let actual = Color.black.frame(width: 10, height: 6).p(4).px(2)
        let native = Color.black.frame(width: 10, height: 6)
            .padding(EdgeInsets(top: 16, leading: 8, bottom: 16, trailing: 8))
        #expect(paddingSize(actual) == paddingSize(native))
    }
    @Test func conditionalPaddingCrossesTransparentModifiersWithoutRemovingNativePadding() {
        for active in [false, true] {
            let actual = Color.black.frame(width: 10, height: 6).p(4)
                .opacity(0.75).padding(3)
                .variant(active) { view, active in view.ps(active ? 0 : 4) }
            let native = Color.black.frame(width: 10, height: 6)
                .padding(EdgeInsets(top: 16, leading: active ? 0 : 16, bottom: 16, trailing: 16))
                .opacity(0.75).padding(3)
            #expect(paddingSize(actual) == paddingSize(native))
        }
    }
    @Test func physicalAndLogicalPaddingRespectEachDeclarationEnvironment() throws {
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let base = Color.black.frame(width: 10, height: 6)
            let leadingFirst = base.ps(4).pl(2).environment(\.layoutDirection, direction)
            let leftFirst = base.pl(2).ps(4).environment(\.layoutDirection, direction)
            let a = direction == .leftToRight ? EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 0)
                : EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 8)
            let b = direction == .leftToRight ? EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 0)
                : EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 8)
            #expect(paddingSize(leadingFirst) == paddingSize(base.padding(a).environment(\.layoutDirection, direction)))
            #expect(paddingSize(leftFirst) == paddingSize(base.padding(b).environment(\.layoutDirection, direction)))
            let actual = try renderedImage(leadingFirst.background(.white))
            let expected = try renderedImage(base.padding(a).environment(\.layoutDirection, direction).background(.white))
            #expect(try #require(actual.dataProvider?.data) as Data == #require(expected.dataProvider?.data) as Data)
        }
        let base = Color.black.frame(width: 10, height: 6)
        let actual = base.ps(4).environment(\.layoutDirection, .rightToLeft).pl(2)
        let native = base.padding(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 8))
            .environment(\.layoutDirection, .rightToLeft)
        #expect(paddingSize(actual) == paddingSize(native))
    }
    @Test func themePaddingResolvesAtItsOriginalEnvironmentAndDoesNotLeakIntoChildren() {
        let inner = TW.ThemeLength("inner", fallback: 3), outer = TW.ThemeLength("outer", fallback: 5)
        let base = Color.black.frame(width: 10, height: 6)
        let actual = base.ps(inner).theme(lengths: ["inner": 12])
            .environment(\.layoutDirection, .rightToLeft).pl(outer).theme(lengths: ["outer": 8])
        let native = base.padding(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 8))
            .environment(\.layoutDirection, .rightToLeft)
        #expect(paddingSize(actual) == paddingSize(native))
        let parent = HStack(spacing: 0) { base.p(1) }.p(4).ps(0)
        let reference = HStack(spacing: 0) { base.padding(4) }
            .padding(EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 16))
        #expect(paddingSize(parent) == paddingSize(reference))
    }
    @Test func paddingKeepsNativeBackgroundAndSizingOrder() throws {
        let base = Color.black.frame(width: 10, height: 6)
        let actual = base.p(4).background(.red).ps(0).padding(3).background(.white)
        let native = base.padding(EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 16))
            .background(.red).padding(3).background(.white)
        let a = try renderedImage(actual), b = try renderedImage(native)
        #expect(try #require(a.dataProvider?.data) as Data == #require(b.dataProvider?.data) as Data)
        #expect(paddingSize(base.w(20).p(4).ps(0)) == paddingSize(base.w(20).padding(EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 16))))
        #expect(paddingSize(base.p(4).w(20).ps(0)) == paddingSize(base.padding(EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 16)).w(20)))
    }
    @Test func paddingDoesNotRewriteIndependentBackgroundOrReusedNativeViewValues() throws {
        let reused = Color.black.frame(width: 10, height: 6).p(4)
        let actual = reused.background(alignment: .topLeading) { reused.background(.red) }.ps(0)
        let reference = Color.black.frame(width: 10, height: 6)
            .padding(EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 16))
            .background(alignment: .topLeading) {
                Color.black.frame(width: 10, height: 6).padding(16).background(.red)
            }
        let a = try renderedImage(actual), b = try renderedImage(reference)
        #expect(try #require(a.dataProvider?.data) as Data == #require(b.dataProvider?.data) as Data)
        let isolated = HStack(spacing: 0) { reused.ps(0); reused.pe(0) }
        let native = HStack(spacing: 0) {
            Color.black.frame(width: 10, height: 6).padding(EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 16))
            Color.black.frame(width: 10, height: 6).padding(EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 0))
        }
        #expect(paddingSize(isolated) == paddingSize(native))
        let c = try renderedImage(isolated), d = try renderedImage(native)
        #expect(try #require(c.dataProvider?.data) as Data == #require(d.dataProvider?.data) as Data)
    }
    @Test func laterPaddingOverridesDeclarationsProducedByOneVariantTransform() throws {
        let base = Color.black.frame(width: 10, height: 6)
        let reference = base.padding(EdgeInsets(top: 16, leading: 8, bottom: 16, trailing: 16))
        let actual = base.p(4).dark { view, _ in view.ps(0) }.ps(2)
        #expect(paddingSize(actual) == paddingSize(reference))
        let a = try renderedImage(actual.background(.white)), b = try renderedImage(reference.background(.white))
        #expect(try #require(a.dataProvider?.data) as Data == #require(b.dataProvider?.data) as Data)
        let created = base.dark { view, _ in view.p(4).ps(0) }.ps(2)
        #expect(paddingSize(created) == paddingSize(reference))
        let noPadding = base.dark { view, _ in view.opacity(0.8) }.ps(2)
        #expect(paddingSize(noPadding) == paddingSize(base.opacity(0.8).padding(.leading, 8)))
        let nested = base.p(4).dark { view, _ in view.ps(0) }.ltr { view, _ in view.px(1) }.ps(2)
        #expect(paddingSize(nested) == paddingSize(base.padding(EdgeInsets(top: 16, leading: 8, bottom: 16, trailing: 4))))
    }
    @Test func paddingKeepsSourceMinContentAndResizeDeclarationBoundaries() {
        var source = AttributedString("Alpha beta gamma")
        source.font = .system(size: 20)
        let insets = EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 16)
        let actual = Text(source).wMin(source).p(4).textIntrinsic(source).ps(0)
        let native = Text(source).wMin(source).textIntrinsic(source).padding(insets)
        #expect(paddingSize(actual) == paddingSize(native))
        let resized = Text(source).w(30).p(4).resize(.both).ps(0).resize(.none)
        let reference = Text(source).w(30).padding(insets).resize(.none)
        #expect(paddingSize(resized) == paddingSize(reference))
        let after = Text(source).w(30).resize(.both).p(4).resize(.none).ps(0)
        #expect(paddingSize(after) == paddingSize(reference))
    }
}
#endif
