import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
@MainActor struct RoundedDeclarationCounterexampleTests {
    @Test func laterNoneMustReplaceOnlyTheEarlierUtilityClip() throws {
        let base = ZStack { Color.clear }.frame(width: 40, height: 40).bg(.black)
        let nativeRectangle = try renderedImage(base.clipShape(Rectangle()).background(.white))
        let nativeCircle = try renderedImage(base.clipShape(Circle()).background(.white))
        let actual = try renderedImage(base.rounded(.full).rounded(.none).background(.white))
        let rectangle = try #require(nativeRectangle.dataProvider?.data) as Data
        let circle = try #require(nativeCircle.dataProvider?.data) as Data
        #expect(rectangle != circle, "Independent native shape controls must paint different corners")
        #expect(try #require(actual.dataProvider?.data) as Data == rectangle)
    }

    @Test func replacingAnEarlierClipWithARectangleIsNotNeutralForOverflow() throws {
        // Native frame changes the proposed box; it does not clip the 60-point content.
        let overflowing = ZStack { Color.black.frame(width: 60, height: 60) }
            .frame(width: 20, height: 20).bg(.red)
        let expected = try renderedImage(overflowing.frame(width: 60, height: 60)
            .background(.white))
        let earlierRectangle = try renderedImage(overflowing.clipShape(Rectangle())
            .frame(width: 60, height: 60).clipShape(Rectangle()).background(.white))
        let actual = try renderedImage(overflowing.rounded(.full)
            .frame(width: 60, height: 60).rounded(.none).background(.white))
        let singleNativeClip = try #require(expected.dataProvider?.data) as Data
        #expect(try #require(earlierRectangle.dataProvider?.data) as Data != singleNativeClip,
            "A rectangular earlier clip still removes native overflowing content")
        #expect(try #require(actual.dataProvider?.data) as Data == singleNativeClip)
    }

    @Test func callerNativeClipMustRemainAfterUtilityReset() throws {
        let base = Color.black.frame(width: 40, height: 40).clipShape(Circle())
        let reference = try renderedImage(base.clipShape(Rectangle()).background(.white))
        let actual = try renderedImage(base.rounded(.full).rounded(.none).background(.white))
        #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data)
    }

    @Test func normalContainerRoundsDecorationsWithoutClippingVisibleChildren() throws {
        let content = ZStack { Color.blue.frame(width: 20, height: 20).offset(x: 25, y: 25) }
            .frame(width: 40, height: 40)
        let reference = content.background(RoundedRectangle(cornerRadius: 20, style: .circular).fill(.red))
        let visible = try renderedImage(reference.padding(20).background(.white))
        let hidden = try renderedImage(reference.clipShape(RoundedRectangle(cornerRadius: 20, style: .circular))
            .padding(20).background(.white))
        #expect(try #require(visible.dataProvider?.data) as Data != #require(hidden.dataProvider?.data) as Data,
            "Independent native overflow-visible and explicit-clip references must differ")
        let actual = try renderedImage(content.bg(.red).rounded(.full).padding(20).background(.white))
        #expect(try #require(actual.dataProvider?.data) as Data == #require(visible.dataProvider?.data) as Data)
    }

    @Test func explicitOverflowHiddenUsesTheRoundedCurve() throws {
        let content = ZStack { Color.blue.frame(width: 20, height: 20).offset(x: 25, y: 25) }
            .frame(width: 40, height: 40)
        let reference = try renderedImage(content
            .background(RoundedRectangle(cornerRadius: 20, style: .circular).fill(.red))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .circular))
            .padding(20).background(.white))
        let actual = try renderedImage(content.bg(.red).rounded(.full).overflowHidden()
            .padding(20).background(.white))
        #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data)
    }

    @Test func replacedImageContentRetainsItsNativeRoundedClip() throws {
        let pixels = try renderedImage(Color.red.frame(width: 40, height: 40))
        let image = Image(decorative: pixels, scale: 1)
        let reference = try renderedImage(image.clipShape(RoundedRectangle(cornerRadius: 20, style: .circular))
            .background(.white))
        let actual = try renderedImage(image.rounded(.full).background(.white))
        #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data)
    }
}
#endif
