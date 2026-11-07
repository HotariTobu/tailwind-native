import SwiftUI

public extension TW {
    /// An explicit reveal request for an existing native scroll view's target.
    @MainActor final class BringIntoViewRequester {
        private weak var target: (any TWScrollMarginTarget)?
        private var focusActive = false
        private var focusPending = false
        private var focusGeneration = UUID()
        private var focusTask: Task<Void, Never>?
        private var readFocus: (@MainActor () -> Bool)?
        public init() {}
        isolated deinit { focusTask?.cancel() }
        public func bringIntoView() { target?.bringIntoView() }
        fileprivate func attach(_ target: any TWScrollMarginTarget) {
            if self.target !== target {
                invalidateFocusTask()
                self.target = target
                if focusActive { focusPending = true }
            }
            scheduleFocusReveal()
        }
        fileprivate func updateFocusReader(_ read: @escaping @MainActor () -> Bool) { readFocus = read }
        fileprivate func focusChanged(_ focused: Bool) {
            guard focusActive != focused else { return }
            invalidateFocusTask()
            focusActive = focused
            focusPending = focused
            scheduleFocusReveal()
        }
        fileprivate func endFocusAssociation() {
            invalidateFocusTask()
            focusActive = false; focusPending = false; readFocus = nil
        }
        fileprivate func targetDidMove(_ target: any TWScrollMarginTarget) {
            guard self.target === target else { return }
            if !target.isMounted {
                invalidateFocusTask()
                focusPending = focusActive
            } else { scheduleFocusReveal() }
        }
        private func invalidateFocusTask() {
            focusGeneration = UUID()
            focusTask?.cancel(); focusTask = nil
        }
        private func scheduleFocusReveal() {
            guard focusActive, focusPending, focusTask == nil, let target, target.isMounted else { return }
            let generation = focusGeneration
            // Leave the current representable/window-update call stack before changing native geometry.
            focusTask = Task { @MainActor [weak self, weak target] in
                guard let self, self.focusGeneration == generation else { return }
                self.focusTask = nil
                guard !Task.isCancelled, let target, self.target === target, target.isMounted,
                      self.focusActive, self.focusPending else { return }
                guard self.readFocus?() == true else {
                    self.focusActive = false; self.focusPending = false
                    return
                }
                self.focusPending = false
                target.bringIntoView()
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

public extension View {
    /// Apply signed reveal outsets without adding layout spacing or enabling snapping.
    func scrollMargin(_ margin: EdgeInsets, requester: TW.BringIntoViewRequester) -> some View {
        modifier(TWScrollMarginDirection(margin: margin, requester: requester))
    }

    /// Reveal this target when the caller's existing focus binding becomes true.
    func scrollMargin(_ margin: EdgeInsets, focused: FocusState<Bool>.Binding) -> some View {
        modifier(TWFocusedScrollMarginModifier(margin: margin, focused: focused.wrappedValue,
            readFocus: { focused.wrappedValue }))
    }

    /// Associate this target with one value of the caller's existing focus binding.
    func scrollMargin<Value: Hashable>(_ margin: EdgeInsets, focused: FocusState<Value?>.Binding, equals value: Value) -> some View {
        modifier(TWFocusedScrollMarginModifier(margin: margin, focused: focused.wrappedValue == value,
            readFocus: { focused.wrappedValue == value }))
    }
}

private struct TWFocusedScrollMarginModifier: ViewModifier {
    let margin: EdgeInsets
    let focused: Bool
    let readFocus: @MainActor () -> Bool
    @State private var requester = TW.BringIntoViewRequester()
    func body(content: Content) -> some View {
        // Refresh only a plain reader cache; no publication, scrolling or task launch occurs in body.
        let _ = requester.updateFocusReader(readFocus)
        content.scrollMargin(margin, requester: requester)
            .onAppear { requester.updateFocusReader(readFocus); requester.focusChanged(focused) }
            .onChange(of: focused) { requester.updateFocusReader(readFocus); requester.focusChanged(focused) }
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

@MainActor fileprivate protocol TWScrollMarginTarget: AnyObject {
    var isMounted: Bool { get }
    func bringIntoView()
}

#if os(macOS)
import AppKit

private final class TWScrollMarginView: NSView, TWScrollMarginTarget {
    var margin = EdgeInsets()
    var rtl = false
    weak var requester: TW.BringIntoViewRequester?
    var isMounted: Bool { window != nil }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); requester?.targetDidMove(self) }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }
    func bringIntoView() {
        guard window != nil else { return }
        var ancestor = superview
        while let view = ancestor {
            if let scroll = view as? NSScrollView, let document = scroll.documentView {
                let outsets = document.isFlipped ? margin : EdgeInsets(top: margin.bottom,
                    leading: margin.leading, bottom: margin.top, trailing: margin.trailing)
                document.scrollToVisible(twSnapArea(convert(bounds, to: document), margin: outsets, rtl: rtl))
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
        view.margin = margin; view.rtl = rtl; view.requester = requester; requester.attach(view)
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
    override func didMoveToWindow() { super.didMoveToWindow(); requester?.targetDidMove(self) }
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    func bringIntoView() {
        guard window != nil else { return }
        var ancestor = superview
        while let view = ancestor {
            if let scroll = view as? UIScrollView {
                scroll.scrollRectToVisible(twSnapArea(convert(bounds, to: scroll), margin: margin, rtl: rtl), animated: false)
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
        let view = TWScrollMarginView(); view.isAccessibilityElement = false; view.backgroundColor = .clear
        return view
    }
    func updateUIView(_ view: TWScrollMarginView, context: Context) {
        if view.requester !== requester { view.requester?.detach(view) }
        view.margin = margin; view.rtl = rtl; view.requester = requester; requester.attach(view)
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
