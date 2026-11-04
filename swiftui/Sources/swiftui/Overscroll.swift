import SwiftUI

#if os(iOS) || os(tvOS) || os(visionOS)
import UIKit
import ObjectiveC

private enum TWOverscrollBehavior { case auto, contain, none }

public extension View {
    func overscrollAuto(_ active: Bool = true) -> some View { modifier(TWOverscrollModifier(behavior: .auto, active: active)) }
    func overscrollContain(_ active: Bool = true) -> some View { modifier(TWOverscrollModifier(behavior: .contain, active: active)) }
    func overscrollNone(_ active: Bool = true) -> some View { modifier(TWOverscrollModifier(behavior: .none, active: active)) }
}

private struct TWOverscrollModifier: ViewModifier {
    let behavior: TWOverscrollBehavior
    let active: Bool
    @StateObject private var owner = TWOverscrollOwner()
    func body(content: Content) -> some View {
        content.background(TWOverscrollMarkerReader(owner: owner, front: false, behavior: active ? behavior : nil))
            .overlay(TWOverscrollMarkerReader(owner: owner, front: true, behavior: active ? behavior : nil))
    }
}

@MainActor private var twOverscrollCoordinatorKey: UInt8 = 0

@MainActor private struct TWOverscrollState {
    var horizontalTransfer: Bool
    var verticalTransfer: Bool
    var horizontalBounce: Bool
    var verticalBounce: Bool
    init(_ scroll: UIScrollView) {
        horizontalTransfer = scroll.transfersHorizontalScrollingToParent
        verticalTransfer = scroll.transfersVerticalScrollingToParent
        horizontalBounce = scroll.bouncesHorizontally
        verticalBounce = scroll.bouncesVertically
    }
    func apply(to scroll: UIScrollView) {
        if scroll.transfersHorizontalScrollingToParent != horizontalTransfer { scroll.transfersHorizontalScrollingToParent = horizontalTransfer }
        if scroll.transfersVerticalScrollingToParent != verticalTransfer { scroll.transfersVerticalScrollingToParent = verticalTransfer }
        if scroll.bouncesHorizontally != horizontalBounce { scroll.bouncesHorizontally = horizontalBounce }
        if scroll.bouncesVertically != verticalBounce { scroll.bouncesVertically = verticalBounce }
    }
    mutating func inheritExternal(_ current: Self, installed: Self) {
        if current.horizontalTransfer != installed.horizontalTransfer { horizontalTransfer = current.horizontalTransfer }
        if current.verticalTransfer != installed.verticalTransfer { verticalTransfer = current.verticalTransfer }
        if current.horizontalBounce != installed.horizontalBounce { horizontalBounce = current.horizontalBounce }
        if current.verticalBounce != installed.verticalBounce { verticalBounce = current.verticalBounce }
    }
    func restoring(_ baseline: Self, installed: Self, bounces: Bool) -> Self {
        var result = self
        if horizontalTransfer == installed.horizontalTransfer { result.horizontalTransfer = baseline.horizontalTransfer }
        if verticalTransfer == installed.verticalTransfer { result.verticalTransfer = baseline.verticalTransfer }
        if bounces && horizontalBounce == installed.horizontalBounce { result.horizontalBounce = baseline.horizontalBounce }
        if bounces && verticalBounce == installed.verticalBounce { result.verticalBounce = baseline.verticalBounce }
        return result
    }
}

@MainActor private final class TWOverscrollEntry {
    weak var owner: TWOverscrollOwner?
    init(_ owner: TWOverscrollOwner) { self.owner = owner }
}

