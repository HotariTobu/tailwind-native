import CoreText
import SwiftUI

#if os(macOS)
    import AppKit
#elseif os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
#endif

private struct TWFontFeaturesKey: EnvironmentKey { static let defaultValue: [String: Int] = [:] }
extension EnvironmentValues {
    var twFontFeatures: [String: Int] {
        get { self[TWFontFeaturesKey.self] }
        set { self[TWFontFeaturesKey.self] = newValue }
    }
}

func twFontWithFeatures(_ font: CTFont, _ settings: [String: Int]) -> CTFont {
    guard !settings.isEmpty else { return font }
    var features = CTFontCopyAttribute(font, kCTFontFeatureSettingsAttribute) as? [[String: Any]] ?? []
    for tag in settings.keys.sorted() {
        precondition(
            tag.utf8.count == 4
                && tag.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) },
            "OpenType tags must contain four ASCII letters or digits")
        precondition(settings[tag]! >= 0, "OpenType feature values must be nonnegative")
        features.append([
            kCTFontOpenTypeFeatureTag as String: tag, kCTFontOpenTypeFeatureValue as String: settings[tag]!,
        ])
    }
    let descriptor = CTFontDescriptorCreateWithAttributes([kCTFontFeatureSettingsAttribute: features] as CFDictionary)
    return CTFontCreateCopyWithAttributes(font, 0, nil, descriptor)
}

private struct TWFontFeatures: ViewModifier {
    @Environment(\.font) private var font
    @Environment(\.fontResolutionContext) private var context
    @Environment(\.twFontFeatures) private var inherited
    let settings: [String: Int]
    func body(content: Content) -> some View {
        let source = font ?? .body
        let combined = inherited.merging(settings) { _, new in new }
        let decorated =
            combined.isEmpty ? source : Font(twFontWithFeatures(source.resolve(in: context).ctFont, combined))
        content.font(decorated)
            .environment(\.twFontFeatures, combined)
    }
}

extension View {
    /// Resolves the inherited font; put an explicit native font outside this modifier.
    public func fontFeatures(_ settings: [String: Int]) -> some View { modifier(TWFontFeatures(settings: settings)) }
    public func normalNums() -> some View {
        fontFeatures(["ordn": 0, "zero": 0, "lnum": 0, "onum": 0, "pnum": 0, "tnum": 0, "frac": 0, "afrc": 0])
    }
    public func ordinal() -> some View { fontFeatures(["ordn": 1]) }
    public func slashedZero() -> some View { fontFeatures(["zero": 1]) }
    public func liningNums() -> some View { fontFeatures(["lnum": 1, "onum": 0]) }
    public func oldstyleNums() -> some View { fontFeatures(["onum": 1, "lnum": 0]) }
    public func proportionalNums() -> some View { fontFeatures(["pnum": 1, "tnum": 0]) }
    public func tabularNums() -> some View { fontFeatures(["tnum": 1, "pnum": 0]) }
    public func diagonalFractions() -> some View { fontFeatures(["frac": 1, "afrc": 0]) }
    public func stackedFractions() -> some View { fontFeatures(["afrc": 1, "frac": 0]) }
}

extension AttributedString {
    /// Resolve each run's font in the current SwiftUI environment before adding features.
    /// Recompute this value when that environment changes, as with other resolved fonts.
    public func fontFeatures(_ settings: [String: Int], in environment: EnvironmentValues) -> Self {
        guard !settings.isEmpty else { return self }
        var result = self
        for run in runs {
            let font: Font
            if let explicit = run.swiftUI.font {
                font = explicit
            } else {
                #if os(macOS)
                    let nsRun = NSAttributedString(AttributedString(self[run.range]))
                    if nsRun.length > 0, let native = nsRun.attribute(.font, at: 0, effectiveRange: nil) as? NSFont {
                        font = Font(native)
                    } else {
                        font = environment.font ?? .body
                    }
                #elseif os(iOS) || os(tvOS) || os(visionOS)
                    if let native = run.uiKit.font { font = Font(native) } else { font = environment.font ?? .body }
                #else
                    font = environment.font ?? .body
                #endif
            }
            result[run.range].swiftUI.font = Font(
                twFontWithFeatures(
                    font.resolve(in: environment.fontResolutionContext).ctFont, settings))
        }
        return result
    }
    public func normalNums(in environment: EnvironmentValues) -> Self {
        fontFeatures(
            ["ordn": 0, "zero": 0, "lnum": 0, "onum": 0, "pnum": 0, "tnum": 0, "frac": 0, "afrc": 0], in: environment)
    }
    public func ordinal(in environment: EnvironmentValues) -> Self { fontFeatures(["ordn": 1], in: environment) }
    public func slashedZero(in environment: EnvironmentValues) -> Self { fontFeatures(["zero": 1], in: environment) }
    public func liningNums(in environment: EnvironmentValues) -> Self {
        fontFeatures(["lnum": 1, "onum": 0], in: environment)
    }
    public func oldstyleNums(in environment: EnvironmentValues) -> Self {
        fontFeatures(["onum": 1, "lnum": 0], in: environment)
    }
    public func proportionalNums(in environment: EnvironmentValues) -> Self {
        fontFeatures(["pnum": 1, "tnum": 0], in: environment)
    }
    public func tabularNums(in environment: EnvironmentValues) -> Self {
        fontFeatures(["tnum": 1, "pnum": 0], in: environment)
    }
    public func diagonalFractions(in environment: EnvironmentValues) -> Self {
        fontFeatures(["frac": 1, "afrc": 0], in: environment)
    }
    public func stackedFractions(in environment: EnvironmentValues) -> Self {
        fontFeatures(["afrc": 1, "frac": 0], in: environment)
    }
}
