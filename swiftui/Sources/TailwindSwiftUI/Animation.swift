import SwiftUI
import Synchronization

extension TW {
    public struct Ease: Sendable, Hashable {
        public let x1, y1, x2, y2: Double
        public init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
            precondition(
                [x1, y1, x2, y2].allSatisfy(\.isFinite) && (0...1).contains(x1) && (0...1).contains(x2),
                "Bezier control points must be finite; x must be between zero and one")
            self.x1 = x1
            self.y1 = y1
            self.x2 = x2
            self.y2 = y2
        }
        public static let linear = Self(0, 0, 1, 1)
        public static let `in` = Self(0.4, 0, 1, 1)
        public static let out = Self(0, 0, 0.2, 1)
        public static let inOut = Self(0.4, 0, 0.2, 1)
        public var native: UnitCurve {
            .bezier(startControlPoint: UnitPoint(x: x1, y: y1), endControlPoint: UnitPoint(x: x2, y: y2))
        }
    }

    /// Milliseconds, matching Tailwind duration and delay values.
    public static func transition(duration: Double = 150, delay: Double = 0, ease: Ease = .inOut) -> Animation {
        precondition(
            duration.isFinite && duration >= 0 && delay.isFinite,
            "Transition duration must be finite and nonnegative; delay must be finite")
        return .timingCurve(ease.native, duration: duration / 1000).delay(delay / 1000)
    }
}

private struct TWTransitionModifier<Value: Equatable>: ViewModifier {
    let value: Value
    let animation: Animation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

private final class TWTransitionGate: Sendable {
    private let state = Mutex(UInt64(0))
    var generation: UInt64 { state.withLock { $0 } }
    func cancel() { state.withLock { $0 &+= 1 } }
    func contains(_ generation: UInt64) -> Bool {
        state.withLock { $0 == generation }
    }
}

private struct TWScopedTransitionAnimation: CustomAnimation {
    let base: Animation
    let gate: TWTransitionGate
    let generation: UInt64

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.base == rhs.base && lhs.gate === rhs.gate && lhs.generation == rhs.generation
    }
    func hash(into hasher: inout Hasher) {
        hasher.combine(base)
        hasher.combine(ObjectIdentifier(gate))
        hasher.combine(generation)
    }
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        guard gate.contains(generation) else { return nil }
        return base.animate(value: value, time: time, context: &context)
    }
    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        gate.contains(generation) ? base.velocity(value: value, time: time, context: context) : .zero
    }
    func shouldMerge<V: VectorArithmetic>(
        previous: Animation, value: V, time: TimeInterval,
        context: inout AnimationContext<V>
    ) -> Bool {
        guard gate.contains(generation) else { return false }
        let previousTiming: Animation
        if let previous = previous.base as? Self {
            guard previous.gate === gate && previous.generation == generation else { return false }
            previousTiming = previous.base
        } else {
            previousTiming = previous
        }
        return base.shouldMerge(previous: previousTiming, value: value, time: time, context: &context)
    }
}

@MainActor private final class TWTransitionGateOwner: ObservableObject {
    let gate = TWTransitionGate()
}

