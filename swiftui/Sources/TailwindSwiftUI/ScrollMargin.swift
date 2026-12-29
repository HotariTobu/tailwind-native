import SwiftUI

extension TW {
    /// Associates focus reveals with the phase of one native scroll view.
    @MainActor public final class ScrollMarginFocusScope {
        fileprivate weak var observer: TWScrollMarginPhaseObserver?
        public init() {}
    }

    /// An explicit reveal request for an existing native scroll view's target.
    @MainActor public final class BringIntoViewRequester {
        private weak var target: (any TWScrollMarginTarget)?
        private var focusActive = false
        private var focusPending = false
        private var focusGeneration = UUID()
        private var focusTask: Task<Void, Never>?
        private var readFocus: (@MainActor () -> Bool)?
        private weak var focusScope: ScrollMarginFocusScope?
        public init() {}
        isolated deinit { focusTask?.cancel() }
        public func bringIntoView() { target?.bringIntoView(nearestOnly: false) }
        fileprivate func attach(_ target: any TWScrollMarginTarget) {
            if self.target !== target {
                invalidateFocusTask()
                self.target = target
                if focusActive { focusPending = true }
            }
            scheduleFocusReveal()
        }
        fileprivate func updateFocusReader(_ read: @escaping @MainActor () -> Bool, in scope: ScrollMarginFocusScope) {
            readFocus = read
            focusScope = scope
        }
        fileprivate func focusChanged(_ focused: Bool) {
            guard focusActive != focused else { return }
            invalidateFocusTask()
            focusActive = focused
            focusPending = focused
            scheduleFocusReveal()
        }
        fileprivate func endFocusAssociation() {
            invalidateFocusTask()
            focusActive = false
            focusPending = false
            readFocus = nil
            focusScope = nil
        }
        fileprivate func targetDidMove(_ target: any TWScrollMarginTarget) {
            guard self.target === target else { return }
            if !target.isMounted {
                invalidateFocusTask()
                focusPending = focusActive
            } else {
                scheduleFocusReveal()
            }
        }
        private func invalidateFocusTask() {
            focusGeneration = UUID()
            focusTask?.cancel()
            focusTask = nil
        }
        private func scheduleFocusReveal() {
            guard focusActive, focusPending, focusTask == nil, let target, target.isMounted else { return }
            let generation = focusGeneration
            let scope = focusScope
            // Leave the current representable/window-update call stack before changing native geometry.
            focusTask = Task { @MainActor [weak self, weak target, weak scope] in
                guard let self, self.focusGeneration == generation else { return }
                self.focusTask = nil
                guard !Task.isCancelled, let target, self.target === target, target.isMounted,
                    self.focusActive, self.focusPending
                else { return }
                guard self.readFocus?() == true else {
                    self.focusActive = false
                    self.focusPending = false
                    return
                }
                self.focusPending = false
                // An active scroll owns its destination. Consume this focus request without replaying it at idle.
                guard let scope, self.focusScope === scope, scope.observer?.phase == .idle else { return }
                target.bringIntoView(nearestOnly: true)
            }
        }
        fileprivate func detach(_ target: any TWScrollMarginTarget) {
            guard self.target === target else { return }
            invalidateFocusTask()
            self.target = nil
            focusPending = focusActive
        }
    }
}

extension ScrollView {
    /// Observe the phase of this scroll view. Give each scroll view its own scope.
    @MainActor public func scrollMarginFocusScope(_ scope: TW.ScrollMarginFocusScope) -> some View {
        modifier(TWScrollMarginPhaseModifier(scope: scope))
    }
}

extension View {
    /// Apply signed reveal outsets without adding layout spacing or enabling snapping.
    public func scrollMargin(_ margin: EdgeInsets, requester: TW.BringIntoViewRequester) -> some View {
        modifier(TWScrollMarginDirection(margin: margin, requester: requester))
    }

    /// Reveal this target when the caller's existing focus binding becomes true.
    /// Supply the scope installed on the target's nearest scroll view.
    public func scrollMargin(
        _ margin: EdgeInsets, focused: FocusState<Bool>.Binding, in scope: TW.ScrollMarginFocusScope
    ) -> some View {
        modifier(
            TWFocusedScrollMarginModifier(
                margin: margin, focused: focused.wrappedValue,
                readFocus: { focused.wrappedValue }, scope: scope))
    }

    /// Associate this target with one value of the caller's existing focus binding.
    /// Supply the scope installed on the target's nearest scroll view.
    public func scrollMargin<Value: Hashable>(
        _ margin: EdgeInsets, focused: FocusState<Value?>.Binding, equals value: Value,
        in scope: TW.ScrollMarginFocusScope
    ) -> some View {
        modifier(
            TWFocusedScrollMarginModifier(
                margin: margin, focused: focused.wrappedValue == value,
                readFocus: { focused.wrappedValue == value }, scope: scope))
    }
}

@MainActor private final class TWScrollMarginPhaseObserver {
    var phase = ScrollPhase.idle
    private weak var scope: TW.ScrollMarginFocusScope?

    func attach(to scope: TW.ScrollMarginFocusScope) {
        if self.scope?.observer === self { self.scope?.observer = nil }
        self.scope = scope
        scope.observer = self
    }

    func rebind(to scope: TW.ScrollMarginFocusScope) {
        if self.scope != nil { attach(to: scope) }
    }

