package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.animation.core.TweenSpec
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.keyframes
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.graphics.graphicsLayer

internal val bounceFrames =
    listOf(
        TW.Keyframe(-.25f, 0),
        TW.Keyframe(0f, 500, TW.Ease(.8f, 0f, 1f, 1f)),
        TW.Keyframe(-.25f, 1000, TW.Ease.Out),
    )

/**
 * Bounces by a quarter of its own height each second, suppressed when native animations are
 * disabled.
 */
@Composable
fun Modifier.animateBounce(enabled: Boolean = true, paused: Boolean = false): Modifier {
    val fraction =
        TW.animateKeyframes(
            0f,
            bounceFrames,
            enabled = enabled,
            paused = paused,
        )
    return graphicsLayer { translationY = size.height * fraction.value }
}

internal val pingFrames =
    listOf(TW.Keyframe(1f, 750, TW.Ease.Out), TW.Keyframe(1f, 1000, TW.Ease.Linear))

/**
 * Expands to twice its size while fading, repeating each second unless native animations are
 * disabled.
 */
@Composable
fun Modifier.animatePing(enabled: Boolean = true, paused: Boolean = false): Modifier {
    val progress =
        TW.animateKeyframes(
            0f,
            pingFrames,
            enabled = enabled,
            paused = paused,
        )
    return groupOpacity { 1f - progress.value }
        .graphicsLayer {
            scaleX = 1f + progress.value
            scaleY = scaleX
        }
}

internal val pulseFrames =
    listOf(
        TW.Keyframe(.5f, 1000, TW.Ease(.4f, 0f, .6f, 1f)),
        TW.Keyframe(1f, 2000, TW.Ease(.4f, 0f, .6f, 1f)),
    )

/**
 * Fades to half opacity and back over two seconds, suppressed when native animations are disabled.
 */
@Composable
fun Modifier.animatePulse(enabled: Boolean = true, paused: Boolean = false): Modifier {
    val opacity =
        TW.animateKeyframes(
            1f,
            pulseFrames,
            enabled = enabled,
            paused = paused,
        )
    return groupOpacity { opacity.value }
}

/** A clockwise turn each second, suppressed when native animations are disabled. */
@Composable
fun Modifier.animateSpin(enabled: Boolean = true, paused: Boolean = false): Modifier {
    val rotation =
        TW.animateKeyframes(
            0f,
            listOf(TW.Keyframe(360f, 1000, TW.Ease.Linear)),
            enabled = enabled,
            paused = paused,
        )
    return graphicsLayer { rotationZ = rotation.value }
}

/** Milliseconds, matching Tailwind duration and delay values. */
fun <T> TW.transition(
    duration: Int = 150,
    delay: Int = 0,
    ease: TW.Ease = TW.Ease.InOut,
): TweenSpec<T> {
    require(duration >= 0) { "Transition duration must be nonnegative" }
    return tween(durationMillis = duration, delayMillis = delay, easing = ease.native)
}

/** Animates only the selected native property value; other modifier values remain independent. */
@Composable
fun <T, V : androidx.compose.animation.core.AnimationVector> TW.transition(
    targetValue: T,
    typeConverter: androidx.compose.animation.core.TwoWayConverter<T, V>,
    duration: Int = 150,
    delay: Int = 0,
    ease: TW.Ease = TW.Ease.InOut,
    enabled: Boolean = true,
    label: String = "Tailwind transition",
): androidx.compose.runtime.State<T> {
    val timing = transition<T>(duration, delay, ease)
    val animation =
        androidx.compose.runtime.remember {
            androidx.compose.animation.core.Animatable(targetValue, typeConverter, label = label)
        }
    androidx.compose.runtime.LaunchedEffect(targetValue, timing, enabled) {
        if (enabled) animation.animateTo(targetValue, timing) else animation.snapTo(targetValue)
    }
    return animation.asState()
}

/** Use with native animateFloat, Animatable, or TargetBasedAnimation. */
fun TW.keyframes(
    initialValue: Float,
    frames: List<TW.Keyframe>,
): androidx.compose.animation.core.KeyframesSpec<Float> {
    require(initialValue.isFinite() && frames.isNotEmpty()) {
        "A finite initial value and at least one keyframe are required"
    }
    require(frames.zipWithNext().all { (first, second) -> first.time < second.time }) {
        "Keyframes must have increasing times"
    }
    return keyframes {
        durationMillis = frames.last().time
        initialValue at 0 using frames.first().ease.native
        frames.forEachIndexed { index, frame ->
            frame.value at
                frame.time using
                (frames.getOrNull(index + 1)?.ease ?: TW.Ease.Linear).native
        }
    }
}

