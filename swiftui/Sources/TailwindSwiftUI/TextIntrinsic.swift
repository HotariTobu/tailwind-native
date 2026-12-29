import CoreText
import SwiftUI

#if os(macOS)
    import AppKit
#elseif os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
#endif

extension TW {
    public enum TextIntrinsicWrap: Sendable { case normal, nowrap, anywhere }
    public enum TextIntrinsicHyphens: Sendable { case none, manual }
}

struct TWTextIntrinsicContextKey: LayoutValueKey {
    static let defaultValue: TWPreferredSizeContext? = nil
}

struct TWTextIntrinsicPacket: Equatable, Sendable {
    enum Provenance: Sendable { case authored, automatic }
    var metrics: TWTextIntrinsicMetrics
    var provenance: Provenance
}
struct TWResolvedTextIntrinsicSource: Equatable, Sendable {
    var packet: TWTextIntrinsicPacket?
}

struct TWTextIntrinsicMetricsKey: LayoutValueKey {
    static let defaultValue: TWTextIntrinsicPacket? = nil
}

struct TWTextIntrinsicMetrics: Equatable, Sendable {
    var minimum: CGFloat
    var maximum: CGFloat
}

/// Resolves the supplied text's actual runs, including native font fallback.
/// The caller supplies displayed content; this does not inspect opaque Text storage.
@MainActor func twTextIntrinsicAttributedString(_ source: AttributedString, environment: EnvironmentValues)
    -> NSAttributedString
{
    let result = NSMutableAttributedString(attributedString: NSAttributedString(source))
    for run in source.runs {
        let range = NSRange(run.range, in: source)
        var font: Font
        if let explicit = run.swiftUI.font {
            font = explicit
        } else {
            #if os(macOS)
                font =
                    (range.length > 0
                        ? (result.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont).map(Font.init)
                        : nil) ?? environment.font ?? .body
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
        result.addAttribute(
            NSAttributedString.Key(kCTFontAttributeName as String),
            value: font.resolve(in: environment.fontResolutionContext).ctFont, range: range)
        result.addAttribute(
            NSAttributedString.Key(kCTLanguageAttributeName as String),
            value: run.languageIdentifier ?? environment.locale.identifier, range: range)
        if let kern = run.swiftUI.kern {
            result.addAttribute(NSAttributedString.Key(kCTKernAttributeName as String), value: kern, range: range)
        }
        if let tracking = run.swiftUI.tracking {
            result.addAttribute(
                NSAttributedString.Key(kCTTrackingAttributeName as String), value: tracking, range: range)
        }
        if let color = run.swiftUI.foregroundColor {
            result.addAttribute(
                NSAttributedString.Key(kCTForegroundColorAttributeName as String),
                value: color.resolve(in: environment).cgColor, range: range)
        }
    }
    return result
}

private func twTextLineRanges(_ string: NSString) -> [NSRange] {
    guard string.length > 0 else { return [] }
    let cf = string as CFString
    var result: [NSRange] = []
    var index = 0
    while index < string.length {
        var start = 0
        var end = 0
        var contentsEnd = 0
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
    let tokenizer = CFStringTokenizerCreate(
        nil, string as CFString, CFRange(location: 0, length: string.length),
        kCFStringTokenizerUnitLineBreak, Locale(identifier: "und") as CFLocale)
    var result: [NSRange] = []
    while CFStringTokenizerAdvanceToNextToken(tokenizer).rawValue != 0 {
        let value = CFStringTokenizerGetCurrentTokenRange(tokenizer)
        let range = NSRange(location: value.location, length: value.length)
        if hyphens == .none, let last = result.last, last.length > 0,
            string.character(at: NSMaxRange(last) - 1) == 0x00ad
        {
            result[result.count - 1] = NSRange(location: last.location, length: NSMaxRange(range) - last.location)
        } else {
            result.append(range)
        }
    }
    return result
}
private func twTextTrimCollapsibleEnds(_ original: NSRange, string: NSString) -> NSRange {
    // CSS Text phase II: NBSP and other non-collapsible Unicode spaces stay intact.
    func collapsible(_ value: unichar) -> Bool {
        value == 0x20 || value == 0x09 || value == 0x0a || value == 0x0c || value == 0x0d
    }
    var range = original
    while range.length > 0 && collapsible(string.character(at: NSMaxRange(range) - 1)) { range.length -= 1 }
    while range.length > 0 && collapsible(string.character(at: range.location)) {
        range.location += 1
        range.length -= 1
    }
    return range
}

/// Source-aware native shaping. nil means the native hyphen insertion was not available.
func twTextIntrinsicMetrics(
    _ source: NSAttributedString, locale: Locale,
    wrapping: TW.TextIntrinsicWrap, hyphens: TW.TextIntrinsicHyphens
) -> TWTextIntrinsicMetrics? {
    guard source.length > 0 else { return TWTextIntrinsicMetrics(minimum: 0, maximum: 0) }
    if wrapping == .anywhere { return twTextAnywhereIntrinsicMetrics(source) }
    let string = source.string as NSString
    let typesetter = CTTypesetterCreateWithAttributedString(source as CFAttributedString)
    func width(_ range: NSRange) -> CGFloat {
        guard range.length > 0 else { return 0 }
        return max(
            0,
            CTLineGetTypographicBounds(
                CTTypesetterCreateLine(
                    typesetter,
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
            let language =
                source.attribute(
                    NSAttributedString.Key(kCTLanguageAttributeName as String), at: range.location, effectiveRange: nil)
                as? String
            _ = CFStringGetHyphenationLocationBeforeIndex(
                string as CFString, NSMaxRange(range),
                CFRange(location: range.location, length: range.length), 0,
                (language.map(Locale.init(identifier:)) ?? locale) as CFLocale, &character)
            guard character > 0, let scalar = UnicodeScalar(character) else { return nil }
            let fragment = NSMutableAttributedString(attributedString: source.attributedSubstring(from: range))
            fragment.replaceCharacters(in: NSRange(location: fragment.length - 1, length: 1), with: String(scalar))
            measured = max(
                0,
                CTLineGetTypographicBounds(
                    CTLineCreateWithAttributedString(fragment as CFAttributedString), nil, nil, nil))
        } else {
            measured = width(range)
        }
        minimum = max(minimum, measured)
    }
    return TWTextIntrinsicMetrics(minimum: minimum, maximum: max(minimum, maximum))
}

struct TWTextIntrinsicWidth: Sendable {
    let source: AttributedString
    let wrapping: TW.TextIntrinsicWrap
    let hyphens: TW.TextIntrinsicHyphens
    @MainActor func minimum(in environment: EnvironmentValues) -> CGFloat? {
        twTextIntrinsicMetrics(
            twTextIntrinsicAttributedString(source, environment: environment),
            locale: environment.locale, wrapping: wrapping, hyphens: hyphens)?.minimum
    }
}

protocol TWTextIntrinsicSource: View {}
extension ModifiedContent: TWTextIntrinsicSource where Content: TWTextIntrinsicSource, Modifier: ViewModifier {}
extension TWPreferredSize: TWTextIntrinsicSource where Content: TWTextIntrinsicSource {}

/// Only a known original native Text and its explicit native padding expose
/// this inset. An opaque renderer keeps its normal measurement path.
private protocol TWTextIntrinsicPaddingSource: View {
    var twIntrinsicNativePaddingWidth: CGFloat? { get }
}
extension Text: TWTextIntrinsicPaddingSource {
    fileprivate var twIntrinsicNativePaddingWidth: CGFloat? { 0 }
}
extension ModifiedContent: TWTextIntrinsicPaddingSource
where Content: TWTextIntrinsicPaddingSource, Modifier: ViewModifier {
    fileprivate var twIntrinsicNativePaddingWidth: CGFloat? {
        guard !twIsNativeSizeBoundary(modifier), let inherited = content.twIntrinsicNativePaddingWidth else {
            return nil
        }
        if let explicit = twExplicitNativePaddingInsets(modifier) { return inherited + explicit.width }
        return Modifier.Body.self == Never.self ? inherited : nil
    }
}

/// The immutable Text path keeps the same original foreground whether or not
/// a source packet is active. Do not infer this capability for opaque views.
private protocol TWKnownImmutableTextCarrier: View {
    var twHasKnownImmutableText: Bool { get }
}
extension Text: TWKnownImmutableTextCarrier {
    fileprivate var twHasKnownImmutableText: Bool { true }
}
extension TWPreferredSize: TWKnownImmutableTextCarrier where Content: TWKnownImmutableTextCarrier {
    fileprivate var twHasKnownImmutableText: Bool { content.twHasKnownImmutableText }
}
extension TWElementDeclaration: TWKnownImmutableTextCarrier where Content: TWKnownImmutableTextCarrier {
    fileprivate var twHasKnownImmutableText: Bool { content.twHasKnownImmutableText }
}

private protocol TWNativeFrameAroundOwnedText: View {
    var twHasNativeFrameAroundOwnedText: Bool { get }
    var twSeparatesAuthoredTextMinimum: Bool { get }
}
extension ModifiedContent: TWNativeFrameAroundOwnedText
where Content: TWKnownImmutableTextCarrier, Modifier: ViewModifier {
    fileprivate var twHasNativeFrameAroundOwnedText: Bool {
        (Modifier.self == _FrameLayout.self || Modifier.self == _FlexFrameLayout.self)
            && content.twHasKnownImmutableText
            && (content as? any TWElementDeclarationSource)?.twHasElementScope == true
    }
    fileprivate var twSeparatesAuthoredTextMinimum: Bool {
        twHasNativeFrameAroundOwnedText
            && (content as? any TWSizingSource)?.twSizeOptions.width?.isMinContent == true
    }
}

@MainActor func twNativeFrameSeparatesAuthoredTextMinimum(_ content: some View) -> Bool {
    (content as? any TWNativeFrameAroundOwnedText)?.twSeparatesAuthoredTextMinimum == true
}

protocol TWNativeTextIntrinsicDeclaration: View {
    var twHasAuthoredTextIntrinsic: Bool { get }
    var twIsDirectNativeText: Bool { get }
    var twCanMeasureNativeText: Bool { get }
}

private protocol TWAdmittedAuthoredTextIntrinsic: View {
    var twHasAuthoredTextIntrinsic: Bool { get }
}
extension TWElementDeclaration: TWAdmittedAuthoredTextIntrinsic where Content: TWNativeTextIntrinsicDeclaration {
    fileprivate var twHasAuthoredTextIntrinsic: Bool {
        own.isEmpty && content.twIsDirectNativeText && content.twHasAuthoredTextIntrinsic
    }
}

private protocol TWGridAuthoredTextFrame: View {
    func twGridAuthoredTextFrameEnvelope() -> AnyView?
}
extension ModifiedContent: TWGridAuthoredTextFrame where Content: View, Modifier: ViewModifier {
    fileprivate func twGridAuthoredTextFrameEnvelope() -> AnyView? {
        guard Modifier.self == _FrameLayout.self || Modifier.self == _FlexFrameLayout.self,
            (content as? any TWAdmittedAuthoredTextIntrinsic)?.twHasAuthoredTextIntrinsic == true
        else { return nil }
        return AnyView(
            TWNativeFrameIntrinsicEnvelope(
                content: content, modifier: modifier,
                usesAuthoredTextGuide: true))
    }
}

@MainActor func twGridAuthoredTextFrameEnvelope<V: View>(_ view: V) -> AnyView? {
    (view as? any TWGridAuthoredTextFrame)?.twGridAuthoredTextFrameEnvelope()
}

private struct TWTextIntrinsicView<Content: View>: View, TWTextIntrinsicSource {
    var content: Content
    let intrinsic: TWTextIntrinsicModifier
    var laterElementRecords: [TWResolvedElementRecord] = []
    @Environment(\.self) private var environment
    private var usesOwnedSource: Bool {
        (content as? any TWKnownImmutableTextCarrier)?.twHasKnownImmutableText == true && twHasElementScope
    }
    @ViewBuilder var body: some View {
        if usesOwnedSource {
            let packet = intrinsic.resolvedMetrics(in: environment).map {
                TWTextIntrinsicPacket(metrics: $0, provenance: .authored)
            }
            let records =
                packet.map {
                    [TWResolvedElementRecord.authoredTextIntrinsic(TWResolvedTextIntrinsicSource(packet: $0))]
                } ?? []
            twElementAppending(content, records + laterElementRecords)
        } else {
            content.modifier(intrinsic)
        }
    }
}
extension TWTextIntrinsicView: TWNativeTextIntrinsicDeclaration {
    var twHasAuthoredTextIntrinsic: Bool { intrinsic.active }
    var twIsDirectNativeText: Bool { Content.self == Text.self }
    var twCanMeasureNativeText: Bool { content is any TWTextIntrinsicSource && content is any TWSizingSource }
}
extension TWTextIntrinsicView: TWKnownImmutableTextCarrier where Content: TWKnownImmutableTextCarrier {
    fileprivate var twHasKnownImmutableText: Bool { usesOwnedSource }
}
extension TWTextIntrinsicView: TWPaddingSource {
    var twHasPadding: Bool { (content as? any TWPaddingSource)?.twHasPadding == true }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.content = twPaddingAppending(content, values)
        return copy
    }
}
extension TWTextIntrinsicView: TWSizingSource where Content: TWSizingSource {
    var twSizeOptions: TWSizeOptions { content.twSizeOptions }
    func twNativeIntrinsicContent(_ source: TWResolvedTextIntrinsicSource?) -> AnyView {
        if !intrinsic.active { return content.twNativeIntrinsicContent(source) }
        return twNativeTextIntrinsicContent(self, source: source)
    }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        AnyView(
            TWIntrinsicSizingSourceResolver(
                content: content, intrinsic: intrinsic,
                options: options, metadata: metadata, context: context, theme: theme))
    }
    func twSizedGridContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell
    ) -> AnyView {
        AnyView(
            TWIntrinsicGridSourceResolver(
                content: content, intrinsic: intrinsic,
                options: options, metadata: metadata, context: context, theme: theme, cell: cell))
    }

}

extension TWTextIntrinsicView: TWGridNativeFrameIntrinsicProjection where Content: TWSizingSource {
    func twGridNativeFrameIntrinsicSource(appending records: [TWResolvedElementRecord]) -> (any TWSizingSource)? {
        // Do not turn an opaque view's supplied metrics into an assumed
        // native frame. The existing typed sizing source knows how to
        // project the original immutable Text through its authored frame.
        guard (content as? any TWNativeFrameAroundOwnedText)?.twHasNativeFrameAroundOwnedText == true else {
            return nil
        }
        return twAppendingElementRecords(records)
    }
}

private struct TWIntrinsicSizingSourceResolver<Content: TWSizingSource>: View {
    let content: Content
    let intrinsic: TWTextIntrinsicModifier
    let options: TWResolvedSizeOptions
    let metadata: TWResolvedSizeOptions
    let context: TWPreferredSizeContext
    let theme: TW.Theme
    @Environment(\.self) private var environment
    var body: some View {
        let metrics =
            intrinsic.active
            ? twTextIntrinsicMetrics(
                twTextIntrinsicAttributedString(intrinsic.source, environment: environment),
                locale: environment.locale, wrapping: intrinsic.wrapping, hyphens: intrinsic.hyphens) : nil
        let source = TWResolvedTextIntrinsicSource(
            packet: metrics.map { TWTextIntrinsicPacket(metrics: $0, provenance: .authored) })
        var resolved = options
        if intrinsic.active { resolved.intrinsicSourceOverride = source }
        return content.twSizedContent(resolved, metadata: metadata, context: context, theme: theme)
    }
}

private struct TWIntrinsicGridSourceResolver<Content: TWSizingSource>: View {
    let content: Content
    let intrinsic: TWTextIntrinsicModifier
    let options: TWResolvedSizeOptions
    let metadata: TWResolvedSizeOptions
    let context: TWPreferredSizeContext
    let theme: TW.Theme
    let cell: TWGridCell
    @Environment(\.self) private var environment
    var body: some View {
        let metrics =
            intrinsic.active
            ? twTextIntrinsicMetrics(
                twTextIntrinsicAttributedString(intrinsic.source, environment: environment),
                locale: environment.locale, wrapping: intrinsic.wrapping, hyphens: intrinsic.hyphens) : nil
        var resolved = cell
        if intrinsic.active && resolved.intrinsicSource?.packet == nil {
            resolved.intrinsicSource = TWResolvedTextIntrinsicSource(
                packet: metrics.map { TWTextIntrinsicPacket(metrics: $0, provenance: .authored) })
        }
        return content.twSizedGridContent(options, metadata: metadata, context: context, theme: theme, cell: resolved)
    }
}

struct TWResolvedTextIntrinsicView<Content: View>: View, TWTextIntrinsicSource {
    let content: Content
    let source: TWResolvedTextIntrinsicSource
    @StateObject private var owner = TWTextIntrinsicOwner()
    var body: some View {
        twTextIntrinsicContent(
            content, metrics: source.packet?.metrics, context: owner.context,
            automatic: source.packet?.provenance == .automatic)
    }
}

@MainActor func twNativeTextIntrinsicContent<Content: View>(
    _ content: Content,
    source: TWResolvedTextIntrinsicSource? = nil
) -> AnyView {
    #if os(macOS)
        if let text = content as? Text {
            return AnyView(TWImmutableTextIntrinsicView(content: text, text: text, sourceOverride: source))
        }
    #endif
    if let source { return AnyView(TWResolvedTextIntrinsicView(content: content, source: source)) }
    return AnyView(content)
}

private enum TWTextSourceStart: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 }
}
private enum TWTextSourceProposal: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 }
}
private enum TWAuthoredTextSourceOffer: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 }
}
private enum TWTextSourceMinimum: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 }
}
private enum TWAuthoredTextSourceMinimum: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 }
}
private enum TWAuthoredTextSourceMaximum: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 }
}
let twTextSourceStart = HorizontalAlignment(TWTextSourceStart.self)
private let twTextSourceProposal = HorizontalAlignment(TWTextSourceProposal.self)
private let twAuthoredTextSourceOffer = HorizontalAlignment(TWAuthoredTextSourceOffer.self)
let twTextSourceMinimum = HorizontalAlignment(TWTextSourceMinimum.self)
private let twAuthoredTextSourceMinimum = HorizontalAlignment(TWAuthoredTextSourceMinimum.self)
private let twAuthoredTextSourceMaximum = HorizontalAlignment(TWAuthoredTextSourceMaximum.self)