    func detach() {
        if scope?.observer === self { scope?.observer = nil }
        scope = nil
        phase = .idle
    }
}

private struct TWScrollMarginPhaseModifier: ViewModifier {
    let scope: TW.ScrollMarginFocusScope
    @State private var observer = TWScrollMarginPhaseObserver()

    func body(content: Content) -> some View {
        content.onScrollPhaseChange { _, phase in observer.phase = phase }
            .onAppear { observer.attach(to: scope) }
            .onChange(of: ObjectIdentifier(scope)) { observer.rebind(to: scope) }
            .onDisappear { observer.detach() }
    }
}

private struct TWFocusedScrollMarginModifier: ViewModifier {
    let margin: EdgeInsets
    let focused: Bool
    let readFocus: @MainActor () -> Bool
    let scope: TW.ScrollMarginFocusScope
    @State private var requester = TW.BringIntoViewRequester()
    func body(content: Content) -> some View {
        // Refresh only a plain reader cache; no publication, scrolling or task launch occurs in body.
        let _ = requester.updateFocusReader(readFocus, in: scope)
        content.scrollMargin(margin, requester: requester)
            .onAppear {
                requester.updateFocusReader(readFocus, in: scope)
                requester.focusChanged(focused)
            }
            .onChange(of: focused) {
                requester.updateFocusReader(readFocus, in: scope)
                requester.focusChanged(focused)
            }
            .onDisappear { requester.endFocusAssociation() }
    }
}

// Read the target's layout direction, independently of its scroll container.
private struct TWScrollMarginDirection: ViewModifier {
    let margin: EdgeInsets
    let requester: TW.BringIntoViewRequester
    @Environment(\.layoutDirection) private var direction
    func body(content: Content) -> some View {
        content.background(TWScrollMarginReader(margin: margin, rtl: direction == .rightToLeft, requester: requester))
    }
}

@MainActor private protocol TWScrollMarginTarget: AnyObject {
    var isMounted: Bool { get }
    func bringIntoView(nearestOnly: Bool)
}

#if os(macOS)
    import AppKit

    private final class TWScrollMarginView: NSView, TWScrollMarginTarget {
        var margin = EdgeInsets()
        var rtl = false
        weak var requester: TW.BringIntoViewRequester?
        var isMounted: Bool { window != nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            requester?.targetDidMove(self)
        }
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func isAccessibilityElement() -> Bool { false }
        func bringIntoView(nearestOnly: Bool) {
            guard window != nil else { return }
            var ancestor = superview
            while let view = ancestor {
                if let scroll = view as? NSScrollView {
                    if let document = scroll.documentView {
                        let outsets =
                            document.isFlipped
                            ? margin
                            : EdgeInsets(
                                top: margin.bottom,
                                leading: margin.leading, bottom: margin.top, trailing: margin.trailing)
                        document.scrollToVisible(twSnapArea(convert(bounds, to: document), margin: outsets, rtl: rtl))
                    }
                    if nearestOnly { return }
                }
                ancestor = view.superview
            }
        }
    }

    private struct TWScrollMarginReader: NSViewRepresentable {
        let margin: EdgeInsets
        let rtl: Bool
        let requester: TW.BringIntoViewRequester
        func makeNSView(context: Context) -> TWScrollMarginView { TWScrollMarginView() }
        func updateNSView(_ view: TWScrollMarginView, context: Context) {
            if view.requester !== requester { view.requester?.detach(view) }
            view.margin = margin
            view.rtl = rtl
            view.requester = requester
            requester.attach(view)
        }
        static func dismantleNSView(_ view: TWScrollMarginView, coordinator: ()) { view.requester?.detach(view) }
    }
#elseif canImport(UIKit)
    import UIKit

    private final class TWScrollMarginView: UIView, TWScrollMarginTarget {
        var margin = EdgeInsets()
        var rtl = false
        weak var requester: TW.BringIntoViewRequester?
        var isMounted: Bool { window != nil }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            requester?.targetDidMove(self)
        }
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
        func bringIntoView(nearestOnly: Bool) {
            guard window != nil else { return }
            var ancestor = superview
            while let view = ancestor {
                if let scroll = view as? UIScrollView {
                    scroll.scrollRectToVisible(
                        twSnapArea(convert(bounds, to: scroll), margin: margin, rtl: rtl), animated: false)
                    if nearestOnly { return }
                }
                ancestor = view.superview
            }
        }
    }

    private struct TWScrollMarginReader: UIViewRepresentable {
        let margin: EdgeInsets
        let rtl: Bool
        let requester: TW.BringIntoViewRequester
        func makeUIView(context: Context) -> TWScrollMarginView {
            let view = TWScrollMarginView()
            view.isAccessibilityElement = false
            view.backgroundColor = .clear
            return view
        }
        func updateUIView(_ view: TWScrollMarginView, context: Context) {
            if view.requester !== requester { view.requester?.detach(view) }
            view.margin = margin
            view.rtl = rtl
            view.requester = requester
            requester.attach(view)
        }
        static func dismantleUIView(_ view: TWScrollMarginView, coordinator: ()) { view.requester?.detach(view) }
    }
#else
    private struct TWScrollMarginReader: View {
        let margin: EdgeInsets
        let rtl: Bool
        let requester: TW.BringIntoViewRequester
        var body: some View { Color.clear }
    }
#endif