/// All modifiers targeting one native scroller share its preceding native configuration.
@MainActor private final class TWOverscrollCoordinator {
    weak var scroll: UIScrollView?
    private var entries: [ObjectIdentifier: TWOverscrollEntry] = [:]
    private var baseline: TWOverscrollState?
    private var installed: TWOverscrollState?
    private var ownsBounces = false
    init(_ scroll: UIScrollView) { self.scroll = scroll }
    func update(_ owner: TWOverscrollOwner) {
        entries[ObjectIdentifier(owner)] = TWOverscrollEntry(owner)
        apply()
    }
    func remove(_ identity: ObjectIdentifier) {
        entries[identity] = nil
        apply()
    }
    private func apply() {
        guard let scroll else { return }
        entries = entries.filter { $0.value.owner != nil }
        let styles = entries.values.compactMap { entry -> (TWOverscrollBehavior, [Int])? in
            guard let owner = entry.owner, let behavior = owner.behavior,
                  owner.scopedScrollView() === scroll, let path = owner.backPath() else { return nil }
            return (behavior, path)
        }
        guard let style = styles.min(by: { $0.1.lexicographicallyPrecedes($1.1) }) else {
            if let baseline, let installed { TWOverscrollState(scroll).restoring(baseline, installed: installed, bounces: ownsBounces).apply(to: scroll) }
            baseline = nil; installed = nil; ownsBounces = false
            if entries.isEmpty, objc_getAssociatedObject(scroll, &twOverscrollCoordinatorKey) as? TWOverscrollCoordinator === self {
                objc_setAssociatedObject(scroll, &twOverscrollCoordinatorKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            }
            return
        }
        let current = TWOverscrollState(scroll)
        var saved = baseline ?? current
        if let installed { saved.inheritExternal(current, installed: installed) }
        var desired = current
        desired.horizontalTransfer = style.0 == .auto
        desired.verticalTransfer = style.0 == .auto
        if style.0 == .none {
            if !ownsBounces {
                saved.horizontalBounce = current.horizontalBounce
                saved.verticalBounce = current.verticalBounce
            }
            desired.horizontalBounce = false; desired.verticalBounce = false
        } else if ownsBounces, let installed {
            let restored = current.restoring(saved, installed: installed, bounces: true)
            desired.horizontalBounce = restored.horizontalBounce
            desired.verticalBounce = restored.verticalBounce
        }
        baseline = saved
        ownsBounces = style.0 == .none
        desired.apply(to: scroll)
        installed = desired
    }
}

@MainActor private final class TWOverscrollOwner: NSObject, ObservableObject {
    weak var back: TWOverscrollMarker?
    weak var front: TWOverscrollMarker?
    weak var coordinator: TWOverscrollCoordinator?
    var behavior: TWOverscrollBehavior?
    private var scheduled = false
    isolated deinit { coordinator?.remove(ObjectIdentifier(self)) }

    func schedule() {
        guard !scheduled else { return }
        scheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            scheduled = false
            refresh()
        }
    }
    func detach(_ view: TWOverscrollMarker) {
        if back === view { back = nil }
        if front === view { front = nil }
        refresh()
    }
    private func refresh() {
        let target = behavior == nil ? nil : scopedScrollView()
        if coordinator?.scroll !== target {
            coordinator?.remove(ObjectIdentifier(self))
            coordinator = nil
        }
        guard let target else { return }
        let existing = objc_getAssociatedObject(target, &twOverscrollCoordinatorKey) as? TWOverscrollCoordinator
        let shared = existing ?? TWOverscrollCoordinator(target)
        if existing == nil { objc_setAssociatedObject(target, &twOverscrollCoordinatorKey, shared, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
        coordinator = shared
        shared.update(self)
    }
    func backPath() -> [Int]? {
        guard let back, let window = back.window else { return nil }
        var path: [Int] = []
        var current: UIView = back
        while current !== window {
            guard let parent = current.superview, let index = parent.subviews.firstIndex(where: { $0 === current }) else { return nil }
            path.append(index); current = parent
        }
        return path.reversed()
    }
    func scopedScrollView() -> UIScrollView? {
        guard let back, let front, let window = back.window, front.window === window else { return nil }
        var ancestors: Set<ObjectIdentifier> = []
        var current: UIView? = back.superview
        while let view = current { ancestors.insert(ObjectIdentifier(view)); current = view.superview }
        current = front.superview
        while let view = current, !ancestors.contains(ObjectIdentifier(view)) { current = view.superview }
        guard let common = current else { return nil }
        func branch(_ marker: UIView) -> UIView? {
            var view = marker
            while view.superview !== common {
                guard let parent = view.superview else { return nil }
                view = parent
            }
            return view
        }
        guard let before = branch(back), let after = branch(front),
              let start = common.subviews.firstIndex(where: { $0 === before }),
              let end = common.subviews.firstIndex(where: { $0 === after }), start < end else { return nil }
        func topLevelScrolls(_ view: UIView) -> [UIScrollView] {
            if let scroll = view as? UIScrollView { return [scroll] }
            return view.subviews.flatMap(topLevelScrolls)
        }
        let candidates = common.subviews[(start + 1)..<end].flatMap(topLevelScrolls)
        return candidates.count == 1 ? candidates[0] : nil
    }
}

private final class TWOverscrollMarker: UIView {
    weak var owner: TWOverscrollOwner?
    override func didMoveToSuperview() { super.didMoveToSuperview(); owner?.schedule() }
    override func didMoveToWindow() { super.didMoveToWindow(); owner?.schedule() }
    override func layoutSubviews() { super.layoutSubviews(); owner?.schedule() }
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
}

private struct TWOverscrollMarkerReader: UIViewRepresentable {
    let owner: TWOverscrollOwner
    let front: Bool
    let behavior: TWOverscrollBehavior?
    func makeUIView(context: Context) -> TWOverscrollMarker {
        let view = TWOverscrollMarker()
        view.owner = owner
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        if front { owner.front = view } else { owner.back = view }
        return view
    }
    func updateUIView(_ view: TWOverscrollMarker, context: Context) {
        owner.behavior = behavior
        owner.schedule()
    }
    static func dismantleUIView(_ view: TWOverscrollMarker, coordinator: ()) {
        view.owner?.detach(view)
        view.owner = nil
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: TWOverscrollMarker, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }
}
#endif
