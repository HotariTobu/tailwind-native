import SwiftUI
import Testing
@testable import swiftui

@Test func transitionCurvesUseCSSBezierValues() {
    #expect(abs(TW.Ease.linear.native.value(at: 0.5) - 0.5) < 0.001)
    #expect(abs(TW.Ease.in.native.value(at: 0.5) - 0.324815) < 0.001)
    #expect(abs(TW.Ease.out.native.value(at: 0.5) - 0.839245) < 0.001)
    #expect(abs(TW.Ease.inOut.native.value(at: 0.5) - 0.775561) < 0.001)
    let overshoot = TW.Ease(0.5, 0, 0.5, 2)
    #expect(overshoot.native.value(at: 0.75) > 1)
}

@Test func bounceUsesTwoDistinctNativeTimingCurves() {
    let timeline = TW.keyframes(initialValue: 0, frames: twBounceFrames)
    #expect(timeline.duration == 1)
    #expect(timeline.value(time: 0) == -0.25)
    #expect(abs(timeline.value(time: 0.25) + 0.20981125) < 0.001)
    #expect(abs(timeline.value(time: 0.5)) < 0.001)
    #expect(abs(timeline.value(time: 0.75) + 0.20981125) < 0.001)
    #expect(timeline.value(time: 1) == -0.25)
}

@Test func pingReachesItsFinalFrameAtThreeQuartersOfTheNativeTimeline() {
    let timeline = TW.keyframes(initialValue: 0, frames: twPingFrames)
    #expect(timeline.duration == 1)
    #expect(timeline.value(time: 0) == 0)
    #expect(abs(timeline.value(time: 0.375) - 0.839245) < 0.001)
    #expect(timeline.value(time: 0.75) == 1)
    #expect(timeline.value(time: 0.9) == 1)
    #expect(timeline.value(time: 1) == 1)
}

@Test func pulseUsesTheNativeTwoSecondKeyframeTimeline() {
    let timeline = TW.keyframes(initialValue: 1, frames: twPulseFrames)
    #expect(timeline.duration == 2)
    #expect(timeline.value(time: 0) == 1)
    #expect(abs(timeline.value(time: 0.25) - 0.9323464) < 0.001)
    #expect(abs(timeline.value(time: 0.5) - 0.75) < 0.001)
    #expect(abs(timeline.value(time: 1) - 0.5) < 0.001)
    #expect(abs(timeline.value(time: 1.5) - 0.75) < 0.001)
    #expect(abs(timeline.value(time: 2) - 1) < 0.001)
}

#if os(macOS)
import AppKit
import Combine

@MainActor private final class SpinFrames { var values: [CGRect] = [] }

@MainActor private final class MotionState: ObservableObject {
    @Published var enabled = false
    var animations: [Animation?] = []
    var reduced: [Bool] = []
    var safe: [Bool] = []
    var highContrast: [Bool] = []
}

@MainActor private final class TriggeredKeyframeState: ObservableObject {
    @Published var trigger = 0
    @Published var paused = false
    @Published var delay = 0.0
    @Published var loopFrames = [TW.Keyframe(2, at: 200, ease: .linear)]
    @Published var enabled = true
    @Published var iterations = 1.0
    @Published var fillMode = TW.AnimationFillMode.both
    @Published var triggeredFrames = [TW.Keyframe(2, at: 200, ease: .linear)]
    @Published var direction = TW.AnimationDirection.normal
}

private struct TriggeredKeyframeScene: View {
    @ObservedObject var state: TriggeredKeyframeState
    let frames: SpinFrames
    var body: some View {
        Color.red.frame(width: 20, height: 20)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.values.append($0) }
            .animateKeyframes(initialValue: 1, frames: state.triggeredFrames,
                trigger: state.trigger, enabled: state.enabled, iterations: state.iterations, direction: state.direction, delay: state.delay, fillMode: state.fillMode, paused: state.paused) { view, value in view.scaleEffect(value) }
            .frame(width: 100, height: 100)
    }
}

private struct RepeatingKeyframeDirectionScene: View {
    @ObservedObject var state: TriggeredKeyframeState
    let frames: SpinFrames
    var body: some View {
        Color.red.frame(width: 20, height: 20)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.values.append($0) }
            .animateKeyframes(initialValue: 1, frames: state.loopFrames, enabled: state.enabled,
                direction: state.direction, delay: state.delay, fillMode: state.fillMode, paused: state.paused) { view, value in view.scaleEffect(value) }
            .frame(width: 100, height: 100)
    }
}

