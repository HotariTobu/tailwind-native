import SwiftUI
import CoreText

public extension TW {
    enum FontFamily: CaseIterable, Sendable {
        case sans, serif, mono
        var native: Font.Design {
            switch self {
            case .sans: .default
            case .serif: .serif
            case .mono: .monospaced
            }
        }
    }
}

private struct TWLeadingKey: EnvironmentKey { static let defaultValue: AttributedString.LineHeight? = nil }
private extension EnvironmentValues {
    var twLeading: AttributedString.LineHeight? {
        get { self[TWLeadingKey.self] }
        set { self[TWLeadingKey.self] = newValue }
    }
}

struct TWTextSizeModifier: ViewModifier {
    @Environment(\.font) private var inheritedFont
    @Environment(\.twLeading) private var leading
    @Environment(\.twFontFeatures) private var features
    @Environment(\.fontResolutionContext) private var context
    @ScaledMetric private var points: Double
    @ScaledMetric private var lineHeight: Double
    init(_ size: TW.TextSize) {
        self._points = ScaledMetric(wrappedValue: size.rawValue, relativeTo: .body)
        self._lineHeight = ScaledMetric(wrappedValue: size.lineHeight, relativeTo: .body)
    }
    func body(content: Content) -> some View {
        let base = inheritedFont.map {
            CTFontCreateCopyWithAttributes($0.resolve(in: context).ctFont, points, nil, nil)
        } ?? Font.system(size: points).resolve(in: context).ctFont
        let font = Font(features.isEmpty ? base : twFontWithFeatures(base, features))
        content.font(font).lineHeight(leading ?? .exact(points: lineHeight))
    }
}

private struct TWLineHeightModifier: ViewModifier {
    @ScaledMetric private var points: Double
    init(_ units: Double) { self._points = ScaledMetric(wrappedValue: TW.spacing(units), relativeTo: .body) }
    func body(content: Content) -> some View {
        let height = AttributedString.LineHeight.exact(points: points)
        content.lineHeight(height).environment(\.twLeading, height)
    }
}

public extension Text {
    func fontFamily(_ family: TW.FontFamily) -> Text { fontDesign(family.native) }
    func fontSans() -> Text { fontFamily(.sans) }
    func fontSerif() -> Text { fontFamily(.serif) }
    func fontMono() -> Text { fontFamily(.mono) }
    func italicText() -> Text { italic() }
}
public extension View {
    func uppercase(_ active: Bool = true) -> some View {
        transformEnvironment(\.textCase) { if active { $0 = .uppercase } }
    }
    func lowercase(_ active: Bool = true) -> some View {
        transformEnvironment(\.textCase) { if active { $0 = .lowercase } }
    }
    func normalCase(_ active: Bool = true) -> some View {
        transformEnvironment(\.textCase) { if active { $0 = nil } }
    }
    func italicText(_ active: Bool = true) -> some View { modifier(TWFontStyle(italic: active)) }
    func notItalic() -> some View { modifier(TWFontStyle(italic: false)) }
    func fontFamily(_ family: TW.FontFamily) -> some View { fontDesign(family.native) }
    func fontSans() -> some View { fontFamily(.sans) }
    func fontSerif() -> some View { fontFamily(.serif) }
    func fontMono() -> some View { fontFamily(.mono) }
    func leading(_ value: Double) -> some View { modifier(TWLineHeightModifier(value)) }
    func leadingEm(_ multiplier: Double) -> some View {
        precondition(multiplier.isFinite && multiplier >= 0, "Line height must be finite and nonnegative")
        let height = AttributedString.LineHeight.multiple(factor: multiplier)
        return lineHeight(height).environment(\.twLeading, height)
    }
    func leading(_ token: TW.Leading) -> some View { leadingEm(token.rawValue) }
    func textCenter() -> some View { multilineTextAlignment(strategy: .layoutBased).multilineTextAlignment(.center) }
    func textStart() -> some View { multilineTextAlignment(strategy: .layoutBased).multilineTextAlignment(.leading) }
    func textEnd() -> some View { multilineTextAlignment(strategy: .layoutBased).multilineTextAlignment(.trailing) }
    func truncate() -> some View { lineLimit(1).truncationMode(.tail) }
    func lineClamp(_ lines: Int) -> some View {
        precondition(lines > 0, "Line clamp must be positive")
        return lineLimit(lines)
    }
    func blur(_ points: CGFloat) -> some View {
        precondition(points.isFinite && points >= 0, "Blur radius must be finite and nonnegative")
        return blur(radius: points)
    }
}

