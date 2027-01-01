package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.animation.core.TargetBasedAnimation
import androidx.compose.animation.core.VectorConverter
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import androidx.compose.ui.unit.width
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w800dp-h1200dp-xhdpi")
class AnimationTest {
    @get:Rule val composeRule = createComposeRule()

    @Test
    fun transitionAdvancesFromInitialThroughMidpointToFinalValue() {
        composeRule.mainClock.autoAdvance = false

        var target by mutableFloatStateOf(0f)
        var current = -1f

        composeRule.setContent {
            val animated by
                TW.transition(
                    targetValue = target,
                    typeConverter = Float.VectorConverter,
                    duration = 200,
                    ease = TW.Ease.InOut,
                )
            current = animated
        }

        composeRule.mainClock.advanceTimeByFrame()
        assertEquals(0f, current, 0.01f)

        composeRule.runOnIdle { target = 100f }
        composeRule.mainClock.advanceTimeByFrame()
        composeRule.mainClock.advanceTimeBy(100L)
        assertTrue(
            "Midpoint value should be strictly between 0 and 100 (actual=$current)",
            current > 5f && current < 95f,
        )

        composeRule.mainClock.advanceTimeBy(300L)
        assertEquals(100f, current, 0.01f)
    }

    @Test
    fun easePresetsAndCustomControlPoints() {
        assertEquals(TW.Ease(0f, 0f, 1f, 1f), TW.Ease.Linear)
        assertEquals(TW.Ease(0.4f, 0f, 1f, 1f), TW.Ease.In)
        assertEquals(TW.Ease(0f, 0f, 0.2f, 1f), TW.Ease.Out)
        assertEquals(TW.Ease(0.4f, 0f, 0.2f, 1f), TW.Ease.InOut)

        val custom = TW.Ease(0.4f, 0f, 0.6f, 1f)
        assertEquals(0.4f, custom.x1, 1e-6f)
        assertEquals(0f, custom.y1, 1e-6f)
        assertEquals(0.6f, custom.x2, 1e-6f)
        assertEquals(1f, custom.y2, 1e-6f)

        assertEquals(0f, TW.Ease.Linear.native.transform(0f), 1e-6f)
        assertEquals(0.5f, TW.Ease.Linear.native.transform(0.5f), 1e-3f)
        assertEquals(1f, TW.Ease.Linear.native.transform(1f), 1e-6f)
        assertTrue(TW.Ease.In.native.transform(0.5f) < 0.5f)
        assertTrue(TW.Ease.Out.native.transform(0.5f) > 0.5f)
    }

    @Test
    fun keyframeSpecInterpolatesLinearTimeline() {
        val frames = listOf(TW.Keyframe(100f, 1000, TW.Ease.Linear))
        val animation =
            TargetBasedAnimation(
                animationSpec = TW.keyframes(0f, frames),
                typeConverter = Float.VectorConverter,
                initialValue = 0f,
                targetValue = 100f,
            )

        assertEquals(1_000_000_000L, animation.durationNanos)
        assertEquals(0f, animation.getValueFromNanos(0L), 1e-6f)
        assertEquals(50f, animation.getValueFromNanos(500_000_000L), 1e-2f)
        assertEquals(100f, animation.getValueFromNanos(1_000_000_000L), 1e-6f)
    }

