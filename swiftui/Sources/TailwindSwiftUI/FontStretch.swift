import CoreText
import SwiftUI

/// The nine CSS font-width classes, expressed as percentages of normal width.
extension TW {
    public enum FontStretch: Double, CaseIterable, Sendable {
        case ultraCondensed = 50
        case extraCondensed = 62.5
        case condensed = 75
        case semiCondensed = 87.5
        case normal = 100
        case semiExpanded = 112.5
        case expanded = 125
        case extraExpanded = 150
        case ultraExpanded = 200
    }
}

private let twWidthAxis: UInt32 = 0x7764_7468

private func twStaticWidth(_ font: CTFont) -> Double? {
    guard let bytes = CTFontCopyTable(font, 0x4F53_2F32, []) as Data?, bytes.count >= 8 else { return nil }
    let widthClass = Int(bytes[6]) << 8 | Int(bytes[7])
    guard (1...9).contains(widthClass) else { return nil }
    return TW.FontStretch.allCases[widthClass - 1].rawValue
}

private func twClosestStaticWidth(_ font: CTFont, percentage: Double) -> CTFont {
    guard twStaticWidth(font) != nil else { return font }
    let descriptor = CTFontDescriptorCreateWithAttributes(
        [
            kCTFontFamilyNameAttribute: CTFontCopyFamilyName(font)
        ] as CFDictionary)
    guard
        let matches = CTFontDescriptorCreateMatchingFontDescriptors(
            descriptor,
            NSSet(object: kCTFontFamilyNameAttribute) as CFSet) as? [CTFontDescriptor]
    else { return font }
    let traits = CTFontCopyTraits(font) as NSDictionary
    let weight = (traits[kCTFontWeightTrait] as? NSNumber)?.doubleValue ?? 0
    let italic = CTFontGetSymbolicTraits(font).contains(.traitItalic)
    let candidates = matches.compactMap { descriptor -> (CTFont, Double)? in
        let candidate = CTFontCreateWithFontDescriptor(descriptor, CTFontGetSize(font), nil)
        guard let width = twStaticWidth(candidate) else { return nil }
        return (candidate, width)
    }
    let ordered = candidates.sorted { lhs, rhs in
        func rank(_ item: (CTFont, Double)) -> (Int, Double, Int, Double, String) {
            let preferredSide = percentage <= 100 ? item.1 <= percentage : item.1 >= percentage
            let candidateTraits = CTFontCopyTraits(item.0) as NSDictionary
            let candidateWeight = (candidateTraits[kCTFontWeightTrait] as? NSNumber)?.doubleValue ?? 0
            return (
                preferredSide ? 0 : 1, abs(item.1 - percentage),
                CTFontGetSymbolicTraits(item.0).contains(.traitItalic) == italic ? 0 : 1,
                abs(candidateWeight - weight), CTFontCopyPostScriptName(item.0) as String
            )
        }
        return rank(lhs) < rank(rhs)
    }
    guard let chosen = ordered.first?.0,
        CTFontCopyPostScriptName(chosen) != CTFontCopyPostScriptName(font)
    else { return font }
    return CTFontCreateCopyWithAttributes(font, 0, nil, CTFontCopyFontDescriptor(chosen))
}

extension CTFont {
    /// Changes the real width axis or selects an available width face in the same family.
    /// Other variation axes, font features, point size and the font matrix are retained.
    func fontStretch(_ percentage: Double, _ active: Bool = true) -> CTFont {
        precondition(percentage.isFinite && percentage > 0, "Font stretch must be finite and positive")
        guard active else { return self }
        guard let axes = CTFontCopyVariationAxes(self) as? [[String: Any]],
            let width = axes.first(where: {
                ($0[kCTFontVariationAxisIdentifierKey as String] as? NSNumber)?.uint32Value == twWidthAxis
            }),
            let minimum = (width[kCTFontVariationAxisMinimumValueKey as String] as? NSNumber)?.doubleValue,
            let maximum = (width[kCTFontVariationAxisMaximumValueKey as String] as? NSNumber)?.doubleValue,
            let normal = (width[kCTFontVariationAxisDefaultValueKey as String] as? NSNumber)?.doubleValue
        else {
            return twClosestStaticWidth(self, percentage: percentage)
        }
        // Apple GX/AAT fonts use 1.0 for normal width; OpenType uses 100 percent.
        let requested = normal == 1 ? percentage / 100 : percentage
        let value = min(maximum, max(minimum, requested))
        let descriptor = CTFontDescriptorCreateCopyWithVariation(
            CTFontCopyFontDescriptor(self),
            NSNumber(value: twWidthAxis), value)
        return CTFontCreateCopyWithAttributes(self, 0, nil, descriptor)
    }

    func fontStretch(_ stretch: TW.FontStretch, _ active: Bool = true) -> CTFont {
        fontStretch(stretch.rawValue, active)
    }
}

private struct TWFontStretchModifier: ViewModifier {
    @Environment(\.font) private var font
    @Environment(\.fontResolutionContext) private var context
    let percentage: Double
    let active: Bool

    func body(content: Content) -> some View {
        let resolvedFont = active ? Font((font ?? .body).resolve(in: context).ctFont.fontStretch(percentage)) : font
        content.font(resolvedFont)
    }
}

extension View {
    /// Changes the width of the inherited font. Apply an explicit font outside this modifier.
    public func fontStretch(_ percentage: Double, _ active: Bool = true) -> some View {
        precondition(percentage.isFinite && percentage > 0, "Font stretch must be finite and positive")
        return modifier(TWFontStretchModifier(percentage: percentage, active: active))
    }

    public func fontStretch(_ stretch: TW.FontStretch, _ active: Bool = true) -> some View {
        fontStretch(stretch.rawValue, active)
    }
}
