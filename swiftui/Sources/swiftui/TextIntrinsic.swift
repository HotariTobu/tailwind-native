import SwiftUI
import CoreText
#if os(macOS)
import AppKit
#elseif os(iOS) || os(tvOS) || os(visionOS)
import UIKit
#endif

public extension TW {
    enum TextIntrinsicWrap: Sendable { case normal, nowrap }
    enum TextIntrinsicHyphens: Sendable { case none, manual }
}

struct TWTextIntrinsicContextKey: LayoutValueKey {
    static let defaultValue: TWPreferredSizeContext? = nil
}

struct TWAutomaticTextIntrinsicMetricsKey: LayoutValueKey {
    static let defaultValue: TWTextIntrinsicMetrics? = nil
}

struct TWTextIntrinsicMetrics: Equatable, Sendable {
    var minimum: CGFloat
    var maximum: CGFloat
}

/// Resolves the supplied text's actual runs, including native font fallback.
/// The caller supplies displayed content; this does not inspect opaque Text storage.
@MainActor func twTextIntrinsicAttributedString(_ source: AttributedString, environment: EnvironmentValues) -> NSAttributedString {
    let result = NSMutableAttributedString(attributedString: NSAttributedString(source))
    for run in source.runs {
        let range = NSRange(run.range, in: source)
        var font: Font
        if let explicit = run.swiftUI.font { font = explicit }
        else {
            #if os(macOS)
            font = run.appKit.font.map(Font.init) ?? environment.font ?? .body
            #elseif os(iOS) || os(tvOS) || os(visionOS)
            font = run.uiKit.font.map(Font.init) ?? environment.font ?? .body
            #else
            font = environment.font ?? .body
            #endif
        }
        if let intent = run.inlinePresentationIntent {
            if intent.contains(.stronglyEmphasized) { font = font.bold() }
            if intent.contains(.emphasized) { font = font.italic() }
            if intent.contains(.code) { font = font.monospaced() }
        }
        #if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
        result.removeAttribute(.font, range: range)
        #endif
        result.addAttribute(NSAttributedString.Key(kCTFontAttributeName as String),
                            value: font.resolve(in: environment.fontResolutionContext).ctFont, range: range)
        result.addAttribute(NSAttributedString.Key(kCTLanguageAttributeName as String),
                            value: run.languageIdentifier ?? environment.locale.identifier, range: range)
        if let kern = run.swiftUI.kern {
            result.addAttribute(NSAttributedString.Key(kCTKernAttributeName as String), value: kern, range: range)
        }
        if let tracking = run.swiftUI.tracking {
            result.addAttribute(NSAttributedString.Key(kCTTrackingAttributeName as String), value: tracking, range: range)
        }
        if let color = run.swiftUI.foregroundColor {
            result.addAttribute(NSAttributedString.Key(kCTForegroundColorAttributeName as String),
                                value: color.resolve(in: environment).cgColor, range: range)
        }
    }
    return result
}

private func twTextLineRanges(_ string: NSString) -> [NSRange] {
    guard string.length > 0 else { return [] }
    let cf = string as CFString
    var result: [NSRange] = [], index = 0
    while index < string.length {
        var start = 0, end = 0, contentsEnd = 0
        CFStringGetLineBounds(cf, CFRange(location: index, length: 0), &start, &end, &contentsEnd)
        result.append(NSRange(location: start, length: contentsEnd - start))
        guard end > index else { break }
        index = end
    }
    return result
}
private func twTextBreakRanges(_ string: NSString, hyphens: TW.TextIntrinsicHyphens) -> [NSRange] {
    guard string.length > 0 else { return [] }
    // The language-neutral line iterator follows Unicode opportunities. CF's
    // Japanese dictionary path can instead return words, including breaks
    // inside combining sequences. Actual run languages remain on the typesetter.
    let tokenizer = CFStringTokenizerCreate(nil, string as CFString, CFRange(location: 0, length: string.length),
                                           kCFStringTokenizerUnitLineBreak, Locale(identifier: "und") as CFLocale)
    var result: [NSRange] = []
    while CFStringTokenizerAdvanceToNextToken(tokenizer).rawValue != 0 {
        let value = CFStringTokenizerGetCurrentTokenRange(tokenizer)
        let range = NSRange(location: value.location, length: value.length)
        if hyphens == .none, let last = result.last, last.length > 0,
           string.character(at: NSMaxRange(last) - 1) == 0x00ad {
            result[result.count - 1] = NSRange(location: last.location, length: NSMaxRange(range) - last.location)
        } else { result.append(range) }
    }
    return result
}
private func twTextTrimCollapsibleEnds(_ original: NSRange, string: NSString) -> NSRange {
    // CSS Text phase II: NBSP and other non-collapsible Unicode spaces stay intact.
    func collapsible(_ value: unichar) -> Bool { value == 0x20 || value == 0x09 || value == 0x0a || value == 0x0c || value == 0x0d }
    var range = original
    while range.length > 0 && collapsible(string.character(at: NSMaxRange(range) - 1)) { range.length -= 1 }
    while range.length > 0 && collapsible(string.character(at: range.location)) { range.location += 1; range.length -= 1 }
    return range
}

