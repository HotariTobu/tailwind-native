import SwiftUI
import Testing
@testable import swiftui

@MainActor @Test func customKeyframesUseAbsoluteMillisecondsAndSegmentEasing() {
    let frames: [TW.Keyframe] = [
        .init(10, at: 100, ease: .linear), .init(-10, at: 300, ease: .linear),
        .init(-10, at: 400, ease: .linear), .init(0, at: 500, ease: .in)
    ]
    let timeline = TW.keyframes(initialValue: 0, frames: frames)
    #expect(abs(timeline.duration - 0.5) < 0.0001)
    for (time, value) in [(0.0, 0.0), (0.05, 5), (0.1, 10), (0.2, 0), (0.3, -10), (0.35, -10), (0.5, 0)] {
        #expect(abs(timeline.value(time: time) - value) < 0.001)
    }
    #expect(abs(timeline.value(time: 0.45) - (-10 + 10 * TW.Ease.in.native.value(at: 0.5))) < 0.001)
}

@MainActor @Test func aZeroTimeKeyframeOverridesTheInitialNativeValue() {
    let timeline = TW.keyframes(initialValue: -1, frames: [.init(99, at: 0), .init(5, at: 100, ease: .linear)])
    #expect(timeline.value(time: 0) == 99)
    #expect(abs(timeline.value(time: 0.05) - 52) < 0.001)
    #expect(timeline.value(time: 0.1) == 5)
}

#if os(macOS)
@MainActor @Test func customKeyframesUseUnderlyingValueWhenDisabled() throws {
    let view = Color.red.frame(width: 20, height: 20)
        .animateKeyframes(initialValue: 1, frames: [.init(0.2, at: 0), .init(0.4, at: 100)], enabled: false) { view, value in
            view.opacity(value)
        }
    #expect(try pixel(view, x: 10, y: 10)[3] == 255)
}
#endif

@MainActor @Test func zeroDurationKeyframesHaveAConstantNativeTimeline() {
    let timeline = TW.keyframes(initialValue: -1, frames: [.init(3, at: 0)])
    #expect(timeline.duration == 0)
    #expect(timeline.value(time: 0) == 3)
    #expect(timeline.value(time: 1) == 3)
}

@MainActor @Test func finiteKeyframeIterationsResetEachCycleAndKeepTheLastValue() {
    let timeline = TW.keyframes(initialValue: 0, frames: [.init(10, at: 100, ease: .linear)], iterations: 3)
    #expect(abs(timeline.duration - 0.3) < 0.0001)
    for (time, value) in [(0.0, 0.0), (0.05, 5), (0.1, 0), (0.15, 5), (0.2, 0), (0.25, 5), (0.3, 10), (0.4, 10)] {
        #expect(abs(timeline.value(time: time) - value) < 0.001, "Time \(time)")
    }
}

@MainActor @Test func finiteKeyframeCycleBoundariesStayAlignedWithMultipleSegments() {
    for period in [100.0, 150.0, 250.0] {
        let timeline = TW.keyframes(initialValue: 0,
            frames: [.init(5, at: period / 3, ease: .linear), .init(10, at: period, ease: .linear)], iterations: 3)
        for cycle in [1.0, 2.0] {
            let boundary = cycle * period / 1000
            #expect(timeline.value(time: boundary - 0.000001) > 9.99)
            #expect(abs(timeline.value(time: boundary)) < 0.001)
            #expect(timeline.value(time: boundary + 0.000001) < 0.001)
        }
        #expect(abs(timeline.value(time: 3 * period / 1000) - 10) < 0.001)
    }
}

@MainActor @Test func keyframeDirectionsReverseTimeAndEasingAcrossOddAndEvenCycles() {
    let frames: [TW.Keyframe] = [.init(5, at: 0), .init(10, at: 100, ease: .in), .init(20, at: 300, ease: .out)]
    let forward = TW.keyframes(initialValue: 0, frames: frames)
    for direction in TW.AnimationDirection.allCases {
        for iterations in 1...3 {
            let timeline = TW.keyframes(initialValue: 0, frames: frames, iterations: iterations, direction: direction)
            #expect(abs(timeline.duration - Double(iterations) * 0.3) < 0.0001)
            let duration = iterations * 300
            for milliseconds in stride(from: 0, through: duration, by: 25) {
                let cycle = milliseconds == duration ? iterations - 1 : milliseconds / 300
                var phase = milliseconds == duration ? 300 : milliseconds % 300
                if direction.reverses(cycle) { phase = 300 - phase }
                let expected = forward.value(time: Double(phase) / 1000)
                #expect(abs(timeline.value(time: Double(milliseconds) / 1000) - expected) < 0.003,
                    "Direction \(direction), iterations \(iterations), time \(milliseconds)")
            }
        }
    }
}

