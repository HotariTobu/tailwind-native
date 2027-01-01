import SwiftUI

extension TW {
    public enum OverscrollBehavior: Sendable { case auto, contain, none }
}

#if os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
    import ObjectiveC

    extension View {
        public func overscroll(
            _ behavior: TW.OverscrollBehavior, active: Bool = true, axes: Axis.Set = [.horizontal, .vertical]
        ) -> some View {
            modifier(TWOverscrollModifier(behavior: behavior, active: active, axes: axes))
        }
        public func overscrollX(_ behavior: TW.OverscrollBehavior, active: Bool = true) -> some View {
            overscroll(behavior, active: active, axes: .horizontal)
        }
        public func overscrollY(_ behavior: TW.OverscrollBehavior, active: Bool = true) -> some View {
            overscroll(behavior, active: active, axes: .vertical)
        }
        public func overscrollAuto(_ active: Bool = true, axes: Axis.Set = [.horizontal, .vertical]) -> some View {
            overscroll(.auto, active: active, axes: axes)
        }
        public func overscrollContain(_ active: Bool = true, axes: Axis.Set = [.horizontal, .vertical]) -> some View {
            overscroll(.contain, active: active, axes: axes)
        }
        public func overscrollNone(_ active: Bool = true, axes: Axis.Set = [.horizontal, .vertical]) -> some View {
            overscroll(.none, active: active, axes: axes)
        }
    }

    private struct TWOverscrollModifier: ViewModifier {
        let behavior: TW.OverscrollBehavior
        let active: Bool
        let axes: Axis.Set
        @StateObject private var owner = TWOverscrollOwner()
        func body(content: Content) -> some View {
            let behavior = active && !axes.isEmpty ? self.behavior : nil
            content.background(TWOverscrollMarkerReader(owner: owner, front: false, behavior: behavior, axes: axes))
                .overlay(TWOverscrollMarkerReader(owner: owner, front: true, behavior: behavior, axes: axes))
        }
    }

    @MainActor private var twOverscrollCoordinatorKey: UInt8 = 0

    private struct TWOverscrollSetting {
        private var previous: Bool?
        private var installed: Bool?

        mutating func resolve(current: Bool, desired: Bool?) -> Bool {
            if let desired {
                if installed != current { previous = current }
                installed = desired
                return desired
            }
            let restored = installed == current ? previous ?? current : current
            previous = nil
            installed = nil
            return restored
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
        private var horizontalTransfer = TWOverscrollSetting()
        private var verticalTransfer = TWOverscrollSetting()
        private var horizontalBounce = TWOverscrollSetting()
        private var verticalBounce = TWOverscrollSetting()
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
            let styles = entries.values.compactMap {
                entry -> (behavior: TW.OverscrollBehavior, axes: Axis.Set, path: [Int])? in
                guard let owner = entry.owner, let behavior = owner.behavior,
                    owner.scopedScrollView() === scroll, let path = owner.backPath()
                else { return nil }
                return (behavior, owner.axes, path)
            }.sorted { $0.path.lexicographicallyPrecedes($1.path) }
            let horizontal = styles.first { $0.axes.contains(.horizontal) }?.behavior
            let vertical = styles.first { $0.axes.contains(.vertical) }?.behavior
            Self.apply(
                \UIScrollView.transfersHorizontalScrollingToParent, on: scroll,
                setting: &horizontalTransfer, desired: horizontal.map { $0 == .auto })
            Self.apply(
                \UIScrollView.transfersVerticalScrollingToParent, on: scroll,
                setting: &verticalTransfer, desired: vertical.map { $0 == .auto })
            Self.apply(
                \UIScrollView.bouncesHorizontally, on: scroll,
                setting: &horizontalBounce, desired: horizontal == TW.OverscrollBehavior.none ? false : nil)
            Self.apply(
                \UIScrollView.bouncesVertically, on: scroll,
                setting: &verticalBounce, desired: vertical == TW.OverscrollBehavior.none ? false : nil)
            if entries.isEmpty,
                objc_getAssociatedObject(scroll, &twOverscrollCoordinatorKey) as? TWOverscrollCoordinator === self
            {
                objc_setAssociatedObject(scroll, &twOverscrollCoordinatorKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            }
        }
        private static func apply(
            _ key: ReferenceWritableKeyPath<UIScrollView, Bool>, on scroll: UIScrollView,
            setting: inout TWOverscrollSetting, desired: Bool?
        ) {
            let current = scroll[keyPath: key]
            let resolved = setting.resolve(current: current, desired: desired)
            if resolved != current { scroll[keyPath: key] = resolved }
        }
    }

    @MainActor private final class TWOverscrollOwner: NSObject, ObservableObject {
        weak var back: TWOverscrollMarker?
        weak var front: TWOverscrollMarker?
        weak var coordinator: TWOverscrollCoordinator?
        var behavior: TW.OverscrollBehavior?
        var axes: Axis.Set = []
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
            if existing == nil {
                objc_setAssociatedObject(
                    target, &twOverscrollCoordinatorKey, shared, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            }
            coordinator = shared
            shared.update(self)
        }
        func backPath() -> [Int]? { twNativeScrollMarkerPath(back) }
        func scopedScrollView() -> UIScrollView? { twScopedNativeScrollView(back: back, front: front) }

    }

    private final class TWOverscrollMarker: UIView {
        weak var owner: TWOverscrollOwner?
        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            owner?.schedule()
        }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            owner?.schedule()
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            owner?.schedule()
        }
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    }

    private struct TWOverscrollMarkerReader: UIViewRepresentable {
        let owner: TWOverscrollOwner
        let front: Bool
        let behavior: TW.OverscrollBehavior?
        let axes: Axis.Set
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
            owner.axes = axes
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
#else
    extension View {
        /// No-op on platforms without UIKit scroll-view overscroll policies.
        public func overscroll(
            _ behavior: TW.OverscrollBehavior, active: Bool = true, axes: Axis.Set = [.horizontal, .vertical]
        ) -> some View {
            self
        }
        /// No-op on platforms without UIKit scroll-view overscroll policies.
        public func overscrollX(_ behavior: TW.OverscrollBehavior, active: Bool = true) -> some View {
            self
        }
        /// No-op on platforms without UIKit scroll-view overscroll policies.
        public func overscrollY(_ behavior: TW.OverscrollBehavior, active: Bool = true) -> some View {
            self
        }
        /// No-op on platforms without UIKit scroll-view overscroll policies.
        public func overscrollAuto(_ active: Bool = true, axes: Axis.Set = [.horizontal, .vertical]) -> some View {
            self
        }
        /// No-op on platforms without UIKit scroll-view overscroll policies.
        public func overscrollContain(_ active: Bool = true, axes: Axis.Set = [.horizontal, .vertical]) -> some View {
            self
        }
        /// No-op on platforms without UIKit scroll-view overscroll policies.
        public func overscrollNone(_ active: Bool = true, axes: Axis.Set = [.horizontal, .vertical]) -> some View {
            self
        }
    }
#endif
