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
        func detach() {
            onChange = { _ in }
            resize = nil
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
        static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
            guard let view = nsView as? TWViewportWindowView else { return }
            view.detach()
        }
        func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? { .zero }
    }
#elseif os(iOS) || os(tvOS) || os(visionOS)
    import SwiftUI
    import UIKit
    import ObjectiveC

    @MainActor private var twViewportRegionKey: UInt8 = 0

    /// One shared transparent child per window broadcasts layout updates to all viewport readers.
    private final class TWViewportUIKitRegion: UIView {
        private var listeners: [ObjectIdentifier: () -> Void] = [:]

        static func shared(for window: UIWindow) -> TWViewportUIKitRegion {
            if let existing = objc_getAssociatedObject(window, &twViewportRegionKey) as? TWViewportUIKitRegion {
                if existing.superview !== window {
                    existing.attach(to: window)
                }
                return existing
            }
            let region = TWViewportUIKitRegion(frame: window.bounds)
            region.translatesAutoresizingMaskIntoConstraints = false
            region.attach(to: window)
            objc_setAssociatedObject(window, &twViewportRegionKey, region, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return region
        }

        private func attach(to window: UIWindow) {
            window.insertSubview(self, at: 0)
            NSLayoutConstraint.activate([
                leadingAnchor.constraint(equalTo: window.leadingAnchor),
                trailingAnchor.constraint(equalTo: window.trailingAnchor),
                topAnchor.constraint(equalTo: window.topAnchor),
                bottomAnchor.constraint(equalTo: window.bottomAnchor),
            ])
        }

        func addListener(_ id: ObjectIdentifier, _ handler: @escaping () -> Void) {
            listeners[id] = handler
        }

        func removeListener(_ id: ObjectIdentifier, from window: UIWindow?) {
            listeners.removeValue(forKey: id)
            if listeners.isEmpty {
                if let window,
                    objc_getAssociatedObject(window, &twViewportRegionKey) as? TWViewportUIKitRegion === self
                {
                    objc_setAssociatedObject(window, &twViewportRegionKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                }
                removeFromSuperview()
            }
        }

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
            for handler in listeners.values { handler() }
        }
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    }

    final class TWViewportUIKitView: UIView {
        var onChange: (CGSize?) -> Void = { _ in }
        private weak var sharedRegion: TWViewportUIKitRegion?
        private weak var observedWindow: UIWindow?
        private var lastSize: CGSize?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            accessibilityElementsHidden = true
        }
        required init?(coder: NSCoder) { nil }
        isolated deinit { detach() }
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            guard let window else {
                publishSize()
                return
            }
            let region = TWViewportUIKitRegion.shared(for: window)
            region.addListener(ObjectIdentifier(self)) { [weak self, weak window] in
                guard let self, let window, self.window === window else { return }
                self.publishSize()
            }
            sharedRegion = region
            observedWindow = window
            publishSize()
        }
        func detach() {
            sharedRegion?.removeListener(ObjectIdentifier(self), from: observedWindow)
            sharedRegion = nil
            observedWindow = nil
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