@MainActor @Test func triggeredKeyframeDelayOffsetsAllCyclesOnceAndSeeksAcrossBoundaries() {
    let timeline = TWKeyframeSampler(initialValue: 1, frames: [.init(3, at: 200, ease: .linear)], iterations: 2, direction: .normal)
    for (delay, samples) in [(100.0, [(0.0, 1.0), (0.05, 1), (0.1, 1), (0.15, 1.5), (0.2, 2), (0.35, 1.5), (0.5, 3), (0.6, 3)]),
                             (-100.0, [(0.0, 2.0), (0.05, 2.5), (0.15, 1.5), (0.25, 2.5), (0.3, 3), (0.4, 3)]),
                             (-500.0, [(0.0, 3.0), (0.1, 3)])] {
        for (time, expected) in samples {
            #expect(abs(timeline.displayedValue(elapsed: time, delay: delay, fillMode: .both, underlying: 1) - expected) < 0.001, "Delay \(delay), time \(time)")
        }
    }
}

@MainActor @Test func repeatingKeyframeDelayShiftsTheLoopOriginWithoutDelayingEachCycle() {
    let timeline = TW.keyframes(initialValue: 1, frames: [.init(3, at: 200, ease: .linear)])
    for (delay, samples) in [(100.0, [(0.0, 1.0), (0.05, 1), (0.15, 1.5), (0.2, 2), (0.35, 1.5), (0.55, 1.5)]),
                             (-100.0, [(0.0, 2.0), (0.05, 2.5), (0.15, 1.5), (0.35, 1.5)]),
                             (-500.0, [(0.0, 2.0), (0.05, 2.5), (0.15, 1.5)])] {
        for (elapsed, expected) in samples {
            let time = twKeyframeLoopTime(elapsed: elapsed, duration: timeline.duration, delay: delay)
            #expect(abs(timeline.value(time: time) - expected) < 0.001)
        }
    }
    let alternate = TW.keyframes(initialValue: 1, frames: [.init(3, at: 200, ease: .linear)], iterations: 2, direction: .alternate)
    for (elapsed, expected) in [(0.0, 2.5), (0.1, 1.5), (0.2, 1.5)] {
        let time = twKeyframeLoopTime(elapsed: elapsed, duration: alternate.duration, delay: -250)
        #expect(abs(alternate.value(time: time) - expected) < 0.001)
    }
    #expect(twKeyframeLoopTime(elapsed: 100, duration: 0, delay: -200) == 0)
}

@MainActor @Test func fractionalIterationsStopOnTheNativeCurveAndRespectDirection() {
    let frames: [TW.Keyframe] = [.init(2, at: 0), .init(10, at: 200, ease: .in)]
    for count in [0.0, 0.25, 1, 1.25, 2.5] {
        for direction in TW.AnimationDirection.allCases {
            let sampler = TWKeyframeSampler(initialValue: -1, frames: frames, iterations: count, direction: direction)
            #expect(abs(sampler.duration - count * 0.2) < 0.000001)
            for time in [0.0, 0.025, 0.1, 0.199, 0.2, 0.25, 0.5, 1] {
                let cycles = min(time / 0.2, count)
                let atEnd = cycles > 0 && cycles == count && count.rounded(.down) == count
                let cycle = atEnd ? max(0, Int(cycles) - 1) : Int(cycles)
                let phase = atEnd ? 1 : cycles - Double(cycle)
                let reversed: Bool = switch direction {
                case .normal: false
                case .reverse: true
                case .alternate: cycle % 2 == 1
                case .alternateReverse: cycle % 2 == 0
                }
                let expected = 2 + 8 * TW.Ease.in.native.value(at: reversed ? 1 - phase : phase)
                #expect(abs(sampler.value(time: time) - expected) < 0.001,
                    "Count \(count), direction \(direction), time \(time)")
            }
        }
    }
    let overshoot = TW.Ease(0.5, 0, 0.5, 2)
    let sampler = TWKeyframeSampler(initialValue: 0, frames: [.init(1, at: 200, ease: overshoot)], iterations: 0.75, direction: .normal)
    #expect(sampler.value(time: 1) > 1)
    #expect(abs(sampler.value(time: 1) - overshoot.native.value(at: 0.75)) < 0.001)
}

