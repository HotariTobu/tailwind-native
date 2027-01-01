import SwiftUI

private enum TWProjectedTextStart: AlignmentID { static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 } }
private enum TWProjectedTextAvailable: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 }
}
private enum TWProjectedTextMinimum: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 }
}
let twProjectedTextStart = HorizontalAlignment(TWProjectedTextStart.self)
let twProjectedTextAvailable = HorizontalAlignment(TWProjectedTextAvailable.self)
let twProjectedTextMinimum = HorizontalAlignment(TWProjectedTextMinimum.self)
func twIsProjectedTextGuide(_ guide: HorizontalAlignment) -> Bool {
    guide == twProjectedTextStart || guide == twProjectedTextAvailable || guide == twProjectedTextMinimum
}

private enum TWTextContentStart: AlignmentID { static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 } }
private enum TWTextContentMinimum: AlignmentID { static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 } }
let twTextContentStart = HorizontalAlignment(TWTextContentStart.self)
let twTextContentMinimum = HorizontalAlignment(TWTextContentMinimum.self)
func twIsTextContentGuide(_ guide: HorizontalAlignment) -> Bool {
    guide == twTextContentStart || guide == twTextContentMinimum
}

/// Content-size suggestion before the renderer's preferred point/percentage
/// width. Known native frame values project it; owned padding uses typed insets.
func twTextIntrinsicContentMinimum(_ child: LayoutSubview) -> CGFloat? {
    _ = child.sizeThatFits(ProposedViewSize(width: 0, height: nil))
    let traits = TWSizingTraits(child)
    return traits.intrinsicContentMinimum.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
}

/// A contribution query changes no native layout inputs. The source's available
/// width is exposed before its preferred percentage is applied.
func twProjectedTextIntrinsicMinimum(_ child: LayoutSubview) -> CGFloat? {
    let nativeZero = child.sizeThatFits(ProposedViewSize(width: 0, height: nil)).width
    guard TWSizingTraits(child).projectsIntrinsicWidth else { return nil }
    func query(_ width: CGFloat) -> (width: CGFloat, available: CGFloat, minimum: CGFloat)? {
        let d = child.dimensions(in: ProposedViewSize(width: width, height: nil))
        guard let start = d[explicit: twProjectedTextStart],
            let end = d[explicit: twProjectedTextAvailable],
            let minimum = TWSizingTraits(child).intrinsicMinimum
        else { return nil }
        let available = end - start
        guard d.width.isFinite, d.width >= 0, available.isFinite, available >= 0,
            minimum.isFinite, minimum > 0
        else { return nil }
        return (d.width, available, minimum)
    }
    guard nativeZero.isFinite, let zero = query(0) else { return nil }
    if zero.available >= zero.minimum { return zero.width }
    guard let base = query(zero.width), base.width == zero.width,
        base.available == zero.available, base.minimum == zero.minimum
    else { return nil }
    let envelope = base.width - base.available
    let proposal = base.width + (base.minimum - base.available)
    guard envelope >= 0, proposal.isFinite, let next = query(proposal),
        next.minimum == base.minimum, next.available >= next.minimum,
        next.available - base.available == proposal - zero.width
    else { return nil }
    return max(nativeZero, envelope + max(zero.available, next.minimum))
}

private struct TWIntrinsicBudgetBox: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
}
private final class TWNativeFrameIntrinsicOwner: ObservableObject { let context = TWPreferredSizeContext() }

/// Only known native frame/padding values are copied onto the empty measurement
/// box. The original content is rendered once, in its original modifier.
struct TWNativeFrameIntrinsicEnvelope<Content: View, Modifier: ViewModifier>: View {
    let content: Content
    let modifier: Modifier
    var usesAuthoredTextGuide = false
    var body: some View {
        Group(subviews: content.modifier(modifier)) { children in
            ForEach(children) { child in
                TWNativeFrameIntrinsicLeaf(
                    content: child, modifier: modifier, usesAuthoredTextGuide: usesAuthoredTextGuide)
            }
        }
    }
}
private struct TWNativeFrameIntrinsicLeaf<Modifier: ViewModifier>: View {
    let content: Subview
    let modifier: Modifier
    let usesAuthoredTextGuide: Bool
    @StateObject private var owner = TWNativeFrameIntrinsicOwner()
    var body: some View {
        TWNativeFrameIntrinsicLayout(
            context: owner.context, padding: twIsNativePaddingModifier(Modifier.self),
            usesAuthoredTextGuide: usesAuthoredTextGuide
        ) {
            content
            TWIntrinsicBudgetBox { Color.clear }.modifier(modifier).accessibilityHidden(true)
        }
        .layoutValue(key: TWFractionContextKey.self, value: owner.context)
        .layoutValue(key: TWTextIntrinsicContextKey.self, value: owner.context)
        .containerValue(\.twNativeSizingContext, owner.context)
    }
}
private struct TWNativeFrameIntrinsicLayout: Layout {
    let context: TWPreferredSizeContext
    let padding: Bool
    let usesAuthoredTextGuide: Bool
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let native = subviews[0].sizeThatFits(proposal)
        var traits = TWSizingTraits(subviews[0])
        let zero = ProposedViewSize(width: 0, height: nil)
        let floor = subviews[0].sizeThatFits(zero).width
        let inset = padding ? subviews[1].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width : 0
        // An admitted authored Text can retain its guide after the native
        // frame obscures its layout values. Project that requirement through
        // the frame itself, keeping the original native floor as a lower bound.
        let authored =
            usesAuthoredTextGuide ? twAuthoredTextIntrinsicRequirement(subviews[0].dimensions(in: zero)) : nil
        func includingAuthored(_ value: CGFloat?) -> CGFloat? {
            authored.map { max(value ?? 0, $0) } ?? value
        }
        let minimum = includingAuthored(traits.intrinsicEnvelopeMinimum ?? traits.intrinsicMinimum)
        let content = includingAuthored(traits.intrinsicContentMinimum)
        let projected =
            minimum.map { subviews[1].sizeThatFits(ProposedViewSize(width: $0 + inset, height: nil)).width } ?? floor
        let raw =
            content.map { subviews[1].sizeThatFits(ProposedViewSize(width: $0 + inset, height: nil)).width } ?? floor
        traits.projectsIntrinsicWidth = true
        traits.intrinsicMinimum = projected > 0 ? projected : nil
        traits.intrinsicEnvelopeMinimum = projected > 0 ? projected : nil
        traits.intrinsicContentMinimum = raw > 0 ? raw : nil
        context.inherit(traits)
        return native
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
    }
    func spacing(subviews: Subviews, cache: inout ()) -> ViewSpacing { subviews[0].spacing }
    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        guard twIsProjectedTextGuide(guide) || twIsTextContentGuide(guide) else {
            return subviews[0].dimensions(in: proposal)[explicit: guide]
        }
        let original = subviews[0]
        _ = original.dimensions(in: proposal)
        let nativeFloor = original.sizeThatFits(ProposedViewSize(width: 0, height: nil)).width
        let required =
            twIsTextContentGuide(guide) ? context.traits.intrinsicContentMinimum : context.traits.intrinsicMinimum
        let available = max(
            nativeFloor, subviews[1].sizeThatFits(ProposedViewSize(width: proposal.width ?? 0, height: nil)).width)
        guard let required, required.isFinite, required > 0, available.isFinite else { return nil }
        if guide == twProjectedTextStart || guide == twTextContentStart { return 0 }
        if guide == twProjectedTextAvailable { return available }
        return required
    }
    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        subviews[0].dimensions(in: proposal)[explicit: guide]
    }
}