private struct TWScopedTransition<Base: View, AnimatedContent: View>: View, TWElementDeclarationSource {
    let base: Base
    let animation: Animation
    let enabled: Bool
    let content: (PlaceholderContentView<Base>) -> AnimatedContent
    var laterElementRecords: [TWResolvedElementRecord] = []
    var twHasElementScope: Bool { true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.laterElementRecords += records
        return copy
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var gateOwner = TWTransitionGateOwner()

    private func scopedPaddingBase() -> (base: Base, records: [TWResolvedElementRecord], selectsPadding: Bool) {
        // Only direct padding of this placeholder can use the copied dimensions
        // without relocating other authored modifiers or replaying the callback.
        guard AnimatedContent.self == TWPadding<PlaceholderContentView<Base>>.self else {
            return (base, laterElementRecords, false)
        }
        if let source = base as? any TWTransitionScalarSizingSource,
            let (projected, size) = source.twTransferringTransitionScalarSize(),
            let original = projected as? Base, size.width != nil, size.height != nil
        {
            return (original, [.sizing(TWElementSizingDeclaration(size))] + laterElementRecords, true)
        }
        let hasEarlierScope = (base as? any TWElementDeclarationSource)?.twHasElementScope == true
        return (base, laterElementRecords, !hasEarlierScope)
    }

    private func selectingPadding(_ generated: AnimatedContent, enabled: Bool) -> AnimatedContent {
        guard enabled, var padding = generated as? TWPadding<PlaceholderContentView<Base>> else { return generated }
        padding.selectsOwnPadding = true
        return padding as? AnimatedContent ?? generated
    }

    var body: some View {
        let active = enabled && !reduceMotion
        let gate = gateOwner.gate
        let generation = gate.generation
        let timing = Animation(TWScopedTransitionAnimation(base: animation, gate: gate, generation: generation))
        let (mountedBase, records, selectsPadding) = scopedPaddingBase()
        mountedBase.animation(active ? timing : nil) { placeholder in
            // Apply later declarations to the callback's actual output, inside
            // the original native animation body and without replaying it.
            let generated = selectingPadding(content(placeholder), enabled: selectsPadding)
            TWElementDeclaration(content: generated, own: records)
        }
        .onChange(of: active, initial: true) { _, active in
            if !active { gate.cancel() }
        }
    }
}

private struct TWSpinModifier: ViewModifier {
    let enabled: Bool
    let paused: Bool
    @Environment(\.layoutDirection) private var direction
    func body(content: Content) -> some View {
        let physicalDirection = direction
        content.animateKeyframes(
            initialValue: 0, frames: [.init(360, at: 1000, ease: .linear)],
            enabled: enabled, paused: paused
        ) { view, degrees in
            view.modifier(TWPhysicalAffine(direction: physicalDirection, degrees: degrees, origin: .center))
        }
    }
}

let twPulseFrames: [TW.Keyframe] = [
    .init(0.5, at: 1000, ease: TW.Ease(0.4, 0, 0.6, 1)), .init(1, at: 2000, ease: TW.Ease(0.4, 0, 0.6, 1)),
]
let twPingFrames: [TW.Keyframe] = [.init(1, at: 750, ease: .out), .init(1, at: 1000, ease: .linear)]
let twBounceFrames: [TW.Keyframe] = [
    .init(-0.25, at: 0), .init(0, at: 500, ease: TW.Ease(0.8, 0, 1, 1)), .init(-0.25, at: 1000, ease: .out),
]

private struct TWHeightTranslation: GeometryEffect {
    var fraction: Double
    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 0, y: size.height * fraction))
    }
}

private struct TWBounceModifier: ViewModifier {
    let enabled: Bool
    let paused: Bool
    func body(content: Content) -> some View {
        content.animateKeyframes(
            initialValue: 0,
            frames: twBounceFrames,
            enabled: enabled, paused: paused
        ) { view, fraction in
            view.modifier(TWHeightTranslation(fraction: fraction))
        }
    }
}

private struct TWPingModifier: ViewModifier {
    let enabled: Bool
    let paused: Bool
    func body(content: Content) -> some View {
        content.animateKeyframes(
            initialValue: 0,
            frames: twPingFrames,
            enabled: enabled, paused: paused
        ) { view, progress in
            view.scaleEffect(1 + progress).opacity(1 - progress)
        }
    }
}

private struct TWPulseModifier: ViewModifier {
    let enabled: Bool
    let paused: Bool
    func body(content: Content) -> some View {
        content.animateKeyframes(
            initialValue: 1, frames: twPulseFrames,
            enabled: enabled, paused: paused
        ) { view, opacity in view.opacity(opacity) }
    }
}

