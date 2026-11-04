import SwiftUI

public extension TW {
    enum SnapAlign: Sendable, CaseIterable { case start, center, end }
    enum SnapStrictness: Sendable, CaseIterable { case mandatory, proximity }

    static func scrollPadding(_ value: Double = 0, x: Double? = nil, y: Double? = nil,
                              top: Double? = nil, end: Double? = nil,
                              bottom: Double? = nil, start: Double? = nil) -> EdgeInsets {
        EdgeInsets(top: spacing(top ?? y ?? value), leading: spacing(start ?? x ?? value),
            bottom: spacing(bottom ?? y ?? value), trailing: spacing(end ?? x ?? value))
    }

    /// Signed outsets of a target's snap area; this does not add layout spacing.
    static func scrollMargin(_ value: Double = 0, x: Double? = nil, y: Double? = nil,
                             top: Double? = nil, end: Double? = nil,
                             bottom: Double? = nil, start: Double? = nil) -> EdgeInsets {
        EdgeInsets(top: signedSpacing(top ?? y ?? value), leading: signedSpacing(start ?? x ?? value),
            bottom: signedSpacing(bottom ?? y ?? value), trailing: signedSpacing(end ?? x ?? value))
    }

    /// Pass explicit target measurements to the native scrollTargetBehavior modifier.
    static func snap(_ alignment: SnapAlign = .start, enabled: Bool = true, padding: EdgeInsets = EdgeInsets(), targets: SnapTargets,
                     strictness: SnapStrictness = .mandatory) -> AnyScrollTargetBehavior {
        precondition([padding.top, padding.leading, padding.bottom, padding.trailing].allSatisfy { $0.isFinite && $0 >= 0 },
                     "Snap padding must be finite and nonnegative")
        guard enabled else { return AnyScrollTargetBehavior(TWUnsnappedScroll()) }
        let fallback = AnyScrollTargetBehavior(ViewAlignedScrollTargetBehavior(limitBehavior: .never, anchor: .topLeading))
        let snapped = AnyScrollTargetBehavior(TWMeasuredSnap(targets: targets, alignment: alignment, padding: padding, fallback: fallback))
        return strictness == .mandatory ? snapped : AnyScrollTargetBehavior(TWProximitySnap(base: snapped))
    }
}

private struct TWProximitySnap: ScrollTargetBehavior {
    let base: AnyScrollTargetBehavior
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let natural = target
        base.updateTarget(&target, context: context)
        let sourceAnchor = natural.anchor ?? .topLeading
        let snapAnchor = target.anchor ?? .topLeading
        let source = CGPoint(x: natural.rect.minX + sourceAnchor.x * (natural.rect.width - context.containerSize.width),
            y: natural.rect.minY + sourceAnchor.y * (natural.rect.height - context.containerSize.height))
        let candidate = CGPoint(x: target.rect.minX + snapAnchor.x * (target.rect.width - context.containerSize.width),
            y: target.rect.minY + snapAnchor.y * (target.rect.height - context.containerSize.height))
        let x = context.axes.contains(.horizontal)
            ? twProximitySnapOffset(proposed: source.x, candidate: candidate.x, viewport: context.containerSize.width) : source.x
        let y = context.axes.contains(.vertical)
            ? twProximitySnapOffset(proposed: source.y, candidate: candidate.y, viewport: context.containerSize.height) : source.y
        target.rect = CGRect(origin: CGPoint(x: x, y: y), size: context.containerSize)
        target.anchor = .topLeading
    }
    func properties(context: PropertiesContext) -> Properties { base.properties(context: context) }
}

func twProximitySnapOffset(proposed: CGFloat, candidate: CGFloat, viewport: CGFloat) -> CGFloat {
    abs(candidate - proposed) <= max(0, viewport) / 3 ? candidate : proposed
}

private struct TWUnsnappedScroll: ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {}
}

public extension View {
    /// Mark the content stack with snapTargetLayout and each native item with snapTarget.
    func snap(_ alignment: TW.SnapAlign = .start, enabled: Bool = true, padding: EdgeInsets = EdgeInsets(),
              targets: TW.SnapTargets? = nil, strictness: TW.SnapStrictness = .mandatory) -> some View {
        modifier(TWSnapModifier(alignment: alignment, enabled: enabled, padding: padding, targets: targets, strictness: strictness))
    }
}

private final class TWSnapOwner: ObservableObject {
    let targets = TW.SnapTargets()
}
private struct TWSnapConfiguration: Equatable {
    let alignment: TW.SnapAlign
    let enabled: Bool
    let padding: EdgeInsets
    let strictness: TW.SnapStrictness
    let rtl: Bool
}

private struct TWSnapModifier: ViewModifier {
    let alignment: TW.SnapAlign
    let enabled: Bool
    let padding: EdgeInsets
    let targets: TW.SnapTargets?
    let strictness: TW.SnapStrictness
    @StateObject private var owner = TWSnapOwner()
    @State private var phase = ScrollPhase.idle
    @Environment(\.layoutDirection) private var direction
    func body(content: Content) -> some View {
        let resolved = targets ?? owner.targets
        let rtl = direction == .rightToLeft
        let alignment = alignment, padding = padding, strictness = strictness
        let configuration = TWSnapConfiguration(alignment: alignment, enabled: enabled, padding: padding, strictness: strictness, rtl: rtl)
        let updateSettlement: (ScrollPhase) -> Void = { phase in
            if phase == .idle, configuration.enabled {
                resolved.setSettlement { [weak resolved] in
                    resolved?.settle(alignment: alignment, padding: padding, strictness: strictness, rtl: rtl)
                }
            } else { resolved.setSettlement(nil) }
        }
        content.environment(\.twSnapTargets, resolved)
            .scrollTargetBehavior(TW.snap(alignment, enabled: enabled, padding: padding, targets: resolved, strictness: strictness))
            .onScrollPhaseChange { _, newPhase in
                phase = newPhase
                updateSettlement(newPhase)
            }
            .onAppear { updateSettlement(phase) }
            .onChange(of: configuration) { updateSettlement(phase) }
            .onChange(of: ObjectIdentifier(resolved)) { updateSettlement(phase) }
            .onScrollGeometryChange(for: CGPoint.self, of: { $0.contentOffset }) { _, _ in
                resolved.scrollOffsetChanged()
            }
            .onDisappear { resolved.setSettlement(nil) }
    }
}