func twAuthoredTextIntrinsicRequirement(_ dimensions: ViewDimensions) -> CGFloat? {
    guard let start = dimensions[explicit: twTextSourceStart],
        let end = dimensions[explicit: twAuthoredTextSourceMinimum]
    else { return nil }
    let width = end - start
    return width.isFinite && width > 0 ? width : nil
}

func twAuthoredTextIntrinsicAlignment(
    _ guide: HorizontalAlignment, available: CGFloat,
    minimum: CGFloat, maximum: CGFloat
) -> CGFloat? {
    if guide == twTextSourceStart { return 0 }
    if guide == twTextSourceProposal { return available }
    if guide == twTextSourceMinimum || guide == twAuthoredTextSourceMinimum { return minimum }
    if guide == twAuthoredTextSourceMaximum, minimum == maximum { return maximum }
    return nil
}

/// Reads the source's native response in its own coordinate space. Alignment
/// coordinates travel through native padding and frames without changing sizing.
func twTextIntrinsicMinimum(
    _ child: LayoutSubview, includeAutomatic: Bool = false,
    mountedEnvelope: CGFloat? = nil,
    recordMaximum: ((CGFloat) -> Void)? = nil
) -> CGFloat? {
    let zero = child.sizeThatFits(ProposedViewSize(width: 0, height: nil)).width
    // Each source distinguishes its own native floor from ancestor padding.
    let requiredGuide = includeAutomatic ? twTextSourceMinimum : twAuthoredTextSourceMinimum
    typealias Measurement = (
        width: CGFloat, source: CGFloat, minimum: CGFloat, authored: Bool, offer: CGFloat?, atMaximum: Bool
    )
    func query(_ width: CGFloat) -> Measurement? {
        let dimensions = child.dimensions(in: ProposedViewSize(width: width, height: nil))
        guard let start = dimensions[explicit: twTextSourceStart],
            let end = dimensions[explicit: twTextSourceProposal],
            let minimumEnd = dimensions[explicit: requiredGuide]
        else { return nil }
        let source = end - start
        let minimum = minimumEnd - start
        guard dimensions.width.isFinite, dimensions.width >= 0, source.isFinite, minimum.isFinite,
            source >= 0, minimum >= 0
        else { return nil }
        let authored = dimensions[explicit: twAuthoredTextSourceMinimum] == minimumEnd
        let offer = dimensions[explicit: twAuthoredTextSourceOffer].map { $0 - start }
        let atMaximum =
            recordMaximum != nil && source == minimum
            && dimensions[explicit: twAuthoredTextSourceMaximum] == minimumEnd
        return (dimensions.width, source, minimum, authored, offer, atMaximum)
    }
    func resolved(_ measurement: Measurement, width: CGFloat) -> CGFloat {
        // This is the native outer response at the selected box's own cap.
        // Ancestor padding remains in that response.
        if measurement.atMaximum, width == measurement.width, width >= measurement.minimum {
            recordMaximum?(width)
        }
        return width
    }
    guard let initial = query(0), initial.minimum > 0 else { return nil }
    if initial.source >= initial.minimum { return resolved(initial, width: zero) }
    // Verify the measured Grid envelope in the mounted authored source's
    // coordinates, including any padding hidden by a zero-width response.
    if initial.authored, let mountedEnvelope, mountedEnvelope.isFinite, mountedEnvelope > zero,
        let mounted = query(mountedEnvelope), mounted.authored, mounted.width == mountedEnvelope,
        mounted.minimum == initial.minimum, mounted.source == mounted.minimum
    {
        return resolved(mounted, width: mountedEnvelope)
    }
    // A native flexible frame can offer its floor while the text returns a
    // smaller width. Use the actual offer to reconstruct the envelope, then
    // verify the result through the original frame and source.
    if initial.authored, let offer = initial.offer, offer.isFinite, offer > initial.source,
        offer <= initial.width, offer < initial.minimum
    {
        let proposal = initial.width + initial.minimum - offer
        if proposal.isFinite, let next = query(proposal), next.authored,
            next.width == proposal, next.minimum == initial.minimum,
            next.offer == next.minimum, next.source == next.minimum
        {
            return resolved(next, width: proposal)
        }
    }
    let firstProposal = max(initial.minimum, initial.width + initial.minimum - initial.source)
    guard firstProposal.isFinite, let first = query(firstProposal) else { return nil }
    if first.source >= first.minimum { return resolved(first, width: max(zero, first.width)) }
    let nextProposal = firstProposal + first.minimum - first.source
    guard nextProposal.isFinite, nextProposal > firstProposal,
        let next = query(nextProposal)
    else { return nil }
    if next.source >= next.minimum { return resolved(next, width: max(zero, next.width)) }
    if next.source == first.source, next.width == first.width {
        return max(zero, next.width)
    }
    // Standard padding/frame transforms either meet the source request or stop
    // at a native bound. Other transforms retain the original native minimum.
    return nil
}

