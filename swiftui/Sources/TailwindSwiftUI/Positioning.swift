import SwiftUI

struct TWAbsolutePosition: Equatable, Sendable {
    var top: CGFloat?, right: CGFloat?, bottom: CGFloat?, left: CGFloat?, start: CGFloat?, end: CGFloat?
    func horizontal(rtl: Bool) -> (left: CGFloat?, right: CGFloat?) {
        (rtl ? end ?? left : start ?? left, rtl ? start ?? right : end ?? right)
    }
}
struct TWAbsoluteKey: LayoutValueKey { static let defaultValue: TWAbsolutePosition? = nil }

extension View {
    /// Absolute inset positioning within Tailwind Native Flex and Grid; values use signed spacing units.
    public func absolute(
        top: Double? = nil, right: Double? = nil, bottom: Double? = nil, left: Double? = nil,
        start: Double? = nil, end: Double? = nil, enabled: Bool = true
    ) -> some View {
        let position =
            enabled
            ? TWAbsolutePosition(
                top: top.map(TW.signedSpacing),
                right: right.map(TW.signedSpacing), bottom: bottom.map(TW.signedSpacing),
                left: left.map(TW.signedSpacing),
                start: start.map(TW.signedSpacing), end: end.map(TW.signedSpacing)) : nil
        return TWElementDeclaration(
            content: modifier(TWAbsolute(position: position)),
            own: [.layoutTrait(.absolute(position))])
    }
}
private struct TWAbsolute: ViewModifier {
    @Environment(\.layoutDirection) private var direction
    let position: TWAbsolutePosition?
    func body(content: Content) -> some View {
        let edges = position?.horizontal(rtl: direction == .rightToLeft)
        let fillWidth = edges?.left != nil && edges?.right != nil
        let fillHeight = position?.top != nil && position?.bottom != nil
        content.frame(
            minWidth: fillWidth ? 0 : nil, maxWidth: fillWidth ? .infinity : nil,
            minHeight: fillHeight ? 0 : nil, maxHeight: fillHeight ? .infinity : nil
        )
        .layoutValue(key: TWAbsoluteKey.self, value: position)
    }
}

func twAbsoluteOffset(
    length: CGFloat, size: CGFloat, before: CGFloat?, after: CGFloat?,
    autoBefore: Bool, autoAfter: Bool, reversed: Bool, vertical: Bool = false
) -> CGFloat {
    if let before, let after {
        let free = length - before - after - size
        if autoBefore || autoAfter {
            let leading =
                autoBefore && autoAfter
                ? (vertical || free >= 0 ? free / 2 : (reversed ? free : 0)) : (autoBefore ? free : 0)
            return before + leading
        }
        return reversed && !vertical ? length - after - size : before
    }
    if let before { return before }
    if let after { return length - after - size }
    return reversed && !vertical ? length - size : 0
}

