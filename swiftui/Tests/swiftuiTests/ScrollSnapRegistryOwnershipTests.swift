import SwiftUI
import Testing
import Combine
@testable import swiftui

@Test func snapLayoutIgnoresLateGeometryFromItsPreviousRegistry() {
    let first = TW.SnapTargets(), second = TW.SnapTargets(), layout = TWSnapLayoutRegistration()
    let item = UUID(), frame = CGRect(x: 0, y: 0, width: 40, height: 80)
    first.set(item, frame: frame, layoutOwner: layout.id)
    second.set(item, frame: frame, layoutOwner: layout.id)
    layout.updateOrigin(CGPoint(x: 10, y: 0), in: first)
    layout.appear(in: first)
    let previousGeneration = layout.generation
    layout.updateTargets(in: second)
    layout.updateOrigin(CGPoint(x: 20, y: 0), in: second, generation: layout.generation)
    layout.updateOrigin(CGPoint(x: 100, y: 0), in: first, generation: previousGeneration)
    #expect(second.frames() == [frame.offsetBy(dx: 20, dy: 0)])
    #expect(first.frames().isEmpty)
}

@Test func snapTargetIgnoresLateGeometryAndKeepsItsCurrentCachedMeasurement() {
    let first = TW.SnapTargets(), second = TW.SnapTargets(), target = TWSnapRegistration()
    let frame = CGRect(x: 0, y: 0, width: 40, height: 80)
    target.measure(TWSnapMeasurement(layoutOwner: nil, frame: frame))
    target.appear(to: first, margin: EdgeInsets(), rtl: false)
    let previousGeneration = target.generation
    target.attach(to: second, margin: EdgeInsets(), rtl: false)
    target.publishMeasurement(TWSnapMeasurement(layoutOwner: nil, frame: frame.offsetBy(dx: 20, dy: 0), generation: target.generation), to: second, margin: EdgeInsets(), rtl: false)
    target.publishMeasurement(TWSnapMeasurement(layoutOwner: nil, frame: frame.offsetBy(dx: 100, dy: 0), generation: previousGeneration), to: first, margin: EdgeInsets(), rtl: false)
    #expect(second.frames() == [frame.offsetBy(dx: 20, dy: 0)])
    #expect(first.frames().isEmpty)
    target.publish(to: second, margin: EdgeInsets(), rtl: false)
    #expect(second.frames() == [frame.offsetBy(dx: 20, dy: 0)], "A rejected callback must not poison a later margin/direction publication")
}

@Test func snapLayoutRejectsAnOldGenerationAfterReturningToTheSameRegistry() {
    let first = TW.SnapTargets(), second = TW.SnapTargets(), layout = TWSnapLayoutRegistration()
    let frame = CGRect(x: 0, y: 0, width: 40, height: 80)
    first.set(UUID(), frame: frame, layoutOwner: layout.id)
    layout.updateOrigin(.zero, in: first)
    layout.appear(in: first)
    let oldGeneration = layout.generation
    layout.updateTargets(in: second)
    layout.updateTargets(in: first)
    layout.updateOrigin(CGPoint(x: 30, y: 0), in: first, generation: layout.generation)
    layout.updateOrigin(CGPoint(x: 100, y: 0), in: first, generation: oldGeneration)
    #expect(first.frames() == [frame.offsetBy(dx: 30, dy: 0)])
}

@Test func snapTargetRejectsAnOldGenerationAfterReturningToTheSameRegistry() {
    let first = TW.SnapTargets(), second = TW.SnapTargets(), target = TWSnapRegistration()
    let frame = CGRect(x: 0, y: 0, width: 40, height: 80)
    target.measure(TWSnapMeasurement(layoutOwner: nil, frame: frame))
    target.appear(to: first, margin: EdgeInsets(), rtl: false)
    let oldGeneration = target.generation
    target.attach(to: second, margin: EdgeInsets(), rtl: false)
    target.attach(to: first, margin: EdgeInsets(), rtl: false)
    target.publishMeasurement(TWSnapMeasurement(layoutOwner: nil, frame: frame.offsetBy(dx: 30, dy: 0), generation: target.generation), to: first, margin: EdgeInsets(), rtl: false)
    target.publishMeasurement(TWSnapMeasurement(layoutOwner: nil, frame: frame.offsetBy(dx: 100, dy: 0), generation: oldGeneration), to: first, margin: EdgeInsets(), rtl: false)
    #expect(first.frames() == [frame.offsetBy(dx: 30, dy: 0)])
}