/// Source-aware native shaping. nil means the native hyphen insertion was not available.
func twTextIntrinsicMetrics(_ source: NSAttributedString, locale: Locale,
                            wrapping: TW.TextIntrinsicWrap, hyphens: TW.TextIntrinsicHyphens) -> TWTextIntrinsicMetrics? {
    guard source.length > 0 else { return TWTextIntrinsicMetrics(minimum: 0, maximum: 0) }
    let string = source.string as NSString
    let typesetter = CTTypesetterCreateWithAttributedString(source as CFAttributedString)
    func width(_ range: NSRange) -> CGFloat {
        guard range.length > 0 else { return 0 }
        return max(0, CTLineGetTypographicBounds(CTTypesetterCreateLine(typesetter,
            CFRange(location: range.location, length: range.length)), nil, nil, nil))
    }
    let lines = twTextLineRanges(string)
    let maximum = lines.map { width($0) }.max() ?? 0
    guard wrapping == .normal else { return TWTextIntrinsicMetrics(minimum: maximum, maximum: maximum) }
    var minimum: CGFloat = 0
    var lineIndex = 0
    for original in twTextBreakRanges(string, hyphens: hyphens) {
        let range = twTextTrimCollapsibleEnds(original, string: string)
        guard range.length > 0 else { continue }
        while lineIndex + 1 < lines.count && lines[lineIndex + 1].location <= range.location { lineIndex += 1 }
        let lineEnd = lines.isEmpty ? string.length : NSMaxRange(lines[lineIndex])
        let measured: CGFloat
        // A preserved newline ends a paragraph without taking its preceding
        // discretionary hyphen, even when more paragraphs follow.
        if hyphens == .manual, string.character(at: NSMaxRange(range) - 1) == 0x00ad, NSMaxRange(range) < lineEnd {
            // Ask the native language hyphenator for its insertion character. Never
            // measure the missing SHY font glyph or guess a fixed-width dash.
            var character: UTF32Char = 0
            let language = source.attribute(NSAttributedString.Key(kCTLanguageAttributeName as String), at: range.location, effectiveRange: nil) as? String
            _ = CFStringGetHyphenationLocationBeforeIndex(string as CFString, NSMaxRange(range),
                CFRange(location: range.location, length: range.length), 0,
                (language.map(Locale.init(identifier:)) ?? locale) as CFLocale, &character)
            guard character > 0, let scalar = UnicodeScalar(character) else { return nil }
            let fragment = NSMutableAttributedString(attributedString: source.attributedSubstring(from: range))
            fragment.replaceCharacters(in: NSRange(location: fragment.length - 1, length: 1), with: String(scalar))
            measured = max(0, CTLineGetTypographicBounds(CTLineCreateWithAttributedString(fragment as CFAttributedString), nil, nil, nil))
        } else { measured = width(range) }
        minimum = max(minimum, measured)
    }
    return TWTextIntrinsicMetrics(minimum: minimum, maximum: max(minimum, maximum))
}

struct TWTextIntrinsicWidth: Sendable {
    let source: AttributedString
    let wrapping: TW.TextIntrinsicWrap
    let hyphens: TW.TextIntrinsicHyphens
    @MainActor func minimum(in environment: EnvironmentValues) -> CGFloat? {
        twTextIntrinsicMetrics(twTextIntrinsicAttributedString(source, environment: environment),
            locale: environment.locale, wrapping: wrapping, hyphens: hyphens)?.minimum
    }
}

