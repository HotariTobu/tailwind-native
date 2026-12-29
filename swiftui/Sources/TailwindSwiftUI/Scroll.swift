import SwiftUI

extension TW {
    public enum SnapAlign: Sendable, CaseIterable { case start, center, end }
    public enum SnapStrictness: Sendable, CaseIterable { case mandatory, proximity }

    public static func scrollPadding(
        _ value: Double = 0, x: Double? = nil, y: Double? = nil,
        top: Double? = nil, end: Double? = nil,
        bottom: Double? = nil, start: Double? = nil
    ) -> EdgeInsets {
        EdgeInsets(
            top: spacing(top ?? y ?? value), leading: spacing(start ?? x ?? value),
            bottom: spacing(bottom ?? y ?? value), trailing: spacing(end ?? x ?? value))
    }

    /// Signed outsets of a target's snap area; this does not add layout spacing.
    public static func scrollMargin(
        _ value: Double = 0, x: Double? = nil, y: Double? = nil,
        top: Double? = nil, end: Double? = nil,
        bottom: Double? = nil, start: Double? = nil
    ) -> EdgeInsets {
        EdgeInsets(
            top: signedSpacing(top ?? y ?? value), leading: signedSpacing(start ?? x ?? value),
            bottom: signedSpacing(bottom ?? y ?? value), trailing: signedSpacing(end ?? x ?? value))
    }

    /// Pass explicit target measurements to the native scrollTargetBehavior modifier.
    public static func snap(
        _ alignment: SnapAlign = .start, enabled: Bool = true, padding: EdgeInsets = EdgeInsets(), targets: SnapTargets,
        strictness: SnapStrictness = .mandatory
    ) -> AnyScrollTargetBehavior {
        precondition(
            [padding.top, padding.leading, padding.bottom, padding.trailing].allSatisfy { $0.isFinite && $0 >= 0 },
            "Snap padding must be finite and nonnegative")
        guard enabled else { return AnyScrollTargetBehavior(TWUnsnappedScroll()) }
        let fallback = AnyScrollTargetBehavior(
            ViewAlignedScrollTargetBehavior(limitBehavior: .never, anchor: .topLeading))
        let snapped = AnyScrollTargetBehavior(
            TWMeasuredSnap(targets: targets, alignment: alignment, padding: padding, fallback: fallback))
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
        let source = CGPoint(
            x: natural.rect.minX + sourceAnchor.x * (natural.rect.width - context.containerSize.width),
            y: natural.rect.minY + sourceAnchor.y * (natural.rect.height - context.containerSize.height))
        let candidate = CGPoint(
            x: target.rect.minX + snapAnchor.x * (target.rect.width - context.containerSize.width),
            y: target.rect.minY + snapAnchor.y * (target.rect.height - context.containerSize.height))
        let x =
            context.axes.contains(.horizontal)
            ? twProximitySnapOffset(proposed: source.x, candidate: candidate.x, viewport: context.containerSize.width)
            : source.x
        let y =
            context.axes.contains(.vertical)
            ? twProximitySnapOffset(proposed: source.y, candidate: candidate.y, viewport: context.containerSize.height)
            : source.y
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

extension View {
    /// Mark the content stack with snapTargetLayout and each native item with snapTarget.
    public func snap(
        _ alignment: TW.SnapAlign = .start, enabled: Bool = true, padding: EdgeInsets = EdgeInsets(),
        targets: TW.SnapTargets? = nil, strictness: TW.SnapStrictness = .mandatory
    ) -> some View {
        modifier(
            TWSnapModifier(
                alignment: alignment, enabled: enabled, padding: padding, targets: targets, strictness: strictness))
    }
}

private final class TWSnapOwner: ObservableObject {
    let targets = TW.SnapTargets()
    let settlement = TWSnapSettlementRegistration()
}
@MainActor final class TWSnapSettlementRegistration {
    let id = UUID()
    private var isActive = false
    private var phase = ScrollPhase.idle
    private weak var targets: TW.SnapTargets?
    private var idleAction: (@MainActor @Sendable () -> Void)?
    isolated deinit { targets?.deactivateSettlement(id) }

    func appear(in targets: TW.SnapTargets, action: (@MainActor @Sendable () -> Void)?) {
        guard !isActive else { return }
        self.targets = targets
        idleAction = action
        isActive = true
        targets.activateSettlement(self)
    }
    func updateTargets(in targets: TW.SnapTargets, action: (@MainActor @Sendable () -> Void)?) {
        idleAction = action
        if self.targets !== targets {
            self.targets?.deactivateSettlement(id)
            self.targets = targets
            if isActive { targets.activateSettlement(self) }
        } else {
            publishCachedAction(to: targets)
        }
    }
    func configure(in expected: TW.SnapTargets, action: (@MainActor @Sendable () -> Void)?) {
        guard targets === expected else { return }
        idleAction = action
        publishCachedAction(to: expected)
    }
    func updatePhase(_ phase: ScrollPhase) {
        self.phase = phase
        if let targets { publishCachedAction(to: targets) }
    }
    func scrollOffsetChanged() { if isActive { targets?.scrollOffsetChanged() } }
    func disappear(from expected: TW.SnapTargets) {
        guard isActive, targets === expected else { return }
        isActive = false
        targets?.deactivateSettlement(id)
        targets = nil
        idleAction = nil
    }
    func publishCachedAction(to targets: TW.SnapTargets) {
        guard isActive, self.targets === targets else { return }
        targets.setSettlement(phase == .idle ? idleAction : nil, owner: id)
    }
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
    @Environment(\.layoutDirection) private var direction
    func body(content: Content) -> some View {
        let resolved = targets ?? owner.targets
        let rtl = direction == .rightToLeft
        let alignment = alignment
        let padding = padding
        let strictness = strictness
        let configuration = TWSnapConfiguration(
            alignment: alignment, enabled: enabled, padding: padding, strictness: strictness, rtl: rtl)
        let action: (@MainActor @Sendable () -> Void)?
        if configuration.enabled {
            action = { [weak resolved] in
                resolved?.settle(alignment: alignment, padding: padding, strictness: strictness, rtl: rtl)
            }
        } else {
            action = nil
        }
        return content.environment(\.twSnapTargets, resolved)
            .scrollTargetBehavior(
                TW.snap(alignment, enabled: enabled, padding: padding, targets: resolved, strictness: strictness)
            )
            .onScrollPhaseChange { _, newPhase in
                owner.settlement.updatePhase(newPhase)
            }
            .onAppear { owner.settlement.appear(in: resolved, action: action) }
            .onChange(of: configuration) { owner.settlement.configure(in: resolved, action: action) }
            .onChange(of: ObjectIdentifier(resolved)) { owner.settlement.updateTargets(in: resolved, action: action) }
            .onScrollGeometryChange(for: CGPoint.self, of: { $0.contentOffset }) { _, _ in
                owner.settlement.scrollOffsetChanged()
            }
            .onDisappear { owner.settlement.disappear(from: resolved) }
    }
}
