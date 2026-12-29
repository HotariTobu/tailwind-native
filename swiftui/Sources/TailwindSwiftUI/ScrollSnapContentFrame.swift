import SwiftUI

#if os(macOS)
    import AppKit

    private final class TWSnapContentView: NSView, TWSnapViewportReader {
        var onChange: ((CGPoint?, (any TWSnapViewportReader)?) -> Void)?
        private var scheduled = false
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func isAccessibilityElement() -> Bool { false }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            schedule()
        }
        override func setFrameOrigin(_ newOrigin: NSPoint) {
            super.setFrameOrigin(newOrigin)
            schedule()
        }
        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            schedule()
        }
        override func layout() {
            super.layout()
            schedule()
        }
        func schedule() {
            guard !scheduled else { return }
            scheduled = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                scheduled = false
                publish()
            }
        }
        private var scrollView: NSScrollView? {
            var ancestor = superview
            while let view = ancestor {
                if let scroll = view as? NSScrollView { return scroll }
                ancestor = view.superview
            }
            return nil
        }
        func snapViewport(rtl: Bool) -> TWSnapViewport? {
            guard let scroll = scrollView, let document = scroll.documentView else { return nil }
            let bounds = scroll.contentView.bounds
            return TWSnapViewport(
                offset: CGPoint(
                    x: rtl ? document.bounds.width - bounds.maxX : bounds.minX,
                    y: document.isFlipped ? bounds.minY : document.bounds.height - bounds.maxY),
                container: bounds.size, content: document.bounds.size, scale: window?.backingScaleFactor ?? 1)
        }
        func scrollSnap(to offset: CGPoint, rtl: Bool) {
            guard let scroll = scrollView, let document = scroll.documentView else { return }
            let size = scroll.contentView.bounds.size
            scroll.contentView.scroll(
                to: CGPoint(
                    x: rtl ? document.bounds.width - size.width - offset.x : offset.x,
                    y: document.isFlipped ? offset.y : document.bounds.height - size.height - offset.y))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        func publish() {
            var ancestor = superview
            while let view = ancestor {
                if let scroll = view as? NSScrollView, let document = scroll.documentView {
                    let rect = convert(bounds, to: document)
                    let y = document.isFlipped ? rect.minY - document.bounds.minY : document.bounds.maxY - rect.maxY
                    onChange?(CGPoint(x: rect.minX - document.bounds.minX, y: y), self)
                    return
                }
                ancestor = view.superview
            }
            onChange?(nil, nil)
        }
    }
    struct TWSnapContentFrameReader: NSViewRepresentable {
        var trigger = CGRect.null
        let onChange: (CGPoint?, (any TWSnapViewportReader)?) -> Void
        func makeNSView(context: Context) -> NSView {
            let view = TWSnapContentView()
            view.alphaValue = 0
            view.onChange = onChange
            return view
        }
        func updateNSView(_ nsView: NSView, context: Context) {
            guard let view = nsView as? TWSnapContentView else { return }
            view.onChange = onChange
            view.schedule()
        }
        static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
            guard let view = nsView as? TWSnapContentView else { return }
            view.onChange?(nil, nil)
            view.onChange = nil
        }
        func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
            proposal.replacingUnspecifiedDimensions(by: .zero)
        }
    }
#elseif os(iOS) || os(tvOS) || os(visionOS)
    import UIKit

    private final class TWSnapContentView: UIView, TWSnapViewportReader {
        var onChange: ((CGPoint?, (any TWSnapViewportReader)?) -> Void)?
        private var scheduled = false
        override var frame: CGRect { didSet { schedule() } }
        override var bounds: CGRect { didSet { schedule() } }
        override var center: CGPoint { didSet { schedule() } }
        override var transform: CGAffineTransform { didSet { schedule() } }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            schedule()
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            schedule()
        }
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
        func schedule() {
            guard !scheduled else { return }
            scheduled = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                scheduled = false
                publish()
            }
        }
        private var scrollView: UIScrollView? {
            var ancestor = superview
            while let view = ancestor {
                if let scroll = view as? UIScrollView { return scroll }
                ancestor = view.superview
            }
            return nil
        }
        func snapViewport(rtl: Bool) -> TWSnapViewport? {
            guard let scroll = scrollView else { return nil }
            return TWSnapViewport(
                offset: CGPoint(
                    x: rtl
                        ? scroll.contentSize.width - scroll.bounds.width - scroll.contentOffset.x
                        : scroll.contentOffset.x,
                    y: scroll.contentOffset.y), container: scroll.bounds.size, content: scroll.contentSize,
                scale: window?.screen.scale ?? 1)
        }
        func scrollSnap(to offset: CGPoint, rtl: Bool) {
            guard let scroll = scrollView else { return }
            scroll.setContentOffset(
                CGPoint(
                    x: rtl ? scroll.contentSize.width - scroll.bounds.width - offset.x : offset.x,
                    y: offset.y), animated: false)
        }
        func publish() {
            var ancestor = superview
            while let view = ancestor {
                if let scroll = view as? UIScrollView {
                    onChange?(convert(bounds, to: scroll).origin, self)
                    return
                }
                ancestor = view.superview
            }
            onChange?(nil, nil)
        }
    }
    struct TWSnapContentFrameReader: UIViewRepresentable {
        var trigger = CGRect.null
        let onChange: (CGPoint?, (any TWSnapViewportReader)?) -> Void
        func makeUIView(context: Context) -> UIView {
            let view = TWSnapContentView()
            view.alpha = 0
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            view.accessibilityElementsHidden = true
            view.onChange = onChange
            return view
        }
        func updateUIView(_ uiView: UIView, context: Context) {
            guard let view = uiView as? TWSnapContentView else { return }
            view.onChange = onChange
            view.schedule()
        }
        static func dismantleUIView(_ uiView: UIView, coordinator: ()) {
            guard let view = uiView as? TWSnapContentView else { return }
            view.onChange?(nil, nil)
            view.onChange = nil
        }
        func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIView, context: Context) -> CGSize? {
            proposal.replacingUnspecifiedDimensions(by: .zero)
        }
    }
#else
    struct TWSnapContentFrameReader: View {
        var trigger = CGRect.null
        let onChange: (CGPoint?, (any TWSnapViewportReader)?) -> Void
        var body: some View { EmptyView() }
    }
#endif