@Test func snapTargetCachesBeforeAppearanceAndRequiresFreshGeometryAfterHandoff() {
    let first = TW.SnapTargets(), second = TW.SnapTargets(), target = TWSnapRegistration()
    let original = CGRect(x: 10, y: 0, width: 40, height: 80), updated = original.offsetBy(dx: 20, dy: 0)
    target.publishMeasurement(TWSnapMeasurement(layoutOwner: nil, frame: original, generation: target.generation), to: first, margin: EdgeInsets(), rtl: false)
    #expect(first.frames().isEmpty)
    target.appear(to: first, margin: EdgeInsets(), rtl: false)
    #expect(first.frames() == [original])
    let early = TWSnapMeasurement(layoutOwner: nil, frame: updated, generation: target.generation)
    target.publishMeasurement(early, to: second, margin: EdgeInsets(), rtl: false)
    #expect(first.frames() == [original], "A geometry callback cannot perform the authoritative handoff")
    target.attach(to: second, margin: EdgeInsets(), rtl: false)
    let fresh = TWSnapMeasurement(layoutOwner: nil, frame: updated, generation: target.generation)
    #expect(fresh != early, "The Equatable geometry payload must force a new read even when the rectangle is unchanged")
    target.publishMeasurement(fresh, to: second, margin: EdgeInsets(), rtl: false)
    #expect(first.frames().isEmpty)
    #expect(second.frames() == [updated])
}

@Test func snapLayoutCachesBeforeAppearanceAndAcceptsFreshGeometryAfterHandoff() {
    let first = TW.SnapTargets(), second = TW.SnapTargets(), layout = TWSnapLayoutRegistration()
    let frame = CGRect(x: 0, y: 0, width: 40, height: 80)
    first.set(UUID(), frame: frame, layoutOwner: layout.id)
    second.set(UUID(), frame: frame, layoutOwner: layout.id)
    layout.updateOrigin(CGPoint(x: 10, y: 0), in: first, generation: layout.generation)
    #expect(first.frames().isEmpty)
    layout.appear(in: first)
    #expect(first.frames() == [frame.offsetBy(dx: 10, dy: 0)])
    let previousGeneration = layout.generation
    layout.updateOrigin(CGPoint(x: 20, y: 0), in: second, generation: previousGeneration)
    #expect(first.frames() == [frame.offsetBy(dx: 10, dy: 0)])
    layout.updateTargets(in: second)
    layout.updateOrigin(CGPoint(x: 20, y: 0), in: second, generation: layout.generation)
    #expect(first.frames().isEmpty)
    #expect(second.frames() == [frame.offsetBy(dx: 20, dy: 0)])
}

@Test func snapTargetDoesNotDetachItsNewRegistryForAnOldUnavailableContext() {
    let first = TW.SnapTargets(), second = TW.SnapTargets(), target = TWSnapRegistration()
    let frame = CGRect(x: 10, y: 20, width: 40, height: 80)
    target.measure(TWSnapMeasurement(layoutOwner: nil, frame: frame))
    target.appear(to: first, margin: EdgeInsets(), rtl: false)
    let oldGeneration = target.generation
    target.disconnect()
    target.publishMeasurement(TWSnapMeasurement(layoutOwner: nil, frame: frame.offsetBy(dx: 100, dy: 0), generation: oldGeneration), to: first, margin: EdgeInsets(), rtl: false)
    #expect(first.frames().isEmpty)
    target.attach(to: second, margin: EdgeInsets(), rtl: false)
    target.publish(to: nil, margin: EdgeInsets(), rtl: false)
    #expect(second.frames() == [frame])
}

@Test func snapRegistryTeardownDoesNotPublishObservableChanges() {
    let targets = TW.SnapTargets(), layout = TWSnapLayoutRegistration(), target = TWSnapRegistration()
    var layoutChanges = 0, targetChanges = 0
    let layoutSubscription = layout.objectWillChange.sink { layoutChanges += 1 }
    let targetSubscription = target.objectWillChange.sink { targetChanges += 1 }
    layout.updateOrigin(.zero, in: targets)
    target.publishMeasurement(TWSnapMeasurement(layoutOwner: nil, frame: CGRect(x: 0, y: 0, width: 40, height: 80), generation: target.generation), to: targets, margin: EdgeInsets(), rtl: false)
    #expect(layoutChanges == 0 && targetChanges == 0, "Preappearance geometry is cache data, never an observable attachment")
    layout.appear(in: targets); target.appear(to: targets, margin: EdgeInsets(), rtl: false)
    #expect(layoutChanges > 0 && targetChanges > 0)
    let oldLayout = layout.generation, oldTarget = target.generation
    layoutChanges = 0; targetChanges = 0
    layout.disappear(); target.detach()
    layout.updateOrigin(nil, in: targets, generation: oldLayout)
    target.publishMeasurement(TWSnapMeasurement(layoutOwner: nil, frame: nil, generation: oldTarget), to: targets, margin: EdgeInsets(), rtl: false)
    #expect(layoutChanges == 0 && targetChanges == 0, "Graph teardown cannot synchronously invalidate its own observable graph")
    withExtendedLifetime((layoutSubscription, targetSubscription)) {}
}