/// An owned expanding frame exposes its already-measured contribution at its
/// outer boundary. Native modifiers above it still receive ordinary proposals.
struct TWTextIntrinsicProjectionLayout: Layout {
    let minimum: @Sendable (_ includeAutomatic: Bool) -> CGFloat?
    var horizontal = true
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(proposal)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
    }
    func spacing(subviews: Subviews, cache: inout ()) -> ViewSpacing { subviews[0].spacing }
    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        // Resolve the native child before reading a contribution recorded there.
        let dimensions = subviews[0].dimensions(in: proposal)
        if horizontal, twIsProjectedTextGuide(guide), let required = minimum(true) {
            if guide == twProjectedTextStart { return 0 }
            if guide == twProjectedTextAvailable { return dimensions.width }
            if guide == twProjectedTextMinimum { return required }
        }
        if guide == twTextSourceStart { return minimum(true).map { _ in 0 } }
        if guide == twTextSourceProposal { return minimum(true) == nil ? nil : dimensions.width }
        if guide == twAuthoredTextSourceOffer { return minimum(false) == nil ? nil : proposal.width }
        if guide == twTextSourceMinimum { return minimum(true) }
        if guide == twAuthoredTextSourceMinimum { return minimum(false) }
        return dimensions[explicit: guide]
    }
    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        subviews[0].dimensions(in: proposal)[explicit: guide]
    }
}

