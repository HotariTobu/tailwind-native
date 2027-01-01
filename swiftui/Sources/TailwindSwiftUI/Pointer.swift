import SwiftUI

extension TW {
    public enum Cursor: Sendable, CaseIterable {
        case `default`, pointer, text, verticalText, crosshair, grab, grabbing
        case zoomIn, zoomOut, colResize, rowResize, none
        case contextMenu, alias, copy, noDrop, notAllowed
        case nResize, eResize, sResize, wResize, neResize, nwResize, seResize, swResize
        case ewResize, nsResize, neswResize, nwseResize
    }
}

#if os(macOS)
    import AppKit

    extension TW.Cursor {
        @MainActor fileprivate func native(rtl: Bool) -> PointerStyle? {
            switch self {
            case .default: .default
            case .pointer: .link
            case .text: .horizontalText
            case .verticalText: .verticalText
            case .crosshair: .rectSelection
            case .grab: .grabIdle
            case .grabbing: .grabActive
            case .zoomIn: .zoomIn
            case .zoomOut: .zoomOut
            case .colResize: .columnResize
            case .rowResize: .rowResize
            case .contextMenu, .alias, .copy, .noDrop, .notAllowed: nil
            case .nResize: .frameResize(position: .top, directions: .outward)
            case .eResize: .frameResize(position: (rtl ? .leading : .trailing), directions: .outward)
            case .sResize: .frameResize(position: .bottom, directions: .outward)
            case .wResize: .frameResize(position: (rtl ? .trailing : .leading), directions: .outward)
            case .neResize: .frameResize(position: (rtl ? .topLeading : .topTrailing), directions: .outward)
            case .nwResize: .frameResize(position: (rtl ? .topTrailing : .topLeading), directions: .outward)
            case .seResize: .frameResize(position: (rtl ? .bottomLeading : .bottomTrailing), directions: .outward)
            case .swResize: .frameResize(position: (rtl ? .bottomTrailing : .bottomLeading), directions: .outward)
            case .ewResize: .frameResize(position: (rtl ? .leading : .trailing), directions: .all)
            case .nsResize: .frameResize(position: .top, directions: .all)
            case .neswResize: .frameResize(position: (rtl ? .topLeading : .topTrailing), directions: .all)
            case .nwseResize: .frameResize(position: (rtl ? .topTrailing : .topLeading), directions: .all)
            case .none: nil
            }
        }
        @MainActor fileprivate var appKitCursor: NSCursor? {
            switch self {
            case .contextMenu: .contextualMenu
            case .alias: .dragLink
            case .copy: .dragCopy
            case .noDrop, .notAllowed: .operationNotAllowed
            default: nil
            }
        }
    }

    final class TWCursorRegionView: NSView {
        private static weak var active: TWCursorRegionView?
        private var area: NSTrackingArea?
        private var inside = false
        var nativeCursor: NSCursor? {
            didSet {
                guard nativeCursor !== oldValue else { return }
                if (nativeCursor == nil) != (oldValue == nil) { updateTrackingAreas() }
                if inside && Self.active === self && NSCursor.current == oldValue { nativeCursor?.set() }
            }
        }
        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            clipsToBounds = true
            setAccessibilityElement(false)
        }
        required init?(coder: NSCoder) {
            super.init(coder: coder)
            clipsToBounds = true
            setAccessibilityElement(false)
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func updateTrackingAreas() {
            if let area {
                removeTrackingArea(area)
                self.area = nil
            }
            if nativeCursor != nil {
                let area = NSTrackingArea(
                    rect: .zero,
                    options: [.cursorUpdate, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
                addTrackingArea(area)
                self.area = area
            } else {
                inside = false
                if Self.active === self { Self.active = nil }
            }
            super.updateTrackingAreas()
        }
        override func mouseEntered(with event: NSEvent) { inside = true }
        override func mouseExited(with event: NSEvent) {
            inside = false
            if Self.active === self { Self.active = nil }
        }
        override func cursorUpdate(with event: NSEvent) {
            if let nativeCursor {
                inside = true
                Self.active = self
                nativeCursor.set()
            } else {
                super.cursorUpdate(with: event)
            }
        }
    }

    private struct TWCursorRegion: NSViewRepresentable {
        let cursor: NSCursor?
        func makeNSView(context: Context) -> TWCursorRegionView { TWCursorRegionView(frame: .zero) }
        func updateNSView(_ view: TWCursorRegionView, context: Context) { view.nativeCursor = cursor }
        func sizeThatFits(_ proposal: ProposedViewSize, nsView: TWCursorRegionView, context: Context) -> CGSize? {
            proposal.replacingUnspecifiedDimensions(by: .zero)
        }
    }

    private struct TWCursorModifier: ViewModifier {
        @Environment(\.layoutDirection) private var direction
        let style: TW.Cursor
        func body(content: Content) -> some View {
            content.pointerStyle(style.native(rtl: direction == .rightToLeft))
                .pointerVisibility(style == .none ? .hidden : .visible)
                .overlay {
                    if let cursor = style.appKitCursor {
                        TWCursorRegion(cursor: cursor).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
        }
    }

    extension View {
        /// Uses system pointer styles and native cursor tracking without replacing controls.
        public func cursor(_ style: TW.Cursor) -> some View {
            modifier(TWCursorModifier(style: style))
        }
    }
#else
    extension View {
        /// No-op on platforms without desktop pointer cursors.
        public func cursor(_ style: TW.Cursor) -> some View { self }
    }
#endif