    @Test
    fun delayedKeyframesRespectsDirectionAndFillModes() {
        val frames =
            listOf(
                TW.Keyframe(20f, 0),
                TW.Keyframe(100f, 1000, TW.Ease.Linear),
            )
        val forward =
            TargetBasedAnimation(
                animationSpec =
                    TW.delayedKeyframes(
                        0f,
                        frames,
                        iterations = 1.0,
                        direction = TW.AnimationDirection.Normal,
                        delay = 0,
                        fillMode = TW.AnimationFillMode.Both,
                    ),
                typeConverter = Float.VectorConverter,
                initialValue = 20f,
                targetValue = 100f,
            )
        val reversed =
            TargetBasedAnimation(
                animationSpec =
                    TW.delayedKeyframes(
                        0f,
                        frames,
                        iterations = 1.0,
                        direction = TW.AnimationDirection.Reverse,
                        delay = 0,
                        fillMode = TW.AnimationFillMode.Both,
                    ),
                typeConverter = Float.VectorConverter,
                initialValue = 100f,
                targetValue = 20f,
            )

        assertEquals(20f, forward.getValueFromNanos(0L), 1e-6f)
        assertEquals(100f, forward.getValueFromNanos(1_000_000_000L), 1e-6f)
        assertEquals(100f, reversed.getValueFromNanos(0L), 1e-6f)
        assertEquals(20f, reversed.getValueFromNanos(1_000_000_000L), 1e-6f)

        // Before delay: Backwards/Both hold start keyframe (20); None/Forwards hold underlying (0).
        fun sample(delayMs: Int, fillMode: TW.AnimationFillMode, timeMs: Long): Float {
            val spec =
                TW.delayedKeyframes(
                    0f,
                    frames,
                    iterations = 1.0,
                    direction = TW.AnimationDirection.Normal,
                    delay = delayMs,
                    fillMode = fillMode,
                )
            val anim =
                TargetBasedAnimation(
                    animationSpec = spec,
                    typeConverter = Float.VectorConverter,
                    initialValue = 20f,
                    targetValue = if (fillMode.fillsAfter) 100f else 0f,
                )
            return anim.getValueFromNanos(timeMs * 1_000_000L)
        }

        assertEquals(0f, sample(delayMs = 500, TW.AnimationFillMode.None, timeMs = 100L), 1e-6f)
        assertEquals(0f, sample(delayMs = 500, TW.AnimationFillMode.Forwards, timeMs = 100L), 1e-6f)
        assertEquals(
            20f,
            sample(delayMs = 500, TW.AnimationFillMode.Backwards, timeMs = 100L),
            1e-6f,
        )
        assertEquals(20f, sample(delayMs = 500, TW.AnimationFillMode.Both, timeMs = 100L), 1e-6f)

        // After completion: Forwards/Both hold end keyframe (100); None/Backwards restore
        // underlying (0).
        assertEquals(0f, sample(delayMs = 0, TW.AnimationFillMode.None, timeMs = 2000L), 1e-6f)
        assertEquals(0f, sample(delayMs = 0, TW.AnimationFillMode.Backwards, timeMs = 2000L), 1e-6f)
        assertEquals(
            100f,
            sample(delayMs = 0, TW.AnimationFillMode.Forwards, timeMs = 2000L),
            1e-6f,
        )
        assertEquals(100f, sample(delayMs = 0, TW.AnimationFillMode.Both, timeMs = 2000L), 1e-6f)
    }

    @Test
    fun animateKeyframesTracksPauseAndResume() {
        composeRule.mainClock.autoAdvance = false

        var trigger by mutableIntStateOf(0)
        var paused by mutableStateOf(false)
        var current = -1f

        composeRule.setContent {
            val value by
                TW.animateKeyframes(
                    initialValue = 0f,
                    frames = listOf(TW.Keyframe(100f, 1000, TW.Ease.Linear)),
                    trigger = trigger,
                    fillMode = TW.AnimationFillMode.Forwards,
                    paused = paused,
                )
            current = value
        }

        composeRule.mainClock.advanceTimeByFrame()
        assertEquals(0f, current, 0.01f)

        composeRule.runOnIdle { trigger = 1 }
        composeRule.mainClock.advanceTimeByFrame()
        composeRule.waitForIdle()
        composeRule.mainClock.advanceTimeByFrame()
        composeRule.mainClock.advanceTimeBy(300L)
        assertTrue(
            "Expected animation to advance before pause (actual=$current)",
            current > 10f && current < 60f,
        )

        composeRule.runOnIdle { paused = true }
        composeRule.mainClock.advanceTimeByFrame()
        composeRule.waitForIdle()
        val pausedValue = current

        composeRule.mainClock.advanceTimeBy(500L)
        assertEquals("Expected value to remain frozen while paused", pausedValue, current, 0.01f)

        composeRule.runOnIdle { paused = false }
        composeRule.mainClock.advanceTimeByFrame()
        composeRule.waitForIdle()
        composeRule.mainClock.advanceTimeByFrame()
        composeRule.mainClock.advanceTimeBy(300L)
        assertTrue(
            "Expected animation to advance after resume (paused=$pausedValue, actual=$current)",
            current > pausedValue + 10f,
        )

        composeRule.mainClock.advanceTimeBy(1000L)
        assertEquals(100f, current, 0.01f)
    }

    @Test
    fun builtInAnimationsComposeCleanly() {
        composeRule.mainClock.autoAdvance = false

        composeRule.setContent {
            Column {
                Box(modifier = Modifier.size(24.dp).animateSpin().testTag("spin"))
                Box(modifier = Modifier.size(24.dp).animatePulse().testTag("pulse"))
                Box(modifier = Modifier.size(24.dp).animateBounce().testTag("bounce"))
                Box(modifier = Modifier.size(24.dp).animatePing().testTag("ping"))
            }
        }

        composeRule.mainClock.advanceTimeBy(100L)

        for (tag in listOf("spin", "pulse", "bounce", "ping")) {
            val bounds = composeRule.onNodeWithTag(tag).getUnclippedBoundsInRoot()
            assertEquals("$tag width should be 24dp", 24f, bounds.width.value, 1f)
            assertEquals("$tag height should be 24dp", 24f, bounds.height.value, 1f)
        }
    }
}