@Test func snapPreappearanceCachesBelongToTheirCapturedRegistry() {
    let first = TW.SnapTargets(), second = TW.SnapTargets(), layout = TWSnapLayoutRegistration(), target = TWSnapRegistration()
    let frame = CGRect(x: 0, y: 0, width: 40, height: 80)
    second.set(UUID(), frame: frame, layoutOwner: layout.id)
    layout.updateOrigin(CGPoint(x: 100, y: 0), in: first, generation: layout.generation)
    layout.appear(in: second)
    #expect(second.frames() == [frame], "A pending A origin cannot seed B")
    target.publishMeasurement(TWSnapMeasurement(layoutOwner: nil, frame: frame.offsetBy(dx: 100, dy: 0), generation: target.generation), to: first, margin: EdgeInsets(), rtl: false)
    target.appear(to: second, margin: EdgeInsets(), rtl: false)
    #expect(second.registrationIDs().count == 1, "Only the manually registered layout frame exists until a fresh B target measurement")
    target.publishMeasurement(TWSnapMeasurement(layoutOwner: nil, frame: frame, generation: target.generation), to: second, margin: EdgeInsets(), rtl: false)
    #expect(second.registrationIDs().count == 2)
}

#if os(macOS)
import AppKit
import Observation
import ApplicationServices

@MainActor @Observable private final class SnapRegistryHandoffState {
    let first = TW.SnapTargets(), second = TW.SnapTargets()
    var useSecond = false
    var text = "abcdef"
    var positiveText = "Native AX positive control"
    var width: CGFloat = 80
    @ObservationIgnored weak var probe: NSView?
    var active: TW.SnapTargets { useSecond ? second : first }
}

private final class SnapRegistryProbeView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }
}
private struct SnapRegistryTargetProbe: NSViewRepresentable {
    let report: (NSView) -> Void
    func makeNSView(context: Context) -> NSView {
        let view = SnapRegistryProbeView(); view.alphaValue = 0; report(view); return view
    }
    func updateNSView(_ nsView: NSView, context: Context) { report(nsView) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }
}
private struct SnapRegistryHandoffScene: View {
    let state: SnapRegistryHandoffState
    var body: some View {
        @Bindable var state = state
        ScrollView {
            VStack(spacing: 0) {
                TextField("", text: $state.text).frame(width: state.width, height: 80)
                    .background(SnapRegistryTargetProbe { state.probe = $0 })
                    .snapTarget(in: state.active)
                    .accessibilityIdentifier("snap-registry-input")
            }.snapTargetLayout(in: state.active)
        }.snap(.center, targets: state.active).frame(width: 100, height: 100)
    }
}

@MainActor private func snapRegistryAccessibleFields(_ object: Any, depth: Int = 0) -> Set<String> {
    guard depth < 20, let element = object as? any NSAccessibilityProtocol, !element.isAccessibilityHidden() else { return [] }
    var result: Set<String> = []
    if element.accessibilityRole() == .textField, let identifier = element.accessibilityIdentifier() { result.insert(identifier) }
    for child in NSAccessibility.unignoredChildren(from: element.accessibilityChildren() ?? []) {
        result.formUnion(snapRegistryAccessibleFields(child, depth: depth + 1))
    }
    return result
}
@MainActor private func snapRegistryAXSnapshot(_ window: NSWindow) async throws -> Set<String> {
    let processID = ProcessInfo.processInfo.processIdentifier
    let status = await Task.detached {
        let application = AXUIElementCreateApplication(processID)
        AXUIElementSetMessagingTimeout(application, 1)
        var windows: CFTypeRef?
        return AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &windows).rawValue
    }.value
    try #require(status == AXError.success.rawValue || status == AXError.notImplemented.rawValue)
    return snapRegistryAccessibleFields(window)
}