private struct TWTrackingModifier: ViewModifier {
    @ScaledMetric private var points: Double
    init(em: Double, size: TW.TextSize) {
        _points = ScaledMetric(wrappedValue: TW.finite(TW.finite(em) * size.rawValue), relativeTo: .body)
    }
    func body(content: Content) -> some View { content.tracking(points) }
}

public extension View {
    /// Converts ems using the same Dynamic Type scaling as the supplied text size.
    func tracking(_ em: Double, size: TW.TextSize) -> some View {
        modifier(TWTrackingModifier(em: em, size: size))
    }
    func tracking(_ token: TW.Tracking, size: TW.TextSize) -> some View { tracking(token.rawValue, size: size) }
}
public extension View {
    func maxW(_ token: TW.Container) -> some View {
        TWPreferredSize(content: self, maxWidth: token.rawValue)
    }
    func blur(_ token: TW.Blur) -> some View { blur(radius: token.rawValue) }
}

public extension AttributedString {
    func variant(_ condition: Bool, transform: (Self, Bool) -> Self) -> Self {
        transform(self, condition)
    }
    /// Decorate native attributed text without changing its characters or other attributes.
    func textDecoration(underline: Bool = false, lineThrough: Bool = false) -> Self {
        var result = self
        result.swiftUI.underlineStyle = underline ? .single : nil
        result.swiftUI.strikethroughStyle = lineThrough ? .single : nil
        return result
    }
    func underlineText() -> Self { textDecoration(underline: true) }
    func lineThrough() -> Self { textDecoration(lineThrough: true) }
    func noUnderline() -> Self { textDecoration() }

    /// Raises positive offsets and lowers negative offsets relative to the native baseline.
    func verticalAlign(_ points: CGFloat, active: Bool = true) -> Self {
        guard active else { return self }
        precondition(points.isFinite, "Baseline offset must be finite")
        var result = self
        result.swiftUI.baselineOffset = points
        return result
    }

    /// Shifts the baseline by a percentage of this text's used line height in points.
    /// For example, 25 shifts the baseline by one quarter of the line height.
    func verticalAlign(percent: CGFloat, lineHeight: CGFloat, active: Bool = true) -> Self {
        guard active else { return self }
        precondition(lineHeight.isFinite && lineHeight >= 0, "Line height must be finite and nonnegative")
        return verticalAlign((percent / 100) * lineHeight)
    }

    func alignBaseline(_ active: Bool = true) -> Self { verticalAlign(0, active: active) }

    /// Uses the CSS default of lowering by one fifth of the parent's used font size in points.
    func alignSub(parentFontSize: CGFloat, active: Bool = true) -> Self {
        guard active else { return self }
        precondition(parentFontSize.isFinite && parentFontSize >= 0, "Parent font size must be finite and nonnegative")
        return verticalAlign(-parentFontSize / 5)
    }

    /// Uses the CSS default of raising by one third of the parent's used font size in points.
    func alignSuper(parentFontSize: CGFloat, active: Bool = true) -> Self {
        guard active else { return self }
        precondition(parentFontSize.isFinite && parentFontSize >= 0, "Parent font size must be finite and nonnegative")
        return verticalAlign(parentFontSize / 3)
    }
}

