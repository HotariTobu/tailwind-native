import SwiftUI
import Testing

@testable import TailwindSwiftUI

@Suite
struct AnimationTests {
    @Test
    func easePresetsAndCustomControlPoints() {
        #expect(TW.Ease.linear == TW.Ease(0, 0, 1, 1))
        #expect(TW.Ease.in == TW.Ease(0.4, 0, 1, 1))
        #expect(TW.Ease.out == TW.Ease(0, 0, 0.2, 1))
        #expect(TW.Ease.inOut == TW.Ease(0.4, 0, 0.2, 1))

        let custom = TW.Ease(0.4, 0, 0.6, 1)
        #expect(custom.x1 == 0.4)
        #expect(custom.y1 == 0)
        #expect(custom.x2 == 0.6)
        #expect(custom.y2 == 1)
    }

    @Test
    func transitionBuildsNativeAnimation() {
        let defaultAnim = TW.transition()
        let customAnim = TW.transition(duration: 200, delay: 50, ease: .inOut)
        let linearAnim = TW.transition(duration: 300, delay: 0, ease: .linear)

        #expect(defaultAnim != customAnim)
        #expect(customAnim != linearAnim)
    }

    @Test
    func keyframeSamplerInterpolatesLinearTimeline() {
        let frames: [TW.Keyframe] = [
            .init(100, at: 1000, ease: .linear)
        ]
        let sampler = TWKeyframeSampler(initialValue: 0, frames: frames, iterations: 1, direction: .normal)

        #expect(abs(sampler.duration - 1.0) < 1e-6)
        #expect(abs(sampler.value(time: 0.0) - 0.0) < 1e-6)
        #expect(abs(sampler.value(time: 0.5) - 50.0) < 1e-3)
        #expect(abs(sampler.value(time: 1.0) - 100.0) < 1e-6)
    }

    @Test
    func keyframeSamplerRespectsDirectionAndFillModes() {
        let frames: [TW.Keyframe] = [
            .init(20, at: 0),
            .init(100, at: 1000, ease: .linear),
        ]
        let forward = TWKeyframeSampler(initialValue: 0, frames: frames, iterations: 1, direction: .normal)
        let reversed = TWKeyframeSampler(initialValue: 0, frames: frames, iterations: 1, direction: .reverse)

        #expect(abs(forward.value(time: 0.0) - 20.0) < 1e-6)
        #expect(abs(forward.value(time: 1.0) - 100.0) < 1e-6)
        #expect(abs(reversed.value(time: 0.0) - 100.0) < 1e-6)
        #expect(abs(reversed.value(time: 1.0) - 20.0) < 1e-6)

        // Before delay: backwards/both hold start keyframe (20); none/forwards hold underlying (0).
        #expect(abs(forward.displayedValue(elapsed: 0.1, delay: 500, fillMode: .none, underlying: 0) - 0) < 1e-6)
        #expect(abs(forward.displayedValue(elapsed: 0.1, delay: 500, fillMode: .backwards, underlying: 0) - 20) < 1e-6)
        #expect(abs(forward.displayedValue(elapsed: 0.1, delay: 500, fillMode: .both, underlying: 0) - 20) < 1e-6)

        // After completion: forwards/both hold end keyframe (100); none/backwards restore underlying (0).
        #expect(abs(forward.displayedValue(elapsed: 2.0, delay: 0, fillMode: .none, underlying: 0) - 0) < 1e-6)
        #expect(abs(forward.displayedValue(elapsed: 2.0, delay: 0, fillMode: .forwards, underlying: 0) - 100) < 1e-6)
        #expect(abs(forward.displayedValue(elapsed: 2.0, delay: 0, fillMode: .both, underlying: 0) - 100) < 1e-6)
    }

    @Test
    func animationTimeTracksPauseAndResume() {
        let t0 = Date(timeIntervalSinceReferenceDate: 1000)
        var clock = TWAnimationTime(start: t0, paused: false)

        #expect(abs(clock.elapsed(at: t0.addingTimeInterval(0.5)) - 0.5) < 1e-6)

        clock.setPaused(true, at: t0.addingTimeInterval(0.5))
        #expect(abs(clock.elapsed(at: t0.addingTimeInterval(2.0)) - 0.5) < 1e-6)

        clock.setPaused(false, at: t0.addingTimeInterval(2.0))
        #expect(abs(clock.elapsed(at: t0.addingTimeInterval(2.5)) - 1.0) < 1e-6)
    }

    #if os(macOS)
        @Test
        @MainActor
        func builtInAnimationsHostCleanly() {
            let view = VStack(spacing: 8) {
                Color.blue.frame(width: 24, height: 24).animateSpin()
                Color.green.frame(width: 24, height: 24).animatePulse()
                Color.orange.frame(width: 24, height: 24).animateBounce()
                Color.red.frame(width: 24, height: 24).animatePing()
                Color.purple.frame(width: 24, height: 24).transition(value: true, duration: 200, ease: .inOut)
            }
            .frame(width: 200, height: 200)

            let hosted = hostAndMeasure(view, size: CGSize(width: 200, height: 200))
            #expect(hosted.bounds.width == 200)
            #expect(hosted.bounds.height == 200)
        }
    #endif
}
