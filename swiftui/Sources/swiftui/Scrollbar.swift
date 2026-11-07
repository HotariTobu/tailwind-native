#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
import ObjectiveC
import SwiftUI
#if os(macOS)
import AppKit
private typealias TWNativeScrollbarTone = NSScroller.KnobStyle
private typealias TWNativeScrollbarReader = NSViewRepresentable
#else
import UIKit
private typealias TWNativeScrollbarTone = UIScrollView.IndicatorStyle
private typealias TWNativeScrollbarReader = UIViewRepresentable
#endif

public extension TW {
    enum ScrollbarTone: Sendable {
        case automatic, light, dark

        fileprivate var native: TWNativeScrollbarTone {
            switch self {
            case .automatic: .default
            #if os(macOS)
            case .light: .light
            case .dark: .dark
            #else
            case .light: .white
            case .dark: .black
            #endif
            }
        }
    }
}

public extension View {
    #if os(macOS)
    /// Use the smaller native scrollers on the selected axes of this scroll view.
    func scrollbarThin(_ active: Bool = true, axes: Axis.Set = [.horizontal, .vertical]) -> some View {
        modifier(TWScrollbarAppearanceModifier(thinAxes: active ? axes : [], tone: nil))
    }
    #endif

    /// Set the tone of this scroll view's native overlay scrollers. Pass nil to restore the caller's tone.
    func scrollbarTone(_ tone: TW.ScrollbarTone?) -> some View {
        modifier(TWScrollbarAppearanceModifier(thinAxes: [], tone: tone))
    }
}

private struct TWScrollbarAppearanceModifier: ViewModifier {
    let thinAxes: Axis.Set
    let tone: TW.ScrollbarTone?
    @StateObject private var owner = TWScrollbarAppearanceOwner()

    func body(content: Content) -> some View {
        content.background(TWScrollbarAppearanceReader(owner: owner, front: false, thinAxes: thinAxes, tone: tone))
            .overlay(TWScrollbarAppearanceReader(owner: owner, front: true, thinAxes: thinAxes, tone: tone))
    }
}

@MainActor private var twScrollbarAppearanceKey: UInt8 = 0

@MainActor
private struct TWScrollbarSetting<Target: AnyObject, Value: Equatable> {
    private weak var target: Target?
    private var previous: Value?
    private var installed: Value?

    mutating func apply(_ desired: Value?, to target: Target?, at key: ReferenceWritableKeyPath<Target, Value>) -> Bool {
        var changed = false
        if self.target !== target || desired == nil {
            if let old = self.target, let previous, old[keyPath: key] == installed, old[keyPath: key] != previous {
                old[keyPath: key] = previous
                changed = true
            }
            self.target = nil
            previous = nil
            installed = nil
        }
        guard let target, let desired else { return changed }
        self.target = target
        let current = target[keyPath: key]
        if current != installed { previous = current }
        installed = desired
        if current != desired {
            target[keyPath: key] = desired
            changed = true
        }
        return changed
    }
}

@MainActor
private final class TWScrollbarAppearanceEntry {
    weak var owner: TWScrollbarAppearanceOwner?
    init(_ owner: TWScrollbarAppearanceOwner) { self.owner = owner }
}

@MainActor
private final class TWScrollbarAppearanceCoordinator {
    weak var scroll: TWNativeScrollScopeScrollView?
    private var owners: [ObjectIdentifier: TWScrollbarAppearanceEntry] = [:]
    #if os(macOS)
    private var vertical = TWScrollbarSetting<NSScroller, NSControl.ControlSize>()
    private var horizontal = TWScrollbarSetting<NSScroller, NSControl.ControlSize>()
    #endif
    private var tone = TWScrollbarSetting<TWNativeScrollScopeScrollView, TWNativeScrollbarTone>()
    private var scheduled = false

    init(_ scroll: TWNativeScrollScopeScrollView) { self.scroll = scroll }

    func update(_ owner: TWScrollbarAppearanceOwner) {
        owners[ObjectIdentifier(owner)] = TWScrollbarAppearanceEntry(owner)
        schedule()
    }

    func remove(_ id: ObjectIdentifier) {
        owners.removeValue(forKey: id)
        schedule()
    }