private val TW.Ease.reversed: TW.Ease
    get() = TW.Ease(1 - x2, 1 - y2, 1 - x1, 1 - y1)

private fun TW.directionalKeyframes(
    initialValue: Float,
    frames: List<TW.Keyframe>,
    direction: TW.AnimationDirection,
): androidx.compose.animation.core.KeyframesSpec<Float> {
    val forward = keyframes(initialValue, frames)
    if (!direction.reverses(0)) return forward
    val initial = if (frames.first().time == 0) frames.first().value else initialValue
    val positive = frames.filter { it.time > 0 }
    return keyframes {
        durationMillis = frames.last().time
        frames.last().value at
            0 using
            (positive.lastOrNull()?.ease?.reversed ?: TW.Ease.Linear).native
        var elapsed = 0
        for (index in positive.indices.reversed()) {
            elapsed += positive[index].time - (if (index == 0) 0 else positive[index - 1].time)
            val value = if (index == 0) initial else positive[index - 1].value
            value at
                elapsed using
                (positive.getOrNull(index - 1)?.ease?.reversed ?: TW.Ease.Linear).native
        }
    }
}

/** A positive number of native repeat cycles, following the requested playback direction. */
fun TW.keyframes(
    initialValue: Float,
    frames: List<TW.Keyframe>,
    iterations: Int,
    direction: TW.AnimationDirection = TW.AnimationDirection.Normal,
): androidx.compose.animation.core.FiniteAnimationSpec<Float> {
    require(iterations > 0) { "Keyframe iterations must be positive" }
    return androidx.compose.animation.core.repeatable(
        iterations,
        directionalKeyframes(initialValue, frames, direction),
        if (direction.alternates) androidx.compose.animation.core.RepeatMode.Reverse
        else androidx.compose.animation.core.RepeatMode.Restart,
    )
}

/**
 * Repeating scalar keyframes, suppressed when native animations are disabled. Delay is in
 * milliseconds, applies once, and seeks forward when negative.
 */
@Composable
fun TW.animateKeyframes(
    initialValue: Float,
    frames: List<TW.Keyframe>,
    enabled: Boolean = true,
    direction: TW.AnimationDirection = TW.AnimationDirection.Normal,
    delay: Int = 0,
    fillMode: TW.AnimationFillMode = TW.AnimationFillMode.None,
    paused: Boolean = false,
): androidx.compose.runtime.State<Float> {
    val snapshot = frames.toList()
    val spec =
        androidx.compose.runtime.remember(initialValue, snapshot, direction) {
            directionalKeyframes(initialValue, snapshot, direction)
        }
    val offset = androidx.compose.runtime.remember(delay) { keyframeStartOffset(delay) }
    val scale = rememberCoroutineScope().coroutineContext[MotionDurationScale]?.scaleFactor ?: 1f
    if (!enabled || scale == 0f) return androidx.compose.runtime.rememberUpdatedState(initialValue)
    val base = if (snapshot.first().time == 0) snapshot.first().value else initialValue
    val initial = if (direction.reverses(0)) snapshot.last().value else base
    if (snapshot.last().time == 0) {
        return androidx.compose.runtime.key(initialValue, snapshot, direction, delay, fillMode) {
            val end = if (fillMode.fillsAfter) initial else initialValue
            val animation =
                androidx.compose.runtime.remember {
                    androidx.compose.animation.core.Animatable(
                        if (delay > 0) {
                            if (fillMode.fillsBefore) initial else initialValue
                        } else end,
                    )
                }
            val position = androidx.compose.runtime.remember { KeyframePlaybackPosition() }
            androidx.compose.runtime.LaunchedEffect(paused) {
                if (!paused && !position.finished) {
                    animation.animateTo(
                        end,
                        ResumedKeyframeSpec(
                            androidx.compose.animation.core.snap(delayMillis = maxOf(0, delay)),
                            position,
                        ),
                    )
                    position.finished = true
                }
            }
            animation.asState()
        }
    }
    val initialDisplayed =
        androidx.compose.runtime.remember(initialValue, snapshot, direction, delay, fillMode) {
            if (delay > 0 && !fillMode.fillsBefore) initialValue
            else if (delay >= 0) initial
            else {
                val cycles = if (direction.alternates) 2 else 1
                val end = if (direction.reverses(cycles - 1)) base else snapshot.last().value
                val native =
                    androidx.compose.animation.core.TargetBasedAnimation(
                        keyframes(initialValue, snapshot, cycles, direction),
                        Float.VectorConverter,
                        initial,
                        end,
                    )
                val time = (-delay.toLong()) % (snapshot.last().time.toLong() * cycles)
                native.getValueFromNanos(time * 1_000_000)
            }
        }
    return androidx.compose.runtime.key(initialValue, snapshot, direction, delay, fillMode) {
        val animation =
            androidx.compose.runtime.remember {
                androidx.compose.animation.core.Animatable(initialDisplayed)
            }
        val position = androidx.compose.runtime.remember { KeyframePlaybackPosition() }
        androidx.compose.runtime.LaunchedEffect(paused) {
            if (paused) return@LaunchedEffect
            val native =
                infiniteRepeatable(
                    spec,
                    if (direction.alternates) androidx.compose.animation.core.RepeatMode.Reverse
                    else androidx.compose.animation.core.RepeatMode.Restart,
                    initialStartOffset = offset,
                )
            animation.animateTo(
                if (direction.reverses(0)) base else snapshot.last().value,
                ResumedKeyframeSpec(
                    DelayedLoopSpec(native, maxOf(0, delay).toLong() * 1_000_000, initialDisplayed),
                    position,
                ),
            )
        }
        animation.asState()
    }
}

