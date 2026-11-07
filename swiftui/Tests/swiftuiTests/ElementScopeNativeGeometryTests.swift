import SwiftUI
import Testing
import Synchronization
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor private func elementFittingSize<V: View>(_ view: V) -> CGSize {
    NSHostingView(rootView: view).fittingSize
}

private struct NativeElementPlacementReference: Layout {
    let x: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: 80, height: 80)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY), anchor: .topLeading,
            proposal: ProposedViewSize(width: 68, height: 80))
    }
    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout ()) -> CGFloat? {
        subviews.first?.dimensions(in: ProposedViewSize(width: 68, height: 80))[explicit: guide].map { $0 + x }
    }
}

private enum ElementNativeGuideID: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 }
}
private let elementNativeGuide = HorizontalAlignment(ElementNativeGuideID.self)
private final class ElementGuideSample: Sendable {
    let value = Mutex<CGFloat?>(nil)
}
private struct ElementNativeGuideProbe: Layout {
    let sample: ElementGuideSample
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        if let child = subviews.first {
            let dimensions = child.dimensions(in: ProposedViewSize(width: 80, height: 80))
            sample.value.withLock { $0 = dimensions[explicit: elementNativeGuide] }
        }
        return CGSize(width: 80, height: 80)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: 80, height: 80))
    }
}
@MainActor private func elementGuide<V: View>(_ content: V) -> CGFloat? {
    let sample = ElementGuideSample()
    _ = NSHostingView(rootView: ElementNativeGuideProbe(sample: sample) { content }).fittingSize
    return sample.value.withLock { $0 }
}

private func elementPixelRow(_ image: CGImage) throws -> [[UInt8]] {
    try [3, 4, 7, 8, 71, 72, 75, 76].map { try pixel(image: image, x: $0, y: 40) }
}

/// Normative CSS dimensions come from the independent Chrome box baseline,
/// not from a native .frame/.padding chain used as an expected implementation.
@MainActor struct ElementScopeNativeGeometryTests {
    @Test func unstyledNativeReferencesValidateMeasurementAndRasterFixtures() throws {
        let source = Color.black.frame(width: 10, height: 6)
        #expect(elementFittingSize(source) == CGSize(width: 10, height: 6))
        #expect(elementFittingSize(source.padding(3)) == CGSize(width: 16, height: 12))
        #expect(elementFittingSize(source.frame(width: 200)) == CGSize(width: 200, height: 6))
        let semanticRed = try renderedImage(Color.red.frame(width: 80, height: 38))
        let semanticFirst = try pixel(image: semanticRed, x: 0, y: 0)
        let semanticLast = try pixel(image: semanticRed, x: 79, y: 37)
        print("Element raster semantic Color.red actual RGBA: \(semanticFirst), \(semanticLast)")
        let explicitRed = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
        let reference = try renderedImage(explicitRed.frame(width: 80, height: 38))
        let first = try pixel(image: reference, x: 0, y: 0)
        let last = try pixel(image: reference, x: 79, y: 37)
        print("Element raster explicit sRGB red actual RGBA: \(first), \(last)")
        #expect(reference.width == 80)
        #expect(reference.height == 38)
        #expect(first == [255, 0, 0, 255])
        #expect(last == [255, 0, 0, 255])
    }

    @Test func ownWidthAndPaddingShareDefaultBorderBoxInBothOrders() {
        let source = Color.black.frame(width: 10, height: 6)
        #expect(elementFittingSize(source.w(20).p(4)).width == 80)
        #expect(elementFittingSize(source.p(4).w(20)).width == 80)
    }

    @Test func explicitContentBoxAddsOwnPaddingInEitherOrder() {
        let source = Color.black.frame(width: 10, height: 6)
        #expect(elementFittingSize(source.boxContent().w(20).p(4)).width == 112)
        #expect(elementFittingSize(source.p(4).w(20).boxContent()).width == 112)
        #expect(elementFittingSize(source.w(20).boxContent().p(4)).width == 112)
    }

    @Test func paddingFloorCannotProduceNegativeContentBox() {
        let source = Color.black.frame(width: 1, height: 1)
        #expect(elementFittingSize(source.w(2.5).p(4)).width == 32)
        #expect(elementFittingSize(source.p(4).w(2.5)).width == 32)
    }