extension View {
    /// Bounces by a quarter of its own height each second, suppressed by Reduce Motion.
    public func animateBounce(_ enabled: Bool = true, paused: Bool = false) -> some View {
        modifier(TWBounceModifier(enabled: enabled, paused: paused))
    }
    /// Expands to twice its size while fading, repeating each second unless Reduce Motion is enabled.
    public func animatePing(_ enabled: Bool = true, paused: Bool = false) -> some View {
        modifier(TWPingModifier(enabled: enabled, paused: paused))
    }
    /// Fades to half opacity and back over two seconds, suppressed by Reduce Motion.
    public func animatePulse(_ enabled: Bool = true, paused: Bool = false) -> some View {
        modifier(TWPulseModifier(enabled: enabled, paused: paused))
    }
    /// A clockwise turn each second, suppressed by Reduce Motion.
    public func animateSpin(_ enabled: Bool = true, paused: Bool = false) -> some View {
        modifier(TWSpinModifier(enabled: enabled, paused: paused))
    }
    /// Animates changed values with Tailwind timing, following Reduce Motion.
    public func transition<Value: Equatable>(
        value: Value, duration: Double = 150, delay: Double = 0,
        ease: TW.Ease = .inOut
    ) -> some View {
        modifier(
            TWTransitionModifier(value: value, animation: TW.transition(duration: duration, delay: delay, ease: ease)))
    }

    /// Applies Tailwind timing to the modifiers selected by the native animation body.
    public func transition<AnimatedContent: View>(
        duration: Double = 150, delay: Double = 0,
        ease: TW.Ease = .inOut, enabled: Bool = true,
        @ViewBuilder body: @escaping (PlaceholderContentView<Self>) -> AnimatedContent
    ) -> some View {
        TWScopedTransition(
            base: self, animation: TW.transition(duration: duration, delay: delay, ease: ease),
            enabled: enabled, content: body)
    }
}

extension TW {
    public enum AnimationFillMode: Sendable, Hashable, CaseIterable {
        case none, forwards, backwards, both
        var fillsBefore: Bool { self == .backwards || self == .both }
        var fillsAfter: Bool { self == .forwards || self == .both }
    }
    public enum AnimationDirection: Sendable, Hashable, CaseIterable {
        case normal, reverse, alternate, alternateReverse
        func reverses(_ cycle: Int) -> Bool {
            switch self {
            case .normal: false
            case .reverse: true
            case .alternate: cycle % 2 == 1
            case .alternateReverse: cycle % 2 == 0
            }
        }
        var alternates: Bool { self == .alternate || self == .alternateReverse }
    }

    /// A scalar keyframe at an absolute time in milliseconds. Ease applies to
    /// the segment ending at this frame; a frame at zero replaces the initial value.
    public struct Keyframe: Sendable, Hashable {
        public let value: Double
        public let time: Double
        public let ease: Ease
        public init(_ value: Double, at time: Double, ease: Ease = .inOut) {
            precondition(
                value.isFinite && time.isFinite && time >= 0,
                "Keyframe values and times must be finite; time must be nonnegative")
            self.value = value
            self.time = time
            self.ease = ease
        }
    }

    /// Produces a native timeline; a frame at zero supplies its initial value.
    public static func keyframes(
        initialValue: Double, frames: [Keyframe], iterations: Int = 1, direction: AnimationDirection = .normal
    ) -> KeyframeTimeline<Double> {
        precondition(iterations > 0, "Keyframe iterations must be positive")
        let initial = twKeyframeInitialValue(initialValue, frames: frames)
        return KeyframeTimeline(initialValue: direction.reverses(0) ? frames.last!.value : initial) {
            twCustomKeyframes(initialValue: initial, frames: frames, iterations: iterations, direction: direction)
        }
    }
}

private struct TWKeyframeSegment {
    let value: Double
    let duration: Double
    let ease: TW.Ease
}

extension TW.Ease {
    fileprivate var reversed: Self { Self(1 - x2, 1 - y2, 1 - x1, 1 - y1) }
}

