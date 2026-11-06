import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
private struct LedgerCornerReference: Shape {
    let radii: [CGFloat]
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: radii[0], bottomLeadingRadius: radii[3],
            bottomTrailingRadius: radii[2], topTrailingRadius: radii[1], style: .circular).path(in: rect)
    }
}
@MainActor struct RoundedLedgerTests {
    @Test func eachPhysicalLogicalAndEdgeSetterUsesNativeCornerGeometry() throws {
        let base = Color.clear.frame(width: 48, height: 40).bg(.black)
        let views = [AnyView(base.roundedTL(.xl)),AnyView(base.roundedTR(.xl)),
            AnyView(base.roundedBL(.xl)),AnyView(base.roundedBR(.xl)),
            AnyView(base.roundedSS(12.0)),AnyView(base.roundedSE(12.0)),
            AnyView(base.roundedES(12.0)),AnyView(base.roundedEE(12.0)),
            AnyView(base.roundedT(12.0)),AnyView(base.roundedB(12.0)),
            AnyView(base.roundedL(12.0)),AnyView(base.roundedR(12.0)),
            AnyView(base.roundedS(12.0)),AnyView(base.roundedE(12.0))]
        for direction in [LayoutDirection.leftToRight,.rightToLeft] {
            let start = direction == .leftToRight ? [0,3] : [1,2]
            let end = direction == .leftToRight ? [1,2] : [0,3]
            let corners = [[0],[1],[3],[2],[start[0]],[end[0]],[start[1]],[end[1]],
                [0,1],[2,3],[0,3],[1,2],start,end]
            for (index,view) in views.enumerated() {
                var radii = Array(repeating: CGFloat.zero,count:4)
                for corner in corners[index] { radii[corner]=12 }
                let expected = Color.clear.frame(width:48,height:40)
                    .background(LedgerCornerReference(radii:radii).fill(.black))
                let actual = try renderedImage(view.environment(\.layoutDirection,direction))
                let reference = try renderedImage(expected.environment(\.layoutDirection,direction))
                #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data,
                    "setter \(index), direction \(direction)")
            }
        }
    }

    @Test func uniformAndPartialPhysicalLogicalWritesResolveInAuthoredOrder() {
        let ledger = [TWCornerDeclaration(target:.all,radius:.sm),.init(target:.s,radius:.lg),
            .init(target:.tl,radius:.none),.init(target:.ee,radius:.xl)]
        #expect(twResolvedCorners(ledger,direction:.leftToRight) == [.none,.sm,.xl,.lg])
        #expect(twResolvedCorners(ledger,direction:.rightToLeft) == [.none,.lg,.lg,.xl])
        #expect(twResolvedCorners(ledger+[.init(target:.all,radius:.none)],direction:.rightToLeft) == [.none,.none,.none,.none])
    }

    @Test func bareColorProjectionDoesNotClipNativeOverlayOrBackgroundPaint() throws {
        let base = Color.black.frame(width:40,height:40)
        let actual = try renderedImage(base.overlay {Color.blue.frame(width:20,height:20).offset(x:25,y:25)}
            .background(.red).rounded(.full).padding(20).background(.white))
        let expected = try renderedImage(Color.black.clipShape(RoundedRectangle(cornerRadius:20,style:.circular))
            .frame(width:40,height:40).overlay {Color.blue.frame(width:20,height:20).offset(x:25,y:25)}
            .background(.red).padding(20).background(.white))
        #expect(try #require(actual.dataProvider?.data) as Data == #require(expected.dataProvider?.data) as Data)
    }

    @Test func imageLeafProjectionLeavesCallerOverlayAndBackgroundOutsideItsClip() throws {
        let pixels = try renderedImage(Color.black.frame(width:40,height:40))
        let image = Image(decorative:pixels,scale:1)
        let actual = try renderedImage(image.overlay {Color.blue.frame(width:20,height:20).offset(x:25,y:25)}
            .background(.red).rounded(.full).padding(20).background(.white))
        let expected = try renderedImage(image.clipShape(RoundedRectangle(cornerRadius:20,style:.circular))
            .overlay {Color.blue.frame(width:20,height:20).offset(x:25,y:25)}
            .background(.red).padding(20).background(.white))
        #expect(try #require(actual.dataProvider?.data) as Data == #require(expected.dataProvider?.data) as Data)
    }

    @Test func logicalDeclarationsKeepTheirOwnNativeEnvironmentAcrossSizingCarriers() throws {
        let base = Color.clear.frame(width:48,height:40).bg(.black)
        let actual = try renderedImage(base.roundedS(12.0).environment(\.layoutDirection,.leftToRight)
            .w(12).h(10).roundedS(8.0).environment(\.layoutDirection,.rightToLeft))
        let reference = try renderedImage(Color.clear.frame(width:48,height:40)
            .background(LedgerCornerReference(radii:[12,8,8,12]).fill(.black)))
        #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data)
    }

    @Test func laterBackgroundConsumerRetainsEarlierNativeDirectionBoundaries() throws {
        let actual = try renderedImage(Color.clear.frame(width:48,height:40)
            .roundedS(12.0).environment(\.layoutDirection,.leftToRight)
            .roundedS(8.0).environment(\.layoutDirection,.rightToLeft).bg(.black))
        let reference = try renderedImage(Color.clear.frame(width:48,height:40)
            .background(LedgerCornerReference(radii:[12,8,8,12]).fill(.black)))
        #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data)
    }

    @Test func lateCornersOverrideVariantIntroducedDeclarationsWithoutReplacingNativePaint() throws {
        for scheme in [ColorScheme.light,.dark] {
            let base = Color.black.frame(width:40,height:40)
            let reset = try renderedImage(base.dark {view,dark in view.rounded(dark ? .full : .none)}
                .rounded(.none).background(.white).environment(\.colorScheme,scheme))
            let rectangle = try renderedImage(base.clipShape(Rectangle()).background(.white))
            #expect(try #require(reset.dataProvider?.data) as Data == #require(rectangle.dataProvider?.data) as Data)
            let partial = try renderedImage(base.dark {view,dark in view.roundedTL(dark ? .xl : .none)}
                .roundedBR(8.0).background(.white).environment(\.colorScheme,scheme))
            let reference = try renderedImage(Color.clear.frame(width:40,height:40)
                .background(LedgerCornerReference(radii:[scheme == .dark ? 12:0,0,8,0]).fill(.black)).background(.white))
            #expect(try #require(partial.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data)
        }
    }

    @Test func radiusAndOpacityPreserveEachOthersNativeDeclarationsAcrossPadding() throws {
        let actual = try renderedImage(Color.black.frame(width:40,height:40).opacityPercent(50)
            .p(2).rounded(.full).opacityPercent(100).background(.white))
        let reference = try renderedImage(Color.black.clipShape(RoundedRectangle(cornerRadius:20,style:.circular))
            .frame(width:40,height:40).padding(8).background(.white))
        #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data)
    }
}
#endif
