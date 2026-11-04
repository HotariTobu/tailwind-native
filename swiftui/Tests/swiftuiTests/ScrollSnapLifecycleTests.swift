import SwiftUI
import Testing
@testable import swiftui

@Test func snapTargetPublishesOnlyWhileAppearedAndCachesLateGeometryForReappearance() {
    let targets = TW.SnapTargets(), registration = TWSnapRegistration()
    let original = CGRect(x: 10, y: 20, width: 40, height: 80)
    registration.measure(TWSnapMeasurement(layoutOwner: nil, frame: original))
    registration.attach(to: targets, margin: EdgeInsets(), rtl: false)
    #expect(targets.frames().isEmpty)
    registration.appear(to: targets, margin: EdgeInsets(), rtl: false)
    #expect(targets.frames() == [original])
    registration.detach()
    let updated = original.offsetBy(dx: 100, dy: 100)
    registration.measure(TWSnapMeasurement(layoutOwner: nil, frame: updated))
    registration.attach(to: targets, margin: EdgeInsets(), rtl: false)
    #expect(targets.frames().isEmpty)
    registration.appear(to: targets, margin: EdgeInsets(), rtl: false)
    #expect(targets.frames() == [updated])
}

@Test func snapTargetRegistryAvailabilityDoesNotChangeItsAppearance() {
    let targets = TW.SnapTargets(), registration = TWSnapRegistration()
    let frame = CGRect(x: 10, y: 20, width: 40, height: 80)
    registration.measure(TWSnapMeasurement(layoutOwner: nil, frame: frame))
    registration.appear(to: nil, margin: EdgeInsets(), rtl: false)
    registration.attach(to: targets, margin: EdgeInsets(), rtl: false)
    #expect(targets.frames() == [frame])
    registration.disconnect()
    #expect(targets.frames().isEmpty)
    registration.attach(to: targets, margin: EdgeInsets(), rtl: false)
    #expect(targets.frames() == [frame])
    registration.detach()
    registration.attach(to: targets, margin: EdgeInsets(), rtl: false)
    #expect(targets.frames().isEmpty)
}

@Test func activeSnapTargetRegistryHandoffRemovesItsPreviousEntry() {
    let first = TW.SnapTargets(), second = TW.SnapTargets(), registration = TWSnapRegistration()
    let frame = CGRect(x: 10, y: 20, width: 40, height: 80)
    registration.measure(TWSnapMeasurement(layoutOwner: nil, frame: frame))
    registration.appear(to: first, margin: EdgeInsets(), rtl: false)
    #expect(first.frames() == [frame])
    registration.attach(to: second, margin: EdgeInsets(), rtl: false)
    #expect(first.frames().isEmpty)
    #expect(second.frames() == [frame])
    registration.detach()
    #expect(second.frames().isEmpty)
}

@Test func snapLayoutCachesGeometryUntilAppearanceAndLatestActiveLayoutOwnsTheOrigin() {
    let targets = TW.SnapTargets(), first = TWSnapLayoutRegistration(), second = TWSnapLayoutRegistration()
    let frame = CGRect(x: 10, y: 20, width: 40, height: 80)
    targets.set(UUID(), frame: frame)
    first.updateOrigin(CGPoint(x: 7, y: 9), in: targets)
    #expect(targets.frames() == [frame])
    first.appear(in: targets)
    #expect(targets.frames() == [frame.offsetBy(dx: 7, dy: 9)])
    second.updateOrigin(CGPoint(x: 11, y: 13), in: targets)
    #expect(targets.frames() == [frame.offsetBy(dx: 7, dy: 9)])
    second.appear(in: targets)
    #expect(targets.frames() == [frame.offsetBy(dx: 11, dy: 13)])
    first.updateOrigin(CGPoint(x: 17, y: 19), in: targets)
    #expect(targets.frames() == [frame.offsetBy(dx: 11, dy: 13)])
    second.disappear()
    #expect(targets.frames() == [frame.offsetBy(dx: 17, dy: 19)])
    first.disappear()
    first.updateOrigin(CGPoint(x: 99, y: 99), in: targets)
    #expect(targets.frames() == [frame])
}