private func twKeyframeSegments(
    initialValue: Double, frames: [TW.Keyframe], iterations: Int,
    direction: TW.AnimationDirection
) -> [TWKeyframeSegment] {
    let positive = frames.indices.filter { frames[$0].time > 0 }
    let forward = positive.map { index in
        TWKeyframeSegment(
            value: frames[index].value,
            duration: (frames[index].time - (index == 0 ? 0 : frames[index - 1].time)) / 1000,
            ease: frames[index].ease)
    }
    let backward = forward.indices.reversed().map { index in
        TWKeyframeSegment(
            value: index == 0 ? initialValue : forward[index - 1].value,
            duration: forward[index].duration, ease: forward[index].ease.reversed)
    }
    var result: [TWKeyframeSegment] = []
    var cursor = 0.0
    let period = frames.last!.time / 1000
    for cycle in 0..<iterations {
        let reverse = direction.reverses(cycle)
        let sequence = reverse ? backward : forward
        let start = reverse ? frames.last!.value : initialValue
        let finish = reverse ? initialValue : frames.last!.value
        result.append(TWKeyframeSegment(value: start, duration: 0, ease: .linear))
        var elapsed = 0.0
        for (index, segment) in sequence.enumerated() {
            elapsed += segment.duration
            let last = index == sequence.count - 1
            var end = last ? Double(cycle + 1) * frames.last!.time / 1000 : Double(cycle) * period + elapsed
            let nextStart = direction.reverses(cycle + 1) ? frames.last!.value : initialValue
            if last && cycle < iterations - 1 && nextStart != finish {
                // Native timelines select the preceding frame at a tie. Put a
                // discontinuous cycle reset just before the boundary.
                end = end.nextDown
            }
            result.append(TWKeyframeSegment(value: segment.value, duration: max(0, end - cursor), ease: segment.ease))
            cursor = end
        }
    }
    return result
}

@KeyframeTrackContentBuilder<Double>
private func twCustomKeyframes(
    initialValue: Double, frames: [TW.Keyframe], iterations: Int = 1,
    direction: TW.AnimationDirection = .normal
) -> some KeyframeTrackContent<Double> {
    MoveKeyframe(direction.reverses(0) ? frames.last!.value : initialValue)
    for segment in twKeyframeSegments(
        initialValue: initialValue, frames: frames, iterations: iterations, direction: direction)
    {
        if segment.duration == 0 {
            MoveKeyframe(segment.value)
        } else {
            LinearKeyframe(segment.value, duration: segment.duration, timingCurve: segment.ease.native)
        }
    }
}

private func twKeyframeInitialValue(_ initialValue: Double, frames: [TW.Keyframe]) -> Double {
    precondition(
        initialValue.isFinite && !frames.isEmpty, "A finite initial value and at least one keyframe are required")
    precondition(
        zip(frames, frames.dropFirst()).allSatisfy { $0.time < $1.time }, "Keyframes must have increasing times")
    return frames[0].time == 0 ? frames[0].value : initialValue
}

private struct TWKeyframeLoopConfiguration: Hashable {
    let initialValue: Double
    let frames: [TW.Keyframe]
    let direction: TW.AnimationDirection
    let active: Bool
    let delay: Double
    let fillMode: TW.AnimationFillMode
}

private struct TWKeyframeLoopSample {
    let configuration: TWKeyframeLoopConfiguration
    let value: Double
}

private struct TWKeyframeProgressKey: PreferenceKey {
    static var defaultValue: Double? { nil }
    static func reduce(value: inout Double?, nextValue: () -> Double?) { value = nextValue() ?? value }
}

func twKeyframeLoopTime(elapsed: Double, duration: Double, delay: Double) -> Double {
    guard duration > 0 else { return 0 }
    return max(0, elapsed - delay / 1000).truncatingRemainder(dividingBy: duration)
}

struct TWAnimationTime: Sendable {
    let start: Date
    private var pauseStarted: Date?
    private var pausedDuration: TimeInterval = 0
    init(start: Date = Date(), paused: Bool = false) {
        self.start = start
        pauseStarted = paused ? start : nil
    }
    func elapsed(at date: Date) -> TimeInterval {
        max(0, (pauseStarted ?? date).timeIntervalSince(start) - pausedDuration)
    }
    mutating func setPaused(_ paused: Bool, at date: Date) {
        if paused {
            if pauseStarted == nil { pauseStarted = date }
        } else if let since = pauseStarted {
            pausedDuration += max(0, date.timeIntervalSince(since))
            pauseStarted = nil
        }
    }
}