private data class KeyframeRunKey(
    val trigger: Any?,
    val initialValue: Float,
    val frames: List<TW.Keyframe>,
    val active: Boolean,
    val iterations: Double,
    val direction: TW.AnimationDirection,
    val delay: Int,
    val fillMode: TW.AnimationFillMode,
)

/**
 * Plays after a trigger/configuration change; fill mode controls values outside playback. Disabling
 * motion cancels playback and restores the underlying initial value. Pausing preserves playback and
 * any remaining delay. Delay is in milliseconds, applies once, and seeks forward when negative.
 */
@Composable
fun <Trigger> TW.animateKeyframes(
    initialValue: Float,
    frames: List<TW.Keyframe>,
    trigger: Trigger,
    enabled: Boolean = true,
    iterations: Number = 1,
    direction: TW.AnimationDirection = TW.AnimationDirection.Normal,
    delay: Int = 0,
    fillMode: TW.AnimationFillMode = TW.AnimationFillMode.None,
    paused: Boolean = false,
): androidx.compose.runtime.State<Float> {
    val snapshot = frames.toList()
    val count = iterations.toDouble()
    val spec =
        androidx.compose.runtime.remember(
            initialValue,
            snapshot,
            count,
            direction,
            delay,
            fillMode,
        ) {
            delayedKeyframes(initialValue, snapshot, count, direction, delay, fillMode)
        }
    val scale = rememberCoroutineScope().coroutineContext[MotionDurationScale]?.scaleFactor ?: 1f
    val active = enabled && scale != 0f
    val base = if (snapshot.first().time == 0) snapshot.first().value else initialValue
    val initial = if (direction.reverses(0)) snapshot.last().value else base
    val finalValue =
        androidx.compose.runtime.remember(initialValue, snapshot, count, direction, fillMode) {
            if (fillMode.fillsAfter) keyframeEndValue(initialValue, snapshot, count, direction)
            else initialValue
        }
    val animation =
        androidx.compose.runtime.remember {
            val native =
                androidx.compose.animation.core.TargetBasedAnimation(
                    spec,
                    Float.VectorConverter,
                    initial,
                    finalValue,
                )
            androidx.compose.animation.core.Animatable(
                if (active && fillMode.fillsBefore) native.getValueFromNanos(0) else initialValue,
            )
        }
    val run =
        KeyframeRunKey(trigger, initialValue, snapshot, active, count, direction, delay, fillMode)
    val previous =
        androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(run) }
    val position =
        androidx.compose.runtime.remember { KeyframePlaybackPosition().apply { finished = true } }
    androidx.compose.runtime.LaunchedEffect(run, paused) {
        if (previous.value != run) {
            previous.value = run
            position.nanos = 0
            position.finished = !active
            val native =
                androidx.compose.animation.core.TargetBasedAnimation(
                    spec,
                    Float.VectorConverter,
                    initial,
                    finalValue,
                )
            animation.snapTo(
                if (active && fillMode.fillsBefore) native.getValueFromNanos(0) else initialValue,
            )
        }
        if (active && !paused && !position.finished) {
            animation.animateTo(finalValue, ResumedKeyframeSpec(spec, position))
            position.finished = true
        }
    }
    return if (active) animation.asState()
    else androidx.compose.runtime.rememberUpdatedState(initialValue)
}

