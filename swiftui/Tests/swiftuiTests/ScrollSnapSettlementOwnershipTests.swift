import SwiftUI
import Testing
@testable import swiftui

@MainActor private final class SnapSettlementCalls { var first = 0; var second = 0 }

@MainActor @Test func settlementHandoffRetiresThePreviousRegistrysQueuedAction() {
    let first = TW.SnapTargets(), second = TW.SnapTargets(), registration = TWSnapSettlementRegistration(), calls = SnapSettlementCalls()
    registration.appear(in: first) { calls.first += 1 }
    registration.updateTargets(in: second) { calls.second += 1 }
    first.scrollOffsetChanged(); first.performSettlement(); second.performSettlement()
    #expect(calls.first == 0 && calls.second == 1)
    registration.disappear(from: second)
}

@MainActor @Test func staleSettlementConfigurationAndTeardownCannotReclaimThePreviousRegistry() {
    let first = TW.SnapTargets(), second = TW.SnapTargets(), registration = TWSnapSettlementRegistration(), calls = SnapSettlementCalls()
    registration.appear(in: first) { calls.first += 1 }
    registration.updateTargets(in: second) { calls.second += 1 }
    registration.configure(in: first) { calls.first += 100 }
    registration.disappear(from: first)
    first.performSettlement(); second.performSettlement()
    #expect(calls.first == 0 && calls.second == 1)
    registration.disappear(from: second)
}

@MainActor @Test func retiredSettlementOwnerCannotClearAnotherActiveOwnersAction() {
    let targets = TW.SnapTargets(), first = TWSnapSettlementRegistration(), second = TWSnapSettlementRegistration(), calls = SnapSettlementCalls()
    first.appear(in: targets) { calls.first += 1 }
    second.appear(in: targets) { calls.second += 1 }
    first.updatePhase(.animating); first.updatePhase(.idle)
    first.configure(in: targets) { calls.first += 100 }
    first.disappear(from: targets)
    targets.performSettlement()
    #expect(calls.first == 0 && calls.second == 1)
    second.disappear(from: targets)
}

@MainActor @Test func latestSettlementOwnerDisappearanceRestoresTheRemainingActiveOwner() {
    let targets = TW.SnapTargets(), first = TWSnapSettlementRegistration(), second = TWSnapSettlementRegistration(), calls = SnapSettlementCalls()
    first.appear(in: targets) { calls.first += 1 }
    second.appear(in: targets) { calls.second += 1 }
    second.disappear(from: targets)
    targets.performSettlement()
    #expect(calls.first == 1 && calls.second == 0)
    first.disappear(from: targets)
}

@MainActor @Test func animatingCurrentSettlementOwnerDoesNotRunAnOlderOwnersAction() {
    let targets = TW.SnapTargets(), first = TWSnapSettlementRegistration(), second = TWSnapSettlementRegistration(), calls = SnapSettlementCalls()
    first.appear(in: targets) { calls.first += 1 }
    second.appear(in: targets) { calls.second += 1 }
    second.updatePhase(.animating)
    first.configure(in: targets) { calls.first += 100 }
    targets.performSettlement()
    #expect(calls.first == 0 && calls.second == 0)
    second.updatePhase(.idle); targets.performSettlement()
    #expect(calls.first == 0 && calls.second == 1)
    second.disappear(from: targets); first.disappear(from: targets)
}

@MainActor @Test func settlementPhaseRemainsLiveAcrossRegistryHandoff() {
    let first = TW.SnapTargets(), second = TW.SnapTargets(), registration = TWSnapSettlementRegistration(), calls = SnapSettlementCalls()
    registration.appear(in: first) { calls.first += 1 }
    registration.updatePhase(.animating)
    registration.updateTargets(in: second) { calls.second += 1 }
    first.performSettlement(); second.performSettlement()
    #expect(calls.first == 0 && calls.second == 0)
    registration.updatePhase(.idle); second.performSettlement()
    #expect(calls.first == 0 && calls.second == 1)
    registration.disappear(from: second)
}

@MainActor @Test func settlementCachesPhaseBeforeAppearanceAndStopsAfterDisappearance() {
    let targets = TW.SnapTargets(), registration = TWSnapSettlementRegistration(), calls = SnapSettlementCalls()
    registration.updatePhase(.animating)
    registration.appear(in: targets) { calls.first += 1 }
    targets.performSettlement(); #expect(calls.first == 0)
    registration.updatePhase(.idle); targets.performSettlement(); #expect(calls.first == 1)
    registration.disappear(from: targets)
    registration.updatePhase(.idle); registration.scrollOffsetChanged(); targets.performSettlement()
    #expect(calls.first == 1)
}

