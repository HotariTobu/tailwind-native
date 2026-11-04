import SwiftUI
import CoreText
import Testing
@testable import swiftui

#if os(macOS)
func fontTraitSource() throws -> CTFont {
    let base = try #require(CTFontCreateUIFontForLanguage(.system, 28, nil))
    var descriptor = CTFontCopyFontDescriptor(base)
    for (tag, value): (UInt32, Double) in [(0x77647468, 82.25), (0x77676874, 643), (0x47524144, 550)] {
        descriptor = CTFontDescriptorCreateCopyWithVariation(descriptor, NSNumber(value: tag), value)
    }
    let cascade = CTFontDescriptorCreateWithNameAndSize("STSongti-SC-Regular" as CFString, 28)
    descriptor = CTFontDescriptorCreateCopyWithAttributes(descriptor,
        [kCTFontOpticalSizeAttribute: "none", kCTFontCascadeListAttribute: [cascade],
         kCTFontDescriptorLanguageAttribute: "zh-Hans"] as CFDictionary)
    var matrix = CGAffineTransform(a: 1, b: 0.03, c: 0.05, d: 1, tx: 0, ty: 0)
    return twFontWithFeatures(CTFontCreateWithFontDescriptor(descriptor, 28, &matrix), ["tnum": 1, "liga": 0])
}

#endif

func fontTraitValues(_ font: CTFont) -> [NSNumber: NSNumber] {
    CTFontCopyVariation(font) as? [NSNumber: NSNumber] ?? [:]
}

func fontTraitEffectiveValues(_ font: CTFont) -> [NSNumber: Double] {
    let explicit = fontTraitValues(font)
    var result: [NSNumber: Double] = [:]
    for axis in CTFontCopyVariationAxes(font) as? [[String: Any]] ?? [] {
        if let key = axis[kCTFontVariationAxisIdentifierKey as String] as? NSNumber,
           let value = explicit[key] ?? axis[kCTFontVariationAxisDefaultValueKey as String] as? NSNumber {
            result[key] = value.doubleValue
        }
    }
    return result
}

func fontTraitFeatures(_ font: CTFont) -> [String: Int] {
    var result: [String: Int] = [:]
    for feature in CTFontCopyAttribute(font, kCTFontFeatureSettingsAttribute) as? [[String: Any]] ?? [] {
        if let key = feature[kCTFontOpenTypeFeatureTag as String] as? String,
           let value = feature[kCTFontOpenTypeFeatureValue as String] as? NSNumber { result[key] = value.intValue }
    }
    return result
}

func fontTraitFallbackNames(_ font: CTFont) -> [String] {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: "漢",
        attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
    return (CTLineGetGlyphRuns(line) as! [CTRun]).map { run in
        let attributes = CTRunGetAttributes(run) as NSDictionary
        return CTFontCopyPostScriptName(attributes[kCTFontAttributeName] as! CTFont) as String
    }
}

#if os(macOS)
private func traitAdvance(_ font: CTFont, _ text: String = "HHHH ffi 1111") -> Double {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text,
        attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
    return CTLineGetTypographicBounds(line, nil, nil, nil)
}

@MainActor private final class TraitResolvedFont {
    var font: CTFont?
    var leading: Font.Leading?
    var provider: Font?
}
private struct TraitFontProbe: View {
    @Environment(\.font) private var font
    @Environment(\.fontResolutionContext) private var context
    let result: TraitResolvedFont
    var body: some View {
        let resolved = (font ?? .body).resolve(in: context)
        result.font = resolved.ctFont
        result.provider = font ?? .body
        result.leading = resolved.leading
        return Text("HHHH ffi 1111").foregroundStyle(.black)
    }
}