internal fun TW.delayedKeyframes(
    initialValue: Float,
    frames: List<TW.Keyframe>,
    iterations: Int,
    direction: TW.AnimationDirection,
    delay: Int,
): androidx.compose.animation.core.FiniteAnimationSpec<Float> {
    require(iterations > 0) { "Keyframe iterations must be positive" }
    val offset = keyframeStartOffset(delay)
    val animation = directionalKeyframes(initialValue, frames, direction)
    if (delay < 0 && -delay.toLong() >= frames.last().time.toLong() * iterations)
        return androidx.compose.animation.core.snap()
    return androidx.compose.animation.core.repeatable(
        iterations,
        animation,
        if (direction.alternates) androidx.compose.animation.core.RepeatMode.Reverse
        else androidx.compose.animation.core.RepeatMode.Restart,
        initialStartOffset = offset,
    )
}

private fun keyframeStartOffset(delay: Int): androidx.compose.animation.core.StartOffset {
    require(delay != Int.MIN_VALUE) { "Keyframe delay is outside the native start-offset range" }
    return androidx.compose.animation.core.StartOffset(
        kotlin.math.abs(delay),
        if (delay < 0) androidx.compose.animation.core.StartOffsetType.FastForward
        else androidx.compose.animation.core.StartOffsetType.Delay,
    )
}

/** Samples the native whole-cycle timeline at the requested fractional endpoint. */
internal fun TW.keyframeEndValue(
    initialValue: Float,
    frames: List<TW.Keyframe>,
    iterations: Double,
    direction: TW.AnimationDirection,
): Float {
    val cycles = keyframeCycles(iterations, frames)
    val base = if (frames.first().time == 0) frames.first().value else initialValue
    val initial = if (direction.reverses(0)) frames.last().value else base
    val target = if (direction.reverses(cycles - 1)) base else frames.last().value
    val native =
        androidx.compose.animation.core.TargetBasedAnimation(
            keyframes(initialValue, frames, cycles, direction),
            Float.VectorConverter,
            initial,
            target,
        )
    return native.getValueFromNanos((frames.last().time * iterations * 1_000_000).toLong())
}

private fun keyframeCycles(iterations: Double, frames: List<TW.Keyframe>): Int {
    require(
        iterations.isFinite() && iterations >= 0 && kotlin.math.ceil(iterations) <= Int.MAX_VALUE,
    ) {
        "Keyframe iterations must be finite, nonnegative, and within the native cycle range"
    }
    require(
        frames.isNotEmpty() &&
            frames.last().time * iterations * 1_000_000 < Long.MAX_VALUE.toDouble(),
    ) {
        "Keyframe duration is outside the native time range"
    }
    return maxOf(1, kotlin.math.ceil(iterations).toInt())
}

internal fun TW.delayedKeyframes(
    initialValue: Float,
    frames: List<TW.Keyframe>,
    iterations: Double,
    direction: TW.AnimationDirection,
    delay: Int,
    fillMode: TW.AnimationFillMode = TW.AnimationFillMode.Both,
): androidx.compose.animation.core.FiniteAnimationSpec<Float> {
    val cycles = keyframeCycles(iterations, frames)
    val duration = (frames.last().time * iterations * 1_000_000).toLong()
    val delayNanos = delay.toLong() * 1_000_000
    require(duration <= Long.MAX_VALUE - maxOf(0, delayNanos)) {
        "Keyframe duration is outside the native time range"
    }
    val start =
        if (direction.reverses(0)) frames.last().value
        else if (frames.first().time == 0) frames.first().value else initialValue
    return KeyframeWindowSpec(
        keyframes(initialValue, frames, cycles, direction),
        duration,
        delayNanos,
        initialValue,
        start,
        fillMode,
    )
}

