import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit
import ApplicationServices
import Observation

@MainActor @Observable private final class BackgroundTextLinkState {
    var active = true
    var opened: [URL] = []
}

private struct BackgroundTextLinkScene: View {
    let state: BackgroundTextLinkState
    let url = URL(string: "https://example.com/native-text-background")!
    var source: AttributedString {
        var value = AttributedString("Native link")
        value.font = .system(size: 28, weight: .bold)
        value.foregroundColor = .red
        value.link = url
        value.underlineStyle = .single
        return value
    }
    var nativeToggleSource: AttributedString {
        var value = source
        if state.active {
            value.swiftUI.foregroundColor = .clear
            value.appKit.foregroundColor = .clear
        }
        return value
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(source).accessibilityIdentifier("background-text-baseline")
            Text(nativeToggleSource).accessibilityIdentifier("background-text-native-toggle")
            TW.bgClipText(source, state.active,
                background: LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing))
                .accessibilityIdentifier("background-text-painted")
        }
        .textSelection(.enabled)
        .environment(\.openURL, OpenURLAction { url in state.opened.append(url); return .handled })
        .padding(20)
    }
}

private struct BackgroundTextAXRecord {
    let element: any NSAccessibilityProtocol
    let identifiers: [String]
}

@MainActor private func backgroundTextAXRecords(_ object: Any, identifiers: [String] = [], depth: Int = 0) -> [BackgroundTextAXRecord] {
    guard depth < 20, let element = object as? any NSAccessibilityProtocol, !element.isAccessibilityHidden() else { return [] }
    var path = identifiers
    if let identifier = element.accessibilityIdentifier(), !identifier.isEmpty { path.append(identifier) }
    var records = [BackgroundTextAXRecord(element: element, identifiers: path)]
    for child in NSAccessibility.unignoredChildren(from: element.accessibilityChildren() ?? []) {
        records.append(contentsOf: backgroundTextAXRecords(child, identifiers: path, depth: depth + 1))
    }
    return records
}

@MainActor private var backgroundTextMouseEventNumber = 0

@MainActor private func backgroundTextClickLinkedHost(_ host: any NSAccessibilityProtocol, in window: NSWindow) throws -> NSTextField {
    let frame = host.accessibilityFrame()
    try #require(!frame.isEmpty)
    let point = window.convertPoint(fromScreen: CGPoint(x: frame.maxX - min(4, frame.width / 4), y: frame.midY))
    let nativeField = try #require(window.contentView?.hitTest(point) as? NSTextField)
    try #require(nativeField.stringValue == "Native link")
    func event(_ type: NSEvent.EventType) throws -> NSEvent {
        backgroundTextMouseEventNumber += 1
        return try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: backgroundTextMouseEventNumber, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
    }
    NSApplication.shared.sendEvent(try event(.mouseMoved))
    // NSTextView performs native mouse tracking inside mouseDown. Queue the matching
    // release first so its nested event loop can finish, rather than blocking this task.
    let down = try event(.leftMouseDown)
    let up = try event(.leftMouseUp)
    NSApplication.shared.postEvent(up, atStart: true)
    NSApplication.shared.sendEvent(down)
    return nativeField
}

extension NativeControlTests {
    @Test func nativeBackgroundTextRetainsLinkActionsAndNativeSelection() async throws {
        try await withNativeApplication(testName: "nativeBackgroundTextRetainsLinkActionsAndNativeSelection") {
        try #require(NSApplication.shared.isRunning)
        let state = BackgroundTextLinkState()
        let scene = BackgroundTextLinkScene(state: state)
        let host = NSHostingView(rootView: scene)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 260),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.acceptsMouseMovedEvents = true
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(40))
        // Query this test process only, to initialize SwiftUI's lazy native accessibility bridge.
        let processID = ProcessInfo.processInfo.processIdentifier
        _ = await Task.detached {
            let application = AXUIElementCreateApplication(processID)
            AXUIElementSetMessagingTimeout(application, 1)
            var windows: CFTypeRef?
            return AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &windows).rawValue
        }.value
        var nativeFields: [String: NSTextField] = [:]
        for (iteration, active) in [true, false, true].enumerated() {
            state.active = active
            try await Task.sleep(for: .milliseconds(40))
            host.layoutSubtreeIfNeeded()
            let records = backgroundTextAXRecords(window)
            if iteration > 0 {
                let retained = try #require(records.first {
                    $0.identifiers.contains("background-text-painted") && $0.element.accessibilityNumberOfCharacters() >= 11
                })
                try #require(retained.element.accessibilitySelectedTextRange() == NSRange(location: 0, length: 6))
                try #require(retained.element.accessibilitySelectedText() == "Native")
            }
            for identifier in ["background-text-baseline", "background-text-native-toggle", "background-text-painted"] {
                let own = records.filter { $0.identifiers.contains(identifier) }
                let selectable = try #require(own.first { $0.element.accessibilityNumberOfCharacters() >= 11 })
                let link = try #require(own.first { $0.element.accessibilityURL() == scene.url })
                try #require(link.element.accessibilityRole() == .link)
                let count = state.opened.count
                // Native NSAccessibilityTextLink can cache the shared field editor's frame
                // after a selected field updates. Click the visible text host; its entire text is linked.
                let nativeField = try backgroundTextClickLinkedHost(selectable.element, in: window)
                if let original = nativeFields[identifier] { try #require(nativeField === original) }
                else { nativeFields[identifier] = nativeField }
                try await Task.sleep(for: .milliseconds(20))
                try #require(state.opened.count == count + 1 && state.opened.last == scene.url, "identifier=\(identifier), active=\(active), count=\(state.opened.count), before=\(count)")
                selectable.element.setAccessibilitySelectedTextRange(NSRange(location: 0, length: 6))
                try #require(selectable.element.accessibilitySelectedTextRange() == NSRange(location: 0, length: 6))
                try #require(selectable.element.accessibilitySelectedText() == "Native")
            }
        }
        }
    }
}
#endif