@Test func staleLayoutUpdatesAndTeardownCannotReplaceOrClearTheCurrentOrigin() {
    let targets = TW.SnapTargets(), first = TWSnapLayoutRegistration(), second = TWSnapLayoutRegistration()
    let frame = CGRect(x: 10, y: 20, width: 40, height: 80)
    targets.set(UUID(), frame: frame)
    first.updateOrigin(CGPoint(x: 7, y: 9), in: targets)
    first.appear(in: targets)
    second.updateOrigin(CGPoint(x: 11, y: 13), in: targets)
    second.appear(in: targets)
    first.disappear()
    targets.setContentOrigin(nil, owner: first.id)
    targets.setContentOrigin(CGPoint(x: 99, y: 99), owner: first.id)
    #expect(targets.frames() == [frame.offsetBy(dx: 11, dy: 13)])
    second.disappear()
    targets.setContentOrigin(CGPoint(x: 99, y: 99), owner: second.id)
    #expect(targets.frames() == [frame])
}

@Test func snapTargetFramesUseOnlyTheActiveLayoutsCoordinateSpace() {
    let targets = TW.SnapTargets(), first = TWSnapLayoutRegistration(), second = TWSnapLayoutRegistration()
    let firstItem = TWSnapRegistration(), secondItem = TWSnapRegistration()
    let firstFrame = CGRect(x: 10, y: 20, width: 40, height: 80)
    let secondFrame = CGRect(x: 100, y: 200, width: 40, height: 80)
    first.updateOrigin(CGPoint(x: 7, y: 9), in: targets)
    first.appear(in: targets)
    firstItem.measure(TWSnapMeasurement(layoutOwner: first.id, frame: firstFrame))
    firstItem.appear(to: targets, margin: EdgeInsets(), rtl: false, layoutOwner: first.id)
    secondItem.measure(TWSnapMeasurement(layoutOwner: second.id, frame: secondFrame))
    secondItem.appear(to: targets, margin: EdgeInsets(), rtl: false, layoutOwner: second.id)
    #expect(targets.frames() == [firstFrame.offsetBy(dx: 7, dy: 9)])
    second.updateOrigin(CGPoint(x: 11, y: 13), in: targets)
    second.appear(in: targets)
    #expect(targets.frames() == [secondFrame.offsetBy(dx: 11, dy: 13)])
    firstItem.measure(TWSnapMeasurement(layoutOwner: first.id, frame: firstFrame.offsetBy(dx: 50, dy: 50)))
    firstItem.attach(to: targets, margin: EdgeInsets(), rtl: false, layoutOwner: first.id)
    #expect(targets.frames() == [secondFrame.offsetBy(dx: 11, dy: 13)])
    second.disappear()
    #expect(targets.frames() == [firstFrame.offsetBy(dx: 57, dy: 59)])
    first.disappear()
    #expect(targets.frames().isEmpty)
}

@Test func snapLayoutRegistryHandoffRemovesItsOldOriginWithoutChangingAppearance() {
    let first = TW.SnapTargets(), second = TW.SnapTargets(), registration = TWSnapLayoutRegistration()
    let frame = CGRect(x: 10, y: 20, width: 40, height: 80)
    first.set(UUID(), frame: frame)
    second.set(UUID(), frame: frame)
    registration.updateOrigin(CGPoint(x: 7, y: 9), in: first)
    registration.appear(in: first)
    #expect(first.frames() == [frame.offsetBy(dx: 7, dy: 9)])
    registration.updateTargets(in: second)
    #expect(first.frames() == [frame])
    #expect(second.frames() == [frame.offsetBy(dx: 7, dy: 9)])
    first.setContentOrigin(CGPoint(x: 99, y: 99), owner: registration.id)
    #expect(first.frames() == [frame])
    registration.updateOrigin(CGPoint(x: 17, y: 19), in: second)
    #expect(second.frames() == [frame.offsetBy(dx: 17, dy: 19)])
    registration.disappear()
    registration.updateTargets(in: first)
    #expect(first.frames() == [frame])
    #expect(second.frames() == [frame])
}