private struct TWTextIntrinsicLayout: Layout {
    let packet: TWTextIntrinsicPacket?
    let context: TWPreferredSizeContext
    let nativePaddingWidth: CGFloat

    private func measureMinimum(_ packet: TWTextIntrinsicPacket, child: LayoutSubview, height: CGFloat?) -> CGFloat {
        // The packet is in glyph coordinates. Give the unchanged padded
        // native foreground enough room to offer that width to its Text.
        let width = max(0, packet.metrics.minimum + nativePaddingWidth)
        return child.sizeThatFits(ProposedViewSize(width: width, height: height)).width
    }
    struct Cache {
        var minimum: CGFloat?
    }
    func makeCache(subviews: Subviews) -> Cache { Cache() }
    func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = Cache() }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let native = subviews[0].sizeThatFits(proposal)
        var traits = TWSizingTraits(subviews[0])
        if packet != nil || traits.intrinsicSource == nil {
            traits.intrinsicSource = TWResolvedTextIntrinsicSource(packet: packet)
        }
        if !traits.projectsIntrinsicWidth {
            let minimum: CGFloat
            if let cached = cache.minimum {
                minimum = cached
            } else {
                let floor =
                    proposal == ProposedViewSize(width: 0, height: nil)
                    ? native.width : subviews[0].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width
                minimum =
                    packet.map { value in
                        value.provenance == .automatic && floor > 0
                            ? floor : max(floor, measureMinimum(value, child: subviews[0], height: nil))
                    } ?? floor
                cache.minimum = minimum
            }
            traits.intrinsicMinimum = minimum > 0 ? minimum : nil
            traits.intrinsicEnvelopeMinimum = minimum > 0 ? minimum : nil
            traits.intrinsicContentMinimum = minimum > 0 ? minimum : nil
        }
        context.inherit(traits)
        return native
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
    }
    func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing { subviews[0].spacing }
    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout Cache
    ) -> CGFloat? {
        if let packet {
            if guide == twTextSourceStart { return 0 }
            if guide == twTextSourceProposal { return subviews[0].dimensions(in: proposal).width }
            if guide == twAuthoredTextSourceOffer { return packet.provenance == .authored ? proposal.width : nil }
            if guide == twTextSourceMinimum || (guide == twAuthoredTextSourceMinimum && packet.provenance == .authored)
            {
                if packet.provenance == .automatic,
                    subviews[0].sizeThatFits(ProposedViewSize(width: 0, height: proposal.height)).width > 0
                {
                    return nil
                }
                return measureMinimum(packet, child: subviews[0], height: proposal.height)
            }
        }
        return subviews[0].dimensions(in: proposal)[explicit: guide]
    }
    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout Cache
    ) -> CGFloat? {
        subviews[0].dimensions(in: proposal)[explicit: guide]
    }
}
private final class TWTextIntrinsicOwner: ObservableObject {
    let context = TWPreferredSizeContext()
}
private struct TWTextIntrinsicLeaf: View {
    let content: Subview
    let packet: TWTextIntrinsicPacket?
    let sharedContext: TWPreferredSizeContext
    let single: Bool
    let nativePaddingWidth: CGFloat
    @StateObject private var owner = TWTextIntrinsicOwner()
    var body: some View {
        let context = content.containerValues.twNativeSizingContext ?? (single ? sharedContext : owner.context)
        TWTextIntrinsicLayout(packet: packet, context: context, nativePaddingWidth: nativePaddingWidth) { content }
            .twPublishingDisplay(content.containerValues.twDisplayNone)
            .layoutValue(key: TWTextIntrinsicMetricsKey.self, value: packet)
            .layoutValue(key: TWFractionContextKey.self, value: context)
            .layoutValue(key: TWTextIntrinsicContextKey.self, value: context)
            .containerValue(\.twNativeSizingContext, context)
    }
}
@MainActor func twTextIntrinsicContent<Content: View>(
    _ content: Content, metrics: TWTextIntrinsicMetrics?,
    context: TWPreferredSizeContext, automatic: Bool = false, nativePaddingWidth: CGFloat = 0
) -> some View {
    let packet = metrics.map { TWTextIntrinsicPacket(metrics: $0, provenance: automatic ? .automatic : .authored) }
    return Group(subviews: content) { subviews in
        ForEach(subviews) { child in
            TWTextIntrinsicLeaf(
                content: child, packet: packet, sharedContext: context, single: subviews.count == 1,
                nativePaddingWidth: nativePaddingWidth)
        }
    }
}

