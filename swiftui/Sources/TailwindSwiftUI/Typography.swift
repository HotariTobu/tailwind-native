import CoreText
import SwiftUI

extension TW {
    public enum FontFamily: CaseIterable, Sendable {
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

enum TWLineHeightSpec: Equatable, Sendable {
    case exact(CGFloat)
    case multiple(CGFloat)
}

private struct TWLeadingKey: EnvironmentKey { static let defaultValue: AttributedString.LineHeight? = nil }
private struct TWLineHeightSpecKey: EnvironmentKey { static let defaultValue: TWLineHeightSpec? = nil }
extension EnvironmentValues {
    fileprivate var twLeading: AttributedString.LineHeight? {
        get { self[TWLeadingKey.self] }
        set { self[TWLeadingKey.self] = newValue }
    }
    var twLineHeightSpec: TWLineHeightSpec? {
        get { self[TWLineHeightSpecKey.self] }
        set { self[TWLineHeightSpecKey.self] = newValue }
    }
}

enum TWLeadingOverride: Equatable, Sendable {
    case spacing(Double)
    case multiple(Double)
}

@MainActor private protocol TWTextSizeLeadingSource: View {
    func twWithLeadingOverride(_ override: TWLeadingOverride) -> Self
}

extension ModifiedContent: TWTextSizeLeadingSource where Content: View, Modifier == TWTextSizeModifier {
    func twWithLeadingOverride(_ override: TWLeadingOverride) -> Self {
        var copy = self
        copy.modifier.leadingOverride = override
        return copy
    }
}

struct TWTextSizeModifier: ViewModifier {
    @Environment(\.font) private var inheritedFont
    @Environment(\.twLeading) private var leading
    @Environment(\.twLineHeightSpec) private var leadingSpec
    @Environment(\.twFontFeatures) private var features
    @Environment(\.fontResolutionContext) private var context
    @ScaledMetric private var points: Double
    @ScaledMetric private var lineHeight: Double
    @ScaledMetric private var overridePoints: Double
    var leadingOverride: TWLeadingOverride? {
        didSet {
            if case .spacing(let units) = leadingOverride {
                _overridePoints = ScaledMetric(wrappedValue: TW.spacing(units), relativeTo: .body)
            }
        }
    }
    init(_ size: TW.TextSize) {
        self._points = ScaledMetric(wrappedValue: size.rawValue, relativeTo: .body)
        self._lineHeight = ScaledMetric(wrappedValue: size.lineHeight, relativeTo: .body)
        self._overridePoints = ScaledMetric(wrappedValue: size.lineHeight, relativeTo: .body)
    }
    private var resolvedLineHeight: (AttributedString.LineHeight, TWLineHeightSpec) {
        switch leadingOverride {
        case .spacing:
            (.exact(points: overridePoints), .exact(CGFloat(overridePoints)))
        case .multiple(let factor):
            (.multiple(factor: factor), .multiple(CGFloat(factor)))
        case nil:
            if let leading {
                (leading, leadingSpec ?? .exact(CGFloat(lineHeight)))
            } else {
                (.exact(points: lineHeight), .exact(CGFloat(lineHeight)))
            }
        }
    }
    func body(content: Content) -> some View {
        let base =
            inheritedFont.map {
                CTFontCreateCopyWithAttributes($0.resolve(in: context).ctFont, points, nil, nil)
            } ?? Font.system(size: points).resolve(in: context).ctFont
        let font = Font(features.isEmpty ? base : twFontWithFeatures(base, features))
        let (resolvedHeight, resolvedSpec) = resolvedLineHeight
        content
            .font(font)
            .lineHeight(resolvedHeight)
            .environment(\.twLeading, nil)
            .environment(\.twLineHeightSpec, resolvedSpec)
    }
}

private struct TWLineHeightModifier: ViewModifier {
    @ScaledMetric private var points: Double
    let overridesTextSize: Bool
    init(_ units: Double, overridesTextSize: Bool = false) {
        self._points = ScaledMetric(wrappedValue: TW.spacing(units), relativeTo: .body)
        self.overridesTextSize = overridesTextSize
    }
    func body(content: Content) -> some View {
        let height = AttributedString.LineHeight.exact(points: points)
        content
            .lineHeight(height)
            .environment(\.twLeading, overridesTextSize ? height : nil)
            .environment(\.twLineHeightSpec, .exact(CGFloat(points)))
    }
}

extension Text {
    public func fontFamily(_ family: TW.FontFamily) -> Text { fontDesign(family.native) }
    public func fontSans() -> Text { fontFamily(.sans) }
    public func fontSerif() -> Text { fontFamily(.serif) }
    public func fontMono() -> Text { fontFamily(.mono) }
    public func italicText() -> Text { italic() }
}
extension View {
    public func uppercase(_ active: Bool = true) -> some View {
        transformEnvironment(\.textCase) { if active { $0 = .uppercase } }
    }
    public func lowercase(_ active: Bool = true) -> some View {
        transformEnvironment(\.textCase) { if active { $0 = .lowercase } }
    }
    public func normalCase(_ active: Bool = true) -> some View {
        transformEnvironment(\.textCase) { if active { $0 = nil } }
    }
    public func italicText(_ active: Bool = true) -> some View { modifier(TWFontStyle(italic: active)) }
    public func notItalic() -> some View { modifier(TWFontStyle(italic: false)) }
    public func fontFamily(_ family: TW.FontFamily) -> some View { fontDesign(family.native) }
    public func fontSans() -> some View { fontFamily(.sans) }
    public func fontSerif() -> some View { fontFamily(.serif) }
    public func fontMono() -> some View { fontFamily(.mono) }
    @ViewBuilder public func leading(_ value: Double) -> some View {
        if let target = self as? any TWTextSizeLeadingSource {
            AnyView(target.twWithLeadingOverride(.spacing(value)))
        } else {
            modifier(TWLineHeightModifier(value, overridesTextSize: Self.self == AnyView.self))
        }
    }
    @ViewBuilder public func leadingEm(_ multiplier: Double) -> some View {
        let _ = precondition(multiplier.isFinite && multiplier >= 0, "Line height must be finite and nonnegative")
        if let target = self as? any TWTextSizeLeadingSource {
            AnyView(target.twWithLeadingOverride(.multiple(multiplier)))
        } else {
            let height = AttributedString.LineHeight.multiple(factor: multiplier)
            lineHeight(height)
                .environment(\.twLeading, Self.self == AnyView.self ? height : nil)
                .environment(\.twLineHeightSpec, .multiple(CGFloat(multiplier)))
        }
    }
    public func leading(_ token: TW.Leading) -> some View { leadingEm(token.rawValue) }
    public func textCenter() -> some View { modifier(TWTextAlignmentModifier(mode: .center)) }
    public func textStart() -> some View { modifier(TWTextAlignmentModifier(mode: .start)) }
    public func textEnd() -> some View { modifier(TWTextAlignmentModifier(mode: .end)) }
    public func truncate() -> some View { lineLimit(1).truncationMode(.tail) }
    public func lineClamp(_ lines: Int) -> some View {
        precondition(lines > 0, "Line clamp must be positive")
        return lineLimit(lines)
    }
    public func blur(_ points: CGFloat) -> some View {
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

extension View {
    /// Converts ems using the same Dynamic Type scaling as the supplied text size.
    public func tracking(_ em: Double, size: TW.TextSize) -> some View {
        modifier(TWTrackingModifier(em: em, size: size))
    }
    public func tracking(_ token: TW.Tracking, size: TW.TextSize) -> some View { tracking(token.rawValue, size: size) }
}
extension View {
    public func maxW(_ token: TW.Container) -> some View {
        TWPreferredSize(content: self, maxWidth: token.rawValue)
    }
    public func blur(_ token: TW.Blur) -> some View { blur(radius: token.rawValue) }
}

extension AttributedString {
    public func variant(_ condition: Bool, transform: (Self, Bool) -> Self) -> Self {
        transform(self, condition)
    }
    /// Decorate native attributed text without changing its characters or other attributes.
    public func textDecoration(underline: Bool = false, lineThrough: Bool = false) -> Self {
        var result = self
        result.swiftUI.underlineStyle = underline ? .single : nil
        result.swiftUI.strikethroughStyle = lineThrough ? .single : nil
        return result
    }
    public func underlineText() -> Self { textDecoration(underline: true) }
    public func lineThrough() -> Self { textDecoration(lineThrough: true) }
    public func noUnderline() -> Self { textDecoration() }

    /// Raises positive offsets and lowers negative offsets relative to the native baseline.
    public func verticalAlign(_ points: CGFloat, active: Bool = true) -> Self {
        guard active else { return self }
        precondition(points.isFinite, "Baseline offset must be finite")
        var result = self
        result.swiftUI.baselineOffset = points
        return result
    }

    /// Shifts the baseline by a percentage of this text's used line height in points.
    /// For example, 25 shifts the baseline by one quarter of the line height.
    public func verticalAlign(percent: CGFloat, lineHeight: CGFloat, active: Bool = true) -> Self {
        guard active else { return self }
        precondition(lineHeight.isFinite && lineHeight >= 0, "Line height must be finite and nonnegative")
        return verticalAlign((percent / 100) * lineHeight)
    }

    public func alignBaseline(_ active: Bool = true) -> Self { verticalAlign(0, active: active) }

    /// Uses the CSS default of lowering by one fifth of the parent's used font size in points.
    public func alignSub(parentFontSize: CGFloat, active: Bool = true) -> Self {
        guard active else { return self }
        precondition(parentFontSize.isFinite && parentFontSize >= 0, "Parent font size must be finite and nonnegative")
        return verticalAlign(-parentFontSize / 5)
    }

    /// Uses the CSS default of raising by one third of the parent's used font size in points.
    public func alignSuper(parentFontSize: CGFloat, active: Bool = true) -> Self {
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
extension View {
    public func textDecoration(underline: Bool = false, lineThrough: Bool = false) -> ModifiedContent<
        Self, TWTextDecorationModifier
    > {
        modifier(TWTextDecorationModifier(underline: underline, lineThrough: lineThrough))
    }
    public func underlineText() -> ModifiedContent<Self, TWTextDecorationModifier> { textDecoration(underline: true) }
    public func lineThrough() -> ModifiedContent<Self, TWTextDecorationModifier> { textDecoration(lineThrough: true) }
    public func noUnderline() -> ModifiedContent<Self, TWTextDecorationModifier> { textDecoration() }
}
extension ModifiedContent where Modifier == TWTextDecorationModifier, Content: View {
    public func textDecoration(underline: Bool = false, lineThrough: Bool = false) -> Self {
        Self(content: content, modifier: TWTextDecorationModifier(underline: underline, lineThrough: lineThrough))
    }
    public func underlineText() -> Self { textDecoration(underline: true) }
    public func lineThrough() -> Self { textDecoration(lineThrough: true) }
    public func noUnderline() -> Self { textDecoration() }
}

struct TWTextAlignmentKey: LayoutValueKey {
    static let defaultValue: TextAlignment? = nil
}

private struct TWTextAlignmentContainerKey: ContainerValueKey {
    static let defaultValue: TextAlignment? = nil
}

extension ContainerValues {
    var twTextAlignment: TextAlignment? {
        get { self[TWTextAlignmentContainerKey.self] }
        set { self[TWTextAlignmentContainerKey.self] = newValue }
    }
}

private struct TWTextAlignmentEnvironmentKey: EnvironmentKey {
    static let defaultValue: TextAlignment? = nil
}

extension EnvironmentValues {
    var twTextAlignment: TextAlignment? {
        get { self[TWTextAlignmentEnvironmentKey.self] }
        set { self[TWTextAlignmentEnvironmentKey.self] = newValue }
    }
}

private struct TWTextAlignmentModifier: ViewModifier {
    @Environment(\.layoutDirection) private var direction
    enum Mode { case start, center, end, left, right }
    let mode: Mode

    private var resolved: TextAlignment {
        switch mode {
        case .start: .leading
        case .center: .center
        case .end: .trailing
        case .left: direction == .leftToRight ? .leading : .trailing
        case .right: direction == .leftToRight ? .trailing : .leading
        }
    }

    func body(content: Content) -> some View {
        let alignment = resolved
        content
            .multilineTextAlignment(strategy: .layoutBased)
            .multilineTextAlignment(alignment)
            .environment(\.twTextAlignment, alignment)
            .layoutValue(key: TWTextAlignmentKey.self, value: alignment)
            .containerValue(\.twTextAlignment, alignment)
    }
}
extension View {
    public func textLeft() -> some View { modifier(TWTextAlignmentModifier(mode: .left)) }
    public func textRight() -> some View { modifier(TWTextAlignmentModifier(mode: .right)) }
}

/// Changes only the intended slant; native face matching may otherwise quantize unrelated axes.
func twFontWithItalic(_ font: CTFont, _ italic: Bool) -> CTFont {
    guard CTFontGetSymbolicTraits(font).contains(.traitItalic) != italic else { return font }
    guard
        let styled = CTFontCreateCopyWithSymbolicTraits(
            font, 0, nil,
            italic ? .traitItalic : [], .traitItalic)
    else { return font }
    let targetAxes = CTFontCopyVariationAxes(styled) as? [[String: Any]] ?? []
    let sourceAxes = CTFontCopyVariationAxes(font) as? [[String: Any]] ?? []
    let sourceValues = CTFontCopyVariation(font) as? [NSNumber: NSNumber] ?? [:]
    var values = CTFontCopyVariation(styled) as? [NSNumber: NSNumber] ?? [:]
    for axis in sourceAxes {
        guard let identifier = axis[kCTFontVariationAxisIdentifierKey as String] as? NSNumber,
            identifier.uint32Value != 0x6974_616C, identifier.uint32Value != 0x736C_6E74,
            let target = targetAxes.first(where: {
                ($0[kCTFontVariationAxisIdentifierKey as String] as? NSNumber) == identifier
            }),
            let minimum = target[kCTFontVariationAxisMinimumValueKey as String] as? NSNumber,
            let maximum = target[kCTFontVariationAxisMaximumValueKey as String] as? NSNumber,
            let source = sourceValues[identifier] ?? axis[kCTFontVariationAxisDefaultValueKey as String] as? NSNumber
        else { continue }
        values[identifier] = NSNumber(value: min(maximum.doubleValue, max(minimum.doubleValue, source.doubleValue)))
    }
    var attributes: [CFString: Any] = [:]
    if !values.isEmpty { attributes[kCTFontVariationAttribute] = values as CFDictionary }
    for key in [
        kCTFontFeatureSettingsAttribute, kCTFontOpticalSizeAttribute,
        kCTFontCascadeListAttribute, kCTFontDescriptorLanguageAttribute,
    ] {
        if let value = CTFontCopyAttribute(font, key) { attributes[key] = value }
    }
    let descriptor = CTFontDescriptorCreateCopyWithAttributes(
        CTFontCopyFontDescriptor(styled), attributes as CFDictionary)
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