@MainActor private final class StandardPauseState: ObservableObject {
    @Published var paused = true
    @Published var enabled = true
}
private enum StandardPauseKind: CaseIterable { case spin, ping, bounce }
private struct StandardPauseScene: View {
    @ObservedObject var state: StandardPauseState
    let kind: StandardPauseKind
    let frames: SpinFrames
    var body: some View {
        let rectangle = Color.red.frame(width: 20, height: 10)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.values.append($0) }
        Group {
            switch kind {
            case .spin: rectangle.animateSpin(state.enabled, paused: state.paused)
            case .ping: rectangle.animatePing(state.enabled, paused: state.paused)
            case .bounce: rectangle.animateBounce(state.enabled, paused: state.paused)
            }
        }.frame(width: 100, height: 100)
    }
}

private struct MotionScene: View {
    @ObservedObject var state: MotionState
    var body: some View {
        Color.red.size(10).opacityPercent(state.enabled ? 100 : 50)
            .transaction { state.animations.append($0.animation) }
            .transition(value: state.enabled)
            .motionReduce { view, active in view.transaction { _ in state.reduced.append(active) } }
            .motionSafe { view, active in view.transaction { _ in state.safe.append(active) } }
            .contrastMore { view, active in view.transaction { _ in state.highContrast.append(active) } }
    }
}

private final class AnimationCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: AnimationContext<Double>?
    func capture<V>(_ context: AnimationContext<V>) where V: VectorArithmetic {
        lock.withLock { stored = context.withState(AnimationState<Double>()) }
    }
    func context() -> AnimationContext<Double>? { lock.withLock { stored } }
}

private struct CapturingAnimation: CustomAnimation {
    let base: Animation
    let capture: AnimationCapture
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.base == rhs.base && lhs.capture === rhs.capture }
    func hash(into hasher: inout Hasher) { hasher.combine(base); hasher.combine(ObjectIdentifier(capture)) }
    func animate<V>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? where V: VectorArithmetic {
        capture.capture(context)
        return base.animate(value: value, time: time, context: &context)
    }
}