private struct TWTextIntrinsicModifier: ViewModifier {
    @Environment(\.self) private var environment
    @StateObject private var owner = TWTextIntrinsicOwner()
    let source: AttributedString
    let wrapping: TW.TextIntrinsicWrap
    let hyphens: TW.TextIntrinsicHyphens
    let active: Bool
    let nativePaddingWidth: CGFloat
    func resolvedMetrics(in environment: EnvironmentValues) -> TWTextIntrinsicMetrics? {
        active
            ? twTextIntrinsicMetrics(
                twTextIntrinsicAttributedString(source, environment: environment),
                locale: environment.locale, wrapping: wrapping, hyphens: hyphens) : nil
    }
    func body(content: Content) -> some View {
        let metrics = resolvedMetrics(in: environment)
        twTextIntrinsicContent(
            content, metrics: metrics, context: owner.context, nativePaddingWidth: nativePaddingWidth)
    }
}
extension View {
    /// Supplies displayed text contributions to Tailwind layout parents without changing native measurement.
    /// Keep fonts in the attributed source or outside this modifier, as with fontFeatures.
    /// This does not rewrite characters or text wrapping.
    public func textIntrinsic(
        _ source: AttributedString, wrapping: TW.TextIntrinsicWrap = .normal,
        hyphens: TW.TextIntrinsicHyphens = .manual, _ active: Bool = true
    ) -> some View {
        let inset = (self as? any TWTextIntrinsicPaddingSource)?.twIntrinsicNativePaddingWidth ?? 0
        return TWTextIntrinsicView(
            content: self,
            intrinsic: TWTextIntrinsicModifier(
                source: source, wrapping: wrapping,
                hyphens: hyphens, active: active, nativePaddingWidth: inset)
        ).twAdmittingElementScope()
    }
    /// Uses the source-aware minimum-content width of the original native view.
    public func wMin(
        _ source: AttributedString, wrapping: TW.TextIntrinsicWrap = .normal,
        hyphens: TW.TextIntrinsicHyphens = .manual, _ active: Bool = true
    ) -> some View {
        TWPreferredSize(
            content: self,
            options: TWSizeOptions(
                width: active
                    ? .minContent(TWTextIntrinsicWidth(source: source, wrapping: wrapping, hyphens: hyphens)) : nil),
            admitElementScope: true)
    }
}

extension TWTextIntrinsicView: TWElementDeclarationSource {
    var twHasElementScope: Bool { (content as? any TWElementDeclarationSource)?.twHasElementScope == true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        if usesOwnedSource {
            copy.laterElementRecords += records
        } else {
            copy.content = twElementAppending(content, records)
        }
        return copy
    }
}
