import SwiftUI

#if os(macOS)
    import AppKit

    @MainActor
    func hostAndMeasure<V: View>(
        _ view: V,
        size: CGSize,
        settleTicks: Int = 4,
        tickInterval: TimeInterval = 0.02
    ) -> NSHostingView<V> {
        let hostingView = NSHostingView(rootView: view)
        hostingView.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = hostingView
        hostingView.layoutSubtreeIfNeeded()
        for _ in 0..<settleTicks {
            RunLoop.main.run(until: Date().addingTimeInterval(tickInterval))
            hostingView.layoutSubtreeIfNeeded()
        }
        return hostingView
    }
#endif