@MainActor @Test func releasingLatestSettlementRegistrationPreservesOtherActiveOwners() {
    let targets = TW.SnapTargets(), first = TWSnapSettlementRegistration(), calls = SnapSettlementCalls()
    first.appear(in: targets) { calls.first += 1 }
    var second: TWSnapSettlementRegistration? = TWSnapSettlementRegistration()
    second?.appear(in: targets) { calls.second += 1 }
    second = nil
    targets.performSettlement()
    #expect(calls.first == 1 && calls.second == 0)
    first.disappear(from: targets)
}

#if os(macOS)
import AppKit
import Observation

@MainActor @Observable private final class SnapSettlementHandoffState {
    let first = TW.SnapTargets(), second = TW.SnapTargets()
    var useSecond = false
    var prefix: CGFloat = 0
    var position = ScrollPosition(idType: Int.self, y: 0)
    @ObservationIgnored var phases: [ScrollPhase] = []
}
private struct SnapSettlementHandoffScene: View {
    @Bindable var state: SnapSettlementHandoffState
    var body: some View {
        ScrollView {
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: state.prefix)
                    ForEach(0..<20) { index in Text("A \(index)").frame(width: 80, height: 80).snapTarget(in: state.first) }
                }.snapTargetLayout(in: state.first).opacity(state.useSecond ? 0 : 1)
                    .allowsHitTesting(!state.useSecond).accessibilityHidden(state.useSecond)
                VStack(spacing: 0) {
                    ForEach(0..<20) { index in Text("B \(index)").frame(width: 80, height: 100).snapTarget(in: state.second) }
                }.snapTargetLayout(in: state.second).opacity(state.useSecond ? 1 : 0)
                    .allowsHitTesting(state.useSecond).accessibilityHidden(!state.useSecond)
            }
        }.scrollPosition($state.position)
            .snap(.center, targets: state.useSecond ? state.second : state.first)
            .onScrollPhaseChange { _, phase in state.phases.append(phase) }
            .frame(width: 100, height: 100)
    }
}
@MainActor private final class SnapSettlementNativeOffsets { var values: [CGFloat] = [] }

extension NativeControlTests {
    @Test func retiredSnapRegistryCannotMoveTheNativeViewportAfterBehaviorHandoff() async throws {
        let state = SnapSettlementHandoffState()
        let host = NSHostingView(rootView: SnapSettlementHandoffScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        func findScroll(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScroll($0) }.first
        }
        host.layoutSubtreeIfNeeded()
        for _ in 0..<100 {
            if state.first.frames().count == 20 && state.second.frames().count == 20 { break }
            try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
        }
        try #require(state.first.frames().count == 20 && state.second.frames().count == 20)
        let scroll = try #require(findScroll(host)), document = try #require(scroll.documentView)
        state.position.scrollTo(y: 390); host.layoutSubtreeIfNeeded()
        for _ in 0..<100 {
            if abs(scroll.contentView.bounds.minY - 390) < 0.5 { break }
            try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
        }
        try #require(abs(scroll.contentView.bounds.minY - 390) < 0.5)
        state.useSecond = true; host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
        let phaseStart = state.phases.count
        withAnimation(.linear(duration: 0.1)) { state.position.scrollTo(y: 400) }
        var ready = false, stable = 0
        for _ in 0..<100 {
            if state.phases.dropFirst(phaseStart).contains(.animating), state.phases.last == .idle,
               abs(scroll.contentView.bounds.minY - 400) < 0.5 { stable += 1 } else { stable = 0 }
            if stable >= 3 { ready = true; break }
            try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
        }
        try #require(ready, "The real B behavior must complete its native request at B's 400pt anchor, distinct from A's 390pt anchor")
        try #require(findScroll(host) === scroll)
        let frames = state.second.frames(), size = document.bounds.size
        let offsets = SnapSettlementNativeOffsets(), clip = scroll.contentView
        clip.postsBoundsChangedNotifications = true
        let observer = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: clip, queue: nil) { [weak clip] _ in
            MainActor.assumeIsolated { if let clip { offsets.values.append(clip.bounds.minY) } }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        state.prefix = 13; host.layoutSubtreeIfNeeded()
        stable = 0
        for _ in 0..<100 {
            let changed = state.first.frames().map(\.minY).min().map { abs($0 - 13) < 0.5 } ?? false
            if changed, abs(scroll.contentView.bounds.minY - 400) < 0.5 { stable += 1 } else { stable = 0 }
            if stable >= 3 { break }
            try await Task.sleep(for: .milliseconds(10)); host.layoutSubtreeIfNeeded()
        }
        #expect(stable >= 3)
        #expect(state.second.frames() == frames && document.bounds.size == size)
        #expect(offsets.values.allSatisfy { abs($0 - 400) < 0.5 }, "Changing retired A content cannot cause the observed 400→403→400 native viewport jump: \(offsets.values)")
        #expect(abs(scroll.contentView.bounds.minY - 400) < 0.5)
    }
}
#endif
