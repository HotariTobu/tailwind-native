import SwiftUI
import Testing
@testable import swiftui

private struct NativeZEnvelopeReference: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(proposal)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
    }
}

@MainActor struct ElementZDeclarationGeometryTests {
    private func image<V: View>(_ view: V) throws -> CGImage {
        let renderer = ImageRenderer(content: view)
        var result: CGImage?
        renderer.render { size, draw in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: nil, width: Int(ceil(size.width)), height: Int(ceil(size.height)),
                    bitsPerComponent: 8, bytesPerRow: Int(ceil(size.width)) * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            draw(context); result = context.makeImage()
        }
        return try #require(result)
    }
    private func matches<A: View, B: View>(_ actual: A, _ reference: B, width: Int, height: Int,
                                         diagnostic: String = "first-admission-boundary") throws {
        let expected = try image(reference.background(.white))
        #expect(expected.width == width && expected.height == height)
        let rendered = try image(actual.background(.white))
        #expect(rendered.width == width && rendered.height == height)
        let actualData = try #require(rendered.dataProvider?.data) as Data
        let expectedData = try #require(expected.dataProvider?.data) as Data
        print("CANONICAL_Z_COMPARISON",diagnostic,"actualRaw",Array(actualData.prefix(4)),
            "nativeExpectedRaw",Array(expectedData.prefix(4)))
        if actualData != expectedData {
            print("FIRST_ADMISSION_PIXELS", diagnostic, "actual", rendered.width, rendered.height,
                Array(actualData.prefix(32)), "reference", expected.width, expected.height,
                Array(expectedData.prefix(32)), "actualRedPixels", stride(from: 0, to: actualData.count, by: 4).filter {
                    actualData[$0] > 200 && actualData[$0 + 1] < 100 && actualData[$0 + 2] < 100
                }.count)
        }
        #expect(actualData == expectedData)
    }
    private func boundaries<A: View, B: View, C: View, D: View>(after: A, before: B, frameAfter: C, frameBefore: D) throws {
        try matches(after, Color.red.frame(width: 80, height: 20).padding(3), width: 86, height: 26)
        try matches(before, Color.red.frame(width: 74, height: 14).padding(3), width: 80, height: 20)
        try matches(frameAfter, Color.red.frame(width: 80, height: 20).frame(width: 200), width: 200, height: 20)
        try matches(frameBefore, Color.red.frame(width: 200, height: 20).frame(width: 80, height: 20), width: 80, height: 20)
    }

    @Test func zAdmitsBeforeNativePaddingAndFrame() throws {
        try boundaries(after: Color.red.zAuto().padding(3).w(20).h(5),
            before: Color.red.padding(3).zAuto().w(20).h(5),
            frameAfter: Color.red.zAuto().frame(width: 200).w(20).h(5),
            frameBefore: Color.red.frame(width: 200).zAuto().w(20).h(5))
    }
    @Test func zUsesLatestOwnValueAcrossOtherUtilitiesAndNativeBoundaries() throws {
        func compare<V: View>(_ red: V, nativeValue: Double, label:String) throws {
            try matches(ZStack { red; Color.blue.frame(width: 20, height: 20).zIndex(10) },
                ZStack {
                    Color.red.frame(width: 20, height: 20).zIndex(nativeValue)
                    Color.blue.frame(width: 20, height: 20).zIndex(10)
                }, width: 20, height: 20, diagnostic:"\(label) expectedNativeZ=\(nativeValue)")
        }
        let red = Color.red.frame(width: 20, height: 20)
        try compare(red.z(1).z(20), nativeValue: 20,label:"own1-own20")
        try compare(red.z(20).z(2), nativeValue: 2,label:"own20-own2")
        try compare(red.z(20).zAuto(), nativeValue: 0,label:"own20-explicitAuto0")
        try compare(red.z(1).p(0).z(2), nativeValue: 2,label:"own1-padding0-own2")
        try compare(red.z(1).opacityPercent(100).z(2), nativeValue: 2,label:"own1-opacity100-own2")
        // Real native two-writer chains retain the inner value. Preserve the
        // caller's outer writer in the reference rather than replacing both
        // native writers with one zIndex(99).
        let sibling = Color.blue.frame(width:20,height:20).zIndex(10)
        try matches(ZStack { red.z(1).zIndex(99).z(2); sibling },
            ZStack { NativeZEnvelopeReference { red }.zIndex(2).zIndex(99); sibling },
            width:20,height:20,diagnostic:"own1-nativeOuter99-own2 vs native layout inner2 outer99")
        try compare(red.zIndex(99).z(1).z(2), nativeValue: 2,label:"nativeInner99-own1-own2")
    }

    @Test func nativeTwoWriterZChainsClassifyTheAuthoredBoundary() throws {
        let red = Color.red.frame(width: 20, height: 20)
        func pixels<V:View>(_ candidate:V) throws -> Data {
            let result = try image(ZStack {
                candidate
                Color.blue.frame(width:20,height:20).zIndex(10)
            }.background(.white))
            #expect(result.width == 20 && result.height == 20)
            return try #require(result.dataProvider?.data) as Data
        }
        let single99 = try pixels(red.zIndex(99))
        let single2 = try pixels(red.zIndex(2))
        try #require(single99 != single2)
        let redRaw = Array(single99.prefix(4)), blueRaw = Array(single2.prefix(4))
        try #require(redRaw[0] > 200 && redRaw[2] < 100 && redRaw[3] == 255)
        try #require(blueRaw[2] > 200 && blueRaw[0] < 100 && blueRaw[3] == 255)
        func observe<V:View>(_ candidate:V,_ label:String) throws {
            let actual = try pixels(candidate)
            print("NATIVE_Z_TWO_WRITERS",label,"actualRaw",Array(actual.prefix(4)),
                "single99Raw",redRaw,"single2Raw",blueRaw)
            #expect(actual == single99 || actual == single2)
        }
        try observe(red.zIndex(2).zIndex(99),"direct-inner2-outer99")
        try observe(red.zIndex(99).zIndex(2),"direct-inner99-outer2")
        try observe(NativeZEnvelopeReference { red }.zIndex(2).zIndex(99),"layout-inner2-outer99")
        try observe(NativeZEnvelopeReference { red }.zIndex(99).zIndex(2),"layout-inner99-outer2")
        try observe(NativeZEnvelopeReference { red.zIndex(99) }.zIndex(2),"native99-inside-layout-own2-outside")
        try observe(Group { NativeZEnvelopeReference { red }.zIndex(2) }.zIndex(99),"group-layout-inner2-outer99")
    }

    @Test func nativeZWithoutAnOwnedZDeclarationSurvivesAnOwnedSize() throws {
        let red = Color.red.frame(width:20,height:20)
        let sized = Color.red.w(5).h(5)
        let blue = Color.blue.frame(width:20,height:20).zIndex(10)
        try matches(ZStack { sized.zIndex(99); blue },
            ZStack { NativeZEnvelopeReference { red }.zIndex(99); blue },
            width:20,height:20,diagnostic:"no-own-z with caller z99 after owned size")
        try matches(ZStack { Color.red.zIndex(99).w(5).h(5); blue },
            ZStack { NativeZEnvelopeReference { red }.zIndex(99); blue },
            width:20,height:20,diagnostic:"no-own-z with original native z99 before owned size")
        try matches(ZStack { sized; blue },
            ZStack { NativeZEnvelopeReference { red }; blue },
            width:20,height:20,diagnostic:"no-own-z and no caller z writer")
    }
}
