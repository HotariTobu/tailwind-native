import SwiftUI
import CoreText
import Testing
@testable import swiftui

@MainActor private final class FeatureFontRecord { var font: CTFont? }
private struct FeatureFontProbe: View {
    @Environment(\.font) private var font
    @Environment(\.fontResolutionContext) private var context
    let text: String
    let laterBold: Bool
    let record: FeatureFontRecord
    var body: some View {
        let source = font ?? .body
        let shown = laterBold ? source.bold() : source
        record.font = shown.resolve(in: context).ctFont
        return Text(text).font(shown).foregroundStyle(.black)
    }
}

@MainActor struct FontFeatureSemanticsTests {
    private func bytes(_ image: CGImage) throws -> [UInt8] {
        Array(try #require(image.dataProvider?.data) as Data)
    }
    private func advance(_ text: String, font: CTFont) -> Double {
        CTLineGetTypographicBounds(CTLineCreateWithAttributedString(NSAttributedString(string: text,
            attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])), nil, nil, nil)
    }

    @Test func nonemptyFeaturesKeepNativeSemanticLeadingAndActualGlyphSubstitution() throws {
        let sourceText = "Native\nNative\nNative"
        var heights: [Int] = []
        for leading in [Font.Leading.tight, .standard, .loose] {
            let font = Font.body.leading(leading)
            let plain = try #require(ImageRenderer(content: Text(sourceText).font(font).foregroundStyle(.black)).cgImage)
            let featured = try #require(ImageRenderer(content:
                Text(sourceText).tabularNums().font(font).foregroundStyle(.black)).cgImage)
            #expect(plain.width == featured.width && plain.height == featured.height)
            #expect(try bytes(plain) == bytes(featured))
            heights.append(plain.height)
            let record = FeatureFontRecord()
            _ = try #require(ImageRenderer(content: FeatureFontProbe(text: "1111\n8888", laterBold: false,
                record: record).tabularNums().font(font)).cgImage)
            let actual = try #require(record.font)
            #expect(advance("1111", font: actual) == advance("8888", font: actual))
        }
        #expect(heights[0] < heights[1] && heights[1] < heights[2],
            "The native controls must actually expose different leading before comparing preservation")
    }

    @Test func emptyFeaturesKeepObservableNativeOperationsAndNestedInheritedFeatures() throws {
        for font in [Font.body, Font.body.leading(.loose), Font.system(size: 28).width(.condensed)] {
            let before = FeatureFontRecord(), after = FeatureFontRecord()
            let native = try #require(ImageRenderer(content: FeatureFontProbe(text: "Native\n1234", laterBold: true,
                record: before).font(font)).cgImage)
            let noOp = try #require(ImageRenderer(content: FeatureFontProbe(text: "Native\n1234", laterBold: true,
                record: after).fontFeatures([:]).font(font)).cgImage)
            #expect(native.width == noOp.width && native.height == noOp.height)
            #expect(try bytes(native) == bytes(noOp))
        }
        // A new native font face overrides the font value, but still inherits feature declarations.
        let record = FeatureFontRecord()
        let nested = FeatureFontProbe(text: "1111\n8888", laterBold: false, record: record)
            .fontFeatures([:]).font(.system(size: 28)).tabularNums().font(.body)
        _ = try #require(ImageRenderer(content: nested).cgImage)
        let inherited = try #require(record.font)
        #expect(CTFontGetSize(inherited) == 28)
        #expect(advance("1111", font: inherited) == advance("8888", font: inherited))
        let native = try #require(CTFontCreateUIFontForLanguage(.system, 28, nil))
        #expect(advance("1111", font: native) != advance("8888", font: native),
            "The override control must not already have tabular digits")
    }

    @Test func attributedFeaturesKeepNativeLeadingAndUnrelatedRunAttributes() throws {
        let environment = EnvironmentValues()
        for leading in [Font.Leading.tight, .standard, .loose] {
            var source = AttributedString("Native\nNative\nNative")
            source.font = Font.body.leading(leading)
            source.foregroundColor = .blue
            source.underlineStyle = .single
            source.link = URL(string: "https://example.com")
            let featured = source.fontFeatures(["tnum": 1], in: environment)
            #expect(String(featured.characters) == String(source.characters))
            #expect(featured.foregroundColor == source.foregroundColor)
            #expect(featured.underlineStyle == source.underlineStyle)
            #expect(featured.link == source.link)
            let before = try #require(ImageRenderer(content: Text(source)).cgImage)
            let after = try #require(ImageRenderer(content: Text(featured)).cgImage)
            #expect(before.width == after.width && before.height == after.height)
            #expect(try bytes(before) == bytes(after))
        }
    }
}