    @Test func callerNativePaddingAfterFirstOwnScopeRemainsOutsideIt() {
        let source = Color.black.frame(width: 10, height: 6)
        #expect(elementFittingSize(source.w(20).padding(3).p(4)).width == 86)
        #expect(elementFittingSize(source.p(4).padding(3).w(20)).width == 86)
    }

    @Test func callerNativeFrameBetweenOwnDeclarationsKeepsItsGraph() {
        let source = Color.black.frame(width: 10, height: 6)
        #expect(elementFittingSize(source.w(20).frame(width: 200).p(4)).width == 200)
        #expect(elementFittingSize(source.p(4).frame(width: 200).w(20)).width == 200)
    }

    @Test func callerNativePaddingBeforeFirstOwnScopeRemainsOriginalContent() {
        let source = Color.black.frame(width: 10, height: 6).padding(3)
        #expect(elementFittingSize(source.w(20).p(4)).width == 80)
        #expect(elementFittingSize(source.p(4).w(20)).width == 80)
    }

    @Test func transparentGroupKeepsOneElementForEachOriginalLeaf() {
        let original = Group {
            Color.black.frame(width: 10, height: 6)
            Color.black.frame(width: 12, height: 8)
        }
        #expect(elementFittingSize(HStack(spacing: 0) { original.w(20).p(4) }).width == 160)
        #expect(elementFittingSize(HStack(spacing: 0) { original.p(4).w(20) }).width == 160)
    }

    @Test func ownBackgroundUsesCanonicalBorderBoxIncludingLaterPaddingAndSize() throws {
        let source = Color.clear.frame(width: 10, height: 6)
        let expected = try renderedImage(Color.red.frame(width: 80, height: 38))
        let expectedBytes = try #require(expected.dataProvider?.data) as Data
        let images = [
            try renderedImage(source.bg(.red).w(20).p(4)),
            try renderedImage(source.p(4).bg(.red).w(20)),
            try renderedImage(source.w(20).p(4).bg(.red))
        ]
        for actual in images {
            #expect(actual.width == 80)
            #expect(actual.height == 38)
            #expect(try #require(actual.dataProvider?.data) as Data == expectedBytes)
        }
    }