private class KeyframeWindowSpec(
    val base: androidx.compose.animation.core.FiniteAnimationSpec<Float>,
    val duration: Long,
    val delay: Long,
    val underlying: Float,
    val start: Float,
    val fillMode: TW.AnimationFillMode,
) : androidx.compose.animation.core.FiniteAnimationSpec<Float> {
    override fun <V : androidx.compose.animation.core.AnimationVector> vectorize(
        converter: androidx.compose.animation.core.TwoWayConverter<Float, V>,
    ): androidx.compose.animation.core.VectorizedFiniteAnimationSpec<V> {
        val native = base.vectorize(converter)
        return object : androidx.compose.animation.core.VectorizedFiniteAnimationSpec<V> by native {
            fun time(playTimeNanos: Long) = (playTimeNanos - delay).coerceIn(0, duration)

            override fun getDurationNanos(initialValue: V, targetValue: V, initialVelocity: V) =
                (duration + delay).coerceAtLeast(0)

            override fun getEndVelocity(initialValue: V, targetValue: V, initialVelocity: V): V =
                converter.convertToVector(0f)

            override fun getValueFromNanos(
                playTimeNanos: Long,
                initialValue: V,
                targetValue: V,
                initialVelocity: V,
            ): V {
                if (playTimeNanos >= duration + delay && !fillMode.fillsAfter)
                    return converter.convertToVector(underlying)
                if (playTimeNanos < delay)
                    return converter.convertToVector(
                        if (fillMode.fillsBefore) start else underlying,
                    )
                if (duration == 0L) return converter.convertToVector(start)
                return native.getValueFromNanos(
                    time(playTimeNanos),
                    initialValue,
                    targetValue,
                    initialVelocity,
                )
            }

            override fun getVelocityFromNanos(
                playTimeNanos: Long,
                initialValue: V,
                targetValue: V,
                initialVelocity: V,
            ): V =
                if (playTimeNanos < delay || playTimeNanos >= duration + delay)
                    converter.convertToVector(0f)
                else
                    native.getVelocityFromNanos(
                        time(playTimeNanos),
                        initialValue,
                        targetValue,
                        initialVelocity,
                    )
        }
    }
}

/** Native infinite playback with a distinct value during its one-time start delay. */
private class DelayedLoopSpec(
    val base: androidx.compose.animation.core.AnimationSpec<Float>,
    val delay: Long,
    val before: Float,
) : androidx.compose.animation.core.AnimationSpec<Float> {
    override fun <V : androidx.compose.animation.core.AnimationVector> vectorize(
        converter: androidx.compose.animation.core.TwoWayConverter<Float, V>,
    ): androidx.compose.animation.core.VectorizedAnimationSpec<V> {
        val native = base.vectorize(converter)
        return object : androidx.compose.animation.core.VectorizedAnimationSpec<V> by native {
            override fun getValueFromNanos(
                playTimeNanos: Long,
                initialValue: V,
                targetValue: V,
                initialVelocity: V,
            ): V =
                if (playTimeNanos < delay) converter.convertToVector(before)
                else
                    native.getValueFromNanos(
                        playTimeNanos,
                        initialValue,
                        targetValue,
                        initialVelocity,
                    )

            override fun getVelocityFromNanos(
                playTimeNanos: Long,
                initialValue: V,
                targetValue: V,
                initialVelocity: V,
            ): V =
                if (playTimeNanos < delay) converter.convertToVector(0f)
                else
                    native.getVelocityFromNanos(
                        playTimeNanos,
                        initialValue,
                        targetValue,
                        initialVelocity,
                    )
        }
    }
}

private class KeyframePlaybackPosition {
    var nanos = 0L
    var finished = false
}

/** Resume the native spec on its existing time axis without rebuilding its keyframes. */
private class ResumedKeyframeSpec(
    val base: androidx.compose.animation.core.AnimationSpec<Float>,
    val position: KeyframePlaybackPosition,
) : androidx.compose.animation.core.AnimationSpec<Float> {
    private val offset = position.nanos

    override fun <V : androidx.compose.animation.core.AnimationVector> vectorize(
        converter: androidx.compose.animation.core.TwoWayConverter<Float, V>,
    ): androidx.compose.animation.core.VectorizedAnimationSpec<V> {
        val native = base.vectorize(converter)
        return object : androidx.compose.animation.core.VectorizedAnimationSpec<V> by native {
            fun time(playTimeNanos: Long) =
                offset + playTimeNanos.coerceAtMost(Long.MAX_VALUE - offset)

            override fun getDurationNanos(
                initialValue: V,
                targetValue: V,
                initialVelocity: V,
            ): Long =
                if (native.isInfinite) Long.MAX_VALUE
                else
                    (native.getDurationNanos(initialValue, targetValue, initialVelocity) - offset)
                        .coerceAtLeast(0)

            override fun getValueFromNanos(
                playTimeNanos: Long,
                initialValue: V,
                targetValue: V,
                initialVelocity: V,
            ): V {
                val elapsed = time(playTimeNanos)
                position.nanos = elapsed
                return native.getValueFromNanos(elapsed, initialValue, targetValue, initialVelocity)
            }

            override fun getVelocityFromNanos(
                playTimeNanos: Long,
                initialValue: V,
                targetValue: V,
                initialVelocity: V,
            ): V =
                native.getVelocityFromNanos(
                    time(playTimeNanos),
                    initialValue,
                    targetValue,
                    initialVelocity,
                )
        }
    }
}