protocol TWTextIntrinsicSource: View {}
extension ModifiedContent: TWTextIntrinsicSource where Content: TWTextIntrinsicSource, Modifier: ViewModifier {}
extension TWPreferredSize: TWTextIntrinsicSource where Content: TWTextIntrinsicSource {}

private struct TWTextIntrinsicView<Content: View>: View, TWTextIntrinsicSource {
    let content: Content
    let intrinsic: TWTextIntrinsicModifier
    var body: some View { content.modifier(intrinsic) }
}
extension TWTextIntrinsicView: TWSizingSource where Content: TWSizingSource {
    var twSizeOptions: TWSizeOptions { content.twSizeOptions }
    func twSizedContent(_ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
                        context: TWPreferredSizeContext, theme: TW.Theme) -> AnyView {
        AnyView(TWTextIntrinsicView<AnyView>(content: content.twSizedContent(options, metadata: metadata, context: context, theme: theme), intrinsic: intrinsic))
    }
}

private struct TWTextIntrinsicLayout: Layout {
    let metrics: TWTextIntrinsicMetrics?
    let context: TWPreferredSizeContext
    let automatic: Bool
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        if automatic {
            let native = subviews[0].sizeThatFits(proposal)
            context.inherit(TWSizingTraits(subviews[0]))
            return native
        }
        guard let metrics else {
            let size = subviews[0].sizeThatFits(proposal)
            context.inherit(TWSizingTraits(subviews[0]))
            return size
        }
        let useMinimum = proposal.width == 0
        // Source-aware word measurement must not lower a native control or renderer's minimum.
        let nativeMinimum = useMinimum
            ? subviews[0].sizeThatFits(ProposedViewSize(width: 0, height: proposal.height)).width : 0
        let minimum = max(metrics.minimum, nativeMinimum)
        let size = subviews[0].sizeThatFits(ProposedViewSize(width: useMinimum ? minimum : proposal.width, height: proposal.height))
        context.inherit(TWSizingTraits(subviews[0]))
        return CGSize(width: useMinimum ? max(minimum, size.width) : size.width, height: size.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}
@MainActor func twTextIntrinsicContent<Content: View>(_ content: Content, metrics: TWTextIntrinsicMetrics?,
                                                        context: TWPreferredSizeContext, automatic: Bool = false) -> some View {
    TWTextIntrinsicLayout(metrics: metrics, context: context, automatic: automatic) { content }
        .layoutValue(key: TWAutomaticTextIntrinsicMetricsKey.self, value: automatic ? metrics : nil)
        .layoutValue(key: TWFractionContextKey.self, value: context)
        .layoutValue(key: TWTextIntrinsicContextKey.self, value: context)
}

private struct TWTextIntrinsicModifier: ViewModifier {
    @Environment(\.self) private var environment
    @State private var context = TWPreferredSizeContext()
    let source: AttributedString
    let wrapping: TW.TextIntrinsicWrap
    let hyphens: TW.TextIntrinsicHyphens
    let active: Bool
    func body(content: Content) -> some View {
        let metrics = active ? twTextIntrinsicMetrics(twTextIntrinsicAttributedString(source, environment: environment),
            locale: environment.locale, wrapping: wrapping, hyphens: hyphens) : nil
        twTextIntrinsicContent(content, metrics: metrics, context: context)
    }
}
public extension View {
    /// Supplies real displayed text to native intrinsic measurement without replacing the view.
    /// Keep fonts in the attributed source or outside this modifier, as with fontFeatures.
    /// This controls measurement only; it does not rewrite characters or text wrapping.
    func textIntrinsic(_ source: AttributedString, wrapping: TW.TextIntrinsicWrap = .normal,
                       hyphens: TW.TextIntrinsicHyphens = .manual, _ active: Bool = true) -> some View {
        TWTextIntrinsicView(content: self, intrinsic: TWTextIntrinsicModifier(source: source, wrapping: wrapping, hyphens: hyphens, active: active))
    }
    /// Uses the source-aware minimum-content width of the original native view.
    func wMin(_ source: AttributedString, wrapping: TW.TextIntrinsicWrap = .normal,
              hyphens: TW.TextIntrinsicHyphens = .manual, _ active: Bool = true) -> some View {
        TWPreferredSize(content: self, options: TWSizeOptions(width: active
            ? .minContent(TWTextIntrinsicWidth(source: source, wrapping: wrapping, hyphens: hyphens)) : nil))
    }
}
