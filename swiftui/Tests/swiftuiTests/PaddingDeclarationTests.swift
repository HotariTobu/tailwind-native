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
        let fixed = base.padding(EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 16)).frame(width: 80)
        let beforeWidth = try renderedImage(base.p(4).w(20).ps(0))
        let afterWidth = try renderedImage(base.w(20).p(4).ps(0))
        let expected = try renderedImage(fixed)
        #expect(expected.width == 80 && expected.height == 38)
        #expect(beforeWidth.dataProvider?.data == expected.dataProvider?.data)
        #expect(afterWidth.dataProvider?.data == expected.dataProvider?.data)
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
    @Test func paddingKeepsSourceMinContentAndResizeDeclarationBoundaries() throws {
        var source = AttributedString("Alpha beta gamma")
        source.font = .system(size: 20)
        let insets = EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 16)
        let actual = Text(source).wMin(source).p(4).textIntrinsic(source).ps(0)
        let native = Text(source).wMin(source).textIntrinsic(source).padding(insets)
        #expect(paddingSize(actual) == paddingSize(native))
        let resized = Text(source).w(30).p(4).resize(.both).ps(0).resize(.none)
        let after = Text(source).w(30).resize(.both).p(4).resize(.none).ps(0)

        let borderWidth: CGFloat = 120
        let reference = Text(source).frame(width: borderWidth - insets.leading - insets.trailing).padding(insets)
        let exterior = Text(source).frame(width: borderWidth).padding(insets)
        let allEdges = Text(source).frame(width: borderWidth - 32).padding(16)
        let size = paddingSize(reference)
        #expect(size.width == borderWidth)
        #expect(paddingSize(exterior).width == borderWidth + 16)
        #expect(paddingSize(allEdges).height > size.height)
        #expect(paddingSize(resized) == size)
        #expect(paddingSize(after) == size)

        let expected = try renderedImage(reference.background(.white))
        let first = try renderedImage(resized.background(.white))
        let second = try renderedImage(after.background(.white))
        #expect(first.width == expected.width && first.height == expected.height)
        #expect(second.width == expected.width && second.height == expected.height)
        let pixels = try #require(expected.dataProvider?.data) as Data
        #expect(try #require(first.dataProvider?.data) as Data == pixels)
        #expect(try #require(second.dataProvider?.data) as Data == pixels)
    }
    @Test func threeNestedVariantsKeepTheOutermostPaddingPriority() throws {
        let base = Color.black.frame(width: 10, height: 6)
        let actual = base.p(4)
            .dark { view, _ in view.ps(0) }
            .ltr { view, _ in view.px(1) }
            .dark { view, _ in view.ps(3) }
            .ps(0)
        let native = base.padding(EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 4))
        #expect(paddingSize(actual) == paddingSize(native))
        let a = try renderedImage(actual.background(.white)), b = try renderedImage(native.background(.white))
        #expect(try #require(a.dataProvider?.data) as Data == #require(b.dataProvider?.data) as Data)
        let reversed = base.p(4).ps(0).dark { view, _ in view.ps(3) }
        #expect(paddingSize(reversed) == paddingSize(base.padding(EdgeInsets(top: 16, leading: 12, bottom: 16, trailing: 16))))
    }
    @Test func paddingKeepsSourceMinimaInNativeFlexAndGridLayouts() throws {
        var source = AttributedString("Alpha beta gamma")
        source.font = .system(size: 20, design: .monospaced)
        let insets = EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 4)
        let actual = Text(source).wMin(source).p(1).ps(0)
        let native = Text(source).wMin(source).padding(insets)
        func flex<V: View>(_ view: V) -> some View {
            TWFlex(direction: .row, gapX: 0, gapY: 0) {
                view.flexInitial().background(.red)
                Color.blue.frame(width: 10, height: 10)
            }.frame(width: 180, height: 100).background(.white)
        }
        func grid<V: View>(_ view: V) -> some View {
            TWGridLayout(columns: [.auto, .fr(1)], rows: [.points(100)]) {
                view.gridItem(stretchWidth: true).background(.red)
                Color.blue
            }.frame(width: 180, height: 100).background(.white)
        }
        let a = try renderedImage(flex(actual)), b = try renderedImage(flex(native))
        #expect(try #require(a.dataProvider?.data) as Data == #require(b.dataProvider?.data) as Data)
        let c = try renderedImage(grid(actual)), d = try renderedImage(grid(native))
        func redBounds(_ image: CGImage) throws -> CGRect {
            let bytes = try #require(image.dataProvider?.data) as Data
            var minX = image.width, maxX = -1, minY = image.height, maxY = -1
            for y in 0..<image.height { for x in 0..<image.width {
                let i = y * image.bytesPerRow + x * 4
                if Int(bytes[i]) > Int(bytes[i + 1]) * 2 && Int(bytes[i]) > Int(bytes[i + 2]) * 2 && bytes[i + 3] > 0 {
                    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                }
            } }
            try #require(maxX >= minX && maxY >= minY, "independent native red paint positive")
            return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        }
        print("PADDING_GRID_NATIVE_BOUNDS actual", try redBounds(c), "reference", try redBounds(d))
        #expect(try #require(c.dataProvider?.data) as Data == #require(d.dataProvider?.data) as Data)
    }
    @Test func resizePaddingMetadataMatchesThemeRTLAndLaterWidthReset() throws {
        let base = Text("A").font(.system(size: 20))
        let token = TW.ThemeLength("pad", fallback: 2), physical = TW.ThemeLength("left", fallback: 3)
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            for amount in [8.0, 20.0] {
                let actual = base.w(30).p(token).ps(0).pl(physical).resize(.none)
                    .theme(lengths: ["pad": amount, "left": 6]).environment(\.layoutDirection, direction)
                let insets = EdgeInsets(top: amount, leading: direction == .leftToRight ? 6 : 0,
                    bottom: amount, trailing: direction == .leftToRight ? amount : 6)
                let native = base.frame(width: 120 - insets.leading - insets.trailing)
                    .padding(insets).environment(\.layoutDirection, direction)
                let expected = try renderedImage(native)
                #expect(expected.width == 120)
                #expect(try renderedImage(actual).dataProvider?.data == expected.dataProvider?.data)
            }
        }
        let insets = EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 16)
        let reset = try renderedImage(base.w(20).p(4).ps(0).w(30).resize(.none))
        let native = try renderedImage(base.frame(width: 104).padding(insets))
        #expect(native.width == 120 && reset.width == 120)
        #expect(reset.dataProvider?.data == native.dataProvider?.data)
    }
    @Test func percentagePaddingDistinguishesNativeCaptureFromResizeExteriorInsets() throws {
        let red = Color(.sRGB, red: 1, green: 0, blue: 0), blue = Color(.sRGB, red: 0, green: 0, blue: 1)
        func edges(_ image: CGImage) throws -> [Int] {
            let bytes = try #require(image.dataProvider?.data) as Data
            var redLast = -1, blueLast = -1
            for x in 0..<image.width {
                let i = 10 * image.bytesPerRow + x * 4
                if bytes[i] == 255 && bytes[i + 1] == 0 && bytes[i + 2] == 0 { redLast = x }
                if bytes[i] == 0 && bytes[i + 1] == 0 && bytes[i + 2] == 255 { blueLast = x }
            }
            try #require(redLast >= 0 && blueLast >= 0, "actual native red/blue positives")
            return [redLast, blueLast]
        }
        let ordinary = red.wFraction(0.5).p(2).background(blue).h(6)
        let ordinaryNative = red.frame(width: 84, height: 8).padding(8).background(blue)
        let a = try renderedImage(ordinary.frame(width: 200, height: 40, alignment: .topLeading).background(.white))
        let b = try renderedImage(ordinaryNative.frame(width: 200, height: 40, alignment: .topLeading).background(.white))
        #expect(try edges(b) == [91, 99])
        #expect(try #require(a.dataProvider?.data) as Data == #require(b.dataProvider?.data) as Data)

        let resized = red.wFraction(0.5).p(2).background(blue).resize(.none)
        let resizedNative = red.frame(width: 84, height: 24).padding(8).background(blue)
        let c = try renderedImage(resized.frame(width: 200, height: 40, alignment: .topLeading).background(.white))
        let d = try renderedImage(resizedNative.frame(width: 200, height: 40, alignment: .topLeading).background(.white))
        #expect(try edges(d) == [91, 99])
        #expect(try #require(c.dataProvider?.data) as Data == #require(d.dataProvider?.data) as Data)

        let exterior = red.wFraction(0.5).padding(8).background(blue).resize(.none)
        let e = try renderedImage(exterior.frame(width: 200, height: 40, alignment: .topLeading).background(.white))
        #expect(try edges(e) == [99, 107])
    }
}
#endif