@MainActor private final class TWKeyframeLoopClock: ObservableObject {
    private let sampler: TWKeyframeSampler
    private var timing: TWAnimationTime
    private let configuration: TWKeyframeLoopConfiguration
    let duration: Double
    let delay: Double
    init(configuration: TWKeyframeLoopConfiguration, paused: Bool) {
        self.configuration = configuration
        timing = TWAnimationTime(paused: paused)
        sampler = TWKeyframeSampler(
            initialValue: configuration.initialValue, frames: configuration.frames,
            iterations: configuration.direction.alternates ? 2 : 1, direction: configuration.direction)
        duration = sampler.duration
        delay = configuration.delay
    }
    func value(at date: Date) -> Double {
        sampler.loopValue(
            elapsed: elapsed(at: date), delay: delay,
            fillMode: configuration.fillMode, underlying: configuration.initialValue)
    }
    func elapsed(at date: Date) -> Double { timing.elapsed(at: date) }
    func setPaused(_ paused: Bool) { timing.setPaused(paused, at: Date()) }
}

private struct TWRepeatingKeyframeClock: View {
    let configuration: TWKeyframeLoopConfiguration
    let paused: Bool
    @StateObject private var clock: TWKeyframeLoopClock
    @State private var instantaneousEndReached = false
    init(configuration: TWKeyframeLoopConfiguration, paused: Bool) {
        self.configuration = configuration
        self.paused = paused
        _clock = StateObject(wrappedValue: TWKeyframeLoopClock(configuration: configuration, paused: paused))
    }
    var body: some View {
        TimelineView(
            .animation(
                paused: !configuration.active || paused
                    || (clock.duration == 0 && (clock.delay <= 0 || instantaneousEndReached)))
        ) { context in
            Color.clear.frame(width: 0, height: 0)
                .preference(key: TWKeyframeProgressKey.self, value: clock.value(at: context.date))
                .onChange(of: context.date, initial: true) { _, date in
                    if clock.duration == 0 && clock.elapsed(at: date) >= clock.delay / 1000 {
                        instantaneousEndReached = true
                    }
                }
        }
        .onChange(of: paused, initial: true) { _, paused in clock.setPaused(paused) }
    }
}

private struct TWRepeatingKeyframes<Base: View, AnimatedContent: View>: View {
    let base: Base
    let underlyingValue: Double
    let initialValue: Double
    let frames: [TW.Keyframe]
    let enabled: Bool
    let direction: TW.AnimationDirection
    let delay: Double
    let fillMode: TW.AnimationFillMode
    let paused: Bool
    let content: @Sendable (Base, Double) -> AnimatedContent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sample: TWKeyframeLoopSample?