extension NativeControlTests {
    @Test func repeatingKeyframeDelaysApplyOnceAndSeekOnTheNativeView() throws {
        _ = NSApplication.shared
        let state = TriggeredKeyframeState()
        state.delay = 200
        state.paused = true
        let frames = SpinFrames()
        let host = NSHostingView(rootView: RepeatingKeyframeDirectionScene(state: state, frames: frames))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 100, height: 100), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderBack(nil)
        defer { window.close() }
        func advance(_ seconds: Double) {
            host.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, seconds, false); host.layoutSubtreeIfNeeded()
        }
        func width() throws -> CGFloat { try #require(frames.values.last).width }
        let running = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        advance(0.1)
        #expect(abs(try width() - 20) < 0.01)
        state.paused = false
        advance(0.1)
        #expect(abs(try width() - 20) < 0.01)
        advance(0.2)
        if running {
            // Other native rendering tests can occupy the main actor while the
            // run loop is advancing. Observe a frame instead of assuming its phase.
            for _ in 0..<100 {
                let value = try width()
                if value > 25 && value < 36 { break }
                advance(0.01)
            }
        }
        let first = try width()
        if running { #expect(first > 25 && first < 36) }
        advance(0.2)
        #expect(abs(try width() - first) < 5)
        state.delay = -100
        advance(0.03)
        let negative = try width()
        if running { #expect(negative > 28 && negative < 39) }
        advance(0.2)
        #expect(abs(try width() - negative) < 5)
        state.direction = .alternate; state.delay = -250
        advance(0.03)
        let reversed = try width()
        advance(0.2)
        if running { #expect(abs(try width() + reversed - 60) < 5) }
        state.enabled = false
        advance(0.05)
        #expect(abs(try width() - 20) < 0.01)
        state.delay = 200; state.enabled = true
        advance(0.1)
        #expect(abs(try width() - 20) < 0.01)
        state.enabled = false
        advance(0.4)
        #expect(abs(try width() - 20) < 0.01)
        state.loopFrames = [.init(3, at: 0)]; state.delay = 1000; state.enabled = true
        advance(0.1)
        #expect(abs(try width() - (running ? 60 : 20)) < 0.01)
    }

    @Test func triggeredKeyframesPauseTheirDelayAndResumeTheNativeView() throws {
        _ = NSApplication.shared
        let state = TriggeredKeyframeState()
        state.paused = true; state.delay = 300
        state.triggeredFrames = [TW.Keyframe(3, at: 2000, ease: .linear)]
        let frames = SpinFrames()
        let host = NSHostingView(rootView: TriggeredKeyframeScene(state: state, frames: frames))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 100, height: 100), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderBack(nil)
        defer { window.close() }
        func advance(_ seconds: Double) {
            host.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, seconds, false); host.layoutSubtreeIfNeeded()
        }
        func width() throws -> CGFloat { try #require(frames.values.last).width }
        advance(0.1)
        state.trigger += 1
        advance(0.4)
        #expect(abs(try width() - 20) < 0.01)
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        state.paused = false
        advance(0.1)
        state.paused = true
        advance(0.1)
        #expect(abs(try width() - 20) < 0.01)
        advance(0.4)
        #expect(abs(try width() - 20) < 0.01)
        state.paused = false
        advance(0.4)
        for _ in 0..<100 {
            if try width() > 22 { break }
            advance(0.01)
        }
        state.paused = true
        advance(0.1)
        let held = try width()
        #expect(held > 22 && held < 55)
        advance(0.4)
        #expect(abs(try width() - held) < 0.01)
        state.paused = false
        advance(0.3)
        #expect(try width() > held + 2)
        state.paused = true; state.trigger += 1
        advance(0.1)
        #expect(abs(try width() - 20) < 0.01)
        state.enabled = false
        advance(0.1)
        #expect(abs(try width() - 20) < 0.01)
    }

    @Test func triggeredKeyframeDelaysHoldSeekAndCancelOnTheNativeView() throws {
        _ = NSApplication.shared
        let state = TriggeredKeyframeState()
        state.delay = 200; state.iterations = 2
        let frames = SpinFrames()
        let host = NSHostingView(rootView: TriggeredKeyframeScene(state: state, frames: frames))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 100, height: 100), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderBack(nil)
        defer { window.close() }
        func advance(_ seconds: Double) {
            host.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, seconds, false); host.layoutSubtreeIfNeeded()
        }
        func width() throws -> CGFloat { try #require(frames.values.last).width }
        let running = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        advance(0.1)
        #expect(abs(try width() - 20) < 0.01)
        state.trigger += 1
        advance(0.1)
        #expect(abs(try width() - 20) < 0.01)
        advance(0.2)
        if running { #expect(try width() > 25 && width() < 36) }
        advance(0.2)
        if running { #expect(try width() > 25 && width() < 36) }
        advance(0.25)
        #expect(abs(try width() - (running ? 40 : 20)) < 0.01)
        state.delay = -100
        advance(0.03)
        if running { #expect(try width() > 28 && width() < 38) }
        state.delay = -1000
        advance(0.05)
        #expect(abs(try width() - (running ? 40 : 20)) < 0.01)
        state.enabled = false; state.delay = 500
        advance(0.05)
        state.enabled = true
        advance(0.1)
        #expect(abs(try width() - 20) < 0.01)
        state.enabled = false
        advance(0.7)
        #expect(abs(try width() - 20) < 0.01)
    }

    @Test func repeatingKeyframesReactToDirectionChangesOnTheNativeView() throws {
        _ = NSApplication.shared
        let state = TriggeredKeyframeState()
        let frames = SpinFrames()
        let host = NSHostingView(rootView: RepeatingKeyframeDirectionScene(state: state, frames: frames))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 100, height: 100),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        func advance(_ seconds: Double) {
            host.layoutSubtreeIfNeeded()
            CFRunLoopRunInMode(.defaultMode, seconds, false)
            host.layoutSubtreeIfNeeded()
        }
        advance(0.3)
        for direction in [TW.AnimationDirection.alternate, .reverse] {
            state.direction = direction
            advance(0.45)
            frames.values.removeAll()
            advance(0.45)
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let values = frames.values.map(\.width)
                #expect(values.count >= 6)
                let differences = zip(values, values.dropFirst()).map { $1 - $0 }
                #expect(differences.contains { $0 < -0.1 && $0 > -5 })
                if direction == .alternate { #expect(differences.contains { $0 > 0.1 && $0 < 5 }) }
                else { #expect(!differences.contains { $0 > 0.1 && $0 < 5 }) }
            }
        }
    }

    @Test func standardAnimationsKeepTheirNativeGeometryWhilePausedAndResume() throws {
        _ = NSApplication.shared
        for kind in StandardPauseKind.allCases {
            let state = StandardPauseState()
            let frames = SpinFrames()
            let host = NSHostingView(rootView: StandardPauseScene(state: state, kind: kind, frames: frames))
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 100, height: 100),
                styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderBack(nil)
            defer { window.close() }
            func advance(_ seconds: Double) {
                host.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, seconds, false)
                host.layoutSubtreeIfNeeded()
            }
            func rect() throws -> CGRect { try #require(frames.values.last) }
            func distance(_ a: CGRect, _ b: CGRect) -> Double {
                max(abs(a.minX - b.minX), abs(a.minY - b.minY), abs(a.width - b.width), abs(a.height - b.height))
            }
            advance(0.15)
            let initial = try rect()
            state.paused = false
            advance(0.2)
            state.paused = true
            advance(0.05)
            let held = try rect()
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(distance(initial, held) > 0.02) }
            advance(0.2)
            #expect(try distance(held, rect()) < 0.02)
            state.paused = false
            advance(0.15)
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(try distance(held, rect()) > 0.02) }
            state.enabled = false; state.paused = true
            advance(0.05)
            let disabled = try rect()
            #expect(abs(disabled.width - 20) < 0.02 && abs(disabled.height - 10) < 0.02)
        }
    }

    @Test func repeatingKeyframesPauseAndResumeWithoutSeekingOrRestartingTheDelay() throws {
        _ = NSApplication.shared
        let state = TriggeredKeyframeState()
        state.paused = true
        state.loopFrames = [.init(2, at: 1000, ease: .linear)]
        let frames = SpinFrames()
        let host = NSHostingView(rootView: RepeatingKeyframeDirectionScene(state: state, frames: frames))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 100, height: 100),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        func advance(_ seconds: Double) {
            host.layoutSubtreeIfNeeded()
            CFRunLoopRunInMode(.defaultMode, seconds, false)
            host.layoutSubtreeIfNeeded()
        }
        func width() throws -> Double { try #require(frames.values.last).width }
        advance(0.3)
        #expect(abs(try width() - 20) < 0.02)
        state.paused = false
        advance(0.2)
        state.paused = true
        advance(0.1)
        let held = try width()
        advance(0.4)
        #expect(abs(try width() - held) < 0.02)
        state.paused = false
        advance(0.2)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            #expect(try width() > held + 2 && width() < held + 7)
        }
        state.paused = true; state.delay = -1250; state.direction = .alternate
        state.loopFrames = [.init(2, at: 0), .init(4, at: 1000, ease: .in)]
        advance(0.2)
        let reverseHeld = try width()
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            #expect(abs(reverseHeld - (2 + 2 * TW.Ease.in.native.value(at: 0.75)) * 20) < 0.02)
        }
        advance(0.3)
        #expect(abs(try width() - reverseHeld) < 0.02)
        state.paused = false
        advance(0.2)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(try width() < reverseHeld - 4 && width() > 40) }
        state.paused = true; state.delay = 300; state.direction = .normal; state.fillMode = .forwards
        state.loopFrames = [.init(3, at: 0)]
        advance(0.4)
        #expect(abs(try width() - 20) < 0.02)
        state.paused = false
        advance(0.1)
        state.paused = true
        advance(0.4)
        #expect(abs(try width() - 20) < 0.02)
        state.paused = false
        advance(0.3)
        let expected = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 20.0 : 60.0
        #expect(abs(try width() - expected) < 0.02)
        state.paused = true
        advance(0.1)
        #expect(abs(try width() - expected) < 0.02)
        state.enabled = false
        advance(0.1)
        #expect(abs(try width() - 20) < 0.02)
    }

    @Test func repeatingFillModesRespectTheInitialDelayAndInstantaneousEnd() throws {
        _ = NSApplication.shared
        for mode in TW.AnimationFillMode.allCases {
            let state = TriggeredKeyframeState()
            state.fillMode = mode; state.delay = 300
            state.loopFrames = [.init(2, at: 0), .init(3, at: 200, ease: .linear)]
            let frames = SpinFrames()
            let host = NSHostingView(rootView: RepeatingKeyframeDirectionScene(state: state, frames: frames))
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 100, height: 100),
                styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderBack(nil)
            defer { window.close() }
            func advance(_ seconds: Double) {
                host.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, seconds, false)
                host.layoutSubtreeIfNeeded()
            }
            func expectWidth(_ width: Double) throws {
                let expected = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 20 : width
                #expect(abs(try #require(frames.values.last).width - expected) < 0.02, "Fill mode \(mode)")
            }
            advance(0.1)
            try expectWidth(mode.fillsBefore ? 40 : 20)
            advance(0.3)
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let width = try #require(frames.values.last).width
                #expect(width > 40 && width < 60)
            }
            advance(0.2)
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let width = try #require(frames.values.last).width
                #expect(width > 40 && width < 60)
            }
            state.loopFrames = [.init(3, at: 0)]
            advance(0.1)
            try expectWidth(mode.fillsBefore ? 60 : 20)
            advance(0.3)
            try expectWidth(mode.fillsAfter ? 60 : 20)
            state.enabled = false
            advance(0.1)
            #expect(abs(try #require(frames.values.last).width - 20) < 0.02)
        }
    }

    @Test func fillModesKeepNativeViewsAndApplyOnlyInTheirRequestedPhases() throws {
        _ = NSApplication.shared
        for mode in TW.AnimationFillMode.allCases {
            let state = TriggeredKeyframeState()
            state.fillMode = mode
            state.delay = 300
            state.triggeredFrames = [.init(2, at: 0), .init(3, at: 200, ease: .linear)]
            let frames = SpinFrames()
            let host = NSHostingView(rootView: TriggeredKeyframeScene(state: state, frames: frames))
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 100, height: 100),
                styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderBack(nil)
            defer { window.close() }
            func advance(_ seconds: Double) {
                host.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, seconds, false)
                host.layoutSubtreeIfNeeded()
            }
            func expectWidth(_ width: Double) throws {
                let expected = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 20 : width
                #expect(abs(try #require(frames.values.last).width - expected) < 0.02, "Fill mode \(mode)")
            }
            advance(0.1)
            try expectWidth(mode.fillsBefore ? 40 : 20)
            state.trigger += 1
            advance(0.1)
            try expectWidth(mode.fillsBefore ? 40 : 20)
            advance(0.3)
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let width = try #require(frames.values.last).width
                #expect(width > 40 && width < 60)
            }
            advance(0.3)
            try expectWidth(mode.fillsAfter ? 60 : 20)
            state.enabled = false
            advance(0.1)
            #expect(abs(try #require(frames.values.last).width - 20) < 0.02)
        }
    }

    @Test func fractionalKeyframesHoldTheirPartialEndpointOnTheNativeView() throws {
        _ = NSApplication.shared
        let state = TriggeredKeyframeState()
        let frames = SpinFrames()
        state.iterations = 0.25
        let host = NSHostingView(rootView: TriggeredKeyframeScene(state: state, frames: frames))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 100, height: 100),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        func advance(_ seconds: Double) {
            host.layoutSubtreeIfNeeded()
            CFRunLoopRunInMode(.defaultMode, seconds, false)
            host.layoutSubtreeIfNeeded()
        }
        advance(0.1)
        state.trigger += 1
        advance(0.2)
        func expectWidth(_ width: Double) throws {
            let expected = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 20 : width
            #expect(abs(try #require(frames.values.last).width - expected) < 0.02)
        }
        try expectWidth(25)
        for (count, direction, delay, width) in [
            (1.25, TW.AnimationDirection.reverse, 0.0, 35.0),
            (1.25, .alternate, 0, 35), (2.5, .alternateReverse, 0, 30),
            (0, .normal, 0, 20), (0, .reverse, 0, 40),
            (1.25, .alternate, -500, 35), (0.25, .normal, 100, 25)
        ] {
            state.iterations = count; state.direction = direction; state.delay = delay
            state.trigger += 1
            advance(0.7)
            try expectWidth(width)
        }
        advance(0.2)
        try expectWidth(25)
        state.enabled = false
        advance(0.1)
        #expect(abs(try #require(frames.values.last).width - 20) < 0.02)
    }

    @Test func triggeredKeyframesPlayOnceHoldAndRestartOnTheNativeView() throws {
        _ = NSApplication.shared
        let state = TriggeredKeyframeState()
        let frames = SpinFrames()
        let host = NSHostingView(rootView: TriggeredKeyframeScene(state: state, frames: frames))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 100, height: 100),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        func advance(_ seconds: Double) {
            host.layoutSubtreeIfNeeded()
            CFRunLoopRunInMode(.defaultMode, seconds, false)
            host.layoutSubtreeIfNeeded()
        }
        advance(0.1)
        #expect(abs(try #require(frames.values.last).width - 20) < 0.01)
        state.trigger = 1
        advance(0.1)
        let middle = try #require(frames.values.last).width
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(middle > 20 && middle < 40) }
        advance(0.25)
        let completed = try #require(frames.values.last).width
        #expect(abs(completed - (NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 20 : 40)) < 0.01)
        advance(0.25)
        #expect(try #require(frames.values.last).width == completed)
        state.trigger = 2
        advance(0.06)
        let restarted = try #require(frames.values.last).width
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(restarted > 20 && restarted < 36) }
        state.enabled = false
        advance(0.05)
        #expect(abs(try #require(frames.values.last).width - 20) < 0.01)
        state.iterations = 2
        state.enabled = true
        advance(0.3)
        let secondCycle = try #require(frames.values.last).width
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(secondCycle > 20 && secondCycle < 40) }
        advance(0.2)
        #expect(abs(try #require(frames.values.last).width - completed) < 0.01)
        state.iterations = 3
        advance(0.06)
        let changedCount = try #require(frames.values.last).width
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(changedCount > 20 && changedCount < 36) }
        advance(0.65)
        #expect(abs(try #require(frames.values.last).width - completed) < 0.01)
        state.direction = .reverse
        state.iterations = 2
        advance(0.1)
        let reverseMiddle = try #require(frames.values.last).width
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(reverseMiddle > 20 && reverseMiddle < 40) }
        advance(0.45)
        #expect(abs(try #require(frames.values.last).width - 20) < 0.01)
        state.direction = .alternate
        advance(0.5)
        #expect(abs(try #require(frames.values.last).width - 20) < 0.01)
    }

    @Test func bounceUsesItsNativeHeightAndCanBeDisabled() throws {
        _ = NSApplication.shared
        let frames = SpinFrames()
        func scene(_ enabled: Bool, height: CGFloat = 40) -> some View {
            Color.red.frame(width: 20, height: height)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.values.append($0) }
                .animateBounce(enabled).frame(width: 80, height: 80)
        }
        let host = NSHostingView(rootView: scene(true))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 80, height: 80),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.65, false)
        let samples = frames.values
        try #require(!samples.isEmpty)
        #expect(samples.allSatisfy { abs($0.width - 20) < 0.01 && abs($0.height - 40) < 0.01 })
        #expect(samples.allSatisfy { $0.minY >= 9.99 && $0.minY <= 20.01 })
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            #expect(try #require(samples.map(\.minY).max()) - #require(samples.map(\.minY).min()) > 8)
        }
        host.rootView = scene(false, height: 20)
        host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.05, false)
        let stopped = try #require(frames.values.last)
        #expect(abs(stopped.minY - 30) < 0.01 && abs(stopped.height - 20) < 0.01)
        CFRunLoopRunInMode(.defaultMode, 0.2, false)
        #expect(frames.values.last == stopped)
        frames.values.removeAll()
        host.rootView = scene(true, height: 20)
        host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 1.2, false)
        try #require(!frames.values.isEmpty)
        #expect(frames.values.allSatisfy { $0.minY >= 24.99 && $0.minY <= 30.01 })
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let minimum = try #require(frames.values.map(\.minY).min())
            let maximum = try #require(frames.values.map(\.minY).max())
            #expect(maximum - minimum > 4, "Resumed range: \(minimum)...\(maximum)")
        }
    }

    @Test func pingScalesNativeContentAndCanBeDisabled() throws {
        _ = NSApplication.shared
        let frames = SpinFrames()
        func scene(_ enabled: Bool) -> some View {
            Color.red.frame(width: 20, height: 20)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.values.append($0) }
                .animatePing(enabled).frame(width: 80, height: 80)
        }
        let host = NSHostingView(rootView: scene(true))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 80, height: 80),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.4, false)
        host.layoutSubtreeIfNeeded()
        let frame = try #require(frames.values.last)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(abs(frame.width - 20) < 0.01) }
        else { #expect(frame.width > 30 && frame.width <= 40) }
        #expect(abs(frame.midX - 40) < 0.01 && abs(frame.midY - 40) < 0.01)
        host.rootView = scene(false)
        host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.05, false)
        let stopped = try #require(frames.values.last)
        #expect(abs(stopped.width - 20) < 0.01 && abs(stopped.height - 20) < 0.01)
        CFRunLoopRunInMode(.defaultMode, 0.25, false)
        #expect(frames.values.last == stopped)
        host.rootView = scene(true)
        host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.4, false)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(frames.values.last == stopped) }
        else { #expect(try #require(frames.values.last).width > 30) }
    }

    @Test func spinMovesNativeContentAndCanBeDisabled() throws {
        _ = NSApplication.shared
        let frames = SpinFrames()
        func scene(_ enabled: Bool) -> some View {
            Color.clear.frame(width: 40, height: 40)
                .overlay(alignment: .top) {
                    Color.red.frame(width: 12, height: 4)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.values.append($0) }
                }
                .animateSpin(enabled).frame(width: 80, height: 80)
        }
        let host = NSHostingView(rootView: scene(true))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 80, height: 80),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.35, false)
        host.layoutSubtreeIfNeeded()
        let first = try #require(frames.values.first)
        let last = try #require(frames.values.last)
        let distance = hypot(first.midX - last.midX, first.midY - last.midY)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(distance < 1) }
        else { #expect(distance > 15) }
        host.rootView = scene(false)
        host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.05, false)
        let stopped = try #require(frames.values.last)
        #expect(abs(stopped.width - 12) < 0.01 && abs(stopped.height - 4) < 0.01)
        CFRunLoopRunInMode(.defaultMode, 0.25, false)
        #expect(frames.values.last == stopped)
        host.rootView = scene(true)
        host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.35, false)
        let resumed = try #require(frames.values.last)
        let resumedDistance = hypot(resumed.midX - stopped.midX, resumed.midY - stopped.midY)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(resumedDistance < 1) }
        else { #expect(resumedDistance > 15) }
    }

    @Test func nativeTransitionsFollowCurrentReduceMotionPreference() throws {
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let state = MotionState()
        let host = NSHostingView(rootView: MotionScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 40, height: 40),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        state.animations.removeAll()
        state.enabled = true
        CFRunLoopRunInMode(.defaultMode, 0.03, false)
        host.layoutSubtreeIfNeeded()
        try #require(!state.animations.isEmpty)
        #expect(state.animations.contains { $0 != nil } == !reduced)
        #expect(state.reduced.last == reduced)
        #expect(state.safe.last == !reduced)
        #expect(state.highContrast.last == NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast)
    }

    @Test func nativeTransitionEvaluatesMillisecondsAndDelay() throws {
        _ = NSApplication.shared
        let capture = AnimationCapture()
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        view.wantsLayer = true
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 10, height: 10),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderBack(nil)
        defer { window.close() }
        NSAnimationContext.animate(Animation(CapturingAnimation(base: TW.transition(), capture: capture))) {
            view.animator().alphaValue = 0
        }
        CFRunLoopRunInMode(.defaultMode, 0.05, false)
        var context = try #require(capture.context())
        context.isLogicallyComplete = false
        let animation = TW.transition(duration: 200, delay: 100, ease: .linear)
        #expect(abs(try #require(animation.animate(value: 1.0, time: 0.05, context: &context))) < 0.001)
        #expect(abs(try #require(animation.animate(value: 1.0, time: 0.2, context: &context)) - 0.5) < 0.001)
        let finished = animation.animate(value: 1.0, time: 0.4, context: &context)
        #expect(finished == nil || finished == 1)
        var advancedContext = context.withState(AnimationState<Double>())
        advancedContext.isLogicallyComplete = false
        let advanced = TW.transition(duration: 200, delay: -100, ease: .linear)
        #expect(abs(try #require(advanced.animate(value: 1.0, time: 0, context: &advancedContext)) - 0.5) < 0.001)
        #expect(abs(try #require(advanced.animate(value: 1.0, time: 0.05, context: &advancedContext)) - 0.75) < 0.001)
    }
}
#endif
