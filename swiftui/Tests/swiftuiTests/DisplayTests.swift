import SwiftUI
import Testing
import Observation
@testable import swiftui

#if os(macOS)
import AppKit
import ApplicationServices
import Darwin

@MainActor private func displayImageBytes<V: View>(_ view: V) throws -> (Int, Int, Data) {
    let image = try renderedImage(view)
    return (image.width, image.height, try #require(image.dataProvider?.data as Data?))
}

@MainActor @Test func nativeDisplayAwareStackRemovesChildrenAndTheirGapsInBothDirections() throws {
    for rtl in [false, true] {
        let sample = HStackLayout(spacing: 8).displayAware() {
            Color.red.frame(width: 20, height: 20)
            Color.black.frame(width: 200, height: 100).displayNone()
            Color.blue.frame(width: 20, height: 20)
        }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let reference = HStack(spacing: 8) {
            Color.red.frame(width: 20, height: 20)
            Color.blue.frame(width: 20, height: 20)
        }.environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        let actual = try displayImageBytes(sample)
        let expected = try displayImageBytes(reference)
        #expect(actual.0 == 48)
        #expect(actual.1 == 20)
        #expect(actual == expected)
    }
}

@MainActor @Test func hiddenNativeTextDoesNotContributeBaselineOrLayoutPriority() throws {
    let sample = HStackLayout(alignment: .firstTextBaseline, spacing: 8).displayAware() {
        Text("abc").font(.system(size: 12))
        Text("Hidden wide content").font(.system(size: 80)).layoutPriority(1000).displayNone()
        Text("def").font(.system(size: 20))
    }.frame(width: 80)
    let reference = HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text("abc").font(.system(size: 12))
        Text("def").font(.system(size: 20))
    }.frame(width: 80)
    #expect(try displayImageBytes(sample) == displayImageBytes(reference))
}

@MainActor @Test func displayNoneCombinesWithFlexGrowOrderAndAdjacentOverrideWithoutRetainingSpace() throws {
    let sample = TWFlex(direction: .row, gap: 2, items: .start) {
        Color.red.frame(width: 20, height: 20).flexNone()
        Color.black.frame(width: 200, height: 100).grow(100).order(-20).displayNone()
        Color.blue.frame(width: 20, height: 20).flexNone()
    }
    let reference = TWFlex(direction: .row, gap: 2, items: .start) {
        Color.red.frame(width: 20, height: 20).flexNone()
        Color.blue.frame(width: 20, height: 20).flexNone()
    }
    #expect(try displayImageBytes(sample) == displayImageBytes(reference))
    let restored = HStackLayout(spacing: 8).displayAware() {
        Color.red.frame(width: 20, height: 20).displayNone().displayNone(false)
        Color.blue.frame(width: 20, height: 20)
    }
    #expect(try displayImageBytes(restored).0 == 48)
}

@MainActor @Test func displayAwareGridDoesNotReserveAnAutomaticCellForTheHiddenChild() throws {
    let sample = TWGridLayout(columns: [.points(20), .points(20)], gap: 2) {
        Color.red.frame(width: 20, height: 20)
        Color.black.frame(width: 20, height: 100).gridItem(columnSpan: 2).displayNone()
        Color.blue.frame(width: 20, height: 20)
    }
    let reference = TWGridLayout(columns: [.points(20), .points(20)], gap: 2) {
        Color.red.frame(width: 20, height: 20)
        Color.blue.frame(width: 20, height: 20)
    }
    #expect(try displayImageBytes(sample) == displayImageBytes(reference))
}
#endif

#if os(macOS)
@MainActor @Observable private final class DisplayControlState {
    var hidden = false
    var text = "Kept"
    var identities: [UUID] = []
}
private struct DisplayLocalInput: View {
    let state: DisplayControlState
    @State private var value = "Kept"
    @State private var identity = UUID()
    var body: some View {
        TextField("Retained", text: $value).textFieldStyle(.plain).accessibilityIdentifier("display-target")
            .onChange(of: value, initial: true) { _, value in state.text = value }
            .onAppear { state.identities.append(identity) }
    }
}
private struct DisplayControlScene: View {
    let state: DisplayControlState
    var body: some View {
        HStackLayout(spacing: 8).displayAware() {
            Color.red.frame(width: 20, height: 20)
            DisplayLocalInput(state: state).frame(width: 100, height: 24).displayNone(state.hidden)
            Color.blue.frame(width: 20, height: 20)
            TextField("Native hidden baseline", text: .constant("Native hidden baseline"))
                .textFieldStyle(.plain).frame(width: 80, height: 24).hidden().accessibilityHidden(true)
            TextField("Native dynamic", text: .constant("Native dynamic"))
                .textFieldStyle(.plain).frame(width: 80, height: 24)
                .opacity(state.hidden ? 0 : 1).allowsHitTesting(!state.hidden).disabled(state.hidden)
                .accessibilityHidden(true, isEnabled: state.hidden)
        }
    }
}
@MainActor private func displayNativeFields(_ view: NSView) -> [NSTextField] {
    (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(displayNativeFields)
}
@MainActor private func displayAccessibleFields(_ object: Any, depth: Int = 0) -> Set<String> {
    guard depth < 20, let element = object as? any NSAccessibilityProtocol,
          !element.isAccessibilityHidden() else { return [] }
    var result: Set<String> = []
    if element.accessibilityRole() == .textField {
        if let identifier = element.accessibilityIdentifier(), !identifier.isEmpty { result.insert(identifier) }
        if let value = element.accessibilityValue() as? String { result.insert("value:" + value) }
    }
    for child in NSAccessibility.unignoredChildren(from: element.accessibilityChildren() ?? []) {
        result.formUnion(displayAccessibleFields(child, depth: depth + 1))
    }
    return result
}
@MainActor private func displayAXSnapshot(_ window: NSWindow) async throws -> Set<String> {
    let processID = ProcessInfo.processInfo.processIdentifier
    // The public accessibility client request activates SwiftUI's otherwise lazy AX bridge.
    // Only this test process is queried; no trust prompt or accessibility setting is changed.
    // A helper may not expose application-level windows. Actual modern cell positives and
    // negative controls still have to pass, so that status cannot hide an unavailable AX tree.
    let status = await Task.detached {
        let application = AXUIElementCreateApplication(processID)
        AXUIElementSetMessagingTimeout(application, 1)
        var windows: CFTypeRef?
        return AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &windows).rawValue
    }.value
    try #require(status == AXError.success.rawValue || status == AXError.notImplemented.rawValue)
    return displayAccessibleFields(window)
}