    var body: some View {
        let active = enabled && !reduceMotion
        let configuration = TWKeyframeLoopConfiguration(
            initialValue: underlyingValue, frames: frames, direction: direction, active: active, delay: delay,
            fillMode: fillMode)
        let progress: Double
        if sample?.configuration == configuration {
            progress = sample!.value
        } else if delay > 0 && !fillMode.fillsBefore {
            progress = underlyingValue
        } else if frames.last!.time == 0 && delay <= 0 && !fillMode.fillsAfter {
            progress = underlyingValue
        } else if delay < 0 {
            let timeline = TW.keyframes(
                initialValue: initialValue, frames: frames, iterations: direction.alternates ? 2 : 1,
                direction: direction)
            progress = timeline.value(time: twKeyframeLoopTime(elapsed: 0, duration: timeline.duration, delay: delay))
        } else {
            progress = direction.reverses(0) ? frames.last!.value : initialValue
        }
        // The rendered native content keeps a stable identity. Only the invisible
        // native clock restarts when its track configuration changes.
        return content(base, active ? progress : underlyingValue)
            .background {
                TWRepeatingKeyframeClock(configuration: configuration, paused: paused)
                    .onPreferenceChange(TWKeyframeProgressKey.self) { value in
                        sample = TWKeyframeLoopSample(configuration: configuration, value: value ?? progress)
                    }
                    .id(configuration)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
    }
}

extension View {
    /// Repeats scalar keyframes on the original native content, following Reduce Motion.
    /// Delay is in milliseconds, applies once, and seeks forward when negative.
    public func animateKeyframes<AnimatedContent: View>(
        initialValue: Double, frames: [TW.Keyframe], enabled: Bool = true, direction: TW.AnimationDirection = .normal,
        delay: Double = 0, fillMode: TW.AnimationFillMode = .none, paused: Bool = false,
        @ViewBuilder content: @escaping @Sendable (Self, Double) -> AnimatedContent
    ) -> some View {
        precondition(delay.isFinite, "Keyframe delay must be finite")
        let initial = twKeyframeInitialValue(initialValue, frames: frames)
        return TWRepeatingKeyframes(
            base: self, underlyingValue: initialValue, initialValue: initial,
            frames: frames, enabled: enabled, direction: direction, delay: delay, fillMode: fillMode, paused: paused,
            content: content)
    }
}

private struct TWKeyframeRunKey<Value: Equatable>: Equatable {
    let value: Value
    let initialValue: Double
    let frames: [TW.Keyframe]
    let active: Bool
    let iterations: Double
    let direction: TW.AnimationDirection
    let delay: Double
    let fillMode: TW.AnimationFillMode
}

final class TWKeyframeSampler: Sendable {
    private let timeline: Mutex<KeyframeTimeline<Double>>
    let duration: Double
    convenience init(initialValue: Double, frames: [TW.Keyframe], iterations: Int, direction: TW.AnimationDirection) {
        self.init(initialValue: initialValue, frames: frames, iterations: Double(iterations), direction: direction)
    }
    init(initialValue: Double, frames: [TW.Keyframe], iterations: Double, direction: TW.AnimationDirection) {
        precondition(
            iterations.isFinite && iterations >= 0 && iterations.rounded(.up) < Double(Int.max),
            "Keyframe iterations must be finite, nonnegative, and within the native cycle range")
        let native = TW.keyframes(
            initialValue: initialValue, frames: frames,
            iterations: max(1, Int(iterations.rounded(.up))), direction: direction)
        duration = frames.last!.time * iterations / 1000
        precondition(duration.isFinite, "Keyframe duration must be finite")
        timeline = Mutex(native)
    }
    func value(time: Double) -> Double {
        timeline.withLock { $0.value(time: min(duration, max(0, time))) }
    }
    func loopValue(elapsed: Double, delay: Double, fillMode: TW.AnimationFillMode, underlying: Double) -> Double {
        if elapsed < delay / 1000 { return fillMode.fillsBefore ? value(time: 0) : underlying }
        if duration == 0 { return fillMode.fillsAfter ? value(time: 0) : underlying }
        return value(time: twKeyframeLoopTime(elapsed: elapsed, duration: duration, delay: delay))
    }
    func displayedValue(elapsed: Double, delay: Double, fillMode: TW.AnimationFillMode, underlying: Double) -> Double {
        if elapsed < 0 {
            return fillMode.fillsBefore ? value(time: max(0, -delay / 1000)) : underlying
        }
        if elapsed >= max(0, duration + delay / 1000) {
            return fillMode.fillsAfter ? value(time: duration) : underlying
        }
        if elapsed < delay / 1000 { return fillMode.fillsBefore ? value(time: 0) : underlying }
        return value(time: elapsed - delay / 1000)
    }
}

@MainActor private final class TWTriggeredKeyframeTime: ObservableObject {
    private var timing: TWAnimationTime
    let end: Double
    init(duration: Double, delay: Double, paused: Bool) {
        timing = TWAnimationTime(paused: paused)
        end = max(0, duration + delay / 1000)
    }
    func elapsed(at date: Date) -> Double { timing.elapsed(at: date) }
    func setPaused(_ paused: Bool) { timing.setPaused(paused, at: Date()) }
}

private struct TWTriggeredKeyframeClock: View {
    let sampler: TWKeyframeSampler
    let delay: Double
    let fillMode: TW.AnimationFillMode
    let underlying: Double
    let paused: Bool
    @StateObject private var clock: TWTriggeredKeyframeTime
    @State private var finished = false
    init(sampler: TWKeyframeSampler, delay: Double, fillMode: TW.AnimationFillMode, underlying: Double, paused: Bool) {
        self.sampler = sampler
        self.delay = delay
        self.fillMode = fillMode
        self.underlying = underlying
        self.paused = paused
        _clock = StateObject(
            wrappedValue: TWTriggeredKeyframeTime(duration: sampler.duration, delay: delay, paused: paused))
    }
    var body: some View {
        TimelineView(.animation(paused: paused || finished)) { context in
            let elapsed = clock.elapsed(at: context.date)
            Color.clear.frame(width: 0, height: 0)
                .preference(
                    key: TWKeyframeProgressKey.self,
                    value: sampler.displayedValue(
                        elapsed: elapsed, delay: delay, fillMode: fillMode, underlying: underlying)
                )
                .onChange(of: context.date, initial: true) { _, date in
                    if clock.elapsed(at: date) >= clock.end { finished = true }
                }
        }
        .onChange(of: paused, initial: true) { _, paused in clock.setPaused(paused) }
    }
}

private struct TWTriggeredKeyframeSample<Trigger: Equatable> {
    let run: TWKeyframeRunKey<Trigger>
    let value: Double
}

private struct TWTriggeredKeyframes<Base: View, Trigger: Equatable, AnimatedContent: View>: View {
    let base: Base
    let trigger: Trigger
    let initialValue: Double
    let frames: [TW.Keyframe]
    let enabled: Bool
    let iterations: Double
    let direction: TW.AnimationDirection
    let delay: Double
    let fillMode: TW.AnimationFillMode
    let paused: Bool
    let sampler: TWKeyframeSampler
    let content: @Sendable (Base, Double) -> AnimatedContent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started = false
    @State private var generation = 0
    @State private var sample: TWTriggeredKeyframeSample<Trigger>?
    var body: some View {
        let active = enabled && !reduceMotion
        let run = TWKeyframeRunKey(
            value: trigger, initialValue: initialValue, frames: frames, active: active,
            iterations: iterations, direction: direction, delay: delay, fillMode: fillMode)
        let progress =
            sample?.run == run
            ? sample!.value
            : sampler.displayedValue(elapsed: -1, delay: delay, fillMode: fillMode, underlying: initialValue)
        content(base, active ? progress : initialValue)
            .background {
                if started && active {
                    TWTriggeredKeyframeClock(
                        sampler: sampler, delay: delay, fillMode: fillMode,
                        underlying: initialValue, paused: paused
                    )
                    .id(generation)
                    .onPreferenceChange(TWKeyframeProgressKey.self) { next in
                        if let next { sample = TWTriggeredKeyframeSample(run: run, value: next) }
                    }
                    .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .onChange(of: run) { _, _ in
                sample = nil
                generation += 1
                started = true
            }
    }
}

extension View {
    /// Plays when the trigger or configuration changes. Fill mode controls values outside playback;
    /// disabling motion always restores the underlying value. Pausing preserves playback and any remaining delay.
    /// Delay is in milliseconds, applies once, and seeks forward when negative.
    public func animateKeyframes<Trigger: Equatable, AnimatedContent: View>(
        initialValue: Double, frames: [TW.Keyframe],
        trigger: Trigger, enabled: Bool = true, iterations: Int = 1, direction: TW.AnimationDirection = .normal,
        delay: Double = 0, fillMode: TW.AnimationFillMode = .none, paused: Bool = false,
        @ViewBuilder content: @escaping @Sendable (Self, Double) -> AnimatedContent
    ) -> some View {
        animateKeyframes(
            initialValue: initialValue, frames: frames, trigger: trigger,
            enabled: enabled, iterations: Double(iterations), direction: direction, delay: delay, fillMode: fillMode,
            paused: paused, content: content)
    }

    /// Fractional counts stop at the corresponding point in the final cycle, preserving its easing.
    public func animateKeyframes<Trigger: Equatable, AnimatedContent: View>(
        initialValue: Double, frames: [TW.Keyframe],
        trigger: Trigger, enabled: Bool = true, iterations: Double, direction: TW.AnimationDirection = .normal,
        delay: Double = 0, fillMode: TW.AnimationFillMode = .none, paused: Bool = false,
        @ViewBuilder content: @escaping @Sendable (Self, Double) -> AnimatedContent
    ) -> some View {
        precondition(delay.isFinite, "Keyframe delay must be finite")
        let timeline = TWKeyframeSampler(
            initialValue: initialValue, frames: frames, iterations: iterations, direction: direction)
        return TWTriggeredKeyframes(
            base: self, trigger: trigger, initialValue: initialValue, frames: frames,
            enabled: enabled, iterations: iterations, direction: direction, delay: delay, fillMode: fillMode,
            paused: paused, sampler: timeline, content: content)
    }
}