@Test func unchangedSnapRectangleStillPublishesWhenItsCoordinateSpaceOwnerChanges() {
    let targets = TW.SnapTargets(), first = TWSnapLayoutRegistration(), second = TWSnapLayoutRegistration()
    let item = TWSnapRegistration(), frame = CGRect(x: 10, y: 20, width: 40, height: 80)
    let oldMeasurement = TWSnapMeasurement(layoutOwner: first.id, frame: frame)
    let newMeasurement = TWSnapMeasurement(layoutOwner: second.id, frame: frame)
    // The actual geometry observer's Equatable value must include the coordinate-space identity.
    #expect(oldMeasurement != newMeasurement)
    first.updateOrigin(.zero, in: targets)
    first.appear(in: targets)
    item.measure(oldMeasurement)
    item.appear(to: targets, margin: EdgeInsets(), rtl: false, layoutOwner: first.id)
    #expect(targets.frames() == [frame])
    second.updateOrigin(CGPoint(x: 7, y: 9), in: targets)
    second.appear(in: targets)
    item.attach(to: targets, margin: EdgeInsets(), rtl: false, layoutOwner: second.id)
    #expect(targets.frames().isEmpty, "Old-space coordinates must not be relabeled as new-space coordinates")
    item.measure(newMeasurement)
    item.attach(to: targets, margin: EdgeInsets(), rtl: false, layoutOwner: second.id)
    #expect(targets.frames() == [frame.offsetBy(dx: 7, dy: 9)])
}

#if os(macOS)
import AppKit
import Observation

@MainActor @Observable private final class SnapOwnerChangeState {
    let targets = TW.SnapTargets()
    let first = TWSnapLayoutRegistration()
    let second = TWSnapLayoutRegistration()
    var useSecond = false
    var text = "Kept"
    @ObservationIgnored var referenceFrames: [CGRect] = []
    var owner: UUID { useSecond ? second.id : first.id }
}

private struct SnapOwnerChangeScene: View {
    @Bindable var state: SnapOwnerChangeState
    var body: some View {
        let firstName = state.first.id, secondName = state.second.id
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    TextField("Input", text: $state.text).textFieldStyle(.plain)
                        .frame(width: 80, height: 80)
                        .onGeometryChange(for: [CGRect].self, of: { proxy in
                            [proxy.frame(in: .named(firstName)), proxy.frame(in: .named(secondName))]
                        }) { state.referenceFrames = $0 }
                        .snapTarget(in: state.targets)
                }
                .frame(width: 100, height: 100, alignment: .topLeading)
                .coordinateSpace(name: firstName)
            }
            .frame(width: 100, height: 100, alignment: .topLeading)
            .coordinateSpace(name: secondName)
            .environment(\.twSnapSpace, TWSnapSpace(name: state.owner, targets: state.targets))
            .scrollTargetLayout()
        }.snap(enabled: false, targets: state.targets).frame(width: 100, height: 100)
    }
}

extension NativeControlTests {
    @Test func changingOnlyTheCoordinateSpaceOwnerKeepsTheSameNativeEditingTargetRegistered() async throws {
        let state = SnapOwnerChangeState()
        state.first.updateOrigin(.zero, in: state.targets)
        state.first.appear(in: state.targets)
        let host = NSHostingView(rootView: SnapOwnerChangeScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        @MainActor func findField(_ view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.isEditable { return field }
            return view.subviews.lazy.compactMap { findField($0) }.first
        }
        let field = try #require(findField(host))
        #expect(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: editor.selectedRange())
        try #require(editor.hasMarkedText())
        let text = editor.string, selected = editor.selectedRange(), marked = editor.markedRange()
        let original = state.targets.frames()
        let registrationIDs = state.targets.registrationIDs()
        try #require(original.count == 1)
        try #require(registrationIDs.count == 1)
        try #require(state.referenceFrames.count == 2)
        #expect(state.referenceFrames[0] == state.referenceFrames[1], "Both constant native coordinate spaces must exist at the same origin")
        #expect(state.referenceFrames[0] == original[0])
        let nativeFrame = field.frame
        for useSecond in [true, false, true, false] {
            let incoming = useSecond ? state.second : state.first
            let outgoing = useSecond ? state.first : state.second
            incoming.updateOrigin(.zero, in: state.targets)
            incoming.appear(in: state.targets)
            state.useSecond = useSecond
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(80))
            #expect(state.targets.frames() == original, "The rectangle is unchanged; only its coordinate-space owner changed")
            #expect(state.targets.registrationIDs() == registrationIDs, "The geometry observer and its registration must not be recreated")
            #expect(findField(host) === field)
            #expect(field.frame == nativeFrame)
            #expect(window.firstResponder === editor)
            #expect(editor.hasMarkedText())
            #expect(editor.string == text)
            #expect(editor.selectedRange() == selected)
            #expect(editor.markedRange() == marked)
            outgoing.disappear()
            #expect(state.targets.frames() == original)
        }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        #expect(state.text == expected)
    }
}
#endif