extension NativeControlTests {
    @Test func registryHandoffsKeepTheSameNativeEditingTargetAndRejectItsOldContext() async throws {
        try await withNativeApplication(testName: "registryHandoffsKeepTheSameNativeEditingTargetAndRejectItsOldContext") {
        let state = SnapRegistryHandoffState()
        let host = NSHostingView(rootView: SnapRegistryHandoffScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 280, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let container = NSView(frame: CGRect(x: 0, y: 0, width: 280, height: 100))
        host.frame = CGRect(x: 0, y: 0, width: 100, height: 100); container.addSubview(host)
        let positive = NSHostingView(rootView: TextField("", text: Binding(get: { state.positiveText }, set: { state.positiveText = $0 }))
            .frame(width: 140, height: 24).accessibilityIdentifier("snap-registry-positive"))
        positive.frame = CGRect(x: 120, y: 20, width: 140, height: 24)
        container.addSubview(positive)
        window.contentView = container; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        @MainActor func findField(_ view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.isEditable { return field }
            return view.subviews.lazy.compactMap { findField($0) }.first
        }
        @MainActor func findScroll(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScroll($0) }.first
        }
        @MainActor func nativeTargetFrame() -> CGRect? {
            guard let probe = state.probe, probe.window === window, let document = findScroll(host)?.documentView else { return nil }
            let rect = probe.convert(probe.bounds, to: document)
            return CGRect(x: rect.minX - document.bounds.minX,
                y: document.isFlipped ? rect.minY - document.bounds.minY : document.bounds.maxY - rect.maxY,
                width: rect.width, height: rect.height)
        }
        func sameFrame(_ first: CGRect, _ second: CGRect) -> Bool {
            abs(first.minX - second.minX) < 0.5 && abs(first.minY - second.minY) < 0.5
                && abs(first.width - second.width) < 0.5 && abs(first.height - second.height) < 0.5
        }
        container.layoutSubtreeIfNeeded(); host.layoutSubtreeIfNeeded(); positive.layoutSubtreeIfNeeded()
        var initialReady = false
        for _ in 0..<100 {
            if let expected = nativeTargetFrame(), let actual = state.first.frames().first,
               state.first.frames().count == 1, sameFrame(actual, expected), findField(host) != nil, findField(positive) != nil { initialReady = true; break }
            try await Task.sleep(for: .milliseconds(10))
            container.layoutSubtreeIfNeeded(); host.layoutSubtreeIfNeeded(); positive.layoutSubtreeIfNeeded()
        }
        try #require(initialReady)
        let field = try #require(findField(host)), nativeFrame = field.frame
        let positiveField = try #require(findField(positive))
        try #require(positiveField !== field && positiveField.isEditable)
        let ids = state.first.registrationIDs()
        try #require(ids.count == 1)
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: editor.selectedRange())
        try #require(editor.hasMarkedText())
        let text = editor.string, selection = editor.selectedRange(), marked = editor.markedRange()
        let initialAX = try await snapRegistryAXSnapshot(window)
        try #require(initialAX.contains("snap-registry-positive"))
        try #require(initialAX.contains("snap-registry-input"))
        let role = field.accessibilityRole(), accessibility = field.isAccessibilityElement()
        for incomingSecond in [true, false, true, false, true] {
            for useSecond in [incomingSecond, !incomingSecond, incomingSecond] {
                state.useSecond = useSecond; state.width = useSecond ? 120 : 80
                host.layoutSubtreeIfNeeded()
            }
            let active = incomingSecond ? state.second : state.first
            let retired = incomingSecond ? state.first : state.second
            var ready = false
            for _ in 0..<100 {
                if let expected = nativeTargetFrame(), let actual = active.frames().first,
                   abs(expected.width - state.width) < 0.5, sameFrame(actual, expected),
                   active.frames().count == 1, active.registrationIDs() == ids, retired.frames().isEmpty { ready = true; break }
                try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
            }
            try #require(ready, "The logical registry must own the same target after queued A/B/A updates")
            let accessibilityFields = try await snapRegistryAXSnapshot(window)
            try #require(accessibilityFields.contains("snap-registry-positive"))
            try #require(accessibilityFields.contains("snap-registry-input"))
            try #require(findField(host) === field)
            try #require(field.frame.height == nativeFrame.height)
            try #require(abs(field.frame.width - (nativeFrame.width + state.width - 80)) < 1)
            try #require(window.firstResponder === editor)
            try #require(editor.string == text)
            try #require(editor.selectedRange() == selection)
            try #require(editor.markedRange() == marked)
            try #require(editor.hasMarkedText())
            try #require(field.accessibilityRole() == role)
            try #require(field.isAccessibilityElement() == accessibility)
        }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try #require(state.text == expected)
        }
    }
}
#endif