    private func schedule() {
        guard !scheduled else { return }
        scheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            scheduled = false
            apply()
        }
    }

    private func apply() {
        guard let scroll else { return }
        owners = owners.filter { $0.value.owner != nil }
        let active = owners.values.compactMap { entry -> (owner: TWScrollbarAppearanceOwner, path: [Int])? in
            guard let owner = entry.owner, owner.scopedScrollView() === scroll,
                  let path = twNativeScrollMarkerPath(owner.back) else { return nil }
            return (owner, path)
        }.sorted { $0.path.lexicographicallyPrecedes($1.path) }
        let desiredTone = active.lazy.compactMap { $0.owner.tone?.native }.first
        #if os(macOS)
        let axes = active.reduce(into: Axis.Set()) { $0.formUnion($1.owner.thinAxes) }
        let resizedVertical = vertical.apply(axes.contains(.vertical) ? .small : nil, to: scroll.verticalScroller, at: \.controlSize)
        let resizedHorizontal = horizontal.apply(axes.contains(.horizontal) ? .small : nil, to: scroll.horizontalScroller, at: \.controlSize)
        _ = tone.apply(desiredTone, to: scroll, at: \.scrollerKnobStyle)
        if resizedVertical || resizedHorizontal { scroll.tile() }
        #else
        _ = tone.apply(desiredTone, to: scroll, at: \.indicatorStyle)
        #endif
        if owners.isEmpty, objc_getAssociatedObject(scroll, &twScrollbarAppearanceKey) as? TWScrollbarAppearanceCoordinator === self {
            objc_setAssociatedObject(scroll, &twScrollbarAppearanceKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
}

@MainActor
private final class TWScrollbarAppearanceOwner: ObservableObject {
    weak var back: TWScrollbarAppearanceMarker?
    weak var front: TWScrollbarAppearanceMarker?
    private weak var coordinator: TWScrollbarAppearanceCoordinator?
    var thinAxes: Axis.Set = []
    var tone: TW.ScrollbarTone?
    private var scheduled = false

    isolated deinit { coordinator?.remove(ObjectIdentifier(self)) }

    func scopedScrollView() -> TWNativeScrollScopeScrollView? { twScopedNativeScrollView(back: back, front: front) }

    func detach(_ marker: TWScrollbarAppearanceMarker) {
        if back === marker { back = nil }
        if front === marker { front = nil }
        schedule()
    }

    func schedule() {
        guard !scheduled else { return }
        scheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            scheduled = false
            refresh()
        }
    }

    private func refresh() {
        let target = thinAxes.isEmpty && tone == nil ? nil : scopedScrollView()
        if coordinator?.scroll !== target {
            coordinator?.remove(ObjectIdentifier(self))
            coordinator = nil
        }
        guard let target else { return }
        let existing = objc_getAssociatedObject(target, &twScrollbarAppearanceKey) as? TWScrollbarAppearanceCoordinator
        let shared = existing ?? TWScrollbarAppearanceCoordinator(target)
        if existing == nil {
            objc_setAssociatedObject(target, &twScrollbarAppearanceKey, shared, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        coordinator = shared
        shared.update(self)
    }
}

private final class TWScrollbarAppearanceMarker: TWNativeScrollScopeView {
    weak var owner: TWScrollbarAppearanceOwner?
    #if os(macOS)
    override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview(); owner?.schedule() }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); owner?.schedule() }
    override func layout() { super.layout(); owner?.schedule() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }
    #else
    override func didMoveToSuperview() { super.didMoveToSuperview(); owner?.schedule() }
    override func didMoveToWindow() { super.didMoveToWindow(); owner?.schedule() }
    override func layoutSubviews() { super.layoutSubviews(); owner?.schedule() }
    #endif
}

private struct TWScrollbarAppearanceReader: TWNativeScrollbarReader {
    let owner: TWScrollbarAppearanceOwner
    let front: Bool
    let thinAxes: Axis.Set
    let tone: TW.ScrollbarTone?

    private func makeMarker() -> TWScrollbarAppearanceMarker {
        let marker = TWScrollbarAppearanceMarker()
        #if !os(macOS)
        marker.isUserInteractionEnabled = false
        marker.accessibilityElementsHidden = true
        #endif
        marker.owner = owner
        if front { owner.front = marker } else { owner.back = marker }
        return marker
    }

    private func updateOwner() {
        owner.thinAxes = thinAxes
        owner.tone = tone
        owner.schedule()
    }

    private static func dismantle(_ marker: TWScrollbarAppearanceMarker) {
        marker.owner?.detach(marker)
        marker.owner = nil
    }

    #if os(macOS)
    func makeNSView(context: Context) -> TWScrollbarAppearanceMarker { makeMarker() }
    func updateNSView(_ marker: TWScrollbarAppearanceMarker, context: Context) { updateOwner() }
    static func dismantleNSView(_ marker: TWScrollbarAppearanceMarker, coordinator: ()) { dismantle(marker) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: TWScrollbarAppearanceMarker, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }
    #else
    func makeUIView(context: Context) -> TWScrollbarAppearanceMarker { makeMarker() }
    func updateUIView(_ marker: TWScrollbarAppearanceMarker, context: Context) { updateOwner() }
    static func dismantleUIView(_ marker: TWScrollbarAppearanceMarker, coordinator: ()) { dismantle(marker) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: TWScrollbarAppearanceMarker, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }
    #endif
}
#endif
