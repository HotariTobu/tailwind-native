import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

extension NativeControlTests {
    @Test func cursorTrackingUsesNativeCursorsWithoutInterceptingInput() throws {
        _ = NSApplication.shared
        let original = NSCursor.current
        defer { original.set() }
        let view = TWCursorRegionView(frame: CGRect(x: 0, y: 0, width: 120, height: 60))
        view.nativeCursor = .dragCopy
        #expect(view.hitTest(CGPoint(x: 20, y: 20)) == nil)
        #expect(!view.isAccessibilityElement())
        let tracking = try #require(view.trackingAreas.first)
        #expect(tracking.options.contains(.cursorUpdate))
        #expect(tracking.options.contains(.inVisibleRect))
        let event = try #require(NSEvent.enterExitEvent(with: .cursorUpdate, location: CGPoint(x: 20, y: 20),
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0,
            context: nil, eventNumber: 1, trackingNumber: 0, userData: nil))
        view.cursorUpdate(with: event)
        #expect(NSCursor.current == .dragCopy)
        view.nativeCursor = .operationNotAllowed
        #expect(NSCursor.current == .operationNotAllowed)
        #expect(view.trackingAreas.count == 1)
        #expect(view.trackingAreas.first === tracking)
        view.mouseExited(with: event)
        view.nativeCursor = nil
        #expect(view.trackingAreas.isEmpty)
    }
    @Test func cursorTrackingStaysWithinItsOwnBounds() {
        let parent = NSView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        let view = TWCursorRegionView(frame: CGRect(x: 30, y: 40, width: 120, height: 60))
        parent.addSubview(view)
        view.nativeCursor = .dragCopy
        #expect(view.visibleRect == view.bounds)
        // Scrolling or clipping an ancestor must also restrict the tracking region.
        parent.clipsToBounds = true
        view.frame.origin.x = -30
        #expect(view.visibleRect == CGRect(x: 30, y: 0, width: 90, height: 60))
    }
    @Test func parentCursorChangesDoNotOverrideTheActiveChildCursor() throws {
        _ = NSApplication.shared
        let original = NSCursor.current
        defer { original.set() }
        let parent = TWCursorRegionView(frame: CGRect(x: 0, y: 0, width: 120, height: 60))
        let child = TWCursorRegionView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
        parent.nativeCursor = .dragCopy; child.nativeCursor = .dragCopy
        let event = try #require(NSEvent.enterExitEvent(with: .cursorUpdate, location: CGPoint(x: 20, y: 20),
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0,
            context: nil, eventNumber: 1, trackingNumber: 0, userData: nil))
        parent.cursorUpdate(with: event)
        child.cursorUpdate(with: event)
        parent.nativeCursor = .operationNotAllowed
        #expect(NSCursor.current == .dragCopy)
        parent.cursorUpdate(with: event)
        #expect(NSCursor.current == .operationNotAllowed)
        NSCursor.iBeam.set()
        parent.nativeCursor = .dragLink
        #expect(NSCursor.current == .iBeam)
    }
}
#endif
