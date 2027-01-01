import SwiftUI

#if os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
    import ObjectiveC

    private enum TWTouchAction { case auto, none }

    extension View {
        /// Keeps the native default touch policy of the single scroll viewport enclosed by this view.
        public func touchAuto(_ active: Bool = true) -> some View {
            modifier(TWTouchActionModifier(action: .auto, active: active))
        }
        /// Suppresses direct-touch viewport pan/pinch while retaining native child gestures and indirect input.
        /// Apply to one complete scroll viewport; this does not set a policy for a descendant hit region.
        public func touchNone(_ active: Bool = true) -> some View {
            modifier(TWTouchActionModifier(action: .none, active: active))
        }
    }

    private struct TWTouchActionModifier: ViewModifier {
        let action: TWTouchAction
        let active: Bool
        @StateObject private var owner = TWTouchActionOwner()
        func body(content: Content) -> some View {
            content.background(TWTouchMarkerReader(owner: owner, front: false, action: active ? action : nil))
                .overlay(TWTouchMarkerReader(owner: owner, front: true, action: active ? action : nil))
        }
    }

    /// Only the original native recognizers' direct-touch admission changes.
    @MainActor final class TWNativeDirectTouchPolicy {
        private struct Snapshot {
            weak var recognizer: UIGestureRecognizer?
            var original: [NSNumber]
            var installed: [NSNumber]
        }
        private var snapshots: [ObjectIdentifier: Snapshot] = [:]
        func applyNone(to scroll: UIScrollView) {
            var recognizers: [UIGestureRecognizer] = [scroll.panGestureRecognizer]
            #if !os(tvOS)
                if let pinch = scroll.pinchGestureRecognizer { recognizers.append(pinch) }
            #endif
            for recognizer in recognizers {
                let identity = ObjectIdentifier(recognizer)
                let current = recognizer.allowedTouchTypes
                var saved =
                    snapshots[identity] ?? Snapshot(recognizer: recognizer, original: current, installed: current)
                if current != saved.installed { saved.original = current }
                let direct = Set([UITouch.TouchType.direct.rawValue, UITouch.TouchType.pencil.rawValue])
                let desired = current.filter { !direct.contains($0.intValue) }
                if current != desired { recognizer.allowedTouchTypes = desired }
                saved.installed = desired
                snapshots[identity] = saved
            }
        }
        func restore() {
            for saved in snapshots.values {
                if let recognizer = saved.recognizer, recognizer.allowedTouchTypes == saved.installed {
                    recognizer.allowedTouchTypes = saved.original
                }
            }
            snapshots.removeAll()
        }
    }

    @MainActor private var twTouchActionCoordinatorKey: UInt8 = 0
    @MainActor private final class TWTouchEntry {
        weak var owner: TWTouchActionOwner?
        init(_ owner: TWTouchActionOwner) { self.owner = owner }
    }
    @MainActor private final class TWTouchActionCoordinator {
        weak var scroll: UIScrollView?
        private var entries: [ObjectIdentifier: TWTouchEntry] = [:]
        private let native = TWNativeDirectTouchPolicy()
        init(_ scroll: UIScrollView) { self.scroll = scroll }
        func update(_ owner: TWTouchActionOwner) {
            entries[ObjectIdentifier(owner)] = TWTouchEntry(owner)
            apply()
        }
        func remove(_ identity: ObjectIdentifier) {
            entries[identity] = nil
            apply()
        }
        private func apply() {
            guard let scroll else { return }
            entries = entries.filter { $0.value.owner != nil }
            let styles = entries.values.compactMap { entry -> (TWTouchAction, [Int])? in
                guard let owner = entry.owner, let action = owner.action,
                    owner.scopedScrollView() === scroll, let path = twNativeScrollMarkerPath(owner.back)
                else { return nil }
                return (action, path)
            }
            if styles.min(by: { $0.1.lexicographicallyPrecedes($1.1) })?.0 == TWTouchAction.none {
                native.applyNone(to: scroll)
            } else {
                native.restore()
            }
            if entries.isEmpty,
                objc_getAssociatedObject(scroll, &twTouchActionCoordinatorKey) as? TWTouchActionCoordinator === self
            {
                objc_setAssociatedObject(scroll, &twTouchActionCoordinatorKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            }
        }
    }

    @MainActor private final class TWTouchActionOwner: NSObject, ObservableObject {
        weak var back: TWTouchMarker?
        weak var front: TWTouchMarker?
        weak var coordinator: TWTouchActionCoordinator?
        var action: TWTouchAction?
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
        func detach(_ marker: TWTouchMarker) {
            if back === marker { back = nil }
            if front === marker { front = nil }
            refresh()
        }
        private func refresh() {
            let target = action == nil ? nil : scopedScrollView()
            if coordinator?.scroll !== target {
                coordinator?.remove(ObjectIdentifier(self))
                coordinator = nil
            }
            guard let target else { return }
            let existing = objc_getAssociatedObject(target, &twTouchActionCoordinatorKey) as? TWTouchActionCoordinator
            let shared = existing ?? TWTouchActionCoordinator(target)
            if existing == nil {
                objc_setAssociatedObject(
                    target, &twTouchActionCoordinatorKey, shared, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            }
            coordinator = shared
            shared.update(self)
        }
        func scopedScrollView() -> UIScrollView? { twScopedNativeScrollView(back: back, front: front) }
    }

    private final class TWTouchMarker: UIView {
        weak var owner: TWTouchActionOwner?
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
    private struct TWTouchMarkerReader: UIViewRepresentable {
        let owner: TWTouchActionOwner
        let front: Bool
        let action: TWTouchAction?
        func makeUIView(context: Context) -> TWTouchMarker {
            let marker = TWTouchMarker()
            marker.owner = owner
            marker.isUserInteractionEnabled = false
            marker.isAccessibilityElement = false
            marker.accessibilityElementsHidden = true
            if front { owner.front = marker } else { owner.back = marker }
            return marker
        }
        func updateUIView(_ marker: TWTouchMarker, context: Context) {
            owner.action = action
            owner.schedule()
        }
        static func dismantleUIView(_ marker: TWTouchMarker, coordinator: ()) {
            marker.owner?.detach(marker)
            marker.owner = nil
        }
        func sizeThatFits(_ proposal: ProposedViewSize, uiView: TWTouchMarker, context: Context) -> CGSize? {
            proposal.replacingUnspecifiedDimensions(by: .zero)
        }
    }
#else
    extension View {
        /// No-op on platforms without UIKit direct-touch scroll policies.
        public func touchAuto(_ active: Bool = true) -> some View { self }
        /// No-op on platforms without UIKit direct-touch scroll policies.
        public func touchNone(_ active: Bool = true) -> some View { self }
    }
#endif