func twPlaceAbsolute(
    _ child: LayoutSubview, position: TWAbsolutePosition, bounds: CGRect, rtl: Bool, autoMargins: Set<TW.Edge>? = nil,
    staticBounds: CGRect? = nil, staticOffset: ((CGSize) -> CGPoint)? = nil
) {
    let contexts = [
        child[TWPreferredWidthKey.self], child[TWPreferredHeightKey.self], child[TWFractionContextKey.self],
    ]
    for context in contexts {
        context?.configure([], width: bounds.width, height: bounds.height)
    }
    let ideal = child.sizeThatFits(.unspecified)
    let traits = TWSizingTraits(child)
    let edges = position.horizontal(rtl: rtl)
    let stretchWidth = !traits.hasWidth && edges.left != nil && edges.right != nil
    let stretchHeight = !traits.hasHeight && position.top != nil && position.bottom != nil
    var allocatedAxes: Axis.Set = []
    if stretchWidth { allocatedAxes.insert(.horizontal) }
    if stretchHeight { allocatedAxes.insert(.vertical) }
    if !allocatedAxes.isEmpty {
        for context in contexts {
            context?.configure(allocatedAxes, width: bounds.width, height: bounds.height)
        }
    }
    let availableWidth = max(0, bounds.width - (edges.left ?? 0) - (edges.right ?? 0))
    let availableHeight = max(0, bounds.height - (position.top ?? 0) - (position.bottom ?? 0))
    func clamped(_ value: CGFloat, _ minimum: CGFloat?, _ maximum: CGFloat?) -> CGFloat {
        max(minimum ?? 0, min(maximum ?? .infinity, value))
    }
    let preferredWidth = traits.widthFraction.map { bounds.width * CGFloat($0) } ?? ideal.width
    let preferredHeight = traits.heightFraction.map { bounds.height * CGFloat($0) } ?? ideal.height
    let intrinsicWidth = stretchWidth ? availableWidth : min(ideal.width, availableWidth)
    let width = clamped(traits.hasWidth ? preferredWidth : intrinsicWidth, traits.minWidth, traits.maxWidth)
    let height: CGFloat? =
        traits.hasHeight
        ? clamped(preferredHeight, traits.minHeight, traits.maxHeight)
        : (position.top != nil && position.bottom != nil
            ? clamped(availableHeight, traits.minHeight, traits.maxHeight) : nil)
    let proposal = ProposedViewSize(width: width, height: height)
    let measured = child.sizeThatFits(proposal)
    let margins = traits.autoMargins ?? autoMargins ?? []
    let x = twAbsoluteOffset(
        length: bounds.width, size: measured.width, before: edges.left, after: edges.right,
        autoBefore: margins.contains(.left) || margins.contains(rtl ? .end : .start),
        autoAfter: margins.contains(.right) || margins.contains(rtl ? .start : .end), reversed: rtl)
    let y = twAbsoluteOffset(
        length: bounds.height, size: measured.height, before: position.top, after: position.bottom,
        autoBefore: margins.contains(.top), autoAfter: margins.contains(.bottom), reversed: false, vertical: true)
    var origin = CGPoint(x: bounds.minX + (rtl ? bounds.width - x - measured.width : x), y: bounds.minY + y)
    if let offset = staticOffset?(measured) {
        let reference = staticBounds ?? bounds
        if edges.left == nil && edges.right == nil { origin.x = reference.minX + offset.x }
        if position.top == nil && position.bottom == nil { origin.y = reference.minY + offset.y }
    }
    child.place(at: origin, anchor: .topLeading, proposal: proposal)
}

extension View {
    /// Controls sibling paint and hit-test order without changing layout or accessibility order.
    public func z(_ value: Int) -> some View { TWElementDeclaration(content: self, own: [.z(value)]) }
    public func zAuto() -> some View { z(0) }
}

extension View {
    /// Adds fixed content to this native viewport's overlay, outside its scrolling content.
    /// Apply to the ScrollView or other viewport, not to a descendant inside its scroll content.
    public func fixed<Fixed: View>(
        top: Double? = nil, right: Double? = nil, bottom: Double? = nil, left: Double? = nil,
        start: Double? = nil, end: Double? = nil,
        @ViewBuilder content: () -> Fixed
    ) -> some View {
        overlay {
            TWFixedViewport(
                position: TWAbsolutePosition(
                    top: top.map(TW.signedSpacing), right: right.map(TW.signedSpacing),
                    bottom: bottom.map(TW.signedSpacing), left: left.map(TW.signedSpacing),
                    start: start.map(TW.signedSpacing), end: end.map(TW.signedSpacing)), fixed: content())
        }
    }
}

private struct TWFixedViewport<Fixed: View>: View {
    @Environment(\.layoutDirection) private var direction
    let position: TWAbsolutePosition
    let fixed: Fixed
    var body: some View {
        TWFixedViewportLayout(position: position, rtl: direction == .rightToLeft) { fixed }
    }
}

private struct TWFixedViewportLayout: Layout {
    let position: TWAbsolutePosition
    let rtl: Bool
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let edges = position.horizontal(rtl: rtl)
        let width = max(0, bounds.width - (edges.left ?? 0) - (edges.right ?? 0))
        let height = max(0, bounds.height - (position.top ?? 0) - (position.bottom ?? 0))
        for child in subviews {
            let measured = child.sizeThatFits(ProposedViewSize(width: width, height: height))
            let x =
                edges.left ?? edges.right.map { bounds.width - $0 - measured.width }
                ?? (rtl ? bounds.width - measured.width : 0)
            let y = position.top ?? position.bottom.map { bounds.height - $0 - measured.height } ?? 0
            child.place(
                at: CGPoint(x: bounds.minX + (rtl ? bounds.width - x - measured.width : x), y: bounds.minY + y),
                anchor: .topLeading, proposal: ProposedViewSize(width: width, height: height))
        }
    }
}