@MainActor @Test func fillModesSelectUnderlyingOrKeyframeValuesOutsideTheActiveInterval() {
    let frames: [TW.Keyframe] = [.init(2, at: 0), .init(10, at: 200, ease: .linear)]
    for mode in TW.AnimationFillMode.allCases {
        for direction in TW.AnimationDirection.allCases {
            let sampler = TWKeyframeSampler(initialValue: -1, frames: frames, iterations: 1.25, direction: direction)
            let start = direction == .reverse || direction == .alternateReverse ? 10.0 : 2.0
            let end = direction == .normal || direction == .alternateReverse ? 4.0 : 8.0
            for time in [-1.0, 0, 0.05] {
                #expect(sampler.displayedValue(elapsed: time, delay: 100, fillMode: mode, underlying: -1) == (mode.fillsBefore ? start : -1))
            }
            #expect(abs(sampler.displayedValue(elapsed: 0.15, delay: 100, fillMode: mode, underlying: -1) - (start == 2 ? 4 : 8)) < 0.001)
            for time in [0.35, 0.6] {
                #expect(abs(sampler.displayedValue(elapsed: time, delay: 100, fillMode: mode, underlying: -1) - (mode.fillsAfter ? end : -1)) < 0.001)
            }
            #expect(abs(sampler.displayedValue(elapsed: 0.5, delay: -500, fillMode: mode, underlying: -1) - (mode.fillsAfter ? end : -1)) < 0.001)
            #expect(abs(sampler.displayedValue(elapsed: 0, delay: -100, fillMode: mode, underlying: -1) - 6) < 0.001)
            let instant = TWKeyframeSampler(initialValue: -1, frames: [.init(3, at: 0)], iterations: 1.0, direction: direction)
            #expect(instant.displayedValue(elapsed: 0.05, delay: 100, fillMode: mode, underlying: -1) == (mode.fillsBefore ? 3 : -1))
            #expect(instant.displayedValue(elapsed: 0.1, delay: 100, fillMode: mode, underlying: -1) == (mode.fillsAfter ? 3 : -1))
            let zero = TWKeyframeSampler(initialValue: -1, frames: frames, iterations: 0.0, direction: direction)
            #expect(zero.displayedValue(elapsed: 0.1, delay: 100, fillMode: mode, underlying: -1) == (mode.fillsAfter ? start : -1))
        }
    }
}

#if os(macOS)
@MainActor @Test func triggeredKeyframesDefaultToNoFillBeforeAnyTrigger() throws {
    let base = Color.red.frame(width: 20, height: 20)
    let frames: [TW.Keyframe] = [.init(0.25, at: 0), .init(0.5, at: 100)]
    let unfilled = base.animateKeyframes(initialValue: 1, frames: frames, trigger: 0) { view, value in view.opacity(value) }
    let filled = base.animateKeyframes(initialValue: 1, frames: frames, trigger: 0, fillMode: .both) { view, value in view.opacity(value) }
    #expect(try pixel(unfilled, x: 10, y: 10)[3] == 255)
    #expect(abs(Int(try pixel(filled, x: 10, y: 10)[3]) - 64) <= 1)
}
#endif

@MainActor @Test func repeatingFillModesOnlyAffectTheBeforePhaseUnlessDurationIsZero() {
    let sampler = TWKeyframeSampler(initialValue: -1,
        frames: [.init(2, at: 0), .init(10, at: 200, ease: .linear)], iterations: 1, direction: .normal)
    let instant = TWKeyframeSampler(initialValue: -1, frames: [.init(3, at: 0)], iterations: 1, direction: .normal)
    for mode in TW.AnimationFillMode.allCases {
        #expect(sampler.loopValue(elapsed: 0.05, delay: 100, fillMode: mode, underlying: -1) == (mode.fillsBefore ? 2 : -1))
        for time in [0.15, 0.35, 0.55] {
            #expect(abs(sampler.loopValue(elapsed: time, delay: 100, fillMode: mode, underlying: -1) - 4) < 0.001)
        }
        #expect(abs(sampler.loopValue(elapsed: 0, delay: -50, fillMode: mode, underlying: -1) - 4) < 0.001)
        #expect(instant.loopValue(elapsed: 0.05, delay: 100, fillMode: mode, underlying: -1) == (mode.fillsBefore ? 3 : -1))
        #expect(instant.loopValue(elapsed: 0.1, delay: 100, fillMode: mode, underlying: -1) == (mode.fillsAfter ? 3 : -1))
        #expect(instant.loopValue(elapsed: 0, delay: -100, fillMode: mode, underlying: -1) == (mode.fillsAfter ? 3 : -1))
    }
}

#if os(macOS)
@MainActor @Test func repeatingKeyframesDefaultToNoFillDuringTheirStartDelay() throws {
    let base = Color.red.frame(width: 20, height: 20)
    let frames: [TW.Keyframe] = [.init(0.25, at: 0), .init(0.5, at: 100)]
    let unfilled = base.animateKeyframes(initialValue: 1, frames: frames, delay: 100) { view, value in view.opacity(value) }
    let filled = base.animateKeyframes(initialValue: 1, frames: frames, delay: 100, fillMode: .both) { view, value in view.opacity(value) }
    #expect(try pixel(unfilled, x: 10, y: 10)[3] == 255)
    #expect(abs(Int(try pixel(filled, x: 10, y: 10)[3]) - 64) <= 1)
}
#endif

@Test func animationTimeExcludesEveryPauseWithoutResettingItsOrigin() {
    let start = Date(timeIntervalSince1970: 1000)
    var time = TWAnimationTime(start: start, paused: true)
    func date(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
    #expect(time.elapsed(at: date(5)) == 0)
    time.setPaused(false, at: date(5))
    #expect(time.elapsed(at: date(7)) == 2)
    time.setPaused(true, at: date(7))
    time.setPaused(true, at: date(8))
    #expect(time.elapsed(at: date(12)) == 2)
    time.setPaused(false, at: date(12))
    time.setPaused(false, at: date(12))
    #expect(time.elapsed(at: date(13)) == 3)
}