@MainActor struct FontTraitAxisTests {
    @Test func noOpItalicResetKeepsExactSourceAxesAndNativeGlyphAdvances() throws {
        let source = try fontTraitSource()
        let original = fontTraitValues(source)
        #expect(original[NSNumber(value: 0x77647468)]?.doubleValue == 82.25)
        #expect(original[NSNumber(value: 0x77676874)]?.doubleValue == 643)
        #expect(original[NSNumber(value: 0x47524144)]?.doubleValue == 550)
        let native = try #require(CTFontCreateCopyWithSymbolicTraits(source, 0, nil, [], .traitItalic))
        #expect(fontTraitValues(native)[NSNumber(value: 0x77647468)]?.doubleValue != 82.25,
            "The native face-matching control reproduces the lost exact width")
        let preserved = twFontWithItalic(source, false)
        #expect(preserved === source)
        #expect(fontTraitFallbackNames(source) == ["STSongti-SC-Regular"])
        #expect(fontTraitFallbackNames(preserved) == fontTraitFallbackNames(source))
        #expect(fontTraitValues(preserved) == original)
        #expect(traitAdvance(preserved) == traitAdvance(source))
        #expect(abs(traitAdvance(native) - traitAdvance(source)) > 0.1)
        #expect(traitAdvance(preserved, "1111") == traitAdvance(preserved, "8888"))
    }

    @Test func changedItalicPreservesSupportedAxesFeaturesMatrixSizeAndFamily() throws {
        let source = try fontTraitSource()
        let sourceValues = fontTraitEffectiveValues(source)
        let native = try #require(CTFontCreateCopyWithSymbolicTraits(source, 0, nil, .traitItalic, .traitItalic))
        #expect(fontTraitEffectiveValues(native)[NSNumber(value: 0x77676874)] != 643,
            "The control demonstrates unrelated weight quantization during real italic selection")
        let result = twFontWithItalic(source, true)
        #expect(fontTraitFallbackNames(source) == ["STSongti-SC-Regular"])
        #expect(fontTraitFallbackNames(native) != fontTraitFallbackNames(source))
        #expect(fontTraitFallbackNames(result) == fontTraitFallbackNames(source))
        #expect(CTFontCopyAttribute(result, kCTFontDescriptorLanguageAttribute) as? String == "zh-Hans")
        #expect(CTFontGetSymbolicTraits(result).contains(.traitItalic))
        // A concrete system-font instance can use a different family alias from the UI proxy.
        // It must retain the actual native italic face's font file, not fall back to another family.
        let nativeURL = try #require(CTFontCopyAttribute(native, kCTFontURLAttribute) as? URL)
        #expect(CTFontCopyAttribute(result, kCTFontURLAttribute) as? URL == nativeURL)
        #expect(CTFontGetSize(result) == CTFontGetSize(source))
        #expect(CTFontGetMatrix(result) == CTFontGetMatrix(source))
        #expect(fontTraitFeatures(result) == fontTraitFeatures(source))
        #expect(CTFontCopyAttribute(result, kCTFontOpticalSizeAttribute) as? String ==
            CTFontCopyAttribute(source, kCTFontOpticalSizeAttribute) as? String)
        let supported = CTFontCopyVariationAxes(result) as? [[String: Any]] ?? []
        let effective = fontTraitEffectiveValues(result)
        for axis in supported {
            let key = try #require(axis[kCTFontVariationAxisIdentifierKey as String] as? NSNumber)
            guard let original = sourceValues[key], key.uint32Value != 0x6974616C,
                  key.uint32Value != 0x736C6E74 else { continue }
            let minimum = try #require(axis[kCTFontVariationAxisMinimumValueKey as String] as? NSNumber).doubleValue
            let maximum = try #require(axis[kCTFontVariationAxisMaximumValueKey as String] as? NSNumber).doubleValue
            #expect(abs(try #require(effective[key]) - min(maximum, max(minimum, original))) < 0.001)
        }
        #expect(effective[NSNumber(value: 0x77676874)] == 643)
        if !supported.contains(where: {
            ($0[kCTFontVariationAxisIdentifierKey as String] as? NSNumber)?.uint32Value == 0x77647468
        }) { #expect(fontTraitValues(result)[NSNumber(value: 0x77647468)] == nil) }
        #expect(traitAdvance(result, "1111") == traitAdvance(result, "8888"))
        #expect(abs(traitAdvance(result) - traitAdvance(native)) > 0.01,
            "Restoring the exact weight affects actual native glyph advances")
    }

    @Test func genericItalicUtilitiesRetainTheOriginalFontAndFeatureOrderingInRealTextRendering() throws {
        let source = try fontTraitSource()
        let inherited = Font(source)
        func bytes(_ image: CGImage) throws -> [UInt8] { Array(try #require(image.dataProvider?.data) as Data) }
        let baseline = TraitResolvedFont(), featureBaseline = TraitResolvedFont()
        let reference = try #require(ImageRenderer(content: TraitFontProbe(result: baseline).font(inherited)).cgImage)
        let featureReference = try #require(ImageRenderer(content:
            TraitFontProbe(result: featureBaseline).tabularNums().font(inherited)).cgImage)
        for record in [baseline, featureBaseline] {
            let actual = try #require(record.font)
            #expect(fontTraitValues(actual)[NSNumber(value: 0x77647468)]?.doubleValue == 82.25,
                "The effective font before this utility must contain the exact source width")
            #expect(fontTraitValues(actual)[NSNumber(value: 0x77676874)]?.doubleValue == 643)
        }
        for kind in 0..<3 {
            let result = TraitResolvedFont()
            let view: AnyView
            if kind == 0 { view = AnyView(TraitFontProbe(result: result).notItalic().font(inherited)) }
            else if kind == 1 { view = AnyView(TraitFontProbe(result: result).italicText(false).tabularNums().font(inherited)) }
            else { view = AnyView(TraitFontProbe(result: result).tabularNums().notItalic().font(inherited)) }
            let image = try #require(ImageRenderer(content: view).cgImage)
            let resolved = try #require(result.font)
            #expect(fontTraitValues(resolved)[NSNumber(value: 0x77647468)]?.doubleValue == 82.25)
            #expect(fontTraitValues(resolved)[NSNumber(value: 0x77676874)]?.doubleValue == 643)
            #expect(fontTraitFeatures(resolved)["tnum"] == 1)
            let expected = kind == 0 ? reference : featureReference
            #expect(image.width == expected.width && image.height == expected.height)
            #expect(try bytes(image) == bytes(expected))
            if kind == 0 { #expect(result.provider == baseline.provider) }
        }
        let result = TraitResolvedFont()
        let changed = TraitFontProbe(result: result).italicText().font(inherited)
        _ = try #require(ImageRenderer(content: changed).cgImage)
        let italic = try #require(result.font)
        #expect(CTFontGetSymbolicTraits(italic).contains(.traitItalic))
        #expect(fontTraitEffectiveValues(italic)[NSNumber(value: 0x77676874)] == 643)
        #expect(fontTraitFeatures(italic)["tnum"] == 1)

        // Built-in leading must retain the original opaque provider on the no-op path.
        let leading = Font.system(size: 28).leading(.loose)
        let originalLeading = TraitResolvedFont(), preservedLeading = TraitResolvedFont()
        let originalImage = try #require(ImageRenderer(content: TraitFontProbe(result: originalLeading).font(leading)).cgImage)
        let preservedImage = try #require(ImageRenderer(content: TraitFontProbe(result: preservedLeading).notItalic().font(leading)).cgImage)
        #expect(preservedLeading.provider == originalLeading.provider)
        #expect(preservedLeading.leading == originalLeading.leading)
        #expect(try bytes(preservedImage) == bytes(originalImage))
    }
}
#endif

