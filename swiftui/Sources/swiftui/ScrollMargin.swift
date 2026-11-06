import SwiftUI

public extension TW {
    /// An explicit reveal request for an existing native scroll view's target.
    @MainActor final class BringIntoViewRequester {
        private weak var target: (any TWScrollMarginTarget)?
        public init() {}
        public func bringIntoView() { target?.bringIntoView() }
        fileprivate func attach(_ target: any TWScrollMarginTarget) { self.target = target }
        fileprivate func detach(_ target: any TWScrollMarginTarget) {
            if self.target === target { self.target = nil }
        }
    }
}

public extension View {
    /// Apply signed reveal outsets without adding layout spacing or enabling snapping.
    func scrollMargin(_ margin: EdgeInsets, requester: TW.BringIntoViewRequester) -> some View {
        modifier(TWScrollMarginDirection(margin: margin, requester: requester))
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
    func bringIntoView()
}

#if os(macOS)
import AppKit

private final class TWScrollMarginView: NSView, TWScrollMarginTarget {
    var margin = EdgeInsets()
    var rtl = false
    weak var requester: TW.BringIntoViewRequester?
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