@MainActor private func checkDisplayNativeControlsAndAccessibility() async throws {
    try #require(NSApplication.shared.isRunning)
    let state = DisplayControlState()
    let host = NSHostingView(rootView: DisplayControlScene(state: state))
    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 80),
                          styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let container = NSView(frame: CGRect(x: 0, y: 0, width: 600, height: 80))
    host.frame = CGRect(x: 0, y: 0, width: 400, height: 80)
    container.addSubview(host)
    let positive = NSTextField(string: "Native AX positive control")
    positive.frame = CGRect(x: 420, y: 20, width: 160, height: 24)
    positive.setAccessibilityIdentifier("display-positive")
    container.addSubview(positive)
    window.contentView = container
    window.makeKeyAndOrderFront(nil)
    defer { window.close() }
    host.layoutSubtreeIfNeeded()
    try await Task.sleep(for: .milliseconds(40))
    let field = try #require(displayNativeFields(host).first { $0.stringValue == "Kept" })
    let localID = try #require(state.identities.first)
    try #require(window.makeFirstResponder(field))
    let editor = try #require(field.currentEditor() as? NSTextView)
    editor.setSelectedRange(NSRange(location: 4, length: 0))
    editor.insertText("!", replacementRange: NSRange(location: NSNotFound, length: 0))
    try await Task.sleep(for: .milliseconds(30))
    try #require(state.text == "Kept!")
    let visibleWidth = host.intrinsicContentSize.width
    let initialAX = try await displayAXSnapshot(window)
    try #require(initialAX.contains("value:Native AX positive control"))
    try #require(initialAX.contains("display-target"))
    try #require(initialAX.contains("value:Native dynamic"))
    try #require(!initialAX.contains("value:Native hidden baseline"))
    for _ in 0..<3 {
        state.hidden = true
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        host.layoutSubtreeIfNeeded()
        try #require(!field.isEnabled)
        try #require(window.firstResponder !== editor)
        try #require(state.text == "Kept!")
        let hiddenAX = try await displayAXSnapshot(window)
        try #require(hiddenAX.contains("value:Native AX positive control"))
        try #require(!hiddenAX.contains("display-target"))
        try #require(!hiddenAX.contains("value:Native dynamic"))
        try #require(!hiddenAX.contains("value:Native hidden baseline"))
        try #require(abs(host.intrinsicContentSize.width - (visibleWidth - 108)) < 0.01)
        state.hidden = false
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        host.layoutSubtreeIfNeeded()
        try #require(displayNativeFields(host).contains { $0 === field })
        try #require(field.isEnabled)
        try #require(field.stringValue == "Kept!")
        try #require(state.identities.allSatisfy { $0 == localID })
        try #require(abs(host.intrinsicContentSize.width - visibleWidth) < 0.01)
        let shownAX = try await displayAXSnapshot(window)
        try #require(shownAX.contains("value:Native AX positive control"))
        try #require(shownAX.contains("display-target"))
        try #require(shownAX.contains("value:Native dynamic"))
        try #require(!shownAX.contains("value:Native hidden baseline"))
        try #require(window.makeFirstResponder(field))
    }
    let current = try #require(field.currentEditor() as? NSTextView)
    current.setSelectedRange(NSRange(location: 1, length: 2))
    current.insertText("XX", replacementRange: NSRange(location: NSNotFound, length: 0))
    try await Task.sleep(for: .milliseconds(30))
    try #require(state.text == "KXXt!")
}

extension NativeControlTests {
    @Test func displayNoneKeepsLocalStateAndTheNativeControlWhileRemovingItsGapFocusAndAccessibility() async throws {
        try await withNativeApplication(testName: "displayNoneKeepsLocalStateAndTheNativeControlWhileRemovingItsGapFocusAndAccessibility") {
            try await checkDisplayNativeControlsAndAccessibility()
        }
    }
}

#endif

#if os(macOS)
@MainActor @Test func allDisplayNoneChildrenLeaveNoNativeStackDimensions() throws {
    for hidden in [false, true, false] {
        let sample = HStackLayout(spacing: 8).displayAware {
            Color.red.frame(width: 20, height: 20).displayNone(hidden)
            Color.blue.frame(width: 30, height: 30).displayNone(hidden)
        }
        let image = ImageRenderer(content: sample).cgImage
        if hidden { #expect(image == nil) }
        else {
            let visible = try #require(image)
            #expect(visible.width == 58)
            #expect(visible.height == 30)
        }
    }
}
#endif