@MainActor struct PortableFontTraitAxisTests {
    @Test func nativeStyleChangeRetainsTheAvailableSourceAxesAndAttributes() throws {
        let source = try #require(CTFontCreateUIFontForLanguage(.system, 22, nil))
        let current = CTFontGetSymbolicTraits(source).contains(.traitItalic)
        #expect(twFontWithItalic(source, current) === source)
        let control = CTFontCreateCopyWithSymbolicTraits(source, 0, nil, current ? [] : .traitItalic, .traitItalic)
        let result = twFontWithItalic(source, !current)
        guard let control else { #expect(result === source); return }
        #expect(CTFontGetSymbolicTraits(result).contains(.traitItalic) == !current)
        #expect(CTFontGetSize(result) == CTFontGetSize(source))
        #expect(CTFontGetMatrix(result) == CTFontGetMatrix(source))
        #expect(fontTraitFeatures(result) == fontTraitFeatures(source))
        if let url = CTFontCopyAttribute(control, kCTFontURLAttribute) as? URL {
            #expect(CTFontCopyAttribute(result, kCTFontURLAttribute) as? URL == url)
        }
        let sourceValues = fontTraitEffectiveValues(source), actual = fontTraitEffectiveValues(result)
        for axis in CTFontCopyVariationAxes(result) as? [[String: Any]] ?? [] {
            let key = try #require(axis[kCTFontVariationAxisIdentifierKey as String] as? NSNumber)
            guard let value = sourceValues[key], key.uint32Value != 0x6974616C,
                  key.uint32Value != 0x736C6E74 else { continue }
            let minimum = try #require(axis[kCTFontVariationAxisMinimumValueKey as String] as? NSNumber).doubleValue
            let maximum = try #require(axis[kCTFontVariationAxisMaximumValueKey as String] as? NSNumber).doubleValue
            #expect(abs(try #require(actual[key]) - min(maximum, max(minimum, value))) < 0.001)
        }
    }
}
