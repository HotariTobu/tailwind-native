import SwiftUI
import CoreText
import Testing
@testable import swiftui

#if os(macOS)
@MainActor @Test func genericFontFamiliesMatchNativeDesignsAtTheSelectedSize() throws {
    let text = Text("Native 123").text(.xxl)
    let views = [AnyView(text.fontSans()), AnyView(text.fontSerif()), AnyView(text.fontMono())]
    let designs: [Font.Design] = [.default, .serif, .monospaced]
    for (view, design) in zip(views, designs) {
        let image = try #require(ImageRenderer(content: view).cgImage)
        let native = try #require(ImageRenderer(content:
            Text("Native 123").font(.system(size: 24, design: design)).lineHeight(.exact(points: 32))).cgImage)
        #expect(image.width == native.width && image.height == native.height)
        for x in stride(from: 0, to: min(image.width, native.width), by: 3) {
            for y in stride(from: 0, to: min(image.height, native.height), by: 3) {
                #expect(try pixel(image: image, x: x, y: y) == pixel(image: native, x: x, y: y))
            }
        }
    }
}

@MainActor @Test func monospaceFamilyCombinesWithTextSizesAndNumericFeatures() throws {
    func width<V: View>(_ view: V) throws -> Int { try #require(ImageRenderer(content: view).cgImage).width }
    let narrow = try width(Text("iiii").text(.xxl).fontMono())
    let wide = try width(Text("WWWW").text(.xxl).fontMono())
    #expect(narrow == wide)
    #expect(try width(Text("iiii").fontMono().text(.xxl)) == narrow)
    #expect(try width(Text("1111").text(.xxl).fontMono().tabularNums()) == width(Text("8888").text(.xxl).fontMono().tabularNums()))
    #expect(try width(Text("iiii").text(.xxl).fontMono().tabularNums()) == width(Text("WWWW").text(.xxl).fontMono().tabularNums()))
    #expect(try width(Text("iiii").text(.base).fontMono()) < narrow)
}

#endif

@MainActor @Test func genericFontFamiliesFollowThePlatformsDynamicTypeResponse() throws {
    for family in TW.FontFamily.allCases {
        let text = Text("Native\nNative").text(.base).fontFamily(family)
        let normal = try #require(ImageRenderer(content: text.dynamicTypeSize(.large)).cgImage)
        let larger = try #require(ImageRenderer(content: text.dynamicTypeSize(.accessibility3)).cgImage)
        let native = Text("Native\nNative").font(.system(.body, design: family.native))
        let nativeNormal = try #require(ImageRenderer(content: native.dynamicTypeSize(.large)).cgImage)
        let nativeLarger = try #require(ImageRenderer(content: native.dynamicTypeSize(.accessibility3)).cgImage)
        // macOS does not enlarge native body text for this iOS category override.
        // Follow the platform's response instead of imposing a separate scaler.
        #expect((larger.width > normal.width) == (nativeLarger.width > nativeNormal.width))
        #expect((larger.height > normal.height) == (nativeLarger.height > nativeNormal.height))
    }
}

#if os(macOS)
@MainActor @Test func notItalicResetsAnInheritedItalicFontWithoutChangingOtherFontTraits() throws {
    let font = Font.system(size: 28, weight: .bold, design: .serif)
    let views = [
        AnyView(Text("Native ffi 123").notItalic().font(font.italic())),
        AnyView(Text("Native ffi 123").padding(0).notItalic().font(font.italic())),
        AnyView(Text("Native ffi 123").italicText(false).font(font.italic()))
    ]
    let reference = try #require(ImageRenderer(content: Text("Native ffi 123").font(font)).cgImage)
    let slanted = try #require(ImageRenderer(content: Text("Native ffi 123").font(font.italic())).cgImage)
    func bytes(_ image: CGImage) throws -> [UInt8] {
        Array(try #require(image.dataProvider?.data) as Data)
    }
    #expect(try bytes(reference) != bytes(slanted))
    for view in views {
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == reference.width && image.height == reference.height)
        #expect(try bytes(image) == bytes(reference))
    }
}
#endif

#if os(macOS)
@MainActor @Test func italicResetAndNumericFeaturesComposeInEitherOrder() throws {
    let font = Font.system(size: 28, weight: .bold)
    for value in ["1111", "8888", "ffi 1/2"] {
        let reference = try #require(ImageRenderer(content:
            Text(value).tabularNums().font(font)).cgImage)
        let views = [
            AnyView(Text(value).notItalic().tabularNums().font(font.italic())),
            AnyView(Text(value).tabularNums().notItalic().font(font.italic()))
        ]
        for view in views {
            let image = try #require(ImageRenderer(content: view).cgImage)
            #expect(image.width == reference.width && image.height == reference.height)
            for y in 0..<min(image.height, reference.height) {
                for x in 0..<min(image.width, reference.width) {
                    #expect(try pixel(image: image, x: x, y: y) == pixel(image: reference, x: x, y: y))
                }
            }
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func textSizePreservesInheritedCustomFontAndTraits() throws {
    let inherited = Font.custom("Georgia-BoldItalic", fixedSize: 40)
    let reference = try #require(ImageRenderer(content:
        Text("Native ffi 123").font(.custom("Georgia-BoldItalic", fixedSize: 24))
            .lineHeight(.exact(points: 32))).cgImage)
    let image = try #require(ImageRenderer(content:
        Text("Native ffi 123").text(.xxl).font(inherited)).cgImage)
    #expect(image.width == reference.width && image.height == reference.height)
    #expect(Array(try #require(image.dataProvider?.data) as Data) ==
        Array(try #require(reference.dataProvider?.data) as Data))
}
#endif

@MainActor @Test func resettingFontFeaturesRestoresNativeProportionalDigits() throws {
    let base = try #require(CTFontCreateUIFontForLanguage(.system, 24, nil))
    let tabular = twFontWithFeatures(base, ["tnum": 1, "pnum": 0])
    let proportional = twFontWithFeatures(tabular, ["tnum": 0, "pnum": 1])
    func width(_ text: String, _ font: CTFont) throws -> Int {
        try #require(ImageRenderer(content: Text(text).font(Font(font))).cgImage).width
    }
    #expect(try width("1111", tabular) == width("8888", tabular))
    #expect(try width("1111", proportional) != width("8888", proportional))
    #expect(try width("1111", proportional) == width("1111", base))
    #expect(try width("8888", proportional) == width("8888", base))
}
