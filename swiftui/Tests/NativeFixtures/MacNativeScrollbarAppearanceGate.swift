#if os(macOS)
import AppKit
import Darwin
import SwiftUI
import swiftui

@MainActor
private final class ScrollbarGateOracle: NSView {
    static weak var mounted: ScrollbarGateOracle?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            Self.mounted = self
        } else if Self.mounted === self {
            Self.mounted = nil
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }
}

private struct ScrollbarGateMarker: NSViewRepresentable {
    func makeNSView(context: Context) -> ScrollbarGateOracle { ScrollbarGateOracle() }
    func updateNSView(_ view: ScrollbarGateOracle, context: Context) {}
}

private struct ScrollbarGateFailure: Error {
    let description: String
}

@main
private struct MacNativeScrollbarAppearanceGate: App {
    @State private var verticalThin = false
    @State private var bothThin = false
    @State private var tone: TW.ScrollbarTone?
    @State private var outerTone: TW.ScrollbarTone?

    var body: some Scene {
        WindowGroup {
            ScrollView([.horizontal, .vertical]) {
                Rectangle()
                    .fill(.gray)
                    .frame(width: 640, height: 720)
                    .background(ScrollbarGateMarker())
            }
            .scrollIndicators(.visible)
            .scrollbarThin(verticalThin, axes: .vertical)
            .scrollbarThin(bothThin)
            .scrollbarTone(tone)
            .scrollbarTone(outerTone)
            .frame(width: 240, height: 260)
            .task { await run() }
        }
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)
    }

    @MainActor
    private func run() async {
        do {
            NSApp.activate(ignoringOtherApps: true)
            let (scroll, window) = try await nativeScrollView()
            try probe(scroll, window: window)
            try await probeUtilities(scroll, window: window)
            print("PASS native scrollbar appearance")
            fflush(nil)
            exit(EXIT_SUCCESS)
        } catch {
            print("FAIL native scrollbar appearance: \(error)")
            fflush(nil)
            exit(EXIT_FAILURE)
        }
    }

    @MainActor
    private func nativeScrollView() async throws -> (NSScrollView, NSWindow) {
        for _ in 0..<200 {
            if let marker = ScrollbarGateOracle.mounted,
               let scroll = marker.enclosingScrollView,
               let window = marker.window,
               window.isKeyWindow, NSApp.isActive,
               scroll.contentView.documentRect.width > scroll.contentSize.width,
               scroll.contentView.documentRect.height > scroll.contentSize.height,
               scroll.verticalScroller != nil, scroll.horizontalScroller != nil {
                return (scroll, window)
            }
            try await Task.sleep(for: .milliseconds(25))
        }
        let marker = ScrollbarGateOracle.mounted
        let scroll = marker?.enclosingScrollView
        let window = marker?.window
        print("READINESS windows=\(NSApp.windows.count) active=\(NSApp.isActive) marker=\(marker != nil) key=\(window?.isKeyWindow == true) scroll=\(scroll != nil) vertical=\(scroll?.verticalScroller != nil) horizontal=\(scroll?.horizontalScroller != nil) document=\(String(describing: scroll?.contentView.documentRect)) viewport=\(String(describing: scroll?.contentSize))")
        throw ScrollbarGateFailure(description: "Native bidirectional SwiftUI scroll view did not mount")
    }

    @MainActor
    private func probe(_ scroll: NSScrollView, window: NSWindow) throws {
        let initialStyle = scroll.scrollerStyle
        let initialKnobStyle = scroll.scrollerKnobStyle
        defer {
            scroll.scrollerStyle = initialStyle
            scroll.scrollerKnobStyle = initialKnobStyle
        }

        // Exercise both native presentation styles within this fixture's own window.
        for style in [NSScroller.Style.legacy, .overlay] {
            scroll.scrollerStyle = style
            scroll.tile()
            try check(scroll.scrollerStyle == style, "Native scroll view rejected style \(style.rawValue)")
            guard let vertical = scroll.verticalScroller, let horizontal = scroll.horizontalScroller else {
                throw ScrollbarGateFailure(description: "Missing native scrollers")
            }
            let verticalSize = vertical.controlSize
            let horizontalSize = horizontal.controlSize
            let verticalAction = vertical.action
            let horizontalAction = horizontal.action
            let verticalTarget = vertical.target
            let horizontalTarget = horizontal.target
            defer {
                vertical.controlSize = verticalSize
                horizontal.controlSize = horizontalSize
                scroll.scrollerKnobStyle = initialKnobStyle
                scroll.tile()
            }

            func checkOriginalScrollers() throws {
                try check(scroll.verticalScroller === vertical && scroll.horizontalScroller === horizontal,
                          "Appearance changed the native scroller identity")
                try check(scroll.hasVerticalScroller && scroll.hasHorizontalScroller,
                          "Appearance changed native indicator visibility")
                try check(vertical.action == verticalAction && horizontal.action == horizontalAction
                          && vertical.target === verticalTarget && horizontal.target === horizontalTarget,
                          "Appearance changed native scroller action routing")
            }

            vertical.controlSize = .regular
            horizontal.controlSize = .regular
            scroll.tile()
            let regular = NSSize(width: vertical.frame.width, height: horizontal.frame.height)
            if style == .legacy {
                try drag(vertical, in: scroll, window: window)
            } else {
                for tone in [NSScroller.KnobStyle.light, .dark] {
                    scroll.scrollerKnobStyle = tone
                    try check(scroll.scrollerKnobStyle == tone && vertical.knobStyle == tone && horizontal.knobStyle == tone,
                              "Native overlay tone did not propagate")
                    try checkOriginalScrollers()
                }
            }

            vertical.controlSize = .small
            horizontal.controlSize = .small
            scroll.tile()
            try checkOriginalScrollers()
            let small = NSSize(width: vertical.frame.width, height: horizontal.frame.height)
            try check(vertical.controlSize == .small && horizontal.controlSize == .small,
                      "Native scrollers did not accept small control size")
            try check(regular.width > 0 && regular.height > 0 && small.width > 0 && small.height > 0,
                      "Native scrollers have no measurable layout")
            if style == .legacy {
                try drag(vertical, in: scroll, window: window)
            }
            print("NATIVE_SIZE style=\(style.rawValue) regular=\(regular) small=\(small) verticalThin=\(small.width < regular.width) horizontalThin=\(small.height < regular.height)")
        }
    }

    @MainActor
    private func probeUtilities(_ scroll: NSScrollView, window: NSWindow) async throws {
        scroll.scrollerStyle = .legacy
        scroll.tile()
        guard let vertical = scroll.verticalScroller, let horizontal = scroll.horizontalScroller else {
            throw ScrollbarGateFailure(description: "Missing original utility scrollers")
        }
        let verticalAction = vertical.action
        let horizontalAction = horizontal.action
        let verticalTarget = vertical.target
        let horizontalTarget = horizontal.target

        func checkOriginalScrollers() throws {
            try check(ScrollbarGateOracle.mounted?.enclosingScrollView === scroll,
                      "Utilities replaced the caller's native viewport")
            try check(scroll.verticalScroller === vertical && scroll.horizontalScroller === horizontal,
                      "Utilities replaced the original native scrollers")
            try check(vertical.action == verticalAction && horizontal.action == horizontalAction
                      && vertical.target === verticalTarget && horizontal.target === horizontalTarget,
                      "Utilities changed the native scroller actions")
            try check(scroll.hasVerticalScroller && scroll.hasHorizontalScroller,
                      "Appearance utilities changed caller visibility")
        }

        vertical.controlSize = .regular
        horizontal.controlSize = .regular
        scroll.tile()
        let regular = NSSize(width: vertical.frame.width, height: horizontal.frame.height)
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)

        verticalThin = true
        try await ready("vertical thin") { vertical.controlSize == .small }
        try checkOriginalScrollers()
        try check(vertical.frame.width < regular.width && horizontal.frame.height == regular.height,
                  "Vertical thin did not resize only the native vertical scroller")
        try drag(vertical, in: scroll, window: window)
        bothThin = true
        try await ready("both thin") { horizontal.controlSize == .small }
        try check(horizontal.frame.height < regular.height, "Horizontal thin did not resize the original scroller")
        bothThin = false
        try await ready("restore horizontal") { horizontal.controlSize == .regular }
        try check(vertical.controlSize == .small && horizontal.frame.height == regular.height,
                  "Removing one width declaration disturbed the other")

        vertical.controlSize = .mini
        bothThin = true
        try await ready("reapply thin after caller update") {
            vertical.controlSize == .small && horizontal.controlSize == .small
        }
        verticalThin = false
        bothThin = false
        try await ready("restore latest caller sizes") {
            vertical.controlSize == .mini && horizontal.controlSize == .regular
        }
        try checkOriginalScrollers()

        scroll.scrollerStyle = .overlay
        scroll.tile()
        guard let overlayVertical = scroll.verticalScroller, let overlayHorizontal = scroll.horizontalScroller else {
            throw ScrollbarGateFailure(description: "Missing original utility overlay scrollers")
        }
        func checkOriginalOverlayScrollers() throws {
            try check(ScrollbarGateOracle.mounted?.enclosingScrollView === scroll
                      && scroll.verticalScroller === overlayVertical && scroll.horizontalScroller === overlayHorizontal,
                      "Tone changed the original overlay viewport or its scrollers")
            try check(scroll.hasVerticalScroller && scroll.hasHorizontalScroller,
                      "Tone changed the caller's visibility")
        }
        func checkOverlayTone(_ expected: NSScroller.KnobStyle, stage: String) async throws {
            do {
                try await ready(stage) {
                    scroll.scrollerKnobStyle == expected && overlayVertical.knobStyle == expected
                        && overlayHorizontal.knobStyle == expected
                }
            } catch {
                print("NATIVE_TONE style=\(scroll.scrollerStyle.rawValue) scroll=\(scroll.scrollerKnobStyle.rawValue) vertical=\(overlayVertical.knobStyle.rawValue) horizontal=\(overlayHorizontal.knobStyle.rawValue) expected=\(expected.rawValue)")
                throw error
            }
            try checkOriginalOverlayScrollers()
        }
        scroll.scrollerKnobStyle = .dark
        tone = .light
        try await checkOverlayTone(.light, stage: "single overlay tone")
        outerTone = .automatic
        try await checkOverlayTone(.default, stage: "last overlay declaration wins")
        outerTone = nil
        try await checkOverlayTone(.light, stage: "preceding overlay declaration resumes")
        tone = nil
        try await checkOverlayTone(.dark, stage: "restore caller overlay tone")
        print("PASS utilities native vertical/horizontal sizing, overlapping owners, tone and caller restoration")
    }

    @MainActor
    private func ready(_ stage: String, _ predicate: () -> Bool) async throws {
        for _ in 0..<200 {
            if predicate() { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw ScrollbarGateFailure(description: "Native utility stage did not complete: \(stage)")
    }

    @MainActor
    private func drag(_ scroller: NSScroller, in scroll: NSScrollView, window: NSWindow) throws {
        let knob = scroller.rect(for: .knob)
        try check(!knob.isEmpty, "Native scroller has no knob")
        let start = scroller.convert(NSPoint(x: knob.midX, y: knob.midY), to: nil)
        let end = NSPoint(x: start.x, y: start.y - 30)
        try check(scroller.testPart(start) == .knob, "Original control did not hit its native knob")
        try check(scroller.accessibilityRole() == .scrollBar, "Native scroller AX role is absent")
        let before = scroll.contentView.bounds.origin
        guard let oldValue = scroller.accessibilityValue() as? NSNumber else {
            throw ScrollbarGateFailure(description: "Original scroller has no numeric native AX value")
        }

        func event(_ type: NSEvent.EventType, at point: NSPoint, number: Int) throws -> NSEvent {
            guard let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                timestamp: ProcessInfo.processInfo.systemUptime,
                                                windowNumber: window.windowNumber, context: nil,
                                                eventNumber: number, clickCount: 1,
                                                pressure: type == .leftMouseUp ? 0 : 1) else {
                throw ScrollbarGateFailure(description: "Could not make native knob drag event")
            }
            return event
        }
        let down = try event(.leftMouseDown, at: start, number: 1)
        NSApp.postEvent(try event(.leftMouseDragged, at: end, number: 2), atStart: false)
        NSApp.postEvent(try event(.leftMouseUp, at: end, number: 3), atStart: false)
        scroller.mouseDown(with: down)

        let after = scroll.contentView.bounds.origin
        let newValue = scroller.accessibilityValue() as? NSNumber
        try check(before.x == after.x && before.y != after.y, "Native knob drag did not scroll the original viewport")
        try check(scroller.accessibilityRole() == .scrollBar && newValue != nil && newValue != oldValue,
                  "Original scroller AX value did not track its native drag")
        print("NATIVE_DRAG size=\(scroller.controlSize.rawValue) offset=\(before.y)->\(after.y) AX=\(oldValue)->\(String(describing: newValue))")
    }

    private func check(_ condition: Bool, _ failure: String) throws {
        guard condition else { throw ScrollbarGateFailure(description: failure) }
    }
}
#endif
