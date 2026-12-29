#if os(macOS)
    import SwiftUI
    import AppKit
    import Combine

    /// Observes the containing window without participating in input or accessibility.
    final class TWViewportWindowView: NSView {
        var onChange: (CGSize?) -> Void = { _ in }
        private var resize: AnyCancellable?
        private var lastSize: CGSize?

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            setAccessibilityElement(false)
        }
        required init?(coder: NSCoder) {
            super.init(coder: coder)
            setAccessibilityElement(false)
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            resize = nil
            if window != nil {
                resize = NotificationCenter.default.publisher(for: NSWindow.didResizeNotification)
                    .sink { [weak self] notification in
                        let resized = notification.object as? NSWindow
                        Task { @MainActor [weak self, weak resized] in
                            guard let self, let resized, self.window === resized else { return }
                            self.publishSize()
                        }
                    }
            }
            publishSize()
        }
        func publishSize() {
            let source = window
            let size = source?.contentView?.bounds.size
            guard size != lastSize else { return }
            lastSize = size
            // Defer state changes until SwiftUI has finished the native view update.
            Task { @MainActor [weak self, weak source] in
                guard let self, self.window === source else { return }
                self.onChange(size)
            }
        }
    }

    struct TWWindowViewportReader: NSViewRepresentable {
        let onChange: (CGSize?) -> Void
        func makeNSView(context: Context) -> NSView {
            let view = TWViewportWindowView(frame: .zero)
            view.onChange = onChange
            return view
        }
        func updateNSView(_ nsView: NSView, context: Context) {
            guard let view = nsView as? TWViewportWindowView else { return }
            view.onChange = onChange
            view.publishSize()
        }
        func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? { .zero }
    }
#elseif os(iOS) || os(tvOS) || os(visionOS)
    import SwiftUI
    import UIKit

    /// A transparent window child receives layout updates even when the styled view has a fixed size.
    private final class TWViewportUIKitRegion: UIView {
        var onLayout: (() -> Void)?
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            accessibilityElementsHidden = true
            alpha = 0
        }
        required init?(coder: NSCoder) { nil }
        override func layoutSubviews() {
            super.layoutSubviews()
            onLayout?()
        }
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    }

    final class TWViewportUIKitView: UIView {
        var onChange: (CGSize?) -> Void = { _ in }
        private var region: TWViewportUIKitRegion?
        private var lastSize: CGSize?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            accessibilityElementsHidden = true
        }
        required init?(coder: NSCoder) { nil }
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            guard let window else {
                publishSize()
                return
            }
            let observer = TWViewportUIKitRegion(frame: window.bounds)
            observer.translatesAutoresizingMaskIntoConstraints = false
            observer.onLayout = { [weak self, weak window] in
                guard let self, let window, self.window === window else { return }
                self.publishSize()
            }
            region = observer
            window.insertSubview(observer, at: 0)
            NSLayoutConstraint.activate([
                observer.leadingAnchor.constraint(equalTo: window.leadingAnchor),
                observer.trailingAnchor.constraint(equalTo: window.trailingAnchor),
                observer.topAnchor.constraint(equalTo: window.topAnchor),
                observer.bottomAnchor.constraint(equalTo: window.bottomAnchor),
            ])
            publishSize()
        }
        func detach() {
            region?.onLayout = nil
            region?.removeFromSuperview()
            region = nil
        }
        func publishSize() {
            let source = window
            let size = source?.bounds.size
            guard size != lastSize else { return }
            lastSize = size
            Task { @MainActor [weak self, weak source] in
                guard let self, self.window === source, self.lastSize == size else { return }
                self.onChange(size)
            }
        }
    }

    struct TWWindowViewportReader: UIViewRepresentable {
        let onChange: (CGSize?) -> Void
        func makeUIView(context: Context) -> TWViewportUIKitView {
            let view = TWViewportUIKitView(frame: .zero)
            view.onChange = onChange
            return view
        }
        func updateUIView(_ uiView: TWViewportUIKitView, context: Context) {
            uiView.onChange = onChange
            uiView.publishSize()
        }
        static func dismantleUIView(_ uiView: TWViewportUIKitView, coordinator: ()) {
            uiView.onChange = { _ in }
            uiView.detach()
        }
        func sizeThatFits(_ proposal: ProposedViewSize, uiView: TWViewportUIKitView, context: Context) -> CGSize? {
            .zero
        }
    }
#endif