    @Test func resolvedLogicalPaddingIsNotMirroredAgainByNativeLayout() throws {
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
        let actual = try renderedImage(blue.w(20).h(20).ps(2).pl(1)
            .environment(\.layoutDirection, .rightToLeft))
        let nativeLTR = try renderedImage(NativeElementPlacementReference(x: 4) { blue }
            .environment(\.layoutDirection, .leftToRight))
        let nativeRTL = try renderedImage(NativeElementPlacementReference(x: 4) { blue }
            .environment(\.layoutDirection, .rightToLeft))
        let mirroredRTL = try renderedImage(NativeElementPlacementReference(x: 8) { blue }
            .environment(\.layoutDirection, .rightToLeft))
        let actualRow = try elementPixelRow(actual)
        let nativeLTRRow = try elementPixelRow(nativeLTR)
        let nativeRTLRow = try elementPixelRow(nativeRTL)
        let mirroredRTLRow = try elementPixelRow(mirroredRTL)
        print("Element raster x=[3,4,7,8,71,72,75,76]: ownRTL=\(actualRow); nativeLTRx4=\(nativeLTRRow); nativeRTLx4=\(nativeRTLRow); nativeRTLx8=\(mirroredRTLRow)")
        let left = try pixel(image: actual, x: 4, y: 40)
        let right = try pixel(image: actual, x: 72, y: 40)
        // CSS oracle: border width80, physical left4/right8, content width68.
        #expect(actual.width == 80)
        #expect(actual.height == 80)
        #expect(try pixel(image: actual, x: 3, y: 40)[3] == 0)
        #expect(left == [0, 0, 255, 255])
        #expect(try pixel(image: actual, x: 71, y: 40) == [0, 0, 255, 255])
        #expect(right[3] == 0)
        #expect(nativeLTRRow == [[0,0,0,0],[0,0,255,255],[0,0,255,255],[0,0,255,255],
            [0,0,255,255],[0,0,0,0],[0,0,0,0],[0,0,0,0]])
    }

    @Test func resolvedAsymmetricBorderUsesTheSamePhysicalRTLPlacement() throws {
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
        let source = TWElementDeclaration(content: blue, own: [
            .sizing(TWElementSizingDeclaration(TWResolvedSizeOptions(width: 80, height: 80))),
            // RTL start8/end4 is physical right8/left4. This tests the geometry
            // bridge; public border paint/cascade has its own integration gate.
            .borderInsets(TWBoxInsets(right: 8, left: 4))
        ])
        let actual = try renderedImage(source.environment(\.layoutDirection, .rightToLeft))
        let row = try elementPixelRow(actual)
        print("Element resolved RTL border actual RGBA row: \(row)")
        #expect(row == [[0,0,0,0],[0,0,255,255],[0,0,255,255],[0,0,255,255],
            [0,0,255,255],[0,0,0,0],[0,0,0,0],[0,0,0,0]])
    }

    @Test func forwardedGuideUsesTheNativePlacementCoordinateSpace() throws {
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
            .alignmentGuide(elementNativeGuide) { _ in 2 }
        let own = try #require(elementGuide(blue.w(20).h(20).ps(2).pl(1)
            .environment(\.layoutDirection, .rightToLeft)))
        let native = try #require(elementGuide(NativeElementPlacementReference(x: 8) { blue }
            .environment(\.layoutDirection, .rightToLeft)))
        print("Element RTL actual guide own=\(own), independent native reference=\(native)")
        #expect(own == native)
    }

    @Test func parentFlowRetainsNativeOuterFrameAroundTheOwnedBorderBox() throws {
        let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let reference = try renderedImage(HStack(spacing: 0) {
                red.frame(width: 80, height: 20).frame(width: 200, height: 20)
                blue.frame(width: 20, height: 20)
            }.frame(width: 260, height: 20, alignment: .leading)
                .environment(\.layoutDirection, direction))
            let candidate = try renderedImage(TWFlex(items: .start) {
                red.w(20).h(5).frame(width: 200, height: 20)
                blue.w(5).h(5).flexNone()
            }.frame(width: 260, height: 20, alignment: .leading)
                .environment(\.layoutDirection, direction))
            let nativeRow = try (0..<260).map { try pixel(image: reference, x: $0, y: 10) }
            let ownRow = try (0..<260).map { try pixel(image: candidate, x: $0, y: 10) }
            let nativeRed = nativeRow.indices.filter { nativeRow[$0] == [255,0,0,255] }
            let nativeBlue = nativeRow.indices.filter { nativeRow[$0] == [0,0,255,255] }
            let ownRed = ownRow.indices.filter { ownRow[$0] == [255,0,0,255] }
            let ownBlue = ownRow.indices.filter { ownRow[$0] == [0,0,255,255] }
            print("ELEMENT_NATIVE_OUTER_FLOW", direction, "nativeRed", nativeRed,
                "nativeBlue", nativeBlue, "ownRed", ownRed, "ownBlue", ownBlue)
            #expect(nativeRed.count == 80)
            #expect(nativeBlue.count == 20)
            #expect(candidate.width == reference.width)
            #expect(ownRow == nativeRow)
        }
    }

    @Test func parentFlowKeepsNativePaddingOnItsAuthoredSideOfTheScope() throws {
        let red = Color(.sRGB,red:1,green:0,blue:0)
        let blue = Color(.sRGB,red:0,green:0,blue:1)
        for direction in [LayoutDirection.leftToRight,.rightToLeft] {
            func row<V:View>(_ view:V) throws -> [[UInt8]] {
                let image = try renderedImage(view.frame(width:140,height:20,alignment:.leading)
                    .environment(\.layoutDirection,direction))
                return try (0..<140).map { try pixel(image:image,x:$0,y:10) }
            }
            let outside = try row(HStack(spacing:0) {
                red.frame(width:80,height:20).padding(.leading,6)
                blue.frame(width:20,height:20)
            })
            let inside = try row(HStack(spacing:0) {
                red.padding(.leading,6).frame(width:80,height:20)
                blue.frame(width:20,height:20)
            })
            let candidateOutside = try row(TWFlex(items:.start) {
                red.w(20).h(5).padding(.leading,6).flexNone()
                blue.w(5).h(5).flexNone()
            })
            let candidateInside = try row(TWFlex(items:.start) {
                red.padding(.leading,6).w(20).h(5).flexNone()
                blue.w(5).h(5).flexNone()
            })
            #expect(outside != inside)
            #expect(candidateOutside == outside)
            #expect(candidateInside == inside)
        }
    }

    @Test func nativeBoundariesKeepTheirOwnProposalAndUnwrappedFlexStillShrinks() throws {
        let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
        func compare<R:View,C:View>(_ reference:R,_ candidate:C,_ label:String) throws {
            for direction in [LayoutDirection.leftToRight,.rightToLeft] {
                let native = try renderedImage(TWFlex(items:.start) {
                    reference
                    blue.frame(width:20,height:20)
                }.frame(width:260,height:60,alignment:.topLeading).environment(\.layoutDirection,direction))
                let own = try renderedImage(TWFlex(items:.start) {
                    candidate
                    blue.w(5).h(5)
                }.frame(width:260,height:60,alignment:.topLeading).environment(\.layoutDirection,direction))
                let nativePixels = try (0..<60).flatMap { y in try (0..<260).map { x in try pixel(image:native,x:x,y:y) } }
                let ownPixels = try (0..<60).flatMap { y in try (0..<260).map { x in try pixel(image:own,x:x,y:y) } }
                let nativeRed = nativePixels.filter { $0 == [255,0,0,255] }.count
                let ownRed = ownPixels.filter { $0 == [255,0,0,255] }.count
                print("ELEMENT_NATIVE_BOUNDARY_CONTROL",label,direction,"nativeRedPixels",nativeRed,"ownRedPixels",ownRed)
                #expect(nativeRed == 80*20)
                #expect(ownPixels == nativePixels)
            }
        }
        try compare(red.frame(width:80,height:20).frame(maxWidth:.infinity),
            red.w(20).h(5).frame(maxWidth:.infinity),"flexible-native-frame")
        try compare(red.frame(width:80,height:20).padding(),
            red.w(20).h(5).padding(),"default-native-padding")
        try compare(red.frame(width:80,height:20).padding(6),
            red.w(20).h(5).padding(6),"explicit-native-padding")

        let innerFraction = try renderedImage(TWFlex(items:.start) {
            red.wFraction(0.5).h(5).frame(width:200,height:20)
            blue.w(5).h(5)
        }.frame(width:260,height:20,alignment:.leading))
        let fractionReference = try renderedImage(HStack(spacing:0) {
            red.frame(width:100,height:20).frame(width:200,height:20)
            blue.frame(width:20,height:20)
        }.frame(width:260,height:20,alignment:.leading))
        let fractionRow = try (0..<260).map { try pixel(image:innerFraction,x:$0,y:10) }
        let nativeFractionRow = try (0..<260).map { try pixel(image:fractionReference,x:$0,y:10) }
        #expect(nativeFractionRow.filter { $0 == [255,0,0,255] }.count == 100)
        #expect(fractionRow == nativeFractionRow)

        let neutralFraction = try renderedImage(TWFlex(items:.start) {
            red.wFraction(0.5).h(5).frame(width:200,height:20).shrink(0)
            blue.w(5).h(5)
        }.frame(width:260,height:20,alignment:.leading))
        let neutralRow = try (0..<260).map { try pixel(image:neutralFraction,x:$0,y:10) }
        #expect(neutralRow == nativeFractionRow)

        let shrunk = try renderedImage(TWFlex(items:.start) { red.w(20).h(5) }
            .frame(width:40,height:20))
        let shrinkReference = try renderedImage(red.frame(width:40,height:20))
        #expect(shrunk.width == 40)
        #expect(try (0..<40).map { try pixel(image:shrunk,x:$0,y:10) }
            == (0..<40).map { try pixel(image:shrinkReference,x:$0,y:10) })
    }
}
#endif