/// Stores one decoration setting while rendering the original native content.
public struct TWTextDecorationModifier: ViewModifier {
    let underline: Bool
    let lineThrough: Bool
    public func body(content: Content) -> some View {
        content.underline(underline).strikethrough(lineThrough)
    }
}
public extension View {
    func textDecoration(underline: Bool = false, lineThrough: Bool = false) -> ModifiedContent<Self, TWTextDecorationModifier> {
        modifier(TWTextDecorationModifier(underline: underline, lineThrough: lineThrough))
    }
    func underlineText() -> ModifiedContent<Self, TWTextDecorationModifier> { textDecoration(underline: true) }
    func lineThrough() -> ModifiedContent<Self, TWTextDecorationModifier> { textDecoration(lineThrough: true) }
    func noUnderline() -> ModifiedContent<Self, TWTextDecorationModifier> { textDecoration() }
}
public extension ModifiedContent where Modifier == TWTextDecorationModifier, Content: View {
    func textDecoration(underline: Bool = false, lineThrough: Bool = false) -> Self {
        Self(content: content, modifier: TWTextDecorationModifier(underline: underline, lineThrough: lineThrough))
    }
    func underlineText() -> Self { textDecoration(underline: true) }
    func lineThrough() -> Self { textDecoration(lineThrough: true) }
    func noUnderline() -> Self { textDecoration() }
}


private struct TWPhysicalTextAlignment: ViewModifier {
    @Environment(\.layoutDirection) private var direction
    let right: Bool
    func body(content: Content) -> some View {
        content.multilineTextAlignment(strategy: .layoutBased)
            .multilineTextAlignment(right == (direction == .leftToRight) ? .trailing : .leading)
    }
}
public extension View {
    func textLeft() -> some View { modifier(TWPhysicalTextAlignment(right: false)) }
    func textRight() -> some View { modifier(TWPhysicalTextAlignment(right: true)) }
}

/// Changes only the intended slant; native face matching may otherwise quantize unrelated axes.
func twFontWithItalic(_ font: CTFont, _ italic: Bool) -> CTFont {
    guard CTFontGetSymbolicTraits(font).contains(.traitItalic) != italic else { return font }
    guard let styled = CTFontCreateCopyWithSymbolicTraits(font, 0, nil,
        italic ? .traitItalic : [], .traitItalic) else { return font }
    let targetAxes = CTFontCopyVariationAxes(styled) as? [[String: Any]] ?? []
    let sourceAxes = CTFontCopyVariationAxes(font) as? [[String: Any]] ?? []
    let sourceValues = CTFontCopyVariation(font) as? [NSNumber: NSNumber] ?? [:]
    var values = CTFontCopyVariation(styled) as? [NSNumber: NSNumber] ?? [:]
    for axis in sourceAxes {
        guard let identifier = axis[kCTFontVariationAxisIdentifierKey as String] as? NSNumber,
              identifier.uint32Value != 0x6974616C, identifier.uint32Value != 0x736C6E74,
              let target = targetAxes.first(where: {
                  ($0[kCTFontVariationAxisIdentifierKey as String] as? NSNumber) == identifier
              }),
              let minimum = target[kCTFontVariationAxisMinimumValueKey as String] as? NSNumber,
              let maximum = target[kCTFontVariationAxisMaximumValueKey as String] as? NSNumber,
              let source = sourceValues[identifier] ?? axis[kCTFontVariationAxisDefaultValueKey as String] as? NSNumber else { continue }
        values[identifier] = NSNumber(value: min(maximum.doubleValue, max(minimum.doubleValue, source.doubleValue)))
    }
    var attributes: [CFString: Any] = [:]
    if !values.isEmpty { attributes[kCTFontVariationAttribute] = values as CFDictionary }
    for key in [kCTFontFeatureSettingsAttribute, kCTFontOpticalSizeAttribute,
                kCTFontCascadeListAttribute, kCTFontDescriptorLanguageAttribute] {
        if let value = CTFontCopyAttribute(font, key) { attributes[key] = value }
    }
    let descriptor = CTFontDescriptorCreateCopyWithAttributes(CTFontCopyFontDescriptor(styled), attributes as CFDictionary)
    var matrix = CTFontGetMatrix(font)
    return CTFontCreateCopyWithAttributes(styled, CTFontGetSize(font), &matrix, descriptor)
}

private struct TWFontStyle: ViewModifier {
    @Environment(\.font) private var font
    @Environment(\.fontResolutionContext) private var context
    let italic: Bool
    func body(content: Content) -> some View {
        let source = font ?? .body
        let inherited = source.resolve(in: context).ctFont
        let styled = twFontWithItalic(inherited, italic)
        content.font(styled === inherited ? source : Font(styled))
    }
}
