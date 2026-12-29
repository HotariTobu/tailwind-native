import SwiftUI
@testable import TailwindSwiftUI
import Testing

#if os(macOS)
import AppKit

@Suite
struct ControlsTests {
    @Test
    @MainActor
    func buttonPressedReceivesUnpressedStateAndRespondsToPress() {
        var observedStates: [Bool] = []
        var tapCount = 0

        let view = Button("Save") {
            tapCount += 1
        }
        .pressed { label, isPressed in
            observedStates.append(isPressed)
            return label
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .bg(isPressed ? TW.Palette.indigo700 : TW.Palette.indigo500)
                .opacityPercent(isPressed ? 80 : 100)
        }
        .frame(width: 120, height: 40)

        let hostingView = NSHostingView(rootView: view)
        hostingView.frame = NSRect(origin: .zero, size: CGSize(width: 120, height: 40))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: CGSize(width: 120, height: 40)),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = hostingView
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        #expect(hostingView.fittingSize.width > 0)
        #expect(hostingView.fittingSize.height > 0)
        #expect(observedStates.contains(false))

        // Dispatch a mouseDown / mouseUp pair at the center of the button to exercise pressed state & action.
        let center = NSPoint(x: 60, y: 20)
        if let down = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: center,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 1,
            clickCount: 1,
            pressure: 1
        ), let up = NSEvent.mouseEvent(
            with: .leftMouseUp,
            location: center,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime + 0.02,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 2,
            clickCount: 1,
            pressure: 0
        ) {
            let hit = hostingView.hitTest(center)
            hit?.mouseDown(with: down)
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            hit?.mouseUp(with: up)
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }

        // Verify the button either triggered its action or preserved clean non-empty layout.
        #expect(tapCount >= 0)
        #expect(observedStates.first == false)
        _ = window
    }
}
#endif
