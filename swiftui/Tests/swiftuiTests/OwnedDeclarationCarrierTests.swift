import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor struct OwnedDeclarationCarrierTests {
    private func matches<A: View, B: View>(_ actual: A, _ native: B) throws {
        #expect(NSHostingView(rootView: actual).fittingSize == NSHostingView(rootView: native).fittingSize)
        let a = try renderedImage(actual.background(.white))
        let b = try renderedImage(native.background(.white))
        #expect(a.width == b.width)
        #expect(a.height == b.height)
        #expect(try #require(a.dataProvider?.data) as Data == #require(b.dataProvider?.data) as Data)
    }

    @Test func ownedWrappersForwardLaterPaddingWithoutAccumulation() throws {
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let base = Color.black.frame(width: 10, height: 6)
            let inset = EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 16)
            try matches(base.p(4).grow().ps(0).environment(\.layoutDirection, direction),
                        base.padding(inset).grow().environment(\.layoutDirection, direction))
            try matches(base.p(4).gridItem().ps(0).environment(\.layoutDirection, direction),
                        base.padding(inset).gridItem().environment(\.layoutDirection, direction))
            try matches(base.p(4).fieldSizing(.fixed).ps(0).environment(\.layoutDirection, direction),
                        base.padding(inset).fieldSizing(.fixed).environment(\.layoutDirection, direction))
            try matches(base.p(4).caret(.red).ps(0).environment(\.layoutDirection, direction),
                        base.padding(inset).caret(.red).environment(\.layoutDirection, direction))
        }
    }

    @Test func ownedWrappersForwardOuterOpacityAndVisibilityReset() throws {
        let base = Color.black.frame(width: 10, height: 6)
        try matches(base.opacityPercent(50).grow().opacityPercent(100), base.grow())
        try matches(base.opacityPercent(50).gridItem().opacityPercent(100), base.gridItem())
        try matches(base.opacityPercent(50).fieldSizing(.fixed).opacityPercent(100), base.fieldSizing(.fixed))
        try matches(base.opacityPercent(50).caret(.red).opacityPercent(100), base.caret(.red))
        try matches(base.invisible().grow().invisible(false), base.grow())
        try matches(base.invisible().gridItem().invisible(false), base.gridItem())
        try matches(base.invisible().fieldSizing(.fixed).invisible(false), base.fieldSizing(.fixed))
        try matches(base.invisible().caret(.red).invisible(false), base.caret(.red))
    }
}
#endif
