package dev.tailwind.nativeui

import androidx.compose.ui.draw.drawWithCache

import androidx.compose.ui.graphics.drawscope.clipPath

import androidx.compose.ui.graphics.drawscope.Stroke

import androidx.compose.ui.graphics.StrokeCap

import androidx.compose.ui.graphics.PathEffect

import androidx.compose.ui.geometry.Rect

import androidx.compose.ui.graphics.Path

import org.junit.Assert.assertTrue

import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.Image
import androidx.compose.animation.core.VectorConverter
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.foundation.clickable
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.semantics.Role
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.activity.ComponentActivity
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.asImageBitmap
import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.compose.foundation.text.input.rememberTextFieldState
import kotlin.math.roundToInt
import androidx.compose.ui.platform.testTag
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.click
import androidx.compose.ui.test.assertHeightIsEqualTo
import androidx.compose.ui.test.assertWidthIsEqualTo
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
class LayoutTest {
    private val effects = kotlinx.coroutines.test.StandardTestDispatcher()
    private val motionScale = mutableStateOf(1f)
    private val motionContext = object : androidx.compose.ui.MotionDurationScale {
        override val scaleFactor: Float get() = motionScale.value
    }
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>(effectContext = effects + motionContext)

    @Test fun keyframeDirectionsReverseTimeAndEasingAcrossOddAndEvenCycles() {
        val frames = listOf(TW.Keyframe(5f, 0), TW.Keyframe(10f, 100, TW.Ease.In), TW.Keyframe(20f, 300, TW.Ease.Out))
        val forward = androidx.compose.animation.core.TargetBasedAnimation(TW.keyframes(0f, frames), Float.VectorConverter, 5f, 20f)
        for (direction in TW.AnimationDirection.entries) for (iterations in 1..3) {
            val start = if (direction.reverses(0)) 20f else 5f
            val end = if (direction.reverses(iterations - 1)) 5f else 20f
            val animation = androidx.compose.animation.core.TargetBasedAnimation(TW.keyframes(0f, frames, iterations, direction),
                Float.VectorConverter, start, end)
            val duration = iterations * 300
            assertEquals(duration * 1_000_000L, animation.durationNanos)
            for (milliseconds in 0..duration step 25) {
                val cycle = if (milliseconds == duration) iterations - 1 else milliseconds / 300
                var phase = if (milliseconds == duration) 300 else milliseconds % 300
                if (direction.reverses(cycle)) phase = 300 - phase
                val expected = forward.getValueFromNanos(phase * 1_000_000L)
                assertEquals("$direction, iterations $iterations, time $milliseconds", expected,
                    animation.getValueFromNanos(milliseconds * 1_000_000L), .003f)
            }
        }
    }

    @Test fun finiteKeyframeIterationsResetEachCycleAndKeepTheLastValue() {
        val animation = androidx.compose.animation.core.TargetBasedAnimation(TW.keyframes(0f,
            listOf(TW.Keyframe(10f, 100, TW.Ease.Linear)), iterations = 3), Float.VectorConverter, 0f, 10f)
        assertEquals(300_000_000L, animation.durationNanos)
        for ((time, value) in listOf(0L to 0f, 50L to 5f, 100L to 0f, 150L to 5f,
            200L to 0f, 250L to 5f, 300L to 10f, 400L to 10f)) {
            assertEquals("Time $time", value, animation.getValueFromNanos(time * 1_000_000), .001f)
        }
    }

    @Test fun spinKeepsItsClockwisePixelsAndTouchHitRegionInRTL() {
        val rtl = mutableStateOf(false)
        var clicks = 0
        compose.mainClock.autoAdvance = false
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.size(120.dp).bg(Color.White).testTag("spinScene"), contentAlignment = androidx.compose.ui.AbsoluteAlignment.TopLeft) {
                    Box(Modifier.absoluteOffset(40.dp, 50.dp).size(40.dp, 20.dp).animateSpin(), contentAlignment = androidx.compose.ui.AbsoluteAlignment.TopLeft) {
                        Box(Modifier.size(10.dp).clickable { clicks++ }.bg(Color.Red))
                    }
                }
            }
        }
        compose.mainClock.advanceTimeBy(48)
        compose.runOnUiThread { effects.scheduler.runCurrent() }
        compose.mainClock.advanceTimeBy(208)
        compose.runOnUiThread { effects.scheduler.runCurrent() }
        compose.waitForIdle()
        val density = compose.activity.resources.displayMetrics.density
        for (direction in listOf(false, true)) {
            compose.runOnIdle { rtl.value = direction }
            val bounds = compose.onNodeWithTag("spinScene").fetchSemanticsNode().boundsInWindow
            assertEquals(Color.Red, captureColorAt(Offset(bounds.left + 65 * density, bounds.top + 45 * density)))
            assertEquals(Color.White, captureColorAt(Offset(bounds.left + 100 * density, bounds.top + 100 * density)))
            val before = clicks
            compose.onNodeWithTag("spinScene").performTouchInput {
                click(Offset(65 * density, 45 * density))
            }
            compose.runOnIdle { assertEquals(before + 1, clicks) }
            compose.onNodeWithTag("spinScene").performTouchInput {
                click(Offset(100 * density, 100 * density))
            }
            compose.runOnIdle { assertEquals(before + 1, clicks) }
        }
    }

    @Test fun repeatingKeyframeDelaysApplyOnceSeekAndKeepNativeInput() {
        val delay = mutableStateOf(200)
        val direction = mutableStateOf(TW.AnimationDirection.Normal)
        val enabled = mutableStateOf(true)
        val frames = androidx.compose.runtime.mutableStateListOf(TW.Keyframe(1f, 200, TW.Ease.Linear))
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        lateinit var value: androidx.compose.runtime.State<Float>
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            value = TW.animateKeyframes(0f, frames, enabled = enabled.value, direction = direction.value, delay = delay.value, fillMode = TW.AnimationFillMode.Both)
            BasicTextField(input, Modifier.width(200.dp).height(40.dp).groupOpacity { .5f + value.value * .25f }.testTag("loopInput"))
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        compose.onNodeWithTag("loopInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("loopInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        advance(128)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        advance(160)
        val first = compose.runOnIdle { value.value }
        assertTrue(first in .1f.. .8f)
        advance(200)
        assertEquals(first, compose.runOnIdle { value.value }, .1f)
        advance(200)
        assertEquals(first, compose.runOnIdle { value.value }, .1f)
        compose.runOnIdle { delay.value = -100 }
        advance(48)
        val negative = compose.runOnIdle { value.value }
        assertTrue(negative in .45f.. .85f)
        advance(200)
        assertEquals(negative, compose.runOnIdle { value.value }, .1f)
        compose.runOnIdle { delay.value = -500 }
        advance(48)
        assertEquals(negative, compose.runOnIdle { value.value }, .1f)
        compose.runOnIdle { direction.value = TW.AnimationDirection.Alternate; delay.value = -250 }
        advance(48)
        val reversed = compose.runOnIdle { value.value }
        assertTrue(reversed in .55f.. .9f)
        advance(200)
        assertEquals(1f, reversed + compose.runOnIdle { value.value }, .1f)
        compose.onNodeWithTag("loopInput").assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        compose.runOnIdle { enabled.value = false }
        advance(48)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { delay.value = 200; enabled.value = true }
        advance(48); advance(80)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { enabled.value = false }
        advance(500)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { enabled.value = true; motionScale.value = 0f; delay.value = -100 }
        advance(300)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { motionScale.value = 1f; delay.value = 1000; frames.clear(); frames.add(TW.Keyframe(2f, 0)) }
        advance(100)
        assertEquals(2f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { enabled.value = false }
        advance(48)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.onNodeWithTag("loopInput").performTextInput("XX")
        compose.onNodeWithTag("loopInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun repeatingKeyframesPauseAndResumeWithoutRestartingAndKeepNativeInput() {
        val paused = mutableStateOf(true)
        val enabled = mutableStateOf(true)
        val direction = mutableStateOf(TW.AnimationDirection.Normal)
        val delay = mutableStateOf(0)
        val frames = androidx.compose.runtime.mutableStateListOf(TW.Keyframe(2f, 1000, TW.Ease.Linear))
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        lateinit var value: androidx.compose.runtime.State<Float>
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            value = TW.animateKeyframes(1f, frames, enabled = enabled.value, delay = delay.value,
                fillMode = TW.AnimationFillMode.Forwards, paused = paused.value, direction = direction.value)
            BasicTextField(input, Modifier.width(200.dp).height(40.dp)
                .groupOpacity { value.value * .25f }.testTag("pausedInput"))
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        compose.onNodeWithTag("pausedInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("pausedInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        advance(300)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { paused.value = false }
        advance(48); advance(160)
        val first = compose.runOnIdle { value.value }
        assertTrue(first in 1.1f..1.3f)
        compose.runOnIdle { paused.value = true }
        advance(48)
        val held = compose.runOnIdle { value.value }
        advance(1000)
        assertEquals(held, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { paused.value = false }
        advance(48); advance(160)
        assertTrue(compose.runOnIdle { value.value } in held + .1f..held + .3f)
        compose.runOnIdle {
            paused.value = true; direction.value = TW.AnimationDirection.Alternate; delay.value = -1250
            frames.clear(); frames.add(TW.Keyframe(2f, 0)); frames.add(TW.Keyframe(4f, 1000, TW.Ease.In))
        }
        advance(400)
        val reverseHeld = compose.runOnIdle { value.value }
        assertEquals(2 + 2 * TW.Ease.In.native.transform(.75f), reverseHeld, .002f)
        advance(500)
        assertEquals(reverseHeld, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { paused.value = false }
        advance(48); advance(160)
        assertTrue(compose.runOnIdle { value.value } in 2f..reverseHeld - .1f)
        compose.runOnIdle { paused.value = true; direction.value = TW.AnimationDirection.Normal; delay.value = 300; frames.clear(); frames.add(TW.Keyframe(3f, 0)) }
        advance(400)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { paused.value = false }
        advance(48); advance(100)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { paused.value = true }
        advance(500)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { paused.value = false }
        advance(48); advance(250)
        assertEquals(3f, compose.runOnIdle { value.value }, .001f)
        compose.onNodeWithTag("pausedInput").assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection); paused.value = true }
        advance(500)
        assertEquals(3f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { enabled.value = false }
        advance(48)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.onNodeWithTag("pausedInput").performTextInput("XX")
        compose.onNodeWithTag("pausedInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun repeatingFillModesRespectDelayInstantaneousEndAndNativeInput() {
        val fill = mutableStateOf(TW.AnimationFillMode.None)
        val enabled = mutableStateOf(true)
        val delay = mutableStateOf(300)
        val frames = androidx.compose.runtime.mutableStateListOf(TW.Keyframe(2f, 0), TW.Keyframe(3f, 200, TW.Ease.Linear))
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        lateinit var value: androidx.compose.runtime.State<Float>
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            value = TW.animateKeyframes(1f, frames, delay = delay.value, enabled = enabled.value, fillMode = fill.value)
            BasicTextField(input, Modifier.width(200.dp).height(40.dp)
                .groupOpacity { value.value * .25f }.testTag("loopFillInput"))
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        compose.onNodeWithTag("loopFillInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("loopFillInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (mode in TW.AnimationFillMode.entries) {
            compose.runOnIdle {
                fill.value = mode
                frames.clear(); frames.add(TW.Keyframe(2f, 0)); frames.add(TW.Keyframe(3f, 200, TW.Ease.Linear))
                delay.value = 300
            }
            advance(48); advance(100)
            assertEquals(if (mode == TW.AnimationFillMode.Backwards || mode == TW.AnimationFillMode.Both) 2f else 1f,
                compose.runOnIdle { value.value }, .001f)
            advance(240)
            val first = compose.runOnIdle { value.value }
            assertTrue(first in 2.1f..2.9f)
            advance(200)
            assertEquals(first, compose.runOnIdle { value.value }, .1f)
            compose.runOnIdle { frames.clear(); frames.add(TW.Keyframe(3f, 0)) }
            advance(48); advance(100)
            assertEquals(if (mode == TW.AnimationFillMode.Backwards || mode == TW.AnimationFillMode.Both) 3f else 1f,
                compose.runOnIdle { value.value }, .001f)
            advance(300)
            assertEquals(if (mode == TW.AnimationFillMode.Forwards || mode == TW.AnimationFillMode.Both) 3f else 1f,
                compose.runOnIdle { value.value }, .001f)
            compose.runOnIdle { delay.value = -100 }
            advance(48)
            assertEquals(if (mode == TW.AnimationFillMode.Forwards || mode == TW.AnimationFillMode.Both) 3f else 1f,
                compose.runOnIdle { value.value }, .001f)
            compose.onNodeWithTag("loopFillInput").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.runOnIdle { enabled.value = false }
        advance(48)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { enabled.value = true; motionScale.value = 0f }
        advance(500)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.onNodeWithTag("loopFillInput").performTextInput("XX")
        compose.onNodeWithTag("loopFillInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun fillModesSelectValuesOutsidePlaybackAndKeepNativeInput() {
        val trigger = mutableStateOf(0)
        val fill = mutableStateOf(TW.AnimationFillMode.None)
        val enabled = mutableStateOf(true)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        lateinit var value: androidx.compose.runtime.State<Float>
        lateinit var defaultValue: androidx.compose.runtime.State<Float>
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            value = TW.animateKeyframes(1f, listOf(TW.Keyframe(2f, 0), TW.Keyframe(3f, 200, TW.Ease.Linear)),
                trigger = trigger.value, iterations = 1.25, delay = 300,
                enabled = enabled.value, fillMode = fill.value)
            defaultValue = TW.animateKeyframes(1f, listOf(TW.Keyframe(2f, 0), TW.Keyframe(3f, 200, TW.Ease.Linear)),
                trigger = trigger.value, delay = 300)
            BasicTextField(input, Modifier.width(200.dp).height(40.dp)
                .groupOpacity { value.value * .25f }.testTag("fillInput"))
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        compose.onNodeWithTag("fillInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("fillInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        advance(100)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        assertEquals(1f, compose.runOnIdle { defaultValue.value }, .001f)
        for (mode in TW.AnimationFillMode.entries) {
            compose.runOnIdle { fill.value = mode; trigger.value++ }
            advance(48); advance(160)
            assertEquals(if (mode == TW.AnimationFillMode.Backwards || mode == TW.AnimationFillMode.Both) 2f else 1f,
                compose.runOnIdle { value.value }, .001f)
            advance(192)
            assertTrue(compose.runOnIdle { value.value } in 2.1f..2.9f)
            advance(300)
            assertEquals(1f, compose.runOnIdle { defaultValue.value }, .001f)
            assertEquals(if (mode == TW.AnimationFillMode.Forwards || mode == TW.AnimationFillMode.Both) 2.25f else 1f,
                compose.runOnIdle { value.value }, .001f)
            compose.onNodeWithTag("fillInput").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.runOnIdle { enabled.value = false }
        advance(48)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { enabled.value = true; motionScale.value = 0f }
        advance(800)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.onNodeWithTag("fillInput").performTextInput("XX")
        compose.onNodeWithTag("fillInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun fillModesRespectDirectionFractionalEndsAndNegativeDelays() {
        val frames = listOf(TW.Keyframe(2f, 0), TW.Keyframe(10f, 200, TW.Ease.Linear))
        for (mode in TW.AnimationFillMode.entries) for (direction in TW.AnimationDirection.entries) {
            val backwards = mode == TW.AnimationFillMode.Backwards || mode == TW.AnimationFillMode.Both
            val forwards = mode == TW.AnimationFillMode.Forwards || mode == TW.AnimationFillMode.Both
            val start = if (direction == TW.AnimationDirection.Reverse || direction == TW.AnimationDirection.AlternateReverse) 10f else 2f
            val end = if (direction == TW.AnimationDirection.Normal || direction == TW.AnimationDirection.AlternateReverse) 4f else 8f
            for (delay in listOf(100, -500)) {
                val native = androidx.compose.animation.core.TargetBasedAnimation(
                    TW.delayedKeyframes(-1f, frames, 1.25, direction, delay, mode), Float.VectorConverter, -1f, if (forwards) end else -1f)
                if (delay > 0) {
                    assertEquals(if (backwards) start else -1f, native.getValueFromNanos(50_000_000), .001f)
                    assertEquals(if (start == 2f) 4f else 8f, native.getValueFromNanos(150_000_000), .001f)
                }
                assertEquals(if (forwards) end else -1f, native.getValueFromNanos(600_000_000), .001f)
            }
            val advanced = androidx.compose.animation.core.TargetBasedAnimation(
                TW.delayedKeyframes(-1f, frames, 1.25, direction, -100, mode), Float.VectorConverter, -1f, if (forwards) end else -1f)
            assertEquals(6f, advanced.getValueFromNanos(0), .001f)
            val instant = androidx.compose.animation.core.TargetBasedAnimation(
                TW.delayedKeyframes(-1f, listOf(TW.Keyframe(3f, 0)), 1.0, direction, 100, mode), Float.VectorConverter, -1f, if (forwards) 3f else -1f)
            assertEquals(if (backwards) 3f else -1f, instant.getValueFromNanos(50_000_000), .001f)
            assertEquals(if (forwards) 3f else -1f, instant.getValueFromNanos(100_000_000), .001f)
            val zero = androidx.compose.animation.core.TargetBasedAnimation(
                TW.delayedKeyframes(-1f, frames, 0.0, direction, 100, mode), Float.VectorConverter, -1f, if (forwards) start else -1f)
            assertEquals(if (backwards) start else -1f, zero.getValueFromNanos(50_000_000), .001f)
            assertEquals(if (forwards) start else -1f, zero.getValueFromNanos(100_000_000), .001f)
        }
    }

    @Test fun fractionalKeyframesHoldTheirEndpointAndKeepNativeInput() {
        val trigger = mutableStateOf(0)
        val count = mutableStateOf(.25)
        val direction = mutableStateOf(TW.AnimationDirection.Normal)
        val delay = mutableStateOf(0)
        val enabled = mutableStateOf(true)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        lateinit var value: androidx.compose.runtime.State<Float>
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            value = TW.animateKeyframes(0f, listOf(TW.Keyframe(1f, 200, TW.Ease.Linear)),
                trigger = trigger.value, iterations = count.value, direction = direction.value,
                delay = delay.value, enabled = enabled.value, fillMode = TW.AnimationFillMode.Both)
            BasicTextField(input, Modifier.width(200.dp).height(40.dp)
                .groupOpacity { .5f + value.value * .25f }.testTag("fractionalInput"))
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        compose.onNodeWithTag("fractionalInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("fractionalInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        advance(100)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { trigger.value++ }
        advance(200)
        assertEquals(.25f, compose.runOnIdle { value.value }, .001f)
        data class Case(val count: Double, val direction: TW.AnimationDirection, val delay: Int, val end: Float)
        for (case in listOf(Case(1.25, TW.AnimationDirection.Reverse, 0, .75f),
            Case(1.25, TW.AnimationDirection.Alternate, 0, .75f),
            Case(2.5, TW.AnimationDirection.AlternateReverse, 0, .5f),
            Case(0.0, TW.AnimationDirection.Normal, 0, 0f),
            Case(0.0, TW.AnimationDirection.Reverse, 0, 1f),
            Case(1.25, TW.AnimationDirection.Alternate, -500, .75f),
            Case(.25, TW.AnimationDirection.Normal, 100, .25f))) {
            compose.runOnIdle { count.value = case.count; direction.value = case.direction; delay.value = case.delay; trigger.value++ }
            advance(48); advance(700)
            assertEquals(case.end, compose.runOnIdle { value.value }, .001f)
            compose.onNodeWithTag("fractionalInput").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        advance(300)
        assertEquals(.25f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { enabled.value = false }
        advance(48)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { enabled.value = true; motionScale.value = 0f }
        advance(800)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.onNodeWithTag("fractionalInput").performTextInput("XX")
        compose.onNodeWithTag("fractionalInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun fractionalIterationsStopOnTheNativeCurveAndRespectDirection() {
        val frames = listOf(TW.Keyframe(2f, 0), TW.Keyframe(10f, 200, TW.Ease.In))
        for (count in listOf(0.0, .25, 1.0, 1.25, 2.5)) for (direction in TW.AnimationDirection.entries) {
            fun expected(time: Double): Float {
                val cycles = minOf(time / 200, count)
                val atEnd = cycles > 0 && cycles == count && kotlin.math.floor(count) == count
                val cycle = if (atEnd) maxOf(0, cycles.toInt() - 1) else cycles.toInt()
                val phase = if (atEnd) 1.0 else cycles - cycle
                val reverse = when (direction) {
                    TW.AnimationDirection.Normal -> false
                    TW.AnimationDirection.Reverse -> true
                    TW.AnimationDirection.Alternate -> cycle % 2 == 1
                    TW.AnimationDirection.AlternateReverse -> cycle % 2 == 0
                }
                return 2 + 8 * TW.Ease.In.native.transform((if (reverse) 1 - phase else phase).toFloat())
            }
            val end = TW.keyframeEndValue(-1f, frames, count, direction)
            assertEquals(expected(count * 200), end, .001f)
            for (delay in listOf(100, 0, -100, -1000)) {
                val initial = if (direction == TW.AnimationDirection.Reverse || direction == TW.AnimationDirection.AlternateReverse) 10f else 2f
                val native = androidx.compose.animation.core.TargetBasedAnimation(
                    TW.delayedKeyframes(-1f, frames, count, direction, delay), Float.VectorConverter, initial, end)
                assertEquals(maxOf(0, (count * 200 * 1_000_000).toLong() + delay * 1_000_000L), native.durationNanos)
                for (time in listOf(0L, 25, 100, 199, 200, 250, 500, 1000)) {
                    assertEquals("Count $count, direction $direction, delay $delay, time $time",
                        expected(maxOf(0.0, time - delay.toDouble())), native.getValueFromNanos(time * 1_000_000), .002f)
                }
            }
        }
        val curve = TW.Ease(.5f, 0f, .5f, 2f)
        val end = TW.keyframeEndValue(0f, listOf(TW.Keyframe(1f, 200, curve)), .75, TW.AnimationDirection.Normal)
        assertTrue(end > 1)
        assertEquals(curve.native.transform(.75f), end, .001f)
    }

    @Test fun triggeredKeyframeDelayOffsetsAllCyclesOnceAndSeeksAcrossBoundaries() {
        val frames = listOf(TW.Keyframe(3f, 200, TW.Ease.Linear))
        for ((delay, samples) in listOf(
            100 to listOf(0L to 1f, 50L to 1f, 100L to 1f, 150L to 1.5f, 200L to 2f, 350L to 1.5f, 500L to 3f, 600L to 3f),
            -100 to listOf(0L to 2f, 50L to 2.5f, 150L to 1.5f, 250L to 2.5f, 300L to 3f, 400L to 3f),
            -500 to listOf(0L to 3f, 100L to 3f))) {
            val native = androidx.compose.animation.core.TargetBasedAnimation(
                TW.delayedKeyframes(1f, frames, 2, TW.AnimationDirection.Normal, delay), Float.VectorConverter, 1f, 3f)
            assertEquals(maxOf(0, 400 + delay).toLong() * 1_000_000, native.durationNanos)
            for ((time, expected) in samples) assertEquals("Delay $delay, time $time", expected, native.getValueFromNanos(time * 1_000_000), .001f)
        }
        data class DirectionCase(val direction: TW.AnimationDirection, val initial: Float, val target: Float, val expected: Float)
        for ((direction, initial, target, expected) in listOf(
            DirectionCase(TW.AnimationDirection.Alternate, 1f, 1f, 2.5f),
            DirectionCase(TW.AnimationDirection.AlternateReverse, 3f, 3f, 1.5f),
            DirectionCase(TW.AnimationDirection.Reverse, 3f, 1f, 2.5f))) {
            val native = androidx.compose.animation.core.TargetBasedAnimation(
                TW.delayedKeyframes(1f, frames, 2, direction, -250), Float.VectorConverter, initial, target)
            assertEquals(expected, native.getValueFromNanos(0), .001f)
        }
    }

    @Test fun triggeredKeyframesPauseTheirDelayResumeAndKeepNativeInput() {
        val trigger = mutableStateOf(0)
        val paused = mutableStateOf(true)
        val enabled = mutableStateOf(true)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        lateinit var value: androidx.compose.runtime.State<Float>
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            value = TW.animateKeyframes(0f, listOf(TW.Keyframe(1f, 1000, TW.Ease.Linear)), trigger = trigger.value,
                enabled = enabled.value, delay = 200, fillMode = TW.AnimationFillMode.Both, paused = paused.value)
            BasicTextField(input, Modifier.width(200.dp).height(40.dp).groupOpacity { .5f + value.value * .25f }.testTag("pausedFiniteInput"))
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        compose.onNodeWithTag("pausedFiniteInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("pausedFiniteInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        compose.runOnIdle { trigger.value++ }
        advance(500)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { paused.value = false }
        advance(112)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { paused.value = true }
        advance(500)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { paused.value = false }
        advance(288)
        val first = compose.runOnIdle { value.value }
        assertTrue(first in .1f.. .3f)
        compose.runOnIdle { paused.value = true }
        advance(48)
        val held = compose.runOnIdle { value.value }
        advance(500)
        assertEquals(held, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { paused.value = false }
        advance(224)
        assertTrue(compose.runOnIdle { value.value } > held + .1f)
        advance(2000)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { paused.value = true; trigger.value++ }
        advance(500)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { enabled.value = false }
        advance(48)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.onNodeWithTag("pausedFiniteInput").assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        compose.onNodeWithTag("pausedFiniteInput").performTextInput("XX")
        compose.onNodeWithTag("pausedFiniteInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun triggeredKeyframeDelaysHoldSeekCancelAndKeepNativeInput() {
        val trigger = mutableStateOf(0)
        val delay = mutableStateOf(200)
        val enabled = mutableStateOf(true)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        lateinit var value: androidx.compose.runtime.State<Float>
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            value = TW.animateKeyframes(0f, listOf(TW.Keyframe(1f, 200, TW.Ease.Linear)), trigger = trigger.value,
                iterations = 2, enabled = enabled.value, delay = delay.value, fillMode = TW.AnimationFillMode.Both)
            BasicTextField(input, Modifier.width(200.dp).height(40.dp).groupOpacity { .5f + value.value * .25f }.testTag("delayInput"))
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        compose.onNodeWithTag("delayInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("delayInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        advance(128)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { trigger.value++ }
        advance(48); advance(80)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        advance(160)
        val first = compose.runOnIdle { value.value }
        assertTrue(first in .1f.. .8f)
        advance(200)
        assertEquals(first, compose.runOnIdle { value.value }, .09f)
        advance(300)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { delay.value = -100 }
        advance(48)
        assertTrue(compose.runOnIdle { value.value } in .45f.. .85f)
        compose.runOnIdle { delay.value = -250 }
        advance(48)
        assertTrue(compose.runOnIdle { value.value } in .2f.. .6f)
        compose.runOnIdle { delay.value = -1000 }
        advance(48)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.onNodeWithTag("delayInput").assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        compose.runOnIdle { enabled.value = false; delay.value = 300 }
        advance(48)
        compose.runOnIdle { enabled.value = true }
        advance(48); advance(80)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { enabled.value = false }
        advance(600)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { enabled.value = true; motionScale.value = 0f; delay.value = -100 }
        advance(300)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.onNodeWithTag("delayInput").performTextInput("XX")
        compose.onNodeWithTag("delayInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun triggeredKeyframesPlayOnceRestartAndKeepNativeInput() {
        val trigger = mutableStateOf(0)
        val iterations = mutableStateOf(1)
        val direction = mutableStateOf(TW.AnimationDirection.Normal)
        val frames = androidx.compose.runtime.mutableStateListOf(TW.Keyframe(1f, 200, TW.Ease.Linear))
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        lateinit var value: androidx.compose.runtime.State<Float>
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            value = TW.animateKeyframes(0f, frames, trigger = trigger.value, iterations = iterations.value, direction = direction.value, fillMode = TW.AnimationFillMode.Both)
            BasicTextField(input, Modifier.width(200.dp).height(40.dp)
                .groupOpacity { .5f + value.value * .25f }.testTag("keyframeInput"))
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        compose.onNodeWithTag("keyframeInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("keyframeInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        advance(128)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { trigger.value++ }
        advance(48)
        advance(80)
        val middle = compose.runOnIdle { value.value }
        assertEquals(true, middle in .25f.. .85f)
        compose.runOnIdle { trigger.value++ }
        advance(48)
        assertEquals(true, compose.runOnIdle { value.value } < middle)
        advance(300)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        advance(300)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { iterations.value = 3 }
        advance(48)
        advance(64)
        val firstCycle = compose.runOnIdle { value.value }
        assertEquals(true, firstCycle in .1f.. .85f)
        advance(400)
        assertEquals(firstCycle, compose.runOnIdle { value.value }, .09f)
        advance(300)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { direction.value = TW.AnimationDirection.Reverse }
        advance(48)
        advance(80)
        assertEquals(true, compose.runOnIdle { value.value } in .1f.. .95f)
        advance(700)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { direction.value = TW.AnimationDirection.Alternate; iterations.value = 2 }
        advance(48)
        advance(700)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { direction.value = TW.AnimationDirection.Normal; frames[0] = TW.Keyframe(2f, 200, TW.Ease.Linear) }
        advance(48)
        advance(300)
        advance(400)
        assertEquals(2f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { motionScale.value = 0f; trigger.value++ }
        advance(48)
        assertEquals(0f, compose.runOnIdle { value.value }, .001f)
        compose.runOnIdle { frames[0] = TW.Keyframe(3f, 0); motionScale.value = 1f }
        advance(48)
        assertEquals(3f, compose.runOnIdle { value.value }, .001f)
        advance(300)
        assertEquals(3f, compose.runOnIdle { value.value }, .001f)
        compose.onNodeWithTag("keyframeInput").assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        compose.onNodeWithTag("keyframeInput").performTextInput("XX")
        compose.onNodeWithTag("keyframeInput").assertTextEquals("KXXt")
    }

    @Test fun customKeyframesRepeatAndPreserveInputWhenMotionIsDisabled() {
        val enabled = mutableStateOf(true)
        val direction = mutableStateOf(TW.AnimationDirection.Normal)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        lateinit var value: androidx.compose.runtime.State<Float>
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            value = TW.animateKeyframes(1f, listOf(TW.Keyframe(.5f, 200, TW.Ease.Linear)), enabled.value, direction.value)
            BasicTextField(input, Modifier.width(200.dp).height(40.dp).groupOpacity { value.value }.testTag("keyframeInput"))
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        compose.onNodeWithTag("keyframeInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("keyframeInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        advance(48)
        advance(64)
        val first = compose.runOnIdle { value.value }
        assertEquals(true, first < .95f && first >= .5f)
        advance(400)
        assertEquals(first, compose.runOnIdle { value.value }, .09f)
        compose.runOnIdle { direction.value = TW.AnimationDirection.Alternate }
        advance(48)
        advance(240)
        val alternate = compose.runOnIdle { value.value }
        advance(32)
        assertEquals(true, compose.runOnIdle { value.value } > alternate)
        compose.runOnIdle { direction.value = TW.AnimationDirection.Reverse }
        advance(48)
        advance(32)
        val reversed = compose.runOnIdle { value.value }
        advance(32)
        assertEquals(true, compose.runOnIdle { value.value } > reversed)
        for (reduced in listOf(true, false, true)) {
            compose.runOnIdle { motionScale.value = if (reduced) 0f else 1f }
            advance(48)
            if (reduced) assertEquals(1f, compose.runOnIdle { value.value }, .001f)
            compose.onNodeWithTag("keyframeInput").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.runOnIdle { motionScale.value = 1f; enabled.value = false }
        advance(48)
        assertEquals(1f, compose.runOnIdle { value.value }, .001f)
        compose.onNodeWithTag("keyframeInput").performTextInput("XX")
        compose.onNodeWithTag("keyframeInput").assertTextEquals("KXXt")
    }

    @Test fun customKeyframesUseAbsoluteMillisecondsAndSegmentEasing() {
        val frames = listOf(TW.Keyframe(10f, 100, TW.Ease.Linear), TW.Keyframe(-10f, 300, TW.Ease.Linear),
            TW.Keyframe(-10f, 400, TW.Ease.Linear), TW.Keyframe(0f, 500, TW.Ease.In))
        val animation = androidx.compose.animation.core.TargetBasedAnimation(TW.keyframes(0f, frames), Float.VectorConverter, 0f, 0f)
        assertEquals(500_000_000L, animation.durationNanos)
        for ((time, value) in listOf(0L to 0f, 50L to 5f, 100L to 10f, 200L to 0f,
            300L to -10f, 350L to -10f, 500L to 0f)) {
            assertEquals(value, animation.getValueFromNanos(time * 1_000_000), .001f)
        }
        assertEquals(-10 + 10 * TW.Ease.In.native.transform(.5f), animation.getValueFromNanos(450_000_000), .001f)
    }

    @Test fun aZeroTimeKeyframeOverridesTheInitialNativeValue() {
        val animation = androidx.compose.animation.core.TargetBasedAnimation(TW.keyframes(-1f,
            listOf(TW.Keyframe(99f, 0), TW.Keyframe(5f, 100, TW.Ease.Linear))), Float.VectorConverter, -1f, 5f)
        assertEquals(99f, animation.getValueFromNanos(0), .001f)
        assertEquals(52f, animation.getValueFromNanos(50_000_000), .001f)
        assertEquals(5f, animation.getValueFromNanos(100_000_000), .001f)
    }

    @Test fun nativeTransitionClockHonorsDurationDelayAndInterruption() {
        val active = mutableStateOf(false)
        compose.setContent {
            val position = androidx.compose.animation.core.animateFloatAsState(
                targetValue = if (active.value) 20f else 0f,
                animationSpec = TW.transition(duration = 160, delay = 80, ease = TW.Ease.Linear))
            Box(Modifier.w(30).h(5).testTag("canvas")) {
                Box(Modifier.w(5 + position.value).h(5).bg(Color.Red).testTag("moving"))
            }
        }
        compose.waitForIdle()
        compose.mainClock.autoAdvance = false
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        fun widthIncrease(): Float {
            val bounds = compose.onNodeWithTag("moving").getUnclippedBoundsInRoot()
            return (bounds.right - bounds.left).value - 20
        }
        compose.runOnIdle { active.value = true }
        repeat(3) { advance(16) }
        advance(64)
        assertEquals(0f, widthIncrease(), 1f)
        advance(96)
        assertEquals(40f, widthIncrease(), 1f)
        compose.runOnIdle { active.value = false }
        repeat(2) { advance(16) }
        val interrupted = widthIncrease()
        org.junit.Assert.assertTrue(interrupted in 40f..56f)
        advance(64)
        assertEquals(interrupted, widthIncrease(), 1f)
        advance(16)
        val reversing = widthIncrease()
        org.junit.Assert.assertTrue(reversing > 0f && reversing < interrupted)
        advance(80)
        assertEquals(interrupted / 2, reversing - widthIncrease(), 1f)
        advance(128)
        assertEquals(0f, widthIncrease(), 1f)
    }

    @Test fun nativeTransitionRespectsDisabledMotion() {
        val active = mutableStateOf(false)
        motionScale.value = 0f
        compose.setContent {
            val width = androidx.compose.animation.core.animateFloatAsState(
                targetValue = if (active.value) 20f else 5f,
                animationSpec = TW.transition(duration = 10_000, delay = 10_000))
            Box(Modifier.w(width.value).h(5).testTag("reducedMotion"))
        }
        compose.runOnIdle { active.value = true }
        compose.waitForIdle()
        val bounds = compose.onNodeWithTag("reducedMotion").getUnclippedBoundsInRoot()
        assertEquals(80f, (bounds.right - bounds.left).value, .1f)
    }

    @Test fun environmentVariantsReactToDirectionAndNativeMotionScale() {
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Column {
                    Box(Modifier.rtl { w(10) }.ltr { w(5) }.h(5).bg(Color.Red).testTag("direction"))
                    Box(Modifier.size(5).motionReduce { bg(Color.Red) }.motionSafe { bg(Color.Blue) }.testTag("motion"))
                }
            }
        }
        for (reduced in listOf(false, true, false)) {
            compose.runOnIdle { motionScale.value = if (reduced) 0f else 1f }
            assertEquals(if (reduced) Color.Red else Color.Blue, captureCenterColor("motion"))
            for (rightToLeft in listOf(false, true)) {
                compose.runOnIdle { rtl.value = rightToLeft }
                compose.onNodeWithTag("direction").assertWidthIsEqualTo(if (rightToLeft) 40.dp else 20.dp)
            }
        }
    }

    @Test @Config(sdk = [37]) fun contrastVariantObservesSystemChangesAndReentry() {
        val manager = compose.activity.getSystemService(android.app.UiModeManager::class.java)
        val system = org.robolectric.Shadows.shadowOf(manager)
        val shown = mutableStateOf(true)
        var clicks = 0
        lateinit var textState: androidx.compose.foundation.text.input.TextFieldState
        system.setContrast(0f)
        compose.setContent {
            if (shown.value) {
              Column {
                textState = rememberTextFieldState()
                BasicTextField(textState, Modifier.w(40).contrastMore { p(1) }.testTag("contrastInput"),
                    textStyle = TextStyle.Default.text(TW.TextSize.Base).contrastMore { text(TW.TextSize.Xl) })
                BasicText("Contrast", Modifier.testTag("contrastText"),
                    style = TextStyle.Default.text(TW.TextSize.Base).contrastMore { text(TW.TextSize.Xl) })
                Box(Modifier.size(5).bg(Color.Blue).contrastMore { bg(Color.Red) }.testTag("contrast")
                    .clickable { clicks++ })
              }
            }
        }
        compose.onNodeWithTag("contrastInput").performTextInput("Kept")
        compose.onNodeWithTag("contrastInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (contrast in listOf(0f, -1f, -.5f, .5f, 1f, 0f)) {
            compose.runOnIdle { system.setContrast(contrast) }
            assertEquals(if (contrast > 0) Color.Red else Color.Blue, captureCenterColor("contrast"))
            compose.onNodeWithTag("contrastText").assertHeightIsEqualTo((if (contrast > 0) 28 else 24).dp)
            compose.onNodeWithTag("contrastInput").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), textState.selection) }
            compose.onNodeWithTag("contrast").performClick()
        }
        compose.runOnIdle { assertEquals(6, clicks); shown.value = false }
        compose.waitForIdle()
        compose.runOnIdle { system.setContrast(1f); shown.value = true }
        assertEquals(Color.Red, captureCenterColor("contrast"))
    }

    @Test @Config(sdk = [31]) fun contrastVariantDoesNotRequireUnavailablePlatformAPIs() {
        compose.setContent {
            Box(Modifier.size(5).bg(Color.Blue).contrastMore { bg(Color.Red) }.testTag("standardContrast"))
        }
        assertEquals(Color.Blue, captureCenterColor("standardContrast"))
    }

    @Test fun insetShadowRetainsFloatingPointColorAcrossBothCornerPaths() {
        val changed = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            Column {
                for (rounded in listOf(false, true)) {
                    Box(Modifier.size(40.dp).bg(Color.White).insetShadow(
                        listOf(TW.ShadowLayer(10f, 0f, 0f, if (rounded) -2f else 0f, 1f)),
                        color = Palette.green500, radius = if (rounded) TW.Radius.Lg else TW.Radius.None).testTag("floatInset$rounded"))
                }
                BasicTextField(input, Modifier.width(200.dp).bg(Color.White).insetShadow(
                    listOf(TW.ShadowLayer(10f, 0f, 0f, -2f, 1f)),
                    color = if (changed.value) Palette.blue500 else Palette.green500, radius = TW.Radius.Lg).testTag("floatInsetInput"))
            }
        }
        for (canvasDensity in listOf(160, 480)) {
            val colors = listOf(false, true).map { rounded ->
                val bounds = compose.onNodeWithTag("floatInset$rounded").fetchSemanticsNode().boundsInWindow
                val density = compose.activity.resources.displayMetrics.density
                compose.runOnIdle {
                    val view = compose.activity.window.decorView
                    val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.RGBA_F16, true,
                        android.graphics.ColorSpace.get(android.graphics.ColorSpace.Named.LINEAR_EXTENDED_SRGB))
                    try {
                        view.draw(Canvas(bitmap).apply { this.density = canvasDensity })
                        val center = bitmap.getColor((bounds.left + 20 * density).roundToInt(), (bounds.top + 20 * density).roundToInt())
                        assertEquals("Unscaled mask at density $canvasDensity", 1f, center.red(), .001f)
                        bitmap.getColor((bounds.left + 3 * density).roundToInt(), (bounds.top + 20 * density).roundToInt())
                    } finally { bitmap.recycle() }
                }
            }
            colors.forEachIndexed { index, color -> assertTrue("Path $index retains negative red: $colors", color.red() < -.02f) }
        }
        compose.onNodeWithTag("floatInsetInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("floatInsetInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        compose.runOnIdle { changed.value = true }
        compose.onNodeWithTag("floatInsetInput").assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        compose.onNodeWithTag("floatInsetInput").performTextInput("XX")
        compose.onNodeWithTag("floatInsetInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun dropShadowRetainsFloatingPointColorInTheSourceAndShadow() {
        val changed = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            Box(Modifier.size(100.dp, 100.dp).testTag("floatShadowCanvas")) {
                val shadowColor = if (changed.value) Palette.blue500 else Palette.green500
                Box(Modifier.absoluteOffset(10.dp, 10.dp).size(20.dp).bg(Palette.blue500).dropShadow(shadowColor, x = 40))
                BasicTextField(input, Modifier.absoluteOffset(0.dp, 50.dp).width(200.dp).dropShadow(shadowColor, x = 4).testTag("floatShadowInput"))
            }
        }
        val bounds = compose.onNodeWithTag("floatShadowCanvas").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        for (canvasDensity in listOf(160, 480)) {
            val colors = compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.RGBA_F16, true,
                    android.graphics.ColorSpace.get(android.graphics.ColorSpace.Named.LINEAR_EXTENDED_SRGB))
                try {
                    view.draw(Canvas(bitmap).apply { this.density = canvasDensity })
                    listOf(20, 60).map { x -> bitmap.getColor((bounds.left + x * density).roundToInt(), (bounds.top + 20 * density).roundToInt()) }
                } finally { bitmap.recycle() }
            }
            assertTrue("Source retains extended blue: $colors", colors[0].blue() > 1.04f)
            assertTrue("Shadow retains negative red: $colors", colors[1].red() < -.02f)
        }
        compose.onNodeWithTag("floatShadowInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("floatShadowInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        compose.runOnIdle { changed.value = true }
        compose.onNodeWithTag("floatShadowInput").assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        compose.onNodeWithTag("floatShadowInput").performTextInput("XX")
        compose.onNodeWithTag("floatShadowInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun nativeFloatRenderingRetainsPaletteAndGradientGamut() {
        val stops = listOf(0f to Palette.green500, 1f to Palette.green500)
        compose.setContent {
            Column {
                Box(Modifier.size(20.dp).bg(Palette.green500).testTag("floatSolid"))
                Box(Modifier.size(20.dp).testTag("floatBorder").border(Palette.blue500, width = 4f))
                Box(Modifier.size(20.dp).bgLinear(stops).testTag("floatLinear"))
                Box(Modifier.size(20.dp).bgRadial(stops).testTag("floatRadial"))
                Box(Modifier.size(20.dp).bgConic(stops).testTag("floatConic"))
            }
        }
        for (tag in listOf("floatSolid", "floatBorder", "floatLinear", "floatRadial", "floatConic")) {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            val density = compose.activity.resources.displayMetrics.density
            val color = compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.RGBA_F16, true,
                    android.graphics.ColorSpace.get(android.graphics.ColorSpace.Named.LINEAR_EXTENDED_SRGB))
                try {
                    view.draw(Canvas(bitmap))
                    bitmap.getColor((bounds.left + (if (tag == "floatBorder") 1 else 10) * density).roundToInt(),
                        (bounds.top + 10 * density).roundToInt())
                } finally { bitmap.recycle() }
            }
            if (tag == "floatBorder") assertTrue("Blue border retains extended blue: $color", color.blue() > 1.04f)
            else assertTrue("$tag retains negative red: $color", color.red() < -.02f)
            assertEquals(1f, color.alpha(), .001f)
        }
    }

    @Test fun wideGamutGradientDrawsItsUnclippedLinearMidpointAndKeepsNativeInput() {
        val changed = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            Column {
                Box(Modifier.size(100.dp).bgLinear(listOf(0f to Palette.green500, 1f to Color.White), interpolation = TW.GradientInterpolation.LinearRgb).testTag("wideGradient"))
                BasicTextField(input, Modifier.width(200.dp).bgLinear(
                    listOf(0f to Palette.green500, 1f to if (changed.value) Palette.blue500 else Color.White),
                    interpolation = if (changed.value) TW.GradientInterpolation.Oklab else TW.GradientInterpolation.LinearRgb).testTag("wideGradientInput"))
            }
        }
        val color = captureCenterColor("wideGradient")
        assertEquals(185f / 255, color.red, .006f)
        assertEquals(230f / 255, color.green, .006f)
        assertEquals(195f / 255, color.blue, .006f)
        compose.onNodeWithTag("wideGradientInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("wideGradientInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        compose.runOnIdle { changed.value = true }
        compose.onNodeWithTag("wideGradientInput").assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        compose.onNodeWithTag("wideGradientInput").performTextInput("XX")
        compose.onNodeWithTag("wideGradientInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun precisePaletteColorsRenderThroughBackgroundBordersThemesAndNativeInput() {
        val changed = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            TWTheme(colors = mapOf("brand" to if (changed.value) Palette.olive500 else Palette.mauve500, "edge" to Palette.olive500)) {
                Column {
                    Box(Modifier.size(24.dp).testTag("paletteBox").bg(TW.ThemeColor("brand", Color.Transparent))
                        .border(TW.ThemeColor("edge", Color.Transparent), width = 4f))
                    BasicTextField(input, Modifier.width(200.dp).bg(TW.ThemeColor("brand", Color.Transparent))
                        .borderBS(Palette.blue500, 2f).testTag("paletteInput"))
                }
            }
        }
        val center = captureCenterColor("paletteBox")
        assertEquals(121f / 255, center.red, .005f); assertEquals(105f / 255, center.green, .005f); assertEquals(123f / 255, center.blue, .005f)
        val bounds = compose.onNodeWithTag("paletteBox").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        val edge = captureColorAt(Offset(bounds.left + density, bounds.top + 12 * density))
        assertEquals(124f / 255, edge.red, .005f); assertEquals(124f / 255, edge.green, .005f); assertEquals(103f / 255, edge.blue, .005f)
        compose.onNodeWithTag("paletteInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("paletteInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        compose.runOnIdle { changed.value = true }
        compose.onNodeWithTag("paletteInput").assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        compose.onNodeWithTag("paletteInput").performTextInput("XX")
        compose.onNodeWithTag("paletteInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun blockBordersKeepWidthsStylesThemesRTLAndNativeInput() {
        val rtl = mutableStateOf(false)
        val style = mutableStateOf(TW.LineStyle.Solid)
        val reference = mutableStateOf(false)
        val start = TW.ThemeColor("start", Color.Blue)
        val end = TW.ThemeColor("end", Color.Red)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                TWTheme(colors = mapOf("start" to Color.Red, "end" to Color.Blue)) {
                    // Match each native position independently: path-mask AA on SDK37 is position-sensitive.
                    val native = Modifier.drawWithCache {
                        val t = 6f * density; val b = 3f * density
                        fun contour(f: Float) = Path().apply { addRect(Rect(0f, t*f, size.width, size.height-b*f)) }
                        fun band(a: Float, z: Float) = Path().apply {
                            fillType = androidx.compose.ui.graphics.PathFillType.EvenOdd
                            addPath(contour(a)); addPath(contour(z))
                        }
                        val ring = band(0f, 1f)
                        val double = Path().apply {
                            fillType = androidx.compose.ui.graphics.PathFillType.EvenOdd
                            addPath(band(0f, 1f/3)); addPath(band(2f/3, 1f))
                        }
                        val center = contour(.5f)
                        val regions = listOf(Path().apply { addRect(Rect(0f,0f,size.width,t)) },
                            Path().apply { addRect(Rect(0f,size.height-b,size.width,size.height)) })
                        onDrawWithContent {
                            drawContent()
                            for (i in 0..1) clipPath(regions[i]) {
                                val color = if (i == 0) Color.Red else Color.Blue
                                val width = if (i == 0) t else b
                                when (style.value) {
                                    TW.LineStyle.None -> Unit
                                    TW.LineStyle.Solid -> drawPath(ring,color)
                                    TW.LineStyle.Double -> drawPath(double,color)
                                    TW.LineStyle.Dashed,TW.LineStyle.Dotted -> clipPath(ring) {
                                        val dotted = style.value == TW.LineStyle.Dotted
                                        drawPath(center,color,style = Stroke(width,cap = if(dotted) StrokeCap.Round else StrokeCap.Butt,
                                            pathEffect = PathEffect.dashPathEffect(if(dotted) floatArrayOf(0f,width*2) else floatArrayOf(width*3,width*3))))
                                    }
                                }
                            }
                        }
                    }
                    Column {
                        Box(Modifier.size(48.dp, 24.dp).testTag("blockBorder").bg(Color.White).then(if(reference.value) native else Modifier.borderBS(Color.Red,6f,style.value).borderBE(Color.Blue,3f,style.value)))
                        Box(Modifier.size(48.dp, 24.dp).testTag("physicalBorder").bg(Color.White).then(if(reference.value) native else Modifier.borderT(Color.Red,6f,style.value).borderB(Color.Blue,3f,style.value)))
                        Box(Modifier.size(48.dp, 24.dp).testTag("themedBlockBorder").bg(Color.White).then(if(reference.value) native else Modifier.borderBS(start,6f,style.value).borderBE(end,3f,style.value)))
                        BasicTextField(input, Modifier.width(200.dp).borderBS(start, 4f, style.value).borderBE(end, 2f, style.value).testTag("blockBorderInput"))
                    }
                }
            }
        }
        fun pixels(tag: String): IntArray {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    val width = bounds.width.roundToInt(); val height = bounds.height.roundToInt()
                    IntArray(width * height).also { bitmap.getPixels(it, 0, width, bounds.left.roundToInt(), bounds.top.roundToInt(), width, height) }
                } finally { bitmap.recycle() }
            }
        }
        compose.onNodeWithTag("blockBorderInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("blockBorderInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (direction in listOf(false, true)) for (line in TW.LineStyle.entries) {
            compose.runOnIdle { rtl.value = direction; style.value = line }
            val tags = listOf("blockBorder","physicalBorder","themedBlockBorder")
            val actual = tags.map(::pixels)
            compose.runOnIdle { reference.value = true }
            val expected = tags.map(::pixels)
            compose.runOnIdle { reference.value = false }
            for (i in tags.indices) org.junit.Assert.assertArrayEquals("${tags[i]} native-position rtl=$direction style=$line",expected[i],actual[i])
            if (line == TW.LineStyle.Solid) {
                val bounds = compose.onNodeWithTag("blockBorder").fetchSemanticsNode().boundsInWindow
                val density = compose.activity.resources.displayMetrics.density
                assertEquals(Color.Red, captureColorAt(Offset(bounds.left + 24 * density, bounds.top + 2 * density)))
                assertEquals(Color.Blue, captureColorAt(Offset(bounds.left + 24 * density, bounds.top + 22 * density)))
            }
            compose.onNodeWithTag("blockBorderInput").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("blockBorderInput").performTextInput("XX")
        compose.onNodeWithTag("blockBorderInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun blockAxisSpacingPreservesEdgesThemeUnitsNegativeMarginsAndNativeInput() {
        val rtl = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Column {
                    Box(Modifier.testTag("blockNumeric").mbe(2).mbs(-1).pbe(3).pbs(2)) {
                        Box(Modifier.size(12.dp, 8.dp).bg(Color.Red).testTag("blockNumericRed"))
                    }
                    TWTheme(lengths = mapOf("before" to if (rtl.value) 16f else 8f, "after" to 12f, "overlap" to 4f, "bottom" to 8f)) {
                        Box(Modifier.testTag("blockTheme").mbe(TW.ThemeLength("bottom", 1f))
                            .mbs(TW.ThemeLength("overlap", 1f), negative = true)
                            .pbe(TW.ThemeLength("after", 1f)).pbs(TW.ThemeLength("before", 1f))) {
                            Box(Modifier.size(12.dp, 8.dp).bg(Color.Red).testTag("blockThemeRed"))
                        }
                        BasicTextField(input, Modifier.mbe(1).mbs(TW.ThemeLength("overlap", 1f), negative = true)
                            .pbe(2).pbs(TW.ThemeLength("before", 1f)).width(200.dp).testTag("blockInput"))
                    }
                }
            }
        }
        compose.onNodeWithTag("blockInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("blockInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (direction in listOf(false, true)) {
            compose.runOnIdle { rtl.value = direction }
            val numeric = compose.onNodeWithTag("blockNumeric").getUnclippedBoundsInRoot()
            val numericRed = compose.onNodeWithTag("blockNumericRed").getUnclippedBoundsInRoot()
            assertEquals(12.dp, numeric.right - numeric.left); assertEquals(32.dp, numeric.bottom - numeric.top)
            assertEquals(4.dp, numericRed.top - numeric.top)
            val theme = compose.onNodeWithTag("blockTheme").getUnclippedBoundsInRoot()
            val themeRed = compose.onNodeWithTag("blockThemeRed").getUnclippedBoundsInRoot()
            assertEquals(12.dp, theme.right - theme.left)
            assertEquals(if (direction) 40.dp else 32.dp, theme.bottom - theme.top)
            assertEquals(if (direction) 12.dp else 4.dp, themeRed.top - theme.top)
            compose.onNodeWithTag("blockInput").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("blockInput").performTextInput("XX")
        compose.onNodeWithTag("blockInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun logicalSizingKeepsFlexBoundsThemesFractionsAndNativeInput() {
        val rtl = mutableStateOf(false)
        val wide = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Column {
                    androidx.compose.ui.layout.Layout(
                        content = {
                            Box(Modifier.inlineSize(20).blockSize(5).minInlineSize(15).maxInlineSize(16).minBlockSize(4).maxBlockSize(6).testTag("logicalRed"))
                            Box(Modifier.inlineSize(20).blockSize(5).minInlineSize(0).testTag("logicalBlue"))
                        }, modifier = Modifier.width(100.dp).height(20.dp).testTag("logicalFlexParent"), measurePolicy = TW.flexLayout(items = TW.Align.Start))
                    TWTheme(lengths = mapOf("inline" to 48f, "block" to 24f)) {
                        Box(Modifier.inlineSize(TW.ThemeLength("inline", 1f)).blockSize(TW.ThemeLength("block", 1f)).testTag("logicalTheme"))
                    }
                    Box(Modifier.width(200.dp).height(100.dp).testTag("logicalFractionParent")) {
                        Box(Modifier.inlineFraction(.5f).blockFraction(.5f).testTag("logicalFraction"))
                    }
                    BasicTextField(input, Modifier.inlineSize(if (wide.value) 40 else 30).blockSize(10)
                        .minInlineSize(20).maxInlineSize(60).minBlockSize(6).maxBlockSize(12).testTag("logicalInput"))
                }
            }
        }
        compose.onNodeWithTag("logicalInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("logicalInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (direction in listOf(false, true)) {
            compose.runOnIdle { rtl.value = direction; wide.value = direction }
            val red = compose.onNodeWithTag("logicalRed").getUnclippedBoundsInRoot()
            val blue = compose.onNodeWithTag("logicalBlue").getUnclippedBoundsInRoot()
            assertEquals(60.dp, red.right - red.left); assertEquals(40.dp, blue.right - blue.left)
            assertEquals(20.dp, red.bottom - red.top)
            assertEquals(if (direction) 40.dp else 0.dp, red.left - compose.onNodeWithTag("logicalFlexParent").getUnclippedBoundsInRoot().left)
            val theme = compose.onNodeWithTag("logicalTheme").getUnclippedBoundsInRoot()
            assertEquals(48.dp, theme.right - theme.left); assertEquals(24.dp, theme.bottom - theme.top)
            val fraction = compose.onNodeWithTag("logicalFraction").getUnclippedBoundsInRoot()
            val parent = compose.onNodeWithTag("logicalFractionParent").getUnclippedBoundsInRoot()
            assertEquals(100.dp, fraction.right - fraction.left); assertEquals(50.dp, fraction.bottom - fraction.top)
            assertEquals(if (direction) 100.dp else 0.dp, fraction.left - parent.left)
            compose.onNodeWithTag("logicalInput").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("logicalInput").performTextInput("XX")
        compose.onNodeWithTag("logicalInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun standardAnimationsPauseTheirPixelsResumeAndKeepNativeInput() {
        val kind = mutableStateOf(0)
        val paused = mutableStateOf(true)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            Box(Modifier.size(120.dp).bg(Color.White).testTag("standardPauseCanvas"), contentAlignment = androidx.compose.ui.Alignment.Center) {
                val animated = when (kind.value) {
                    0 -> Modifier.animateSpin(paused = paused.value)
                    1 -> Modifier.animatePulse(paused = paused.value)
                    2 -> Modifier.animatePing(paused = paused.value)
                    else -> Modifier.animateBounce(paused = paused.value)
                }
                Box(Modifier.size(60.dp, 30.dp).then(animated).bg(Color.Blue)) {
                    Box(Modifier.size(20.dp, 8.dp).bg(Color.Red))
                    BasicTextField(input, Modifier.width(40.dp).height(10.dp).align(androidx.compose.ui.Alignment.BottomCenter).testTag("standardPauseInput"),
                        cursorBrush = androidx.compose.ui.graphics.SolidColor(Color.Transparent))
                }
            }
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        fun pixels(): IntArray {
            val bounds = compose.onNodeWithTag("standardPauseCanvas").fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    val width = bounds.width.roundToInt(); val height = bounds.height.roundToInt()
                    IntArray(width * height).also { bitmap.getPixels(it, 0, width, bounds.left.roundToInt(), bounds.top.roundToInt(), width, height) }
                } finally { bitmap.recycle() }
            }
        }
        compose.onNodeWithTag("standardPauseInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("standardPauseInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (animation in 0..3) {
            compose.runOnIdle { kind.value = animation; paused.value = true }
            advance(48)
            val initial = pixels()
            advance(200)
            assertTrue("Initially paused $animation", initial.contentEquals(pixels()))
            compose.runOnIdle { paused.value = false }
            advance(48); advance(160)
            compose.runOnIdle { paused.value = true }
            advance(48)
            val held = pixels()
            assertTrue("Started $animation", !initial.contentEquals(held))
            advance(400)
            assertTrue("Held $animation", held.contentEquals(pixels()))
            compose.runOnIdle { paused.value = false }
            advance(48); advance(160)
            assertTrue("Resumed $animation", !held.contentEquals(pixels()))
            compose.onNodeWithTag("standardPauseInput").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("standardPauseInput").performTextInput("XX")
        compose.onNodeWithTag("standardPauseInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun spinRotatesNativeContentRepeatsAndStopsForReducedMotion() {
        val enabled = mutableStateOf(true)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            Box(Modifier.size(20).bg(Color.White).testTag("spinCanvas"), contentAlignment = androidx.compose.ui.Alignment.Center) {
                Box(Modifier.size(10).animateSpin(enabled.value)) {
                    BasicTextField(input, Modifier.w(5).h(3).align(androidx.compose.ui.Alignment.Center).testTag("spinInput"))
                    Box(Modifier.w(3).h(1).bg(Color.Red).align(androidx.compose.ui.Alignment.TopCenter))
                }
            }
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag("spinCanvas").fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        compose.onNodeWithTag("spinInput").performTextInput("Kept")
        compose.onNodeWithTag("spinInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        advance(48)
        assertEquals(Color.Red, at(40, 22))
        advance(240)
        assertEquals(Color.Red, at(58, 40))
        advance(256)
        assertEquals(Color.Red, at(40, 58))
        advance(496)
        assertEquals(Color.Red, at(40, 22))
        compose.onNodeWithTag("spinInput").assertIsFocused().assertTextEquals("Kept")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        compose.runOnIdle { motionScale.value = 0f }
        advance(32)
        assertEquals(Color.Red, at(40, 22))
        assertEquals(Color.White, at(58, 40))
        compose.runOnIdle { motionScale.value = 1f; enabled.value = false }
        advance(256)
        assertEquals(Color.Red, at(40, 22))
        assertEquals(Color.White, at(58, 40))
        compose.onNodeWithTag("spinInput").assertIsFocused().performTextInput("XX")
        compose.onNodeWithTag("spinInput").assertTextEquals("KXXt")
    }

    @Test fun pulseFadesTheWholeNativeGroupRepeatsAndKeepsOverflowAndInput() {
        val enabled = mutableStateOf(true)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            Box(Modifier.size(20).bg(Color.White).testTag("pulseCanvas"), contentAlignment = androidx.compose.ui.Alignment.Center) {
                Box(Modifier.size(10).animatePulse(enabled.value).bg(Color.Blue)) {
                    Box(Modifier.absoluteOffset(30.dp, 10.dp).size(5).bg(Color.Red))
                    BasicTextField(input, Modifier.w(4).h(2).align(androidx.compose.ui.Alignment.BottomCenter).testTag("pulseInput"))
                }
            }
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag("pulseCanvas").fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        fun assertOpacity(alpha: Float) {
            val blue = at(30, 30)
            assertEquals(1 - alpha, blue.red, .02f)
            assertEquals(1 - alpha, blue.green, .02f)
            assertEquals(1f, blue.blue, .02f)
            for (x in listOf(55, 65)) {
                val red = at(x, 40)
                assertEquals(1f, red.red, .02f)
                assertEquals(1 - alpha, red.green, .02f)
                assertEquals(1 - alpha, red.blue, .02f)
            }
        }
        compose.onNodeWithTag("pulseInput").performTextInput("Kept")
        compose.onNodeWithTag("pulseInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        advance(48)
        assertOpacity(1f)
        advance(240)
        assertOpacity(.9323464f)
        advance(752)
        assertOpacity(.5f)
        advance(976)
        assertOpacity(1f)
        compose.onNodeWithTag("pulseInput").assertIsFocused().assertTextEquals("Kept")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection); motionScale.value = 0f }
        advance(32)
        assertOpacity(1f)
        compose.runOnIdle { motionScale.value = 1f; enabled.value = false }
        advance(512)
        assertOpacity(1f)
        compose.onNodeWithTag("pulseInput").assertIsFocused().performTextInput("XX")
        compose.onNodeWithTag("pulseInput").assertTextEquals("KXXt")
    }

    @Test fun pulseUsesTheNativeTwoSecondKeyframeTimeline() {
        val animation = androidx.compose.animation.core.TargetBasedAnimation(TW.keyframes(1f, pulseFrames), Float.VectorConverter, 1f, 1f)
        for ((milliseconds, expected) in listOf(0 to 1f, 250 to .9323464f, 500 to .75f,
            1000 to .5f, 1500 to .75f, 2000 to 1f)) {
            assertEquals(expected, animation.getValueFromNanos(milliseconds * 1_000_000L), .001f)
        }
    }

    @Test fun pingScalesFadesRepeatsAndKeepsNativeInput() {
        val enabled = mutableStateOf(true)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            Box(Modifier.size(20).bg(Color.White).testTag("pingCanvas"), contentAlignment = androidx.compose.ui.Alignment.Center) {
                Box(Modifier.size(5).animatePing(enabled.value).bg(Color.Blue)) {
                    Box(Modifier.w(2.5).h(5).align(androidx.compose.ui.Alignment.CenterEnd).bg(Color.Red))
                    BasicTextField(input, Modifier.w(4).h(1).align(androidx.compose.ui.Alignment.BottomCenter).testTag("pingInput"))
                }
            }
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag("pingCanvas").fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        compose.onNodeWithTag("pingInput").performTextInput("Kept")
        compose.onNodeWithTag("pingInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        advance(48)
        advance(352)
        for (x in listOf(44, 56)) {
            val red = at(x, 40)
            assertEquals(1f, red.red, .03f)
            assertEquals(.839245f, red.green, .03f)
            assertEquals(.839245f, red.blue, .03f)
        }
        val blue = at(24, 40)
        assertEquals(.839245f, blue.red, .03f)
        assertEquals(.839245f, blue.green, .03f)
        assertEquals(1f, blue.blue, .03f)
        advance(416)
        assertEquals(Color.White, at(44, 40))
        assertEquals(Color.White, at(56, 40))
        advance(400)
        org.junit.Assert.assertTrue(at(44, 40).green < .9f)
        compose.onNodeWithTag("pingInput").assertIsFocused().assertTextEquals("Kept")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection); motionScale.value = 0f }
        advance(32)
        assertEquals(Color.Red, at(44, 40))
        assertEquals(Color.White, at(56, 40))
        compose.runOnIdle { motionScale.value = 1f; enabled.value = false }
        advance(400)
        assertEquals(Color.Red, at(44, 40))
        assertEquals(Color.White, at(56, 40))
        compose.onNodeWithTag("pingInput").assertIsFocused().performTextInput("XX")
        compose.onNodeWithTag("pingInput").assertTextEquals("KXXt")
    }

    @Test fun pingReachesItsFinalFrameAtThreeQuartersOfTheNativeTimeline() {
        val animation = androidx.compose.animation.core.TargetBasedAnimation(TW.keyframes(0f, pingFrames), Float.VectorConverter, 0f, 1f)
        for ((milliseconds, expected) in listOf(0 to 0f, 375 to .839245f, 750 to 1f, 900 to 1f, 1000 to 1f)) {
            assertEquals(expected, animation.getValueFromNanos(milliseconds * 1_000_000L), .001f)
        }
    }

    @Test fun bounceUsesItsOwnHeightRepeatsAndKeepsNativeInput() {
        val enabled = mutableStateOf(true)
        val large = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            Box(Modifier.w(20).h(30).bg(Color.White).testTag("bounceCanvas"), contentAlignment = androidx.compose.ui.Alignment.Center) {
                Box(Modifier.w(5).h(if (large.value) 20 else 10).animateBounce(enabled.value).bg(Color.Red)) {
                    BasicTextField(input, Modifier.w(4).h(1).align(androidx.compose.ui.Alignment.Center).testTag("bounceInput"))
                }
            }
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(y: Int): Color {
            val bounds = compose.onNodeWithTag("bounceCanvas").fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + 32 * density, bounds.top + y * density))
        }
        compose.onNodeWithTag("bounceInput").performTextInput("Kept")
        compose.onNodeWithTag("bounceInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        advance(48)
        assertEquals(Color.Red, at(32))
        assertEquals(Color.White, at(75))
        advance(496)
        assertEquals(Color.White, at(32))
        assertEquals(Color.Red, at(75))
        advance(496)
        assertEquals(Color.Red, at(32))
        assertEquals(Color.White, at(75))
        compose.runOnIdle { large.value = true }
        advance(16)
        assertEquals(Color.Red, at(5))
        assertEquals(Color.White, at(95))
        compose.onNodeWithTag("bounceInput").assertIsFocused().assertTextEquals("Kept")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection); motionScale.value = 0f }
        advance(32)
        assertEquals(Color.White, at(5))
        assertEquals(Color.Red, at(95))
        compose.runOnIdle { motionScale.value = 1f; enabled.value = false }
        advance(400)
        assertEquals(Color.White, at(5))
        assertEquals(Color.Red, at(95))
        compose.onNodeWithTag("bounceInput").assertIsFocused().performTextInput("XX")
        compose.onNodeWithTag("bounceInput").assertTextEquals("KXXt")
    }

    @Test fun bounceUsesTwoDistinctNativeTimingCurves() {
        val animation = androidx.compose.animation.core.TargetBasedAnimation(TW.keyframes(0f, bounceFrames), Float.VectorConverter, -.25f, -.25f)
        for ((milliseconds, expected) in listOf(0 to -.25f, 250 to -.20981125f, 500 to 0f,
            750 to -.20981125f, 1000 to -.25f)) {
            assertEquals(expected, animation.getValueFromNanos(milliseconds * 1_000_000L), .001f)
        }
    }

    @Test fun nestedEnvironmentVariantsCanRunNativeAnimationsWithoutReplacingInput() {
        val dark = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val wide = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.mainClock.autoAdvance = false
        compose.setContent {
            input = rememberTextFieldState()
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                TWPreflight(dark = dark.value) {
                    Box(Modifier.w(20).h(30).bg(Color.White).testTag("nestedCanvas"), contentAlignment = androidx.compose.ui.Alignment.Center) {
                        Box(Modifier.w(5).h(10).dark {
                            rtl { motionSafe { at(TW.Breakpoint.Md, if (wide.value) 800f else 400f) { animateBounce() } } }
                        }.bg(Color.Red)) {
                            BasicTextField(input, Modifier.w(4).h(1).align(androidx.compose.ui.Alignment.Center).testTag("nestedInput"))
                        }
                    }
                }
            }
        }
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(y: Int): Color {
            val bounds = compose.onNodeWithTag("nestedCanvas").fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + 32 * density, bounds.top + y * density))
        }
        fun assertInputKept() {
            compose.onNodeWithTag("nestedInput").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("nestedInput").performTextInput("Kept")
        compose.onNodeWithTag("nestedInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        advance(48)
        assertEquals(Color.White, at(32))
        compose.runOnIdle { dark.value = true; rtl.value = true; wide.value = true }
        advance(48)
        assertEquals(Color.Red, at(32))
        assertInputKept()
        advance(496)
        assertEquals(Color.White, at(32))
        assertEquals(Color.Red, at(75))
        compose.runOnIdle { wide.value = false }
        advance(32)
        assertEquals(Color.White, at(32))
        assertInputKept()
        compose.runOnIdle { wide.value = true; motionScale.value = 0f }
        advance(48)
        assertEquals(Color.White, at(32))
        assertInputKept()
        compose.runOnIdle { motionScale.value = 1f }
        advance(48)
        assertEquals(Color.Red, at(32))
        assertInputKept()
        compose.runOnIdle { rtl.value = false }
        advance(32)
        assertEquals(Color.White, at(32))
        assertInputKept()
        compose.runOnIdle { rtl.value = true; dark.value = false }
        advance(32)
        assertEquals(Color.White, at(32))
        assertInputKept()
        compose.onNodeWithTag("nestedInput").performTextInput("XX")
        compose.onNodeWithTag("nestedInput").assertTextEquals("KXXt")
    }

    @Test fun interactionVariantsCanNestEnvironmentDependentCallbacks() {
        val source = MutableInteractionSource()
        lateinit var focusManager: androidx.compose.ui.focus.FocusManager
        compose.setContent {
            focusManager = androidx.compose.ui.platform.LocalFocusManager.current
            TWPreflight(dark = true) {
                Column {
                    BasicTextField(rememberTextFieldState(), Modifier.w(40).testTag("stateInput"), interactionSource = source)
                    Box(Modifier.size(5).bg(Color.Blue).focus(source) { dark { bg(Color.Red) } }.testTag("focusStyle"))
                    Box(Modifier.size(5).bg(Color.Blue).hover(source) { motionSafe { bg(Color.Red) } }.testTag("hoverStyle"))
                }
            }
        }
        assertEquals(Color.Blue, captureCenterColor("focusStyle"))
        assertEquals(Color.Blue, captureCenterColor("hoverStyle"))
        compose.onNodeWithTag("stateInput").performTextInput("Kept")
        compose.onNodeWithTag("stateInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        assertEquals(Color.Red, captureCenterColor("focusStyle"))
        val enter = androidx.compose.foundation.interaction.HoverInteraction.Enter()
        compose.runOnIdle { org.junit.Assert.assertTrue(source.tryEmit(enter)) }
        assertEquals(Color.Red, captureCenterColor("hoverStyle"))
        compose.runOnIdle { motionScale.value = 0f }
        assertEquals(Color.Blue, captureCenterColor("hoverStyle"))
        compose.runOnIdle { motionScale.value = 1f }
        assertEquals(Color.Red, captureCenterColor("hoverStyle"))
        compose.runOnIdle { org.junit.Assert.assertTrue(source.tryEmit(androidx.compose.foundation.interaction.HoverInteraction.Exit(enter))) }
        assertEquals(Color.Blue, captureCenterColor("hoverStyle"))
        compose.onNodeWithTag("stateInput").assertIsFocused().performTextInput("XX")
        compose.onNodeWithTag("stateInput").assertTextEquals("KXXt")
        compose.runOnIdle { focusManager.clearFocus() }
        assertEquals(Color.Blue, captureCenterColor("focusStyle"))
    }

    @OptIn(androidx.compose.foundation.layout.ExperimentalFlexBoxApi::class)
    @Test fun childSpaceUsesSignedMarginsInReverseRTLAndThemeUpdates() {
        val rtl = mutableStateOf(false)
        val reverse = mutableStateOf(false)
        val negative = mutableStateOf(false)
        val themed = mutableStateOf(false)
        val points = mutableStateOf(4f)
        val token = TW.ThemeLength("gutter", 4f)
        compose.setContent {
            TWTheme(lengths = mapOf("gutter" to points.value)) {
                CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                    Column {
                        androidx.compose.foundation.layout.FlexBox(Modifier.width(100.dp).height(20.dp),
                            config = TW.flex(direction = if (reverse.value) TW.FlexDirection.RowReverse else TW.FlexDirection.Row, items = TW.Align.Start)) {
                            repeat(3) { index ->
                                val effect = if (themed.value) Modifier.spaceX(token, index, 3, reverse.value, negative.value)
                                    else Modifier.spaceX(points.value / 4 * if (negative.value) -1 else 1, index, 3, reverse.value)
                                Box(effect.width(20.dp).height(20.dp).testTag("spaceX$index"))
                            }
                        }
                        androidx.compose.foundation.layout.FlexBox(Modifier.width(20.dp).height(100.dp),
                            config = TW.flex(direction = if (reverse.value) TW.FlexDirection.ColumnReverse else TW.FlexDirection.Column, items = TW.Align.Start)) {
                            repeat(3) { index ->
                                val effect = if (themed.value) Modifier.spaceY(token, index, 3, reverse.value, negative.value)
                                    else Modifier.spaceY(points.value / 4 * if (negative.value) -1 else 1, index, 3, reverse.value)
                                Box(effect.width(20.dp).height(20.dp).testTag("spaceY$index"))
                            }
                        }
                        Box(Modifier.spaceX(token, 0, 1).spaceY(token, 0, 1).width(20.dp).height(20.dp).testTag("spaceOnly"))
                    }
                }
            }
        }
        for (rightToLeft in listOf(false, true)) for (reversed in listOf(false, true))
            for (shrink in listOf(false, true)) for (useTheme in listOf(false, true)) for (value in listOf(4f, 8f)) {
                compose.runOnIdle { rtl.value = rightToLeft; reverse.value = reversed; negative.value = shrink; themed.value = useTheme; points.value = value }
                val horizontal = (0..2).map { compose.onNodeWithTag("spaceX$it").getUnclippedBoundsInRoot() }.sortedBy { it.left }
                val vertical = (0..2).map { compose.onNodeWithTag("spaceY$it").getUnclippedBoundsInRoot() }.sortedBy { it.top }
                val gap = (if (shrink) -value else value).dp
                assertEquals(gap, horizontal[1].left - horizontal[0].right)
                assertEquals(gap, horizontal[2].left - horizontal[1].right)
                assertEquals(gap, vertical[1].top - vertical[0].bottom)
                assertEquals(gap, vertical[2].top - vertical[1].bottom)
                assertEquals(60.dp + gap * 2, horizontal.last().right - horizontal.first().left)
                assertEquals(60.dp + gap * 2, vertical.last().bottom - vertical.first().top)
                compose.onNodeWithTag("spaceOnly").assertWidthIsEqualTo(20.dp).assertHeightIsEqualTo(20.dp)
            }
    }

    @Test fun gridAutoMarginsAbsorbFreeSpaceBeforeAlignmentAndHandleOverflow() {
        data class Case(val edges: Set<TW.Edge>, val ltr: Int, val rtl: Int, val y: Int)
        val cases = listOf(
            Case(emptySet(), 60, 0, 40), Case(setOf(TW.Edge.Start), 60, 0, 40),
            Case(setOf(TW.Edge.End), 0, 60, 40), Case(setOf(TW.Edge.Left), 60, 60, 40),
            Case(setOf(TW.Edge.Right), 0, 0, 40), Case(setOf(TW.Edge.Start, TW.Edge.End), 30, 30, 40),
            Case(setOf(TW.Edge.Bottom), 60, 0, 0), Case(setOf(TW.Edge.Top, TW.Edge.Bottom), 60, 0, 20),
            Case(setOf(TW.Edge.Left, TW.Edge.Start), 60, 30, 40),
            Case(setOf(TW.Edge.Left, TW.Edge.Right, TW.Edge.Top, TW.Edge.Bottom), 30, 30, 20))
        val rtl = mutableStateOf(false)
        val mode = mutableStateOf(0)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Column {
                    androidx.compose.ui.layout.Layout(modifier = Modifier.width(80.dp).height(60.dp).testTag("autoMarginGrid"),
                        measurePolicy = TW.grid(listOf(TW.GridTrack.Points(80f)), listOf(TW.GridTrack.Points(60f))),
                        content = { Box(Modifier.width(20.dp).height(20.dp).gridItem(alignment = androidx.compose.ui.Alignment.BottomEnd,
                            autoMargins = setOf(TW.Edge.Start, TW.Edge.End)).autoMargins(cases[mode.value].edges).testTag("autoMarginChild")) })
                    androidx.compose.ui.layout.Layout(modifier = Modifier.width(88.dp).height(20.dp).testTag("autoMarginSpanGrid"),
                        measurePolicy = TW.grid(List(2) { TW.GridTrack.Points(40f) }, listOf(TW.GridTrack.Points(20f)), gap = 2),
                        content = { Box(Modifier.width(20.dp).height(20.dp).autoMargins(setOf(TW.Edge.Start, TW.Edge.End)).gridItem(columnSpan = 2).testTag("autoMarginSpan")) })
                    androidx.compose.ui.layout.Layout(modifier = Modifier.p(2.5).width(10.dp).height(10.dp).testTag("autoMarginOverflowGrid"),
                        measurePolicy = TW.grid(listOf(TW.GridTrack.Points(10f)), listOf(TW.GridTrack.Points(10f))),
                        content = { Box(Modifier.requiredSize(20.dp).gridItem(alignment = androidx.compose.ui.Alignment.Center,
                            autoMargins = setOf(TW.Edge.Start, TW.Edge.End, TW.Edge.Top, TW.Edge.Bottom)).testTag("autoMarginOverflow")) })
                }
            }
        }
        for (rightToLeft in listOf(false, true)) for ((index, case) in cases.withIndex()) {
            compose.runOnIdle { rtl.value = rightToLeft; mode.value = index }
            val grid = compose.onNodeWithTag("autoMarginGrid").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("autoMarginChild").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) case.rtl else case.ltr).dp, child.left - grid.left)
            assertEquals(case.y.dp, child.top - grid.top)
            val spanGrid = compose.onNodeWithTag("autoMarginSpanGrid").getUnclippedBoundsInRoot()
            val span = compose.onNodeWithTag("autoMarginSpan").getUnclippedBoundsInRoot()
            assertEquals(34.dp, span.left - spanGrid.left)
            val overflowGrid = compose.onNodeWithTag("autoMarginOverflowGrid").getUnclippedBoundsInRoot()
            val overflow = compose.onNodeWithTag("autoMarginOverflow").getUnclippedBoundsInRoot()
            assertEquals((-5).dp, overflow.left - overflowGrid.left)
            assertEquals((-5).dp, overflow.top - overflowGrid.top)
        }
    }

    @Test fun dividersUseLogicalEdgesExcludeLastAndUpdateThemeAndStyle() {
        val rtl = mutableStateOf(false)
        val reverse = mutableStateOf(false)
        val style = mutableStateOf(TW.LineStyle.Solid)
        val color = mutableStateOf(Color.Red)
        val token = TW.ThemeColor("divider", Color.Black).opacityPercent(50f)
        compose.setContent {
            TWTheme(colors = mapOf("divider" to color.value)) {
                CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                    Column {
                        Row {
                            repeat(3) { index ->
                                Box(Modifier.width(20.dp).height(20.dp).testTag("divideX$index").bg(Color.White)
                                    .divideX(token, index, 3, width = 4f, reverse = reverse.value, style = style.value))
                            }
                        }
                        Column {
                            repeat(3) { index ->
                                Box(Modifier.width(20.dp).height(20.dp).testTag("divideY$index").bg(Color.White)
                                    .divideY(token, index, 3, width = 4f, reverse = reverse.value, style = style.value))
                            }
                        }
                        Box(Modifier.width(20.dp).height(20.dp).testTag("divideOnly").bg(Color.White)
                            .divideX(token, 0, 1, width = 4f))
                    }
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(tag: String, x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        for (rightToLeft in listOf(false, true)) for (reversed in listOf(false, true)) for (line in listOf(TW.LineStyle.Solid, TW.LineStyle.None)) {
            compose.runOnIdle {
                rtl.value = rightToLeft; reverse.value = reversed; style.value = line
                color.value = if (reversed) Color.Blue else Color.Red
            }
            repeat(3) { index ->
                val left = reversed != rightToLeft
                for (actual in listOf(at("divideX$index", if (left) 1 else 18, 10),
                    at("divideY$index", 10, if (reversed) 1 else 18))) {
                    val active = index < 2 && line == TW.LineStyle.Solid
                    val expected = if (active) Color((color.value.red + 1) / 2, (color.value.green + 1) / 2, (color.value.blue + 1) / 2) else Color.White
                    assertEquals(expected.red, actual.red, .01f)
                    assertEquals(expected.green, actual.green, .01f)
                    assertEquals(expected.blue, actual.blue, .01f)
                }
            }
            assertEquals(Color.White, at("divideOnly", 18, 10))
        }
    }

    @Test fun relativeInsetsKeepNativeFlowBoundsAndClicksInBothDirections() {
        val rtl = mutableStateOf(false)
        val logical = mutableStateOf(false)
        var clicks = 0
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Row {
                    Box(Modifier.width(40.dp).height(40.dp)
                        .relativeInset(top = -1, right = 6, bottom = 4, left = 3,
                            start = if (logical.value) 3 else null, end = if (logical.value) 6 else null)
                        .bg(Color.Red).testTag("relativeFirst").clickable { clicks++ })
                    Box(Modifier.width(40.dp).height(40.dp).bg(Color.Blue).testTag("relativeSecond"))
                }
            }
        }
        compose.onNodeWithTag("relativeFirst").performTouchInput { click(center) }
        compose.runOnIdle { assertEquals(1, clicks) }
        for (rightToLeft in listOf(false, true)) for (useLogical in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft; logical.value = useLogical }
            val first = compose.onNodeWithTag("relativeFirst").getUnclippedBoundsInRoot()
            val second = compose.onNodeWithTag("relativeSecond").getUnclippedBoundsInRoot()
            val offset = if (rightToLeft) (if (useLogical) -12 else -24) else 12
            val original = if (rightToLeft) second.right else second.left - 40.dp
            assertEquals(original + offset.dp, first.left)
            assertEquals(second.top - 4.dp, first.top)
            compose.onNodeWithTag("relativeFirst").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
        }
    }

    @Test fun gradientInterpolationSelectsSRGBAndLinearRGBAndKeepsAlpha() {
        val mode = mutableStateOf(TW.GradientInterpolation.Oklab)
        val stops = listOf(-.5f to Color.Black, 1.5f to Color.White)
        val maskStops = listOf(0f to Color.Black, 1f to Color.Transparent)
        compose.setContent {
            Column {
                repeat(3) { index ->
                    val effect = when (index) {
                        0 -> Modifier.bgLinear(stops, 90, mode.value)
                        1 -> Modifier.bgRadial(stops, Offset.Zero, TW.RadialShape.Circle, mode.value)
                        else -> Modifier.bgConic(stops, interpolation = mode.value)
                    }
                    Box(Modifier.width(80.dp).height(80.dp).then(effect).testTag("interpolation$index"))
                }
                repeat(3) { index ->
                    val effect = when (index) {
                        0 -> Modifier.maskLinear(maskStops, 90, mode.value)
                        1 -> Modifier.maskRadial(maskStops, Offset.Zero, TW.RadialShape.Circle, mode.value)
                        else -> Modifier.maskConic(maskStops, interpolation = mode.value)
                    }
                    Box(Modifier.width(80.dp).height(40.dp).bg(Color.White).testTag("interpolationMask$index")) {
                        Box(Modifier.width(80.dp).height(40.dp).then(effect).bg(Color.Red))
                    }
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        for ((value, expected) in listOf(TW.GradientInterpolation.Oklab to 99, TW.GradientInterpolation.Srgb to 128, TW.GradientInterpolation.LinearRgb to 188)) {
            compose.runOnIdle { mode.value = value }
            repeat(3) { index ->
                val bounds = compose.onNodeWithTag("interpolation$index").fetchSemanticsNode().boundsInWindow
                val color = captureColorAt(Offset(bounds.left + 40 * density, bounds.top + (if (index == 2) 70 else 40) * density))
                assertEquals(expected / 255f, color.red, .02f)
            }
            repeat(3) { index ->
                val bounds = compose.onNodeWithTag("interpolationMask$index").fetchSemanticsNode().boundsInWindow
                val mask = captureColorAt(Offset(bounds.left + 40 * density, bounds.top + (if (index == 2) 35 else 20) * density))
                assertEquals(.5f, mask.green, .02f)
            }
        }
    }

    @Test fun radialAndConicGradientsAndMasksUseOutsideStops() {
        val stops = listOf(-1f to Color.Black, 1f to Color.White)
        val maskStops = listOf(-1f to Color.Black, 1f to Color.Transparent)
        compose.setContent {
            Column {
                Box(Modifier.width(80.dp).height(80.dp).bgRadial(stops, Offset.Zero, TW.RadialShape.Circle).testTag("outsideRadial"))
                Box(Modifier.width(80.dp).height(80.dp).bgConic(stops).testTag("outsideConic"))
                Box(Modifier.width(80.dp).height(80.dp).bg(Color.White).testTag("outsideRadialMask")) {
                    Box(Modifier.width(80.dp).height(80.dp).maskRadial(maskStops, Offset.Zero, TW.RadialShape.Circle).bg(Color.Red))
                }
                Box(Modifier.width(80.dp).height(80.dp).bg(Color.White).testTag("outsideConicMask")) {
                    Box(Modifier.width(80.dp).height(80.dp).maskConic(maskStops).bg(Color.Red))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(tag: String, y: Int): Color {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + 40 * density, bounds.top + y * density))
        }
        assertEquals(174 / 255f, at("outsideRadial", 40).red, .02f)
        assertEquals(174 / 255f, at("outsideConic", 70).red, .02f)
        assertEquals(.75f, at("outsideRadialMask", 40).green, .02f)
        assertEquals(.75f, at("outsideConicMask", 70).green, .02f)
    }

    @Test fun allGradientShapesUsePremultipliedOklabColors() {
        val stops = listOf(0f to Color.Red, 1f to Color.Blue)
        compose.setContent {
            Column {
                Box(Modifier.width(80.dp).height(80.dp).bgLinear(stops, 90).testTag("labLinear"))
                Box(Modifier.width(80.dp).height(80.dp).bgRadial(stops, Offset.Zero, TW.RadialShape.Circle).testTag("labRadial"))
                Box(Modifier.width(80.dp).height(80.dp).bgConic(stops).testTag("labConic"))
                Box(Modifier.width(80.dp).height(20.dp).bg(Color.White)
                    .bgLinear(listOf(0f to Color.Red.copy(alpha = 0f), 1f to Color.Blue), 90).testTag("labTransparent"))
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(tag: String, x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        for (color in listOf(at("labLinear", 40, 40), at("labRadial", 40, 40), at("labConic", 40, 70))) {
            assertEquals(140 / 255f, color.red, .02f)
            assertEquals(83 / 255f, color.green, .02f)
            assertEquals(162 / 255f, color.blue, .02f)
        }
        val transparent = at("labTransparent", 40, 10)
        assertEquals(.5f, transparent.red, .02f)
        assertEquals(.5f, transparent.green, .02f)
        assertEquals(1f, transparent.blue, .01f)
    }

    @Test fun linearGradientsAndMasksUseStopsOutsideTheBox() {
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Column {
                    Box(Modifier.width(80.dp).height(20.dp).bgLinear(listOf(-1f to Color.Black, 1f to Color.White), 90).testTag("outsideGradient"))
                    Box(Modifier.width(80.dp).height(20.dp).bgLinear(listOf(0f to Color.Black, 2f to Color.White), 90).testTag("beyondGradient"))
                    Box(Modifier.width(80.dp).height(20.dp).bgLinear(listOf(-2f to Color.Black, -1f to Color.White), 90).testTag("beforeGradient"))
                    Box(Modifier.width(80.dp).height(20.dp).bgLinear(listOf(2f to Color.Black, 1f to Color.White), 90).testTag("afterGradient"))
                    Box(Modifier.width(80.dp).height(20.dp).bg(Color.White).testTag("outsideMaskHost")) {
                        Box(Modifier.width(80.dp).height(20.dp).maskLinear(listOf(-1f to Color.Black, 1f to Color.Transparent), 90).bg(Color.Red))
                    }
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(tag: String, x: Int): Color {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + 10 * density))
        }
        for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft }
            assertEquals(99 / 255f, at("outsideGradient", 0).red, .02f)
            assertEquals(174 / 255f, at("outsideGradient", 40).red, .02f)
            assertEquals(34 / 255f, at("beyondGradient", 40).red, .02f)
            assertEquals(Color.White, at("beforeGradient", 40))
            assertEquals(Color.Black, at("afterGradient", 40))
            assertEquals(.5f, at("outsideMaskHost", 0).green, .02f)
            assertEquals(.75f, at("outsideMaskHost", 40).green, .02f)
        }
    }

    @Test fun imageAndBackgroundPositionsSupportPhysicalPointOffsets() {
        val rtl = mutableStateOf(false)
        val offset = mutableStateOf(8)
        val scale = mutableStateOf(1f)
        val repetition = mutableStateOf(TW.BackgroundAxisRepeat.NoRepeat)
        val image = stripeBitmap()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides androidx.compose.ui.unit.Density(scale.value),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val position = TW.objectPosition(offsetX = offset.value, offsetY = 4)
                Column {
                    Image(image, "Positioned stripes", Modifier.size(40.dp).bg(Color.White).testTag("offsetImage"),
                        contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, alignment = position)
                    Box(Modifier.size(40.dp).bg(Color.White).bgImage(image,
                        TW.BackgroundSize.Points(40f, 40f), position,
                        repeatX = repetition.value, repeatY = TW.BackgroundAxisRepeat.Space,
                        filterQuality = androidx.compose.ui.graphics.FilterQuality.None).testTag("offsetBackground"))
                }
            }
        }
        for (density in listOf(1f, 2f)) for (rightToLeft in listOf(false, true))
            for (amount in listOf(-8, 8)) for (repeat in listOf(TW.BackgroundAxisRepeat.NoRepeat,
                TW.BackgroundAxisRepeat.Repeat, TW.BackgroundAxisRepeat.Space)) {
            compose.runOnIdle { scale.value = density; rtl.value = rightToLeft; offset.value = amount; repetition.value = repeat }
            for (tag in listOf("offsetImage", "offsetBackground")) {
                val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
                assertEquals(if (amount > 0) Color.Red else Color.Blue,
                    captureColorAt(Offset(bounds.left + 15 * density, bounds.top + 15 * density)))
                assertEquals(Color.White, captureColorAt(Offset(bounds.left + 15 * density, bounds.top + density)))
            }
        }
    }

    @Test fun backgroundAxesMixSpaceRoundAndAutoAspectRatio() {
        val rtl = mutableStateOf(false)
        val image = stripeBitmap()
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Column {
                    Box(Modifier.size(10).bg(Color.White).bgImage(image, TW.BackgroundSize.Points(16f, 16f),
                        repeatX = TW.BackgroundAxisRepeat.Space, repeatY = TW.BackgroundAxisRepeat.Round,
                        filterQuality = androidx.compose.ui.graphics.FilterQuality.None).testTag("mixedRepeat0"))
                    Box(Modifier.size(10).bg(Color.White).bgImage(image, TW.BackgroundSize.Points(16f, 16f),
                        repeatX = TW.BackgroundAxisRepeat.Round, repeatY = TW.BackgroundAxisRepeat.Space,
                        filterQuality = androidx.compose.ui.graphics.FilterQuality.None).testTag("mixedRepeat1"))
                    Box(Modifier.size(10).bg(Color.White).bgImage(image, TW.BackgroundSize.Points(width = 16f),
                        repeatX = TW.BackgroundAxisRepeat.Round, repeatY = TW.BackgroundAxisRepeat.NoRepeat,
                        filterQuality = androidx.compose.ui.graphics.FilterQuality.None).testTag("mixedRepeat2"))
                    Box(Modifier.size(10).bg(Color.White).bgImage(image, TW.BackgroundSize.Points(height = 16f),
                        repeatX = TW.BackgroundAxisRepeat.NoRepeat, repeatY = TW.BackgroundAxisRepeat.Round,
                        filterQuality = androidx.compose.ui.graphics.FilterQuality.None).testTag("mixedRepeat3"))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(index: Int, x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag("mixedRepeat$index").fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft }
            assertEquals(Color.White, at(0, 18, 18)); assertEquals(Color.Red, at(0, 1, 18))
            assertEquals(Color.White, at(1, 18, 18)); assertEquals(Color.Red, at(1, 1, 25))
            assertEquals(Color.Red, at(2, 1, 5)); assertEquals(Color.White, at(2, 1, 8))
            assertEquals(Color.Yellow, at(3, 25, 1)); assertEquals(Color.White, at(3, 29, 1))
        }
    }

    @Test fun backgroundImagesTilePositionAndResizeWithoutChangingNativeActions() {
        val image = stripeBitmap()
        val size = mutableStateOf<TW.BackgroundSize>(TW.BackgroundSize.Auto)
        val position = mutableStateOf(ObjectPosition.TopLeft)
        val repetition = mutableStateOf(TW.BackgroundRepeat.Repeat)
        val rtl = mutableStateOf(false)
        var clicks = 0
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.size(10).bg(Color.White).bgImage(image, size.value, position.value, repetition.value)
                    .testTag("backgroundImage").clickable { clicks++ })
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag("backgroundImage").fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        for (rightToLeft in listOf(false, true)) for (repeat in listOf(TW.BackgroundRepeat.Repeat, TW.BackgroundRepeat.RepeatX, TW.BackgroundRepeat.RepeatY, TW.BackgroundRepeat.NoRepeat)) {
            compose.runOnIdle { rtl.value = rightToLeft; repetition.value = repeat }
            assertEquals(Color.Red, at(1, 1))
            assertEquals(Color.Green, at(3, 1))
            assertEquals(if (repeat == TW.BackgroundRepeat.Repeat || repeat == TW.BackgroundRepeat.RepeatX) Color.Red else Color.White, at(9, 1))
            assertEquals(if (repeat == TW.BackgroundRepeat.Repeat || repeat == TW.BackgroundRepeat.RepeatY) Color.Red else Color.White, at(1, 9))
        }
        compose.runOnIdle { repetition.value = TW.BackgroundRepeat.NoRepeat; position.value = ObjectPosition.Center }
        assertEquals(Color.Red, at(17, 19))
        assertEquals(Color.Yellow, at(23, 19))
        assertEquals(Color.White, at(1, 1))
        compose.runOnIdle { size.value = TW.BackgroundSize.Cover }
        assertEquals(Color.Green, at(5, 20))
        assertEquals(Color.Blue, at(25, 20))
        compose.runOnIdle { size.value = TW.BackgroundSize.Contain; position.value = ObjectPosition.TopLeft }
        assertEquals(Color.Red, at(5, 5))
        assertEquals(Color.Yellow, at(35, 5))
        assertEquals(Color.White, at(5, 25))
        compose.runOnIdle { size.value = TW.BackgroundSize.Points(width = 16f) }
        assertEquals(Color.Green, at(5, 5))
        assertEquals(Color.White, at(17, 5))
        assertEquals(Color.White, at(5, 9))
        compose.runOnIdle { size.value = TW.BackgroundSize.Points(width = 16f, height = 16f) }
        assertEquals(Color.Yellow, at(13, 13))
        assertEquals(Color.White, at(13, 17))
        compose.runOnIdle { size.value = TW.BackgroundSize.Points(height = 8f) }
        assertEquals(Color.Yellow, at(13, 5))
        compose.runOnIdle { size.value = TW.BackgroundSize.Points(width = 0f) }
        assertEquals(Color.White, at(1, 1))
        compose.onNodeWithTag("backgroundImage").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp).performClick()
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @Test fun backgroundFractionSizesUseTheirBoxAndRespondToResize() {
        val image = stripeBitmap()
        val size = mutableStateOf<TW.BackgroundSize>(TW.BackgroundSize.Fraction(width = .5f))
        val position = mutableStateOf(ObjectPosition.TopLeft)
        val wide = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.w(if (wide.value) 20 else 10).h(10).bg(Color.White)
                    .bgImage(image, size.value, position.value, TW.BackgroundRepeat.NoRepeat).testTag("fractionBackground"))
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag("fractionBackground").fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft; size.value = TW.BackgroundSize.Fraction(width = .5f); position.value = ObjectPosition.TopLeft }
            assertEquals(Color.Red, at(3, 5))
            assertEquals(Color.Green, at(8, 5))
            assertEquals(Color.Yellow, at(17, 5))
            assertEquals(Color.White, at(23, 5))
            assertEquals(Color.White, at(5, 13))
            compose.runOnIdle { size.value = TW.BackgroundSize.Fraction(height = .5f) }
            assertEquals(Color.Yellow, at(35, 15))
            assertEquals(Color.White, at(5, 25))
            compose.runOnIdle { size.value = TW.BackgroundSize.Fraction(width = 1.5f, height = .5f); position.value = ObjectPosition.Center }
            assertEquals(Color.Green, at(10, 15))
            assertEquals(Color.Blue, at(25, 15))
            assertEquals(Color.Yellow, at(39, 15))
            assertEquals(Color.White, at(10, 5))
        }
        compose.runOnIdle { wide.value = true; size.value = TW.BackgroundSize.Fraction(width = .5f); position.value = ObjectPosition.TopLeft }
        assertEquals(Color.Yellow, at(35, 15))
        assertEquals(Color.White, at(45, 5))
        compose.runOnIdle { size.value = TW.BackgroundSize.Fraction(width = 0f) }
        assertEquals(Color.White, at(1, 1))
    }

    @Test fun backgroundSpaceAndRoundResolveTileCountsGapsAndPosition() {
        val image = stripeBitmap()
        val size = mutableStateOf<TW.BackgroundSize>(TW.BackgroundSize.Points(width = 16f, height = 16f))
        val position = mutableStateOf(ObjectPosition.BottomRight)
        val repetition = mutableStateOf(TW.BackgroundRepeat.Space)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.size(10).bg(Color.White).bgImage(image, size.value, position.value, repetition.value).testTag("spaced"))
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag("spaced").fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft; size.value = TW.BackgroundSize.Points(width = 16f, height = 16f); position.value = ObjectPosition.BottomRight; repetition.value = TW.BackgroundRepeat.Space }
            assertEquals(Color.Red, at(1, 1))
            assertEquals(Color.White, at(18, 1))
            assertEquals(Color.Red, at(25, 1))
            assertEquals(Color.White, at(1, 18))
            assertEquals(Color.Yellow, at(39, 39))
            compose.runOnIdle { size.value = TW.BackgroundSize.Points(width = 24f, height = 16f) }
            assertEquals(Color.White, at(1, 1))
            assertEquals(Color.Red, at(17, 1))
            assertEquals(Color.White, at(17, 18))
            assertEquals(Color.Red, at(17, 25))
            compose.runOnIdle { size.value = TW.BackgroundSize.Points(width = 16f, height = 16f); repetition.value = TW.BackgroundRepeat.Round; position.value = ObjectPosition.TopLeft }
            assertEquals(Color.Red, at(1, 1))
            assertEquals(Color.Green, at(5, 1))
            assertEquals(Color.Blue, at(8, 1))
            assertEquals(Color.Red, at(15, 1))
            compose.runOnIdle { position.value = ObjectPosition(.25f, 0f) }
            assertEquals(Color.Blue, at(1, 1))
            compose.runOnIdle { size.value = TW.BackgroundSize.Points(width = 60f, height = 60f) }
            assertEquals(Color.Red, at(5, 35))
            assertEquals(Color.Yellow, at(35, 35))
            compose.runOnIdle { size.value = TW.BackgroundSize.Points(width = 0f); repetition.value = TW.BackgroundRepeat.Space }
            assertEquals(Color.White, at(1, 1))
        }
    }

    @Test fun backgroundDimensionsMixPointsFractionsAndAutoAtNativeDensities() {
        val image = stripeBitmap()
        val size = mutableStateOf<TW.BackgroundSize>(TW.BackgroundSize.Dimensions())
        val density = mutableStateOf(1f)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(density.value),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.size(10).bg(Color.White).bgImage(image, size.value, repeat = TW.BackgroundRepeat.NoRepeat).testTag("mixedBackground"))
            }
        }
        fun at(x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag("mixedBackground").fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density.value, bounds.top + y * density.value))
        }
        for (scale in listOf(1f, 2f)) for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle {
                density.value = scale; rtl.value = rightToLeft
                size.value = TW.BackgroundSize.Dimensions(TW.BackgroundDimension.Points(16f), TW.BackgroundDimension.Fraction(.5f))
            }
            assertEquals(Color.Yellow, at(13, 15))
            assertEquals(Color.White, at(17, 15))
            assertEquals(Color.White, at(13, 23))
            compose.runOnIdle { size.value = TW.BackgroundSize.Dimensions(TW.BackgroundDimension.Fraction(.5f), TW.BackgroundDimension.Points(12f)) }
            assertEquals(Color.Yellow, at(17, 5))
            assertEquals(Color.White, at(23, 5))
            assertEquals(Color.White, at(17, 15))
            compose.runOnIdle { size.value = TW.BackgroundSize.Dimensions(height = TW.BackgroundDimension.Points(10f)) }
            assertEquals(Color.Yellow, at(17, 5))
            assertEquals(Color.White, at(23, 5))
            assertEquals(Color.White, at(17, 13))
            compose.runOnIdle { size.value = TW.BackgroundSize.Dimensions(width = TW.BackgroundDimension.Fraction(.5f)) }
            assertEquals(Color.Yellow, at(17, 5))
            assertEquals(Color.White, at(23, 5))
            compose.runOnIdle { size.value = TW.BackgroundSize.Dimensions(TW.BackgroundDimension.Points(0f), TW.BackgroundDimension.Fraction(.5f)) }
            assertEquals(Color.White, at(1, 1))
        }
    }

    @Test fun nativeGridFlowChangesPlacementWithoutChangingSourceOrderInRTL() {
        val flow = mutableStateOf(TW.GridFlow.Row)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(columns = 2, rows = 2, gapX = 2, gapY = 3, flow = flow.value),
                    modifier = Modifier.w(22).h(23).testTag("grid"), content = {
                    repeat(3) { index -> Box(Modifier.wFull().hFull().testTag("grid$index")) }
                })
            }
        }
        for (rightToLeft in listOf(false, true)) for (direction in TW.GridFlow.entries) {
            compose.runOnIdle { rtl.value = rightToLeft; flow.value = direction }
            val grid = compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
            for (index in 0..2) {
                val column = if (direction == TW.GridFlow.Row || direction == TW.GridFlow.RowDense) index % 2 else index / 2
                val row = if (direction == TW.GridFlow.Row || direction == TW.GridFlow.RowDense) index / 2 else index % 2
                val cell = compose.onNodeWithTag("grid$index").getUnclippedBoundsInRoot()
                assertEquals("$direction rtl=$rightToLeft index=$index x", ((if (rightToLeft) 1 - column else column) * 48).dp, cell.left - grid.left)
                assertEquals("$direction rtl=$rightToLeft index=$index y", (row * 52).dp, cell.top - grid.top)
                compose.onNodeWithTag("grid$index").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
            }
        }
    }

    @Test fun gridPolicyPlacesTwoAxisSpansAndKeepsPointerCoordinatesInRTL() {
        val rtl = mutableStateOf(false)
        var clicks = 0
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(columns = 3, rows = 2, gapX = 2, gapY = 3),
                    modifier = Modifier.w(34).h(23).testTag("gridCanvas"), content = {
                    Box(Modifier.wFull().hFull().bg(Color.Blue).testTag("gridAuto"))
                    Box(Modifier.wFull().hFull().gridItem(row = 1, column = 1, rowSpan = 2, columnSpan = 2)
                        .bg(Color.Red).testTag("gridSpan").clickable { clicks++ })
                    Box(Modifier.wFull().hFull().gridItem(row = 1, column = 3).bg(Color.Green).testTag("gridTop"))
                })
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft }
            compose.onNodeWithTag("gridSpan").assertWidthIsEqualTo(88.dp).assertHeightIsEqualTo(92.dp)
            compose.onNodeWithTag("gridTop").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
            val canvas = compose.onNodeWithTag("gridCanvas").fetchSemanticsNode().boundsInWindow
            fun at(x: Int, y: Int) = captureColorAt(Offset(canvas.left + x * density, canvas.top + y * density))
            assertEquals(Color.Red, at(if (rightToLeft) 100 else 5, 70))
            assertEquals(Color.Green, at(if (rightToLeft) 10 else 100, 10))
            assertEquals(Color.Blue, at(if (rightToLeft) 10 else 100, 70))
            compose.onNodeWithTag("gridCanvas").performTouchInput { click(Offset((if (rightToLeft) 100 else 5) * density, 70 * density)) }
        }
        compose.runOnIdle { assertEquals(2, clicks) }
    }

    @Test fun gridAutomaticRowsUseNativeChildrenHeights() {
        compose.setContent {
            androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(columns = 2, gapX = 1, gapY = 2), modifier = Modifier.w(21).testTag("autoGrid"), content = {
                Box(Modifier.wFull().h(2.5).bg(Color.Red).testTag("autoFirst"))
                Box(Modifier.wFull().h(5).bg(Color.Green).testTag("autoSecond"))
                Box(Modifier.wFull().h(7.5).bg(Color.Blue).testTag("autoThird"))
            })
        }
        compose.onNodeWithTag("autoGrid").assertWidthIsEqualTo(84.dp).assertHeightIsEqualTo(58.dp)
        compose.onNodeWithTag("autoFirst").assertHeightIsEqualTo(10.dp)
        compose.onNodeWithTag("autoSecond").assertHeightIsEqualTo(20.dp)
        compose.onNodeWithTag("autoThird").assertHeightIsEqualTo(30.dp)
        val first = compose.onNodeWithTag("autoFirst").getUnclippedBoundsInRoot()
        val third = compose.onNodeWithTag("autoThird").getUnclippedBoundsInRoot()
        assertEquals(28.dp, third.top - first.top)
    }

    @Test fun denseGridBackfillsBothAxesWithoutReplacingNativeInput() {
        val vertical = mutableStateOf(false)
        val dense = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val flow = if (vertical.value) { if (dense.value) TW.GridFlow.ColumnDense else TW.GridFlow.Column }
                    else if (dense.value) TW.GridFlow.RowDense else TW.GridFlow.Row
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(columns = if (vertical.value) 2 else 3,
                    rows = if (vertical.value) 3 else 2, flow = flow, gapX = 2, gapY = 3),
                    modifier = Modifier.w(if (vertical.value) 22 else 34).h(if (vertical.value) 36 else 23).testTag("denseGrid"),
                    content = {
                        Box(Modifier.wFull().hFull().gridItem(rowSpan = if (vertical.value) 2 else 1, columnSpan = if (vertical.value) 1 else 2).bg(Color.Red))
                        Box(Modifier.wFull().hFull().gridItem(rowSpan = if (vertical.value) 2 else 1, columnSpan = if (vertical.value) 1 else 2).bg(Color.Green))
                        Box(Modifier.wFull().hFull().bg(Color.Blue).testTag("denseCell")) {
                            BasicTextField(input, Modifier.wFull().hFull().testTag("denseInput"))
                        }
                    })
            }
        }
        compose.onNodeWithTag("denseInput").performTextInput("Kept")
        compose.onNodeWithTag("denseInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (columnFlow in listOf(false, true)) for (rightToLeft in listOf(false, true)) for (fill in listOf(false, true, false)) {
            compose.runOnIdle { vertical.value = columnFlow; rtl.value = rightToLeft; dense.value = fill }
            val grid = compose.onNodeWithTag("denseGrid").getUnclippedBoundsInRoot()
            val cell = compose.onNodeWithTag("denseCell").getUnclippedBoundsInRoot()
            val column = if (columnFlow) { if (fill) 0 else 1 } else 2
            val row = if (columnFlow) 2 else if (fill) 0 else 1
            val physicalColumn = if (rightToLeft) (if (columnFlow) 1 else 2) - column else column
            assertEquals((physicalColumn * 48).dp, cell.left - grid.left)
            assertEquals((row * 52).dp, cell.top - grid.top)
            compose.onNodeWithTag("denseCell").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
            compose.onNodeWithTag("denseInput").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("denseInput").performTextInput("XX")
        compose.onNodeWithTag("denseInput").assertTextEquals("KXXt")
    }

    @Test fun gridCellAlignmentPositionsFixedSizeChildrenInRTL() {
        val alignment = mutableStateOf<androidx.compose.ui.Alignment>(androidx.compose.ui.Alignment.TopStart)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(columns = 1, rows = 1), modifier = Modifier.w(20).h(10).testTag("alignGrid"), content = {
                    Box(Modifier.w(5).h(2.5).gridItem(alignment = alignment.value).testTag("alignedCell"))
                })
            }
        }
        val positions = listOf(Triple(androidx.compose.ui.Alignment.TopStart, 0, 0),
            Triple(androidx.compose.ui.Alignment.Center, 30, 15), Triple(androidx.compose.ui.Alignment.BottomEnd, 60, 30))
        for (rightToLeft in listOf(false, true)) for ((value, x, y) in positions) {
            compose.runOnIdle { rtl.value = rightToLeft; alignment.value = value }
            val grid = compose.onNodeWithTag("alignGrid").getUnclippedBoundsInRoot()
            val cell = compose.onNodeWithTag("alignedCell").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) 60 - x else x).dp, cell.left - grid.left)
            assertEquals(y.dp, cell.top - grid.top)
            compose.onNodeWithTag("alignedCell").assertWidthIsEqualTo(20.dp).assertHeightIsEqualTo(10.dp)
        }
    }

    @Test fun gridSafeAlignmentPreservesStartOnlyWhenOverflowing() {
        val mode = mutableStateOf(TW.Justify.Center)
        val safe = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val fits = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val tracks = if (fits.value) listOf(TW.GridTrack.Points(20f)) else List(2) { TW.GridTrack.Points(80f) }
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(tracks, rows = tracks, justifyContent = mode.value, alignContent = mode.value,
                    justifySafe = safe.value, alignSafe = safe.value), modifier = Modifier.width(100.dp).height(100.dp).testTag("safeGrid"), content = {
                        Box(Modifier.wFull().hFull().testTag("safeFirst"))
                    })
            }
        }
        for (alignment in listOf(TW.Justify.Center, TW.Justify.End)) for (rightToLeft in listOf(false, true)) for (enabled in listOf(false, true)) {
            compose.runOnIdle { mode.value = alignment; rtl.value = rightToLeft; safe.value = enabled }
            val grid = compose.onNodeWithTag("safeGrid").getUnclippedBoundsInRoot()
            val first = compose.onNodeWithTag("safeFirst").getUnclippedBoundsInRoot()
            val offset = if (enabled) 0 else if (alignment == TW.Justify.Center) -30 else -60
            assertEquals((if (rightToLeft) 20 - offset else offset).dp, first.left - grid.left)
            assertEquals(offset.dp, first.top - grid.top)
        }
        for (alignment in listOf(TW.Justify.Center, TW.Justify.End)) {
            compose.runOnIdle { mode.value = alignment; fits.value = true; safe.value = true }
            val grid = compose.onNodeWithTag("safeGrid").getUnclippedBoundsInRoot()
            val first = compose.onNodeWithTag("safeFirst").getUnclippedBoundsInRoot()
            assertEquals((if (alignment == TW.Justify.Center) 40 else 80).dp, first.top - grid.top)
        }
    }

    @Test fun gridDistributedOverflowFallsBackToSafeStart() {
        val mode = mutableStateOf(TW.Justify.Around)
        val rtl = mutableStateOf(false)
        val single = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val tracks = if (single.value) listOf(TW.GridTrack.Points(20f)) else List(2) { TW.GridTrack.Points(80f) }
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(tracks, rows = tracks, justifyContent = mode.value, alignContent = mode.value),
                    modifier = Modifier.width(100.dp).height(100.dp).testTag("overflowDistributedGrid"), content = {
                        Box(Modifier.wFull().hFull().gridItem(row = 1, column = 1).testTag("overflowDistributedFirst"))
                        if (!single.value) Box(Modifier.wFull().hFull().gridItem(row = 2, column = 2).testTag("overflowDistributedSecond"))
                    })
            }
        }
        for (alignment in listOf(TW.Justify.Between, TW.Justify.Around, TW.Justify.Evenly)) for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { mode.value = alignment; rtl.value = rightToLeft }
            val grid = compose.onNodeWithTag("overflowDistributedGrid").getUnclippedBoundsInRoot()
            val first = compose.onNodeWithTag("overflowDistributedFirst").getUnclippedBoundsInRoot()
            val second = compose.onNodeWithTag("overflowDistributedSecond").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) 20 else 0).dp, first.left - grid.left)
            assertEquals((if (rightToLeft) -60 else 80).dp, second.left - grid.left)
            assertEquals(0.dp, first.top - grid.top)
            assertEquals(80.dp, second.top - grid.top)
        }
        for (alignment in listOf(TW.Justify.Around, TW.Justify.Evenly)) {
            compose.runOnIdle { mode.value = alignment; single.value = true }
            val grid = compose.onNodeWithTag("overflowDistributedGrid").getUnclippedBoundsInRoot()
            val first = compose.onNodeWithTag("overflowDistributedFirst").getUnclippedBoundsInRoot()
            assertEquals(40.dp, first.left - grid.left)
            assertEquals(40.dp, first.top - grid.top)
        }
    }

    @Test fun gridContentDistributionAlsoPositionsAutomaticContentRows() {
        compose.setContent {
            androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(1, alignContent = TW.Justify.Between),
                modifier = Modifier.width(20.dp).height(100.dp).testTag("automaticDistributedGrid"), content = {
                    Box(Modifier.wFull().height(20.dp).testTag("automaticDistributedFirst"))
                    Box(Modifier.wFull().height(20.dp).testTag("automaticDistributedLast"))
                })
        }
        val grid = compose.onNodeWithTag("automaticDistributedGrid").getUnclippedBoundsInRoot()
        assertEquals(0.dp, compose.onNodeWithTag("automaticDistributedFirst").getUnclippedBoundsInRoot().top - grid.top)
        assertEquals(80.dp, compose.onNodeWithTag("automaticDistributedLast").getUnclippedBoundsInRoot().top - grid.top)
    }

    @Test fun gridContentDistributionPositionsTracksAndIncludesGapsInSpans() {
        val mode = mutableStateOf(TW.Justify.Start)
        val rtl = mutableStateOf(false)
        val span = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(List(2) { TW.GridTrack.Points(20f) }, rows = List(2) { TW.GridTrack.Points(20f) },
                    justifyContent = mode.value, alignContent = mode.value), modifier = Modifier.width(100.dp).height(100.dp).testTag("distributedGrid"), content = {
                        Box(Modifier.wFull().hFull().gridItem(row = 1, column = 1, rowSpan = if (span.value) 2 else 1, columnSpan = if (span.value) 2 else 1).testTag("distributedFirst"))
                        if (!span.value) Box(Modifier.wFull().hFull().gridItem(row = 2, column = 2).testTag("distributedSecond"))
                    })
            }
        }
        val cases = listOf(Triple(TW.Justify.Start, 0, 20), Triple(TW.Justify.End, 60, 80), Triple(TW.Justify.Center, 30, 50),
            Triple(TW.Justify.Between, 0, 80), Triple(TW.Justify.Around, 15, 65), Triple(TW.Justify.Evenly, 20, 60))
        for ((alignment, first, second) in cases) for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { mode.value = alignment; rtl.value = rightToLeft }
            val grid = compose.onNodeWithTag("distributedGrid").getUnclippedBoundsInRoot()
            val a = compose.onNodeWithTag("distributedFirst").getUnclippedBoundsInRoot()
            val b = compose.onNodeWithTag("distributedSecond").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) 80 - first else first).dp, a.left - grid.left)
            assertEquals((if (rightToLeft) 80 - second else second).dp, b.left - grid.left)
            assertEquals(first.dp, a.top - grid.top)
            assertEquals(second.dp, b.top - grid.top)
        }
        compose.runOnIdle { mode.value = TW.Justify.Between; span.value = true }
        compose.onNodeWithTag("distributedFirst").assertWidthIsEqualTo(100.dp).assertHeightIsEqualTo(100.dp)
    }

    @Test fun gridFixedMinmaxLeavesRemainingSpaceForFlexibleTracks() {
        val size = mutableStateOf(50)
        compose.setContent {
            Column {
                val tracks = listOf(TW.GridTrack.MinMax(20f, TW.GridMaximum.Points(80f)), TW.GridTrack.Fr(1f))
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(tracks, rows = 1),
                    modifier = Modifier.width(size.value.dp).height(20.dp), content = {
                        Box(Modifier.wFull().hFull().testTag("boundedColumn"))
                        Box(Modifier.wFull().hFull().testTag("boundedRemainingColumn"))
                    })
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(1, rows = tracks),
                    modifier = Modifier.width(20.dp).height(size.value.dp), content = {
                        Box(Modifier.wFull().hFull().testTag("boundedRow"))
                        Box(Modifier.wFull().hFull().testTag("boundedRemainingRow"))
                    })
            }
        }
        for (available in listOf(50, 200)) {
            compose.runOnIdle { size.value = available }
            val bounded = minOf(available, 80)
            compose.onNodeWithTag("boundedColumn").assertWidthIsEqualTo(bounded.dp)
            compose.onNodeWithTag("boundedRow").assertHeightIsEqualTo(bounded.dp)
            compose.onNodeWithTag("boundedRemainingColumn").assertWidthIsEqualTo((available - bounded).dp)
            compose.onNodeWithTag("boundedRemainingRow").assertHeightIsEqualTo((available - bounded).dp)
        }
    }

    @Test fun gridMaxContentTracksUseNativeMeasurementsAndSpans() {
        compose.setContent {
            Column {
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(listOf(TW.GridTrack.Points(40f), TW.GridTrack.MaxContent, TW.GridTrack.Fr(1f)), rows = 2, gapX = 2),
                    modifier = Modifier.width(200.dp).height(40.dp), content = {
                        Box(Modifier.width(132.dp).gridItem(row = 1, column = 1, columnSpan = 2))
                        Box(Modifier.wFull().hFull().gridItem(row = 2, column = 2).testTag("maxColumn"))
                        Box(Modifier.wFull().hFull().gridItem(row = 2, column = 3).testTag("remainingMaxColumn"))
                    })
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(2, rows = listOf(TW.GridTrack.Points(40f), TW.GridTrack.MaxContent, TW.GridTrack.Fr(1f)), gapY = 2),
                    modifier = Modifier.width(40.dp).height(200.dp), content = {
                        Box(Modifier.height(132.dp).gridItem(row = 1, column = 1, rowSpan = 2))
                        Box(Modifier.wFull().hFull().gridItem(row = 2, column = 2).testTag("maxRow"))
                        Box(Modifier.wFull().hFull().gridItem(row = 3, column = 2).testTag("remainingMaxRow"))
                    })
                BasicText("Native unwrapped content", Modifier.testTag("naturalText"))
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(listOf(TW.GridTrack.MaxContent), rows = 1), content = {
                    BasicText("Native unwrapped content", Modifier.testTag("maxContentText"))
                })
            }
        }
        compose.onNodeWithTag("maxColumn").assertWidthIsEqualTo(84.dp)
        compose.onNodeWithTag("remainingMaxColumn").assertWidthIsEqualTo(60.dp)
        compose.onNodeWithTag("maxRow").assertHeightIsEqualTo(84.dp)
        compose.onNodeWithTag("remainingMaxRow").assertHeightIsEqualTo(60.dp)
        val natural = compose.onNodeWithTag("naturalText").getUnclippedBoundsInRoot()
        val gridText = compose.onNodeWithTag("maxContentText").getUnclippedBoundsInRoot()
        assertEquals(natural.right - natural.left, gridText.right - gridText.left)
    }

    @Test fun gridImplicitColumnsRepeatInBothDirectionsAndRespectRTL() {
        val rtl = mutableStateOf(false)
        val flow = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(listOf(TW.GridTrack.Points(20f)), rows = 1,
                    flow = if (flow.value) TW.GridFlow.Column else TW.GridFlow.Row,
                    autoColumns = listOf(TW.GridTrack.Points(30f), TW.GridTrack.Points(50f))),
                    modifier = Modifier.width(150.dp).height(20.dp).testTag("implicitColumns"), content = {
                        Box(Modifier.wFull().hFull().gridItem(columnEnd = if (flow.value) 0 else 1).testTag("precedingColumn"))
                        Box(Modifier.wFull().hFull().gridItem(column = if (flow.value) 0 else 1).testTag("explicitColumn"))
                        Box(Modifier.wFull().hFull().gridItem(column = if (flow.value) 0 else 2, columnEnd = if (flow.value) 0 else 4).testTag("followingColumns"))
                    })
            }
        }
        for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft }
            compose.onNodeWithTag("precedingColumn").assertWidthIsEqualTo(50.dp)
            compose.onNodeWithTag("explicitColumn").assertWidthIsEqualTo(20.dp)
            compose.onNodeWithTag("followingColumns").assertWidthIsEqualTo(80.dp)
            val grid = compose.onNodeWithTag("implicitColumns").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) 80 else 50).dp, compose.onNodeWithTag("explicitColumn").getUnclippedBoundsInRoot().left - grid.left)
        }
        compose.runOnIdle { flow.value = true }
        compose.onNodeWithTag("precedingColumn").assertWidthIsEqualTo(20.dp)
        compose.onNodeWithTag("explicitColumn").assertWidthIsEqualTo(30.dp)
        compose.onNodeWithTag("followingColumns").assertWidthIsEqualTo(50.dp)
    }

    @Test fun gridImplicitRowsRepeatTrackDefinitionsAroundExplicitRows() {
        val flexible = mutableStateOf(false)
        compose.setContent {
            val rows = if (flexible.value) emptyList() else listOf(TW.GridTrack.Points(20f))
            val autoRows = if (flexible.value) listOf(TW.GridTrack.MinMax(80f, 1f), TW.GridTrack.Fr(2f))
                else listOf(TW.GridTrack.Points(30f), TW.GridTrack.Points(50f))
            androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(1, rows, autoRows = autoRows),
                modifier = Modifier.width(20.dp).height(200.dp).testTag("implicitRows"), content = {
                    if (flexible.value) {
                        Box(Modifier.wFull().hFull().testTag("implicitFirst"))
                        Box(Modifier.wFull().hFull().testTag("implicitSecond"))
                    } else {
                        Box(Modifier.wFull().hFull().gridItem(rowEnd = 1).testTag("precedingRow"))
                        Box(Modifier.wFull().hFull().gridItem(row = 1).testTag("explicitRow"))
                        Box(Modifier.wFull().hFull().gridItem(row = 2, rowEnd = 4).testTag("followingRows"))
                    }
                })
        }
        compose.onNodeWithTag("precedingRow").assertHeightIsEqualTo(50.dp)
        compose.onNodeWithTag("explicitRow").assertHeightIsEqualTo(20.dp)
        compose.onNodeWithTag("followingRows").assertHeightIsEqualTo(80.dp)
        val grid = compose.onNodeWithTag("implicitRows").getUnclippedBoundsInRoot()
        assertEquals(50.dp, compose.onNodeWithTag("explicitRow").getUnclippedBoundsInRoot().top - grid.top)
        assertEquals(70.dp, compose.onNodeWithTag("followingRows").getUnclippedBoundsInRoot().top - grid.top)
        compose.runOnIdle { flexible.value = true }
        compose.onNodeWithTag("implicitFirst").assertHeightIsEqualTo(80.dp)
        compose.onNodeWithTag("implicitSecond").assertHeightIsEqualTo(120.dp)
    }

    @Test fun gridEndLinesResolveNegativeIndicesAndImplicitTracks() {
        val rtl = mutableStateOf(false)
        val before = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val columns = if (before.value) listOf(TW.GridTrack.Points(40f)) else List(3) { TW.GridTrack.Fr(1f) }
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(columns, rows = if (before.value) 1 else 2),
                    modifier = Modifier.width(120.dp).height(80.dp).testTag("lineGrid"), content = {
                        Box(Modifier.wFull().hFull().gridItem(column = if (before.value) 1 else 0).testTag("lineAuto"))
                        Box(Modifier.wFull().hFull().gridItem(row = 1, column = if (before.value) 0 else 2,
                            rowEnd = if (before.value) 0 else -1, columnEnd = if (before.value) 1 else -1).testTag("lineExplicit"))
                    })
            }
        }
        for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft }
            compose.onNodeWithTag("lineExplicit").assertWidthIsEqualTo(80.dp).assertHeightIsEqualTo(80.dp)
            compose.onNodeWithTag("lineAuto").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
            val grid = compose.onNodeWithTag("lineGrid").getUnclippedBoundsInRoot()
            val explicit = compose.onNodeWithTag("lineExplicit").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) 0 else 40).dp, explicit.left - grid.left)
        }
        compose.runOnIdle { before.value = true; rtl.value = false }
        compose.onNodeWithTag("lineExplicit").assertWidthIsEqualTo(80.dp)
        compose.onNodeWithTag("lineAuto").assertWidthIsEqualTo(40.dp)
        val grid = compose.onNodeWithTag("lineGrid").getUnclippedBoundsInRoot()
        assertEquals(80.dp, compose.onNodeWithTag("lineAuto").getUnclippedBoundsInRoot().left - grid.left)
    }

    @Test fun gridMinmaxIntrinsicSizeIncludesMinimaAndSpanningContent() {
        val spanning = mutableStateOf(false)
        compose.setContent {
            Column {
                Box(Modifier.w(90).h(5).horizontalScroll(rememberScrollState())) {
                    androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(listOf(TW.GridTrack.MinMax(80f, 1f), TW.GridTrack.Fr(2f)), rows = 1, gapX = 2),
                        modifier = Modifier.testTag("minmaxIntrinsicColumns"), content = {
                            if (spanning.value) Box(Modifier.w(80).hFull().gridItem(columnSpan = 2))
                            else { Box(Modifier.w(2.5).hFull()); Box(Modifier.w(5).hFull()) }
                        })
                }
                Box(Modifier.w(5).h(90).verticalScroll(rememberScrollState())) {
                    androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(1, rows = listOf(TW.GridTrack.MinMax(80f, 1f), TW.GridTrack.Fr(2f)), gapY = 2),
                        modifier = Modifier.testTag("minmaxIntrinsicRows"), content = {
                            if (spanning.value) Box(Modifier.wFull().h(80).gridItem(rowSpan = 2))
                            else { Box(Modifier.wFull().h(2.5)); Box(Modifier.wFull().h(5)) }
                        })
                }
            }
        }
        compose.onNodeWithTag("minmaxIntrinsicColumns").assertWidthIsEqualTo(248.dp)
        compose.onNodeWithTag("minmaxIntrinsicRows").assertHeightIsEqualTo(248.dp)
        compose.runOnIdle { spanning.value = true }
        compose.onNodeWithTag("minmaxIntrinsicColumns").assertWidthIsEqualTo(320.dp)
        compose.onNodeWithTag("minmaxIntrinsicRows").assertHeightIsEqualTo(320.dp)
    }

    @Test fun gridMinmaxRespectsMinimumOnBothAxes() {
        val size = mutableStateOf(100)
        compose.setContent {
            Column {
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(listOf(TW.GridTrack.MinMax(80f, 1f), TW.GridTrack.Fr(2f)), rows = 1),
                    modifier = Modifier.width(size.value.dp).height(20.dp), content = {
                        Box(Modifier.wFull().hFull().testTag("minmaxColumn"))
                        Box(Modifier.wFull().hFull().testTag("remainingColumn"))
                    })
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(1, rows = listOf(TW.GridTrack.MinMax(80f, 1f), TW.GridTrack.Fr(2f))),
                    modifier = Modifier.width(20.dp).height(size.value.dp), content = {
                        Box(Modifier.wFull().hFull().testTag("minmaxRow"))
                        Box(Modifier.wFull().hFull().testTag("remainingRow"))
                    })
            }
        }
        for (available in listOf(100, 200, 300)) {
            compose.runOnIdle { size.value = available }
            val minimum = maxOf(80, available / 3)
            compose.onNodeWithTag("minmaxColumn").assertWidthIsEqualTo(minimum.dp)
            compose.onNodeWithTag("remainingColumn").assertWidthIsEqualTo((available - minimum).dp)
            compose.onNodeWithTag("minmaxRow").assertHeightIsEqualTo(minimum.dp)
            compose.onNodeWithTag("remainingRow").assertHeightIsEqualTo((available - minimum).dp)
        }
    }

    @Test fun gridFixedAndWeightedColumnsShareRemainingWidthAndKeepSpans() {
        val rtl = mutableStateOf(false)
        val span = mutableStateOf(false)
        val partial = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val columns = if (partial.value) listOf(TW.GridTrack.Points(20f), TW.GridTrack.Fr(.5f))
                    else listOf(TW.GridTrack.Points(40f), TW.GridTrack.Fr(1f), TW.GridTrack.Fr(2f))
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(columns, rows = 1, gapX = 2), modifier = Modifier.w(50).h(10).testTag("weightedGrid"), content = {
                    Box(Modifier.wFull().hFull().gridItem(columnSpan = if (span.value) 2 else 1).testTag("weightedFirst"))
                    if (!span.value) Box(Modifier.wFull().hFull().testTag("weightedSecond"))
                    if (!partial.value) Box(Modifier.wFull().hFull().gridItem(column = 3).testTag("weightedThird"))
                })
            }
        }
        for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft }
            compose.onNodeWithTag("weightedFirst").assertWidthIsEqualTo(40.dp)
            compose.onNodeWithTag("weightedSecond").assertWidthIsEqualTo(48.dp)
            compose.onNodeWithTag("weightedThird").assertWidthIsEqualTo(96.dp)
            val grid = compose.onNodeWithTag("weightedGrid").getUnclippedBoundsInRoot()
            val first = compose.onNodeWithTag("weightedFirst").getUnclippedBoundsInRoot()
            val second = compose.onNodeWithTag("weightedSecond").getUnclippedBoundsInRoot()
            val third = compose.onNodeWithTag("weightedThird").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) 160 else 0).dp, first.left - grid.left)
            assertEquals((if (rightToLeft) 104 else 48).dp, second.left - grid.left)
            assertEquals((if (rightToLeft) 0 else 104).dp, third.left - grid.left)
        }
        compose.runOnIdle { span.value = true }
        compose.onNodeWithTag("weightedFirst").assertWidthIsEqualTo(96.dp)
        compose.onNodeWithTag("weightedThird").assertWidthIsEqualTo(96.dp)
        compose.runOnIdle { span.value = false; partial.value = true }
        compose.onNodeWithTag("weightedFirst").assertWidthIsEqualTo(20.dp)
        compose.onNodeWithTag("weightedSecond").assertWidthIsEqualTo(86.dp)
    }

    @Test fun gridWeightedColumnsKeepIntrinsicWidthAndExplicitItemOverflowWhenUnbounded() {
        compose.setContent {
            Box(Modifier.w(60).h(5).horizontalScroll(rememberScrollState())) {
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(listOf(TW.GridTrack.Points(20f), TW.GridTrack.Fr(.5f)), rows = 1, gapX = 2),
                    modifier = Modifier.testTag("intrinsicGrid"), content = {
                        Box(Modifier.w(2.5).hFull())
                        Box(Modifier.w(5).hFull().testTag("intrinsicFraction"))
                    })
            }
        }
        compose.onNodeWithTag("intrinsicGrid").assertWidthIsEqualTo(38.dp)
        compose.onNodeWithTag("intrinsicFraction").assertWidthIsEqualTo(20.dp)
        val grid = compose.onNodeWithTag("intrinsicGrid").getUnclippedBoundsInRoot()
        val item = compose.onNodeWithTag("intrinsicFraction").getUnclippedBoundsInRoot()
        assertEquals(10.dp, item.right - grid.right)
    }

    @Test fun gridFixedAndWeightedRowsDistributeHeightAndKeepSpans() {
        val span = mutableStateOf(false)
        val partial = mutableStateOf(false)
        compose.setContent {
            val rows = if (partial.value) listOf(TW.GridTrack.Points(20f), TW.GridTrack.Fr(.5f))
                else listOf(TW.GridTrack.Points(40f), TW.GridTrack.Fr(1f), TW.GridTrack.Fr(2f))
            androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(columns = 1, rows = rows, gapY = 2),
                modifier = Modifier.w(10).h(50).testTag("weightedRows"), content = {
                    Box(Modifier.wFull().hFull().gridItem(rowSpan = if (span.value) 2 else 1).testTag("rowFirst"))
                    if (!span.value) Box(Modifier.wFull().hFull().testTag("rowSecond"))
                    if (!partial.value) Box(Modifier.wFull().hFull().gridItem(row = 3).testTag("rowThird"))
                })
        }
        compose.onNodeWithTag("rowFirst").assertHeightIsEqualTo(40.dp)
        compose.onNodeWithTag("rowSecond").assertHeightIsEqualTo(48.dp)
        compose.onNodeWithTag("rowThird").assertHeightIsEqualTo(96.dp)
        val grid = compose.onNodeWithTag("weightedRows").getUnclippedBoundsInRoot()
        assertEquals(48.dp, compose.onNodeWithTag("rowSecond").getUnclippedBoundsInRoot().top - grid.top)
        assertEquals(104.dp, compose.onNodeWithTag("rowThird").getUnclippedBoundsInRoot().top - grid.top)
        compose.runOnIdle { span.value = true }
        compose.onNodeWithTag("rowFirst").assertHeightIsEqualTo(96.dp)
        compose.runOnIdle { span.value = false; partial.value = true }
        compose.onNodeWithTag("rowFirst").assertHeightIsEqualTo(20.dp)
        compose.onNodeWithTag("rowSecond").assertHeightIsEqualTo(86.dp)
    }

    @Test fun gridWeightedRowsUseIntrinsicHeightWhenUnbounded() {
        compose.setContent {
            Box(Modifier.w(5).h(60).verticalScroll(rememberScrollState())) {
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(columns = 1,
                    rows = listOf(TW.GridTrack.Points(40f), TW.GridTrack.Fr(1f), TW.GridTrack.Fr(2f)), gapY = 2),
                    modifier = Modifier.testTag("intrinsicRows"), content = {
                        Box(Modifier.wFull().h(2.5))
                        Box(Modifier.wFull().h(5))
                        Box(Modifier.wFull().h(5))
                    })
            }
        }
        compose.onNodeWithTag("intrinsicRows").assertHeightIsEqualTo(116.dp)
    }

    @Test fun gridFrRowCanContainNativeLazyContentBesideImplicitRows() {
        compose.setContent {
            androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(columns = 1, rows = listOf(TW.GridTrack.Fr(1f)), gapY = 2),
                modifier = Modifier.w(20).h(50), content = {
                    androidx.compose.foundation.lazy.LazyColumn(Modifier.wFull().hFull().testTag("nativeLazyGrid")) {
                        items(20) { index -> BasicText("Item $index") }
                    }
                    Box(Modifier.wFull().h(5).testTag("implicitGridRow"))
                })
        }
        compose.onNodeWithTag("nativeLazyGrid").assertHeightIsEqualTo(172.dp)
        compose.onNodeWithTag("implicitGridRow").assertHeightIsEqualTo(20.dp)
        val lazy = compose.onNodeWithTag("nativeLazyGrid").getUnclippedBoundsInRoot()
        val implicit = compose.onNodeWithTag("implicitGridRow").getUnclippedBoundsInRoot()
        assertEquals(180.dp, implicit.top - lazy.top)
    }

    @Test fun transitionDefaultsAndCurvesMatchTailwind() {
        val spec = TW.transition<Float>()
        assertEquals(150, spec.durationMillis)
        assertEquals(0, spec.delay)
        listOf(TW.Ease.Linear to .5f, TW.Ease.In to .324815f,
            TW.Ease.Out to .839245f, TW.Ease.InOut to .775561f).forEach { (ease, expected) ->
            assertEquals(expected, ease.native.transform(.5f), .001f)
        }
        assertEquals(.775561f, spec.easing.transform(.5f), .001f)
        org.junit.Assert.assertTrue(TW.Ease(.5f, 0f, .5f, 2f).native.transform(.75f) > 1)
        val advanced = androidx.compose.animation.core.TargetBasedAnimation(
            animationSpec = TW.transition<Float>(duration = 200, delay = -100, ease = TW.Ease.Linear),
            typeConverter = Float.VectorConverter, initialValue = 0f, targetValue = 1f)
        assertEquals(.5f, advanced.getValueFromNanos(0), .001f)
        assertEquals(.75f, advanced.getValueFromNanos(50_000_000), .001f)
        assertEquals(1f, advanced.getValueFromNanos(150_000_000), .001f)
    }

    @Test fun notItalicPreservesNativeTextStyleAndInputState() {
        val active = mutableStateOf(true)
        val base = TextStyle.Default.text(TW.TextSize.Xxl).fontSerif().font(TW.Weight.Bold)
            .italicText().tabularNums().tracking(.05f).text(Color.Red)
        val upright = base.notItalic()
        assertEquals(base.notItalic().tabularNums(), base.tabularNums().notItalic())
        assertEquals(base.copy(fontStyle = androidx.compose.ui.text.font.FontStyle.Normal), upright)
        assertEquals(upright, base.italicText(false))
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            Column {
                BasicText("Native ffi 123", Modifier.testTag("upright"), upright)
                BasicText("Native ffi 123", Modifier.testTag("reference"),
                    base.copy(fontStyle = androidx.compose.ui.text.font.FontStyle.Normal))
                BasicTextField(input, Modifier.width(240.dp).testTag("italicInput"),
                    textStyle = base.variant(active.value) { notItalic() })
            }
        }
        val actual = compose.onNodeWithTag("upright").getUnclippedBoundsInRoot()
        val reference = compose.onNodeWithTag("reference").getUnclippedBoundsInRoot()
        assertEquals(reference.right - reference.left, actual.right - actual.left)
        assertEquals(reference.bottom - reference.top, actual.bottom - actual.top)
        compose.onNodeWithTag("italicInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("italicInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (value in listOf(false, true, false, true)) {
            compose.runOnIdle { active.value = value }
            compose.onNodeWithTag("italicInput").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("italicInput").performTextInput("XX")
        compose.onNodeWithTag("italicInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun genericFontFamiliesMatchNativeFamiliesAndKeepOtherStyles() {
        val families = listOf(androidx.compose.ui.text.font.FontFamily.SansSerif,
            androidx.compose.ui.text.font.FontFamily.Serif, androidx.compose.ui.text.font.FontFamily.Monospace)
        val base = TextStyle.Default.text(TW.TextSize.Xxl).font(TW.Weight.Bold).italicText().tabularNums()
            .copy(textMotion = androidx.compose.ui.text.style.TextMotion.Animated)
        val styles = listOf(base.fontSans(), base.fontSerif(), base.fontMono())
        compose.setContent {
            Column {
                styles.forEachIndexed { index, style ->
                    BasicText("Native 123", Modifier.testTag("family$index"), style)
                    BasicText("Native 123", Modifier.testTag("reference$index"), base.copy(fontFamily = families[index]))
                }
                BasicText("iiii", Modifier.testTag("narrow"), base.fontMono())
                BasicText("WWWW", Modifier.testTag("wide"), base.fontMono())
            }
        }
        styles.forEachIndexed { index, style ->
            assertEquals(families[index], style.fontFamily)
            assertEquals(base.fontSize, style.fontSize)
            assertEquals(base.fontWeight, style.fontWeight)
            assertEquals(base.fontStyle, style.fontStyle)
            assertEquals(base.fontFeatureSettings, style.fontFeatureSettings)
            val actual = compose.onNodeWithTag("family$index").getUnclippedBoundsInRoot()
            val reference = compose.onNodeWithTag("reference$index").getUnclippedBoundsInRoot()
            assertEquals(reference.right - reference.left, actual.right - actual.left)
            assertEquals(reference.bottom - reference.top, actual.bottom - actual.top)
        }
        val narrow = compose.onNodeWithTag("narrow").getUnclippedBoundsInRoot()
        val wide = compose.onNodeWithTag("wide").getUnclippedBoundsInRoot()
        assertEquals(narrow.right - narrow.left, wide.right - wide.left)
    }

    @Test fun genericFontFamiliesRespectNativeFontScaling() {
        val density = compose.activity.resources.displayMetrics.density
        var expectedLarge = 0.dp
        compose.setContent {
            Row {
                Column {
                    listOf(TextStyle.Default.fontSans(), TextStyle.Default.fontSerif(), TextStyle.Default.fontMono())
                        .forEachIndexed { index, style -> BasicText("A\nA\nA", Modifier.testTag("normal$index"), style.text(TW.TextSize.Base)) }
                }
                CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(density, fontScale = 2f)) {
                    expectedLarge = with(androidx.compose.ui.platform.LocalDensity.current) { (16.sp.toPx() * 1.5f * 3).toDp() }
                    Column {
                        listOf(TextStyle.Default.fontSans(), TextStyle.Default.fontSerif(), TextStyle.Default.fontMono())
                            .forEachIndexed { index, style -> BasicText("A\nA\nA", Modifier.testTag("large$index"), style.text(TW.TextSize.Base)) }
                    }
                }
            }
        }
        repeat(3) { index ->
            compose.onNodeWithTag("normal$index").assertHeightIsEqualTo(72.dp)
            compose.onNodeWithTag("large$index").assertHeightIsEqualTo(expectedLarge)
        }
    }

    @OptIn(androidx.compose.foundation.layout.ExperimentalFlexBoxApi::class)
    @Test fun nativeFlexWrapDirectionsRespectBothAxesAndRTL() {
        data class Case(val rtl: Boolean, val horizontal: Boolean, val reverse: Boolean, val wrapReverse: Boolean)
        val cases = listOf(false, true).flatMap { rtl -> listOf(false, true).flatMap { horizontal ->
            listOf(false, true).flatMap { reverse -> listOf(false, true).map { Case(rtl, horizontal, reverse, it) } }
        } }
        compose.setContent {
            Column {
                cases.withIndex().toList().chunked(4).forEach { row ->
                    Row {
                        row.forEach { (caseIndex, case) ->
                            CompositionLocalProvider(LocalLayoutDirection provides if (case.rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                                val direction = if (case.horizontal) {
                                    if (case.reverse) TW.FlexDirection.RowReverse else TW.FlexDirection.Row
                                } else if (case.reverse) TW.FlexDirection.ColumnReverse else TW.FlexDirection.Column
                                androidx.compose.foundation.layout.FlexBox(Modifier.size(10).testTag("case$caseIndex"),
                                    config = TW.flex(direction = direction,
                                        wrap = if (case.wrapReverse) TW.FlexWrap.WrapReverse else TW.FlexWrap.Wrap)) {
                                    repeat(4) { index ->
                                        Box(Modifier.size(5).flex { flexNone() }.testTag("case$caseIndex-item$index"))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        cases.forEachIndexed { caseIndex, case ->
            val box = compose.onNodeWithTag("case$caseIndex").getUnclippedBoundsInRoot()
            repeat(4) { index ->
                val main = if (case.reverse) 1 - index % 2 else index % 2
                val cross = if (case.wrapReverse) 1 - index / 2 else index / 2
                val x = if (case.horizontal) main else cross
                val y = if (case.horizontal) cross else main
                val item = compose.onNodeWithTag("case$caseIndex-item$index").getUnclippedBoundsInRoot()
                assertEquals("case$caseIndex item$index x", ((if (case.rtl) 1 - x else x) * 20).dp, item.left - box.left)
                assertEquals("case$caseIndex item$index y", (y * 20).dp, item.top - box.top)
            }
        }
    }

    private fun stripeBitmap(width: Int = 8, height: Int = 4): androidx.compose.ui.graphics.ImageBitmap {
        val density = compose.activity.resources.displayMetrics.density
        val bitmap = Bitmap.createBitmap((width * density).roundToInt(), (height * density).roundToInt(), Bitmap.Config.ARGB_8888)
        val colors = intArrayOf(android.graphics.Color.RED, android.graphics.Color.GREEN,
            android.graphics.Color.BLUE, android.graphics.Color.YELLOW)
        for (y in 0 until bitmap.height) for (x in 0 until bitmap.width) {
            bitmap.setPixel(x, y, colors[x * 4 / bitmap.width])
        }
        return bitmap.asImageBitmap()
    }

    @Test fun imageObjectFitRendersAllFiveModes() {
        val small = stripeBitmap()
        val large = stripeBitmap(80, 40)
        var clicks = 0
        compose.setContent {
            Column {
                Row {
                    TW.ObjectFit.entries.forEach { mode ->
                        Image(small, "Stripes", Modifier.size(10).bg(Color.White).testTag(mode.name).clickable { clicks++ },
                            contentScale = mode, alignment = ObjectPosition.Center,
                            filterQuality = androidx.compose.ui.graphics.FilterQuality.None)
                    }
                }
                Image(large, "Large stripes", Modifier.size(10).bg(Color.White).testTag("down"),
                    contentScale = TW.ObjectFit.ScaleDown, filterQuality = androidx.compose.ui.graphics.FilterQuality.None)
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(tag: String, x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        assertEquals(Color.White, at("Contain", 5, 5))
        assertEquals(Color.Red, at("Contain", 5, 20))
        assertEquals(Color.Green, at("Cover", 5, 5))
        assertEquals(Color.Blue, at("Cover", 35, 35))
        assertEquals(Color.Red, at("Fill", 5, 5))
        assertEquals(Color.Yellow, at("Fill", 35, 35))
        listOf("None", "ScaleDown").forEach { tag ->
            assertEquals(Color.White, at(tag, 5, 20))
            assertEquals(Color.Red, at(tag, 16, 20))
            assertEquals(Color.Blue, at(tag, 20, 20))
        }
        assertEquals(Color.White, at("down", 5, 5))
        assertEquals(Color.Red, at("down", 5, 20))
        compose.onNodeWithTag("Contain").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
            .assertContentDescriptionEquals("Stripes").performTouchInput { click(Offset(5 * density, 5 * density)) }
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @Test fun imagePositionUsesPhysicalFractionsAndClipsToItsBox() {
        val source = stripeBitmap()
        val positions = listOf(ObjectPosition.Left, ObjectPosition.Right, ObjectPosition(.25f), ObjectPosition(1.5f))
        compose.setContent {
            Column {
                listOf(LayoutDirection.Ltr, LayoutDirection.Rtl).forEachIndexed { directionIndex, direction ->
                    CompositionLocalProvider(LocalLayoutDirection provides direction) {
                        Row {
                            positions.forEachIndexed { index, position ->
                                Image(source, "Stripes", Modifier.size(10).bg(Color.White).testTag("position$directionIndex-$index"),
                                    contentScale = TW.ObjectFit.Cover, alignment = position,
                                    filterQuality = androidx.compose.ui.graphics.FilterQuality.None)
                            }
                        }
                        Row {
                            listOf(ObjectPosition.Top, ObjectPosition.Bottom).forEachIndexed { index, position ->
                                Image(source, "Stripes", Modifier.size(10).bg(Color.White).testTag("vertical$directionIndex-$index"),
                                    contentScale = TW.ObjectFit.Contain, alignment = position,
                                    filterQuality = androidx.compose.ui.graphics.FilterQuality.None)
                            }
                        }
                    }
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(direction: Int, position: Int, x: Int): Color {
            val bounds = compose.onNodeWithTag("position$direction-$position").fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + 20 * density))
        }
        repeat(2) { direction ->
            assertEquals(Color.Red, at(direction, 0, 5))
            assertEquals(Color.Green, at(direction, 0, 35))
            assertEquals(Color.Blue, at(direction, 1, 5))
            assertEquals(Color.Yellow, at(direction, 1, 35))
            assertEquals(Color.Red, at(direction, 2, 5))
            assertEquals(Color.Green, at(direction, 2, 15))
            assertEquals(Color.Blue, at(direction, 2, 35))
            assertEquals(Color.Yellow, at(direction, 3, 5))
            assertEquals(Color.White, at(direction, 3, 30))
            repeat(2) { position ->
                val bounds = compose.onNodeWithTag("vertical$direction-$position").fetchSemanticsNode().boundsInWindow
                fun vertical(y: Int) = captureColorAt(Offset(bounds.left + 5 * density, bounds.top + y * density))
                assertEquals(if (position == 0) Color.Red else Color.White, vertical(2))
                assertEquals(if (position == 0) Color.White else Color.Red, vertical(38))
            }
        }
    }

    @Test fun imageFitAndPositionUpdateWithNativeState() {
        val source = stripeBitmap()
        val mode = mutableStateOf(TW.ObjectFit.Contain)
        val position = mutableStateOf(ObjectPosition.Center)
        compose.setContent {
            Image(source, "Stripes", Modifier.size(10).bg(Color.White).testTag("image"),
                contentScale = mode.value, alignment = position.value,
                filterQuality = androidx.compose.ui.graphics.FilterQuality.None)
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag("image").fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        assertEquals(Color.White, at(5, 5))
        compose.runOnIdle { mode.value = TW.ObjectFit.Cover; position.value = ObjectPosition.Right }
        assertEquals(Color.Blue, at(5, 5))
        assertEquals(Color.Yellow, at(35, 35))
        compose.onNodeWithTag("image").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
            .assertContentDescriptionEquals("Stripes")
    }

    @OptIn(androidx.compose.foundation.layout.ExperimentalFlexBoxApi::class, androidx.compose.foundation.layout.ExperimentalGridApi::class)
    @Test fun themedGapsReflowNativeLayoutsAndKeepInputFocus() {
        val amount = mutableStateOf(8f)
        val x = TW.ThemeLength("gap-x", 4f)
        val y = TW.ThemeLength("gap-y", 4f)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kott")
            TWTheme(lengths = mapOf("gap-x" to amount.value, "gap-y" to amount.value + 4f)) {
                Column {
                    Row(horizontalArrangement = TW.gap(x)) {
                        Box(Modifier.width(20.dp).height(20.dp).testTag("gapFirst"))
                        BasicTextField(input, Modifier.width(80.dp).testTag("gapInput"))
                    }
                    androidx.compose.foundation.layout.FlexBox(
                        Modifier.width((40 + amount.value).dp).testTag("themeFlex"),
                        config = TW.flex(wrap = TW.FlexWrap.Wrap, items = TW.Align.Start,
                            contentAlignment = TW.AlignContent.Start).gapX(x).gapY(y)
                    ) {
                        repeat(3) { Box(Modifier.width(20.dp).height(20.dp).testTag("gapFlex$it")) }
                    }
                    val nativeConfig: androidx.compose.foundation.layout.GridConfigurationScope.() -> Unit = {
                        repeat(2) { column(20.dp); row(20.dp) }
                    }
                    androidx.compose.foundation.layout.Grid(
                        config = nativeConfig.gap(x).gapY(y), modifier = Modifier.testTag("nativeThemeGrid")
                    ) {
                        repeat(4) { Box(Modifier.width(20.dp).height(20.dp).testTag("nativeGapGrid$it")) }
                    }
                    androidx.compose.ui.layout.Layout(
                        content = { repeat(4) { Box(Modifier.width(20.dp).height(20.dp).testTag("gapGrid$it")) } },
                        modifier = Modifier.testTag("themeGrid"),
                        measurePolicy = TW.grid(
                            columns = List(2) { TW.GridTrack.Points(20f) },
                            rows = List(2) { TW.GridTrack.Points(20f) },
                            gapXTheme = x, gapYTheme = y
                        )
                    )
                }
            }
        }
        compose.onNodeWithTag("gapInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (value in listOf(8f, 16f, 4f)) {
            compose.runOnIdle { amount.value = value }
            val a = compose.onNodeWithTag("gapFirst").getUnclippedBoundsInRoot()
            val b = compose.onNodeWithTag("gapInput").getUnclippedBoundsInRoot()
            assertEquals(value.dp, b.left - a.right)
            val first = compose.onNodeWithTag("gapGrid0").getUnclippedBoundsInRoot()
            val second = compose.onNodeWithTag("gapGrid1").getUnclippedBoundsInRoot()
            val third = compose.onNodeWithTag("gapGrid2").getUnclippedBoundsInRoot()
            assertEquals(value.dp, second.left - first.right)
            assertEquals((value + 4).dp, third.top - first.bottom)
            val nativeFirst = compose.onNodeWithTag("nativeGapGrid0").getUnclippedBoundsInRoot()
            val nativeSecond = compose.onNodeWithTag("nativeGapGrid1").getUnclippedBoundsInRoot()
            val nativeThird = compose.onNodeWithTag("nativeGapGrid2").getUnclippedBoundsInRoot()
            assertEquals(value.dp, nativeSecond.left - nativeFirst.right)
            assertEquals((value + 4).dp, nativeThird.top - nativeFirst.bottom)
            val flexFirst = compose.onNodeWithTag("gapFlex0").getUnclippedBoundsInRoot()
            val flexSecond = compose.onNodeWithTag("gapFlex1").getUnclippedBoundsInRoot()
            val flexThird = compose.onNodeWithTag("gapFlex2").getUnclippedBoundsInRoot()
            assertEquals(value.dp, flexSecond.left - flexFirst.right)
            assertEquals((value + 4).dp, flexThird.top - flexFirst.bottom)
            compose.onNodeWithTag("gapInput").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("gapInput").performTextInput("XX")
        compose.onNodeWithTag("gapInput").assertTextEquals("KXXt")
    }

    @Test fun themedBordersUpdatePaletteOpacityAndLogicalEdges() {
        val color = mutableStateOf(Color.Red)
        val rtl = mutableStateOf(false)
        val token = TW.ThemeColor("edge", Color.Blue).opacityPercent(50f)
        compose.setContent {
            TWTheme(colors = mapOf("edge" to color.value)) {
                CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                    Column {
                        repeat(4) { index ->
                            Box(Modifier.width(60.dp).height(60.dp).bg(Color.White).testTag("themeBorder$index"), contentAlignment = androidx.compose.ui.AbsoluteAlignment.TopLeft) {
                                val effect = when (index) {
                                    0 -> Modifier.border(token, width = 4f)
                                    1 -> Modifier.borderS(token, width = 4f)
                                    2 -> Modifier.outline(token, width = 4f)
                                    else -> Modifier.ring(token, width = 4f, inset = true)
                                }
                                Box(Modifier.absoluteOffset(20.dp, 20.dp).width(20.dp).height(20.dp).then(effect).bg(Color.White))
                            }
                        }
                    }
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        for (rightToLeft in listOf(false, true)) for (value in listOf(Color.Red, Color.Green)) {
            compose.runOnIdle { color.value = value; rtl.value = rightToLeft }
            repeat(4) { index ->
                val bounds = compose.onNodeWithTag("themeBorder$index").fetchSemanticsNode().boundsInWindow
                val x = if (index == 2) 18 else if (index == 1 && rightToLeft) 38 else 21
                val actual = captureColorAt(Offset(bounds.left + x * density, bounds.top + 30 * density))
                assertEquals((value.red + 1) / 2, actual.red, .01f)
                assertEquals((value.green + 1) / 2, actual.green, .01f)
                assertEquals((value.blue + 1) / 2, actual.blue, .01f)
                if (index == 1) {
                    val other = if (rightToLeft) 21 else 38
                    assertEquals(Color.White, captureColorAt(Offset(bounds.left + other * density, bounds.top + 30 * density)))
                }
            }
        }
    }

    @Test fun themedMarginsReflowNativeRowsWithNegativeValuesAndRTL() {
        val amount = mutableStateOf(8f)
        val negative = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val token = TW.ThemeLength("gutter", 4f)
        compose.setContent {
            TWTheme(lengths = mapOf("gutter" to amount.value)) {
                CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                    Column {
                        Row(Modifier.width(100.dp).height(20.dp)) {
                            Box(Modifier.me(token, negative = negative.value).size(5).testTag("themeMarginFirst"))
                            Box(Modifier.size(5).testTag("themeMarginSecond"))
                        }
                        Box(Modifier.testTag("themeMarginAll").m(token, negative = negative.value)) { Box(Modifier.size(5)) }
                    }
                }
            }
        }
        for (rightToLeft in listOf(false, true)) for (shrink in listOf(false, true)) for (value in listOf(4f, 8f)) {
            compose.runOnIdle { rtl.value = rightToLeft; negative.value = shrink; amount.value = value }
            val a = compose.onNodeWithTag("themeMarginFirst").getUnclippedBoundsInRoot()
            val b = compose.onNodeWithTag("themeMarginSecond").getUnclippedBoundsInRoot()
            val margin = if (shrink) -value else value
            assertEquals(margin.dp, if (rightToLeft) a.left - b.right else b.left - a.right)
            compose.onNodeWithTag("themeMarginAll").assertWidthIsEqualTo((20 + 2 * margin).dp).assertHeightIsEqualTo((20 + 2 * margin).dp)
        }
    }

    @Test fun themedLengthsMeasureNativeSizesPaddingAndConstraints() {
        val size = mutableStateOf(24f)
        val token = TW.ThemeLength("control", 12f)
        val fallback = TW.ThemeLength("missing", 10f)
        compose.setContent {
            TWTheme(lengths = mapOf("control" to size.value, "inset" to 8f)) {
                Column {
                    Box(Modifier.w(token).h(fallback).testTag("themeSize"))
                    Box(Modifier.testTag("themePadding").p(TW.ThemeLength("inset", 0f))) { Box(Modifier.size(5)) }
                    Box(Modifier.minW(token).maxW(token).minH(token).maxH(token).testTag("themeConstraints"))
                    TWTheme(lengths = mapOf("control" to 16f)) {
                        Box(Modifier.size(token).testTag("themeSizeOverride"))
                        Box(Modifier.testTag("themeInheritedPadding").p(TW.ThemeLength("inset", 0f))) { Box(Modifier.size(5)) }
                    }
                    TWTheme(replace = true) { Box(Modifier.size(token).testTag("themeSizeFallback")) }
                }
            }
        }
        for (value in listOf(24f, 40f)) {
            compose.runOnIdle { size.value = value }
            compose.onNodeWithTag("themeSize").assertWidthIsEqualTo(value.dp).assertHeightIsEqualTo(10.dp)
            compose.onNodeWithTag("themePadding").assertWidthIsEqualTo(36.dp).assertHeightIsEqualTo(36.dp)
            compose.onNodeWithTag("themeConstraints").assertWidthIsEqualTo(value.dp).assertHeightIsEqualTo(value.dp)
            compose.onNodeWithTag("themeSizeOverride").assertWidthIsEqualTo(16.dp).assertHeightIsEqualTo(16.dp)
            compose.onNodeWithTag("themeInheritedPadding").assertWidthIsEqualTo(36.dp)
            compose.onNodeWithTag("themeSizeFallback").assertWidthIsEqualTo(12.dp)
        }
    }

    @Test fun themedPaddingKeepsPhysicalAndLogicalEdgesDistinctInRTL() {
        val rtl = mutableStateOf(false)
        val inset = TW.ThemeLength("inset", 8f)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Row {
                    Box(Modifier.width(100.dp).height(20.dp).testTag("logicalThemePadding").ps(inset)) { Box(Modifier.size(5).testTag("logicalThemeChild")) }
                    Box(Modifier.width(100.dp).height(20.dp).testTag("physicalThemePadding").pl(inset)) { Box(Modifier.size(5).testTag("physicalThemeChild")) }
                }
            }
        }
        for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft }
            val logical = compose.onNodeWithTag("logicalThemePadding").getUnclippedBoundsInRoot()
            val physical = compose.onNodeWithTag("physicalThemePadding").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) 72 else 8).dp, compose.onNodeWithTag("logicalThemeChild").getUnclippedBoundsInRoot().left - logical.left)
            assertEquals((if (rightToLeft) 80 else 8).dp, compose.onNodeWithTag("physicalThemeChild").getUnclippedBoundsInRoot().left - physical.left)
        }
    }

    @Test fun themedColorOpacityMultipliesResolvedAlphaAfterOverrides() {
        val override = mutableStateOf(false)
        val percent = mutableStateOf(50f)
        val token = TW.ThemeColor("tone", Color.Red.copy(alpha = .5f))
        compose.setContent {
            TWTheme(colors = if (override.value) mapOf("tone" to Color.Blue.copy(alpha = .5f)) else emptyMap()) {
                Box(Modifier.size(10).bg(Color.White)) {
                    Box(Modifier.size(10).bg(token.opacityPercent(80f).opacityPercent(percent.value)).testTag("alphaThemeColor"))
                }
            }
        }
        for (replace in listOf(false, true)) for (value in listOf(0f, 50f, 100f)) {
            compose.runOnIdle { override.value = replace; percent.value = value }
            val actual = captureCenterColor("alphaThemeColor")
            val pale = (255 * (1 - .5f * value / 100)).roundToInt()
            val expected = if (replace) listOf(pale, pale, 255) else listOf(255, pale, pale)
            val channels = listOf(actual.red, actual.green, actual.blue).map { (it * 255).roundToInt() }
            assertTrue(channels.zip(expected).all { (a, e) -> kotlin.math.abs(a - e) <= 1 })
        }
    }

    @Test fun themedContainerThresholdsRemainIndependentOfViewportBreakpoints() {
        val minimum = mutableStateOf(200f)
        val compact = TW.ThemeContainer("compact", 500f)
        compose.setContent {
            TWTheme(breakpoints = mapOf("sm" to 100f), containers = mapOf("sm" to minimum.value, "compact" to 120f)) {
                Column(Modifier.width(150.dp).bg(Color.White).queryContainer(name = "panel").queryViewport()) {
                    Box(Modifier.size(5).at(TW.Breakpoint.Sm) { bg(Color.Blue) }.testTag("independentViewportThreshold"))
                    Box(Modifier.size(5).atContainer(TW.Container.Sm, name = "panel") { bg(Color.Red) }.testTag("themeContainerThreshold"))
                    Box(Modifier.size(5).atContainer(compact, until = TW.ThemeContainer("wide", 180f)) { bg(Color.Green) }.testTag("customContainerThreshold"))
                    TWTheme(containers = mapOf("compact" to 160f)) {
                        Box(Modifier.size(5).atContainer(compact) { bg(Color.Red) }.testTag("innerContainerThreshold"))
                        Box(Modifier.size(5).atContainer(TW.Container.Sm) { bg(Color.Red) }.testTag("inheritedContainerThreshold"))
                    }
                    TWTheme(replace = true) {
                        Box(Modifier.size(5).atContainer(compact) { bg(Color.Red) }.testTag("resetContainerThreshold"))
                    }
                }
            }
        }
        for (value in listOf(200f, 150f, 100f)) {
            compose.runOnIdle { minimum.value = value }
            assertEquals(Color.Blue, captureCenterColor("independentViewportThreshold"))
            assertEquals(if (value <= 150) Color.Red else Color.White, captureCenterColor("themeContainerThreshold"))
            assertEquals(if (value <= 150) Color.Red else Color.White, captureCenterColor("inheritedContainerThreshold"))
            assertEquals(Color.Green, captureCenterColor("customContainerThreshold"))
            assertEquals(Color.White, captureCenterColor("innerContainerThreshold"))
            assertEquals(Color.White, captureCenterColor("resetContainerThreshold"))
        }
    }

    @Test fun themedBreakpointsApplyToExplicitAndMeasuredWidths() {
        val minimum = mutableStateOf(100f)
        val custom = TW.ThemeBreakpoint("compact", 500f)
        compose.setContent {
            TWTheme(breakpoints = mapOf("md" to minimum.value, "lg" to 200f, "compact" to 120f)) {
                Column(Modifier.width(150.dp).bg(Color.White).queryViewport()) {
                    Box(Modifier.size(5).at(TW.Breakpoint.Md, until = TW.Breakpoint.Lg) { bg(Color.Red) }.testTag("themeAutoBreakpoint"))
                    Box(Modifier.size(5).at(TW.Breakpoint.Md, until = TW.Breakpoint.Lg, width = 150f) { bg(Color.Red) }.testTag("themeExplicitBreakpoint"))
                    Box(Modifier.size(5).below(TW.Breakpoint.Md) { bg(Color.Blue) }.testTag("themeMaxBreakpoint"))
                    TWTheme(breakpoints = mapOf("md" to 160f)) {
                        Box(Modifier.size(5).at(custom) { bg(Color.Green) }.testTag("inheritedCustomBreakpoint"))
                        Box(Modifier.size(5).below(TW.Breakpoint.Md, width = 150f) { bg(Color.Blue) }.testTag("innerCustomBreakpoint"))
                    }
                    TWTheme(replace = true) {
                        Box(Modifier.size(5).at(custom) { bg(Color.Green) }.testTag("resetCustomBreakpoint"))
                    }
                }
            }
        }
        for (value in listOf(100f, 150f, 160f)) {
            compose.runOnIdle { minimum.value = value }
            val match = value <= 150
            assertEquals(if (match) Color.Red else Color.White, captureCenterColor("themeAutoBreakpoint"))
            assertEquals(if (match) Color.Red else Color.White, captureCenterColor("themeExplicitBreakpoint"))
            assertEquals(if (match) Color.White else Color.Blue, captureCenterColor("themeMaxBreakpoint"))
            assertEquals(Color.Green, captureCenterColor("inheritedCustomBreakpoint"))
            assertEquals(Color.Blue, captureCenterColor("innerCustomBreakpoint"))
            assertEquals(Color.White, captureCenterColor("resetCustomBreakpoint"))
        }
    }

    @Test fun colorThemesExtendOverrideReplaceAndKeepNativeInput() {
        val replace = mutableStateOf(false)
        val innerColor = mutableStateOf(Color.Blue)
        val opacity = mutableStateOf(100f)
        val brand = TW.ThemeColor("brand", Color.White)
        val accent = TW.ThemeColor("accent", Color.White)
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            TWTheme(mapOf("brand" to Color.Red, "accent" to Color.Green)) {
                Column(Modifier.width(150.dp).queryContainer()) {
                    Box(Modifier.size(5).bg(brand).testTag("outerThemeColor"))
                    TWTheme(mapOf("brand" to innerColor.value), replace = replace.value, breakpoints = mapOf("md" to if (replace.value) 100f else 200f), containers = mapOf("sm" to if (replace.value) 100f else 200f), lengths = mapOf("inputInset" to if (replace.value) 4f else 0f, "inputMargin" to if (replace.value) 4f else 0f)) {
                        Box(Modifier.size(5).bg(brand).testTag("innerThemeColor"))
                        Box(Modifier.size(5).bg(accent).testTag("inheritedThemeColor"))
                        Box(Modifier.size(5).bg(TW.ThemeColor("missing", Color.Green)).testTag("fallbackThemeColor"))
                        BasicText("I", Modifier.testTag("themeForeground"), style = TextStyle(fontSize = 32.sp).fontMono().text(brand))
                        BasicText("I", Modifier.testTag("themeReference"), style = TextStyle(fontSize = 32.sp).fontMono().text(innerColor.value))
                        state = rememberTextFieldState()
                        BasicTextField(state, Modifier.width(150.dp).at(TW.Breakpoint.Md, width = 150f) { p(1) }.atContainer(TW.Container.Sm) { py(1) }.p(TW.ThemeLength("inputInset", 0f)).mx(TW.ThemeLength("inputMargin", 0f), negative = true).borderS(brand.opacityPercent(opacity.value), width = 2f).ring(brand.opacityPercent(opacity.value), inset = true).bg(accent.opacityPercent(opacity.value)).testTag("themedInput"), textStyle = TextStyle.Default.text(brand.opacityPercent(opacity.value)))
                    }
                }
            }
        }
        compose.onNodeWithTag("themedInput").performTextInput("Kept")
        compose.onNodeWithTag("themedInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (reset in listOf(false, true, false)) {
            compose.runOnIdle { replace.value = reset }
            assertEquals(Color.Red, captureCenterColor("outerThemeColor"))
            assertEquals(Color.Blue, captureCenterColor("innerThemeColor"))
            assertEquals(captureCenterColor("themeReference"), captureCenterColor("themeForeground"))
            assertEquals(if (reset) Color.White else Color.Green, captureCenterColor("inheritedThemeColor"))
            assertEquals(Color.Green, captureCenterColor("fallbackThemeColor"))
            compose.onNodeWithTag("themedInput").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), state.selection) }
        }
        compose.runOnIdle { innerColor.value = Color.Green; opacity.value = 50f }
        assertEquals(Color.Green, captureCenterColor("innerThemeColor"))
        assertEquals(captureCenterColor("themeReference"), captureCenterColor("themeForeground"))
        compose.onNodeWithTag("themedInput").assertIsFocused()
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), state.selection) }
        compose.onNodeWithTag("themedInput").performTextInput("XX")
        compose.onNodeWithTag("themedInput").assertTextEquals("KXXt")
    }

    @Test fun groupConditionsMatchAnyEligibleAncestorAndKeepConjunctionsTogether() {
        val checked = mutableStateOf(true)
        compose.setContent {
            Column(Modifier.bg(Color.White).group(name = "shared", checked = checked.value)) {
                Column(Modifier.group(name = "shared", selected = true, invalid = true)) {
                    Box(Modifier.size(5).groupChecked(name = "shared") { bg(Color.Green) }.testTag("outerGroupChecked"))
                    Box(Modifier.size(5).groupWhen(TW.GroupCondition.All(listOf(TW.GroupCondition.Checked, TW.GroupCondition.Not(TW.GroupCondition.Invalid))), name = "shared") { bg(Color.Green) }.testTag("groupAndNot"))
                    Box(Modifier.size(5).groupWhen(TW.GroupCondition.Any(listOf(TW.GroupCondition.Checked, TW.GroupCondition.Selected)), name = "shared") { bg(Color.Green) }.testTag("groupOr"))
                    Box(Modifier.size(5).groupWhen(TW.GroupCondition.All(listOf(TW.GroupCondition.Checked, TW.GroupCondition.Selected)), name = "shared") { bg(Color.Green) }.testTag("sameGroupConjunction"))
                    Box(Modifier.size(5).groupWhen(TW.GroupCondition.Not(TW.GroupCondition.Checked), name = "missing") { bg(Color.Green) }.testTag("missingNegatedGroup"))
                }
                Column(Modifier.group(checked = checked.value)) {
                    Box(Modifier.size(5).groupChecked { bg(Color.Green) }.group().testTag("unnamedAncestorGroup"))
                }
            }
        }
        assertEquals(Color.Green, captureCenterColor("outerGroupChecked"))
        assertEquals(Color.Green, captureCenterColor("groupAndNot"))
        assertEquals(Color.Green, captureCenterColor("groupOr"))
        assertEquals(Color.White, captureCenterColor("sameGroupConjunction"))
        assertEquals(Color.White, captureCenterColor("missingNegatedGroup"))
        assertEquals(Color.Green, captureCenterColor("unnamedAncestorGroup"))
        compose.runOnIdle { checked.value = false }
        assertEquals(Color.White, captureCenterColor("outerGroupChecked"))
        assertEquals(Color.White, captureCenterColor("groupAndNot"))
        assertEquals(Color.Green, captureCenterColor("groupOr"))
    }

    @Test fun groupCheckedSelectedAndInvalidUseNativeControlState() {
        val checked = mutableStateOf(false)
        val selected = mutableStateOf(false)
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            state = rememberTextFieldState("Kept")
            Column(Modifier.width(200.dp).bg(Color.White).group(checked = checked.value, selected = selected.value, invalid = state.text.length < 5)) {
                Box(Modifier.size(5).toggleable(checked.value, role = Role.Checkbox, onValueChange = { checked.value = it }).testTag("groupCheckbox"))
                Box(Modifier.size(5).selectable(selected.value, role = Role.Tab, onClick = { selected.value = !selected.value }).testTag("groupTab"))
                Box(Modifier.size(5).groupChecked { bg(Color.Green) }.testTag("checkedGroupStyle"))
                Box(Modifier.size(5).groupSelected { bg(Color.Blue) }.testTag("selectedGroupStyle"))
                Box(Modifier.size(5).groupInvalid { bg(Color.Red) }.testTag("invalidGroupStyle"))
                BasicTextField(state, Modifier.width(150.dp).groupWhen(TW.GroupCondition.All(listOf(TW.GroupCondition.Checked, TW.GroupCondition.Not(TW.GroupCondition.Disabled)))) { p(1) }.groupInvalid { bg(Color.Yellow) }.testTag("validatedGroupInput"))
            }
        }
        compose.onNodeWithTag("validatedGroupInput").performClick()
        compose.onNodeWithTag("validatedGroupInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        assertEquals(Color.White, captureCenterColor("checkedGroupStyle"))
        assertEquals(Color.White, captureCenterColor("selectedGroupStyle"))
        assertEquals(Color.Red, captureCenterColor("invalidGroupStyle"))
        compose.onNodeWithTag("groupCheckbox").performClick().assertIsOn()
        compose.onNodeWithTag("groupTab").performClick().assertIsSelected()
        assertEquals(Color.Green, captureCenterColor("checkedGroupStyle"))
        assertEquals(Color.Blue, captureCenterColor("selectedGroupStyle"))
        compose.onNodeWithTag("validatedGroupInput").assertIsFocused().assertTextEquals("Kept")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), state.selection) }
        compose.onNodeWithTag("validatedGroupInput").performTextInput("XX!")
        compose.onNodeWithTag("validatedGroupInput").assertTextEquals("KXX!t")
        assertEquals(Color.White, captureCenterColor("invalidGroupStyle"))
    }

    @Test fun groupPressedAndDisabledFollowTheNativeClickable() {
        val source = MutableInteractionSource()
        val enabled = mutableStateOf(true)
        var clicks = 0
        compose.setContent {
            Column(Modifier.width(100.dp).height(60.dp).bg(Color.White).group(name = "button", source = source, enabled = enabled.value)
                .clickable(interactionSource = source, indication = null, enabled = enabled.value) { clicks++ }.testTag("pressedGroup")) {
                Box(Modifier.size(5).groupPressed(name = "button") { bg(Color.Red) }.testTag("groupPressStyle"))
                Box(Modifier.size(5).groupDisabled(name = "button") { bg(Color.Blue) }.testTag("groupDisabledStyle"))
            }
        }
        compose.onNodeWithTag("pressedGroup").performTouchInput { down(center) }
        assertEquals(Color.Red, captureCenterColor("groupPressStyle", useUnmergedTree = true))
        compose.onNodeWithTag("pressedGroup").performTouchInput { up() }
        assertEquals(Color.White, captureCenterColor("groupPressStyle", useUnmergedTree = true))
        compose.runOnIdle { assertEquals(1, clicks); enabled.value = false }
        assertEquals(Color.Blue, captureCenterColor("groupDisabledStyle", useUnmergedTree = true))
        compose.onNodeWithTag("pressedGroup").performTouchInput { click(center) }
        assertEquals(Color.White, captureCenterColor("groupPressStyle", useUnmergedTree = true))
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @Test fun groupFocusFollowsTheNativeTextFieldWithoutResettingItsInput() {
        val source = MutableInteractionSource()
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        lateinit var focusManager: androidx.compose.ui.focus.FocusManager
        compose.setContent {
            focusManager = androidx.compose.ui.platform.LocalFocusManager.current
            state = rememberTextFieldState()
            Column(Modifier.width(200.dp).bg(Color.White).group(name = "field", source = source)) {
                Box(Modifier.size(5).groupFocus(name = "field") { bg(Color.Green) }.testTag("groupFocusStyle"))
                BasicTextField(state, Modifier.width(150.dp).groupFocus(name = "field") { p(1) }.testTag("groupFocusInput"), interactionSource = source)
            }
        }
        assertEquals(Color.White, captureCenterColor("groupFocusStyle"))
        compose.onNodeWithTag("groupFocusInput").performTextInput("Kept")
        compose.onNodeWithTag("groupFocusInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        assertEquals(Color.Green, captureCenterColor("groupFocusStyle"))
        compose.onNodeWithTag("groupFocusInput").assertIsFocused()
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), state.selection); focusManager.clearFocus() }
        assertEquals(Color.White, captureCenterColor("groupFocusStyle"))
        compose.onNodeWithTag("groupFocusInput").performClick()
        compose.onNodeWithTag("groupFocusInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        compose.onNodeWithTag("groupFocusInput").performTextInput("!")
        compose.onNodeWithTag("groupFocusInput").assertIsFocused()
        compose.runOnIdle { assertEquals("K!t", state.text.toString()) }
    }

    @Test fun groupHoverFollowsNativeMouseEventsWithoutBlockingChildClicks() {
        var clicks = 0
        compose.setContent {
            Box(Modifier.size(20).bg(Color.White).group().testTag("mouseGroup")) {
                Box(Modifier.size(10).groupHover { bg(Color.Red) }.clickable { clicks++ }.testTag("mouseGroupChild"))
            }
        }
        assertEquals(Color.White, captureCenterColor("mouseGroupChild"))
        compose.onNodeWithTag("mouseGroup").performMouseInput { enter(center) }
        assertEquals(Color.Red, captureCenterColor("mouseGroupChild"))
        compose.onNodeWithTag("mouseGroupChild").performMouseInput { click(center) }
        compose.runOnIdle { assertEquals(1, clicks) }
        compose.onNodeWithTag("mouseGroup").performMouseInput { exit() }
        assertEquals(Color.White, captureCenterColor("mouseGroupChild"))
    }

    @Test fun groupHoverSelectsNamedParentAndKeepsNativeInput() {
        val outerSource = MutableInteractionSource()
        val innerSource = MutableInteractionSource()
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            Column(Modifier.width(200.dp).bg(Color.White).group(name = "outer", source = outerSource)) {
                Column(Modifier.group(name = "inner", source = innerSource)) {
                    Box(Modifier.size(5).groupHover { bg(Color.Red) }.testTag("nearestGroupHover"))
                    Box(Modifier.size(5).groupHover(name = "outer") { motionSafe { bg(Color.Green) } }.testTag("namedGroupHover"))
                    Box(Modifier.size(5).groupHover(name = "missing") { bg(Color.Red) }.testTag("missingGroupHover"))
                    state = rememberTextFieldState()
                    BasicTextField(state, Modifier.width(150.dp).groupHover(name = "outer") { p(1) }.testTag("groupInput"))
                }
            }
        }
        compose.onNodeWithTag("groupInput").performTextInput("Kept")
        compose.onNodeWithTag("groupInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        val enter = androidx.compose.foundation.interaction.HoverInteraction.Enter()
        compose.runOnIdle { assertTrue(outerSource.tryEmit(enter)) }
        compose.waitForIdle()
        assertEquals(Color.White, captureCenterColor("nearestGroupHover"))
        assertEquals(Color.Green, captureCenterColor("namedGroupHover"))
        assertEquals(Color.White, captureCenterColor("missingGroupHover"))
        compose.onNodeWithTag("groupInput").assertIsFocused().assertTextEquals("Kept")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), state.selection) }
        compose.runOnIdle { assertTrue(outerSource.tryEmit(androidx.compose.foundation.interaction.HoverInteraction.Exit(enter))) }
        compose.waitForIdle()
        assertEquals(Color.White, captureCenterColor("namedGroupHover"))
        compose.onNodeWithTag("groupInput").performTextInput("XX")
        compose.onNodeWithTag("groupInput").assertTextEquals("KXXt")
    }

    @Test fun viewportVariantsUseMeasuredRootBoundsIndependentlyOfContainers() {
        val width = mutableStateOf(768)
        val square = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides androidx.compose.ui.unit.Density(.25f, 1f)) {
                Column(Modifier.width(width.value.dp).height((if (square.value) width.value else 200).dp).bg(Color.White).queryViewport()) {
                    Box(Modifier.size(2).at(TW.Breakpoint.Md, until = TW.Breakpoint.Lg) { bg(Color.Red) }.testTag("autoViewportRange"))
                    Box(Modifier.size(2).below(TW.Breakpoint.Md) { bg(Color.Green) }.testTag("autoViewportBelow"))
                    Box(Modifier.size(2).portrait { bg(Color.Blue) }.testTag("autoViewportPortrait"))
                    Box(Modifier.size(2).atContainer(minWidth = 200f) { bg(Color.Red) }.testTag("viewportIsNotContainer"))
                    Column(Modifier.width(100.dp).height(40.dp).queryContainer(size = true)) {
                        Box(Modifier.size(2).at(TW.Breakpoint.Md, until = TW.Breakpoint.Lg) { bg(Color.Red) }.testTag("viewportInsideContainer"))
                        Box(Modifier.size(2).atContainer(minWidth = 200f) { bg(Color.Red) }.testTag("containerRemainsIndependent"))
                    }
                }
            }
        }
        for (value in listOf(764, 768, 1020, 1024)) {
            compose.runOnIdle { width.value = value }
            val range = if (value >= 768 && value < 1024) Color.Red else Color.White
            assertEquals(range, captureCenterColor("autoViewportRange"))
            assertEquals(range, captureCenterColor("viewportInsideContainer"))
            assertEquals(if (value < 768) Color.Green else Color.White, captureCenterColor("autoViewportBelow"))
            assertEquals(Color.White, captureCenterColor("autoViewportPortrait"))
            assertEquals(Color.White, captureCenterColor("viewportIsNotContainer"))
            assertEquals(Color.White, captureCenterColor("containerRemainsIndependent"))
        }
        compose.runOnIdle { square.value = true }
        assertEquals(Color.Blue, captureCenterColor("autoViewportPortrait"))
    }

    @Test fun orientationVariantsTreatSquaresAsPortraitAndUseEligibleContainers() {
        val height = mutableStateOf(200)
        compose.setContent {
            Column(Modifier.width(200.dp).height(height.value.dp).bg(Color.White).queryContainer(size = true)) {
                Column(Modifier.width(100.dp).height(40.dp).queryContainer()) {
                    Box(Modifier.size(2).atContainer(orientation = TW.Orientation.Portrait) { bg(Color.Red) }.testTag("portraitContainer"))
                    Box(Modifier.size(2).atContainer(orientation = TW.Orientation.Landscape) { bg(Color.Blue) }.testTag("landscapeContainer"))
                    Box(Modifier.size(2).portrait(width = 200f, height = height.value.toFloat()) { bg(Color.Red) }.testTag("portraitDimensions"))
                    Box(Modifier.size(2).landscape(width = 200f, height = height.value.toFloat()) { bg(Color.Blue) }.testTag("landscapeDimensions"))
                }
            }
        }
        for (value in listOf(200, 199, 201)) {
            compose.runOnIdle { height.value = value }
            assertEquals(if (value >= 200) Color.Red else Color.White, captureCenterColor("portraitContainer"))
            assertEquals(if (value < 200) Color.Blue else Color.White, captureCenterColor("landscapeContainer"))
            assertEquals(if (value >= 200) Color.Red else Color.White, captureCenterColor("portraitDimensions"))
            assertEquals(if (value < 200) Color.Blue else Color.White, captureCenterColor("landscapeDimensions"))
        }
    }

    @Test fun containerHeightQueriesSelectTheNearestEligibleSizeContainer() {
        val height = mutableStateOf(200)
        compose.setContent {
            Column(Modifier.bg(Color.White).horizontalScroll(rememberScrollState()).width(400.dp).height(height.value.dp).queryContainer(name = "main", size = true)) {
                Column(Modifier.width(100.dp).height(40.dp).queryContainer(name = "panel")) {
                    Box(Modifier.size(2).atContainer(minHeight = 150f, maxHeight = 250f) { bg(Color.Red) }.testTag("heightAncestor"))
                    Box(Modifier.size(2).atContainer(minHeight = 150f, name = "panel") { bg(Color.Red) }.testTag("heightInline"))
                    Box(Modifier.size(2).atContainer(minWidth = 384f, minHeight = 150f, maxHeight = 250f) { bg(Color.Blue) }.testTag("bothContainerAxes"))
                    Box(Modifier.size(2).atContainer(minWidth = 384f) { bg(Color.Red) }.testTag("widthStillNearest"))
                }
            }
        }
        for (value in listOf(200, 250, 149, 150)) {
            compose.runOnIdle { height.value = value }
            val matches = value >= 150 && value < 250
            assertEquals(if (matches) Color.Red else Color.White, captureCenterColor("heightAncestor"))
            assertEquals(if (matches) Color.Blue else Color.White, captureCenterColor("bothContainerAxes"))
            assertEquals(Color.White, captureCenterColor("heightInline"))
            assertEquals(Color.White, captureCenterColor("widthStillNearest"))
        }
    }

    @Test fun containerVariantsFollowNearestNativeBoundsAndResize() {
        val width = mutableStateOf(300)
        compose.setContent {
            Column(Modifier.bg(Color.White).horizontalScroll(rememberScrollState()).width(400.dp).queryContainer(name = "main")) {
                Box(Modifier.size(10).atContainer(TW.Container.Sm) { bg(Color.Red) }.testTag("outerContainerMatch"))
                Column(Modifier.width(width.value.dp).queryContainer(name = "panel")) {
                    Box(Modifier.size(10).atContainer(minWidth = 300f, maxWidth = 350f) { bg(Color.Red) }.testTag("innerContainerMatch"))
                    Box(Modifier.size(10).atContainer(TW.Container.Sm) { bg(Color.Green) }.testTag("nearestContainerMatch"))
                    Box(Modifier.size(10).atContainer(TW.Container.Sm, name = "main") { bg(Color.Blue) }.testTag("namedAncestorMatch"))
                    Box(Modifier.size(10).atContainer(TW.Container.Sm, name = "missing") { bg(Color.Red) }.testTag("missingContainerMatch"))
                    Column(Modifier.width(200.dp).queryContainer(name = "main")) {
                        Box(Modifier.size(10).atContainer(TW.Container.Sm, name = "main") { bg(Color.Red) }.testTag("shadowedContainerMatch"))
                    }
                }
            }
        }
        assertEquals(Color.Red, captureCenterColor("outerContainerMatch"))
        assertEquals(Color.Blue, captureCenterColor("namedAncestorMatch"))
        assertEquals(Color.White, captureCenterColor("missingContainerMatch"))
        assertEquals(Color.White, captureCenterColor("shadowedContainerMatch"))
        assertEquals(Color.Red, captureCenterColor("innerContainerMatch"))
        assertEquals(Color.White, captureCenterColor("nearestContainerMatch"))
        compose.runOnIdle { width.value = 350 }
        assertEquals(Color.White, captureCenterColor("innerContainerMatch"))
        compose.runOnIdle { width.value = 400 }
        assertEquals(Color.Green, captureCenterColor("nearestContainerMatch"))
        compose.runOnIdle { width.value = 299 }
        assertEquals(Color.White, captureCenterColor("innerContainerMatch"))
    }

    @Test fun widthRangeVariantsUseInclusiveMinimumAndExclusiveMaximum() {
        val width = mutableStateOf(767.5f)
        compose.setContent {
            Column {
                Box(Modifier.size(20).bg(Color.White)) {
                    Box(Modifier.size(20).at(TW.Breakpoint.Md, until = TW.Breakpoint.Lg, width = width.value) { bg(Color.Red) }
                        .below(TW.Breakpoint.Md, width = width.value) { bg(Color.Green) }.testTag("tokenWidthRange"))
                }
                Box(Modifier.size(20).bg(Color.White)) {
                    Box(Modifier.size(20).at(minWidth = 768f, maxWidth = 1024f, width = width.value) { bg(Color.Red) }.testTag("customWidthRange"))
                }
            }
        }
        for (value in listOf(767.5f, 768f, 1023.5f, 1024f)) {
            compose.runOnIdle { width.value = value }
            assertEquals(if (value < 768) Color.Green else if (value < 1024) Color.Red else Color.White, captureCenterColor("tokenWidthRange"))
            assertEquals(if (value >= 768 && value < 1024) Color.Red else Color.White, captureCenterColor("customWidthRange"))
        }
    }

    @Test fun nativeTextDecorationsCombineAndClearWithoutChangingSize() {
        val mode = mutableStateOf(0)
        compose.setContent {
            var style = TextStyle(color = Color.Black, fontSize = 32.sp, fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace)
                .textDecoration(underline = mode.value == 1 || mode.value >= 3, lineThrough = mode.value == 2 || mode.value >= 3)
            if (mode.value == 4) style = style.noUnderline()
            if (mode.value == 5) style = style.underlineText().lineThrough()
            Box(Modifier.width(200.dp).height(60.dp).bg(Color.White)) {
                BasicText("X    X", Modifier.testTag("decorationText"), style = style)
            }
        }
        fun rows(): Set<Int> {
            val bounds = compose.onNodeWithTag("decorationText").fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    (bounds.top.roundToInt() until bounds.bottom.roundToInt()).filter {
                        android.graphics.Color.red(bitmap.getPixel(bounds.center.x.roundToInt(), it)) < 128
                    }.map { it - bounds.top.roundToInt() }.toSet()
                } finally { bitmap.recycle() }
            }
        }
        val plain = compose.onNodeWithTag("decorationText").getUnclippedBoundsInRoot()
        compose.runOnIdle { mode.value = 1 }; val under = rows()
        compose.runOnIdle { mode.value = 2 }; val strike = rows()
        compose.runOnIdle { mode.value = 3 }; val both = rows()
        assertEquals(plain, compose.onNodeWithTag("decorationText").getUnclippedBoundsInRoot())
        assertTrue(under.isNotEmpty() && strike.isNotEmpty())
        assertTrue(under.intersect(strike).isEmpty())
        assertTrue(both.containsAll(under + strike))
        compose.runOnIdle { mode.value = 4 }; assertTrue(rows().isEmpty())
        compose.runOnIdle { mode.value = 5 }; assertEquals(strike, rows())
    }

    @Test fun oversizedFractionsRespectLogicalOverflowAndExplicitClipping() {
        val rtl = mutableStateOf(false)
        val fraction = mutableStateOf(1.5f)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Column {
                    repeat(2) { index ->
                        Box(Modifier.width(80.dp).height(80.dp).bg(Color.White).testTag("fractionOverflow$index"),
                            contentAlignment = androidx.compose.ui.AbsoluteAlignment.TopLeft) {
                            Box(Modifier.absoluteOffset(20.dp, 20.dp).width(40.dp).height(40.dp)
                                .then(if (index == 1) Modifier.clip(androidx.compose.ui.graphics.RectangleShape) else Modifier)) {
                                Box(Modifier.wFraction(fraction.value).hFraction(fraction.value).bg(Color.Red).testTag("fractionOversize$index"))
                            }
                        }
                    }
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        for (rightToLeft in listOf(false, true)) for (value in listOf(1.5f, .5f, 1.5f)) {
            compose.runOnIdle { rtl.value = rightToLeft; fraction.value = value }
            repeat(2) { index ->
                compose.onNodeWithTag("fractionOversize$index").assertWidthIsEqualTo((40 * value).dp)
                    .assertHeightIsEqualTo((40 * value).dp)
                val bounds = compose.onNodeWithTag("fractionOverflow$index").fetchSemanticsNode().boundsInWindow
                val x = if (rightToLeft) 10 else 70
                val actual = captureColorAt(Offset(bounds.left + x * density, bounds.top + 70 * density))
                assertEquals(if (index == 0 && value > 1) Color.Red else Color.White, actual)
            }
        }
    }

    @Test fun physicalTextAlignmentRespectsRTLAndPreservesNativeInput() {
        val rtl = mutableStateOf(false)
        val mode = mutableStateOf(0)
        var layout: androidx.compose.ui.text.TextLayoutResult? = null
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kott")
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val style = when (mode.value) {
                    0 -> TextStyle.Default.textLeft()
                    1 -> TextStyle.Default.textRight()
                    2 -> TextStyle.Default.textStart()
                    else -> TextStyle.Default.textEnd()
                }
                Column {
                    BasicText("MMMMMMMM\nI", Modifier.width(160.dp), style = style.copy(fontSize = 20.sp),
                        onTextLayout = { layout = it })
                    BasicTextField(input, Modifier.width(160.dp).testTag("alignmentInput"), textStyle = style)
                }
            }
        }
        compose.onNodeWithTag("alignmentInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (rightToLeft in listOf(false, true)) for (alignment in 0..3) {
            compose.runOnIdle { rtl.value = rightToLeft; mode.value = alignment }
            compose.runOnIdle {
                val result = requireNotNull(layout)
                val right = alignment == 1 || alignment == 2 && rightToLeft || alignment == 3 && !rightToLeft
                if (right) assertEquals(result.size.width.toFloat(), result.getLineRight(1), 1f)
                else assertEquals(0f, result.getLineLeft(1), 1f)
                assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection)
            }
            compose.onNodeWithTag("alignmentInput").assertIsFocused().assertTextEquals("Kott")
        }
        compose.onNodeWithTag("alignmentInput").performTextInput("XX")
        compose.onNodeWithTag("alignmentInput").assertTextEquals("KXXt")
    }

    @Test fun disabledHyphenationDoesNotUseSoftHyphensOrChangeText() {
        val source = "ack\u00ADnowledge\u00ADment"
        var result: androidx.compose.ui.text.TextLayoutResult? = null
        compose.setContent {
            BasicText(source, Modifier.width(100.dp).testTag("manualHyphenation"),
                style = TextStyle(fontSize = 20.sp,
                    localeList = androidx.compose.ui.text.intl.LocaleList("en-US"),
                    lineBreak = androidx.compose.ui.text.style.LineBreak.Paragraph).hyphensNone(),
                onTextLayout = { result = it })
        }
        compose.onNodeWithTag("manualHyphenation").assertTextEquals(source)
        compose.runOnIdle {
            val layout = requireNotNull(result)
            assertTrue(layout.lineCount > 1)
            assertTrue("Disabled hyphenation must not wrap at the soft hyphen", layout.getLineEnd(0) != 4)
            assertEquals(source, layout.layoutInput.text.text)
        }
    }

    @Test fun automaticHyphenationChangesNativeLineBreaks() {
        val enabled = mutableStateOf(false)
        var result: androidx.compose.ui.text.TextLayoutResult? = null
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kept")
            val base = TextStyle(fontSize = 20.sp,
                localeList = androidx.compose.ui.text.intl.LocaleList("en-US")).hyphensNone()
            val style = base.variant(enabled.value) { hyphensAuto() }
            Column {
                BasicText("acknowledgement acknowledgement acknowledgement", Modifier.width(100.dp),
                    style = style, onTextLayout = { result = it })
                BasicTextField(input, Modifier.width(100.dp).testTag("hyphenationInput"), textStyle = style)
            }
        }
        compose.onNodeWithTag("hyphenationInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        val manual = compose.runOnIdle {
            val layout = requireNotNull(result)
            (0 until layout.lineCount).map { layout.getLineEnd(it) }
        }
        compose.runOnIdle { enabled.value = true }
        compose.runOnIdle {
            val layout = requireNotNull(result)
            val automatic = (0 until layout.lineCount).map { layout.getLineEnd(it) }
            assertTrue("Automatic hyphenation must change native line breaks: $manual / $automatic", manual != automatic)
            assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection)
        }
        compose.onNodeWithTag("hyphenationInput").assertIsFocused().assertTextEquals("Kept")
        compose.runOnIdle { enabled.value = false }
        compose.runOnIdle {
            val layout = requireNotNull(result)
            assertEquals(manual, (0 until layout.lineCount).map { layout.getLineEnd(it) })
            assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection)
        }
        compose.onNodeWithTag("hyphenationInput").assertIsFocused().performTextInput("XX")
        compose.onNodeWithTag("hyphenationInput").assertTextEquals("KXXt")
    }

    @Test fun justifiedTextUsesNativeParagraphLayoutAndKeepsInput() {
        val enabled = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val scale = mutableStateOf(1f)
        var layout: androidx.compose.ui.text.TextLayoutResult? = null
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kept")
            val density = LocalDensity.current.density
            CompositionLocalProvider(LocalDensity provides androidx.compose.ui.unit.Density(density, scale.value),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val style = TextStyle(fontSize = 20.sp).textStart().variant(enabled.value) { textJustify() }
                Column {
                    BasicText("alpha beta gamma delta epsilon alpha beta gamma delta epsilon", Modifier.width(160.dp),
                        style = style, onTextLayout = { layout = it })
                    BasicTextField(input, Modifier.width(160.dp).testTag("justifiedInput"), textStyle = style)
                }
            }
        }
        compose.onNodeWithTag("justifiedInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (rightToLeft in listOf(false, true)) for (fontScale in listOf(1f, 1.5f))
            for (justify in listOf(false, true, false)) {
            compose.runOnIdle { rtl.value = rightToLeft; scale.value = fontScale; enabled.value = justify }
            compose.runOnIdle {
                val result = requireNotNull(layout)
                assertTrue(result.lineCount > 1)
                val lineWidth = result.getLineRight(0) - result.getLineLeft(0)
                if (justify) assertEquals(result.size.width.toFloat(), lineWidth, 1f)
                else assertTrue(lineWidth < result.size.width - 1)
                assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection)
            }
            compose.onNodeWithTag("justifiedInput").assertIsFocused().assertTextEquals("Kept")
        }
        compose.onNodeWithTag("justifiedInput").performTextInput("XX")
        compose.onNodeWithTag("justifiedInput").assertTextEquals("KXXt")
    }

    @Test fun themedSizeBoundsResizeNativeInputWithoutChangingItsState() {
        val changed = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        val cap = TW.ThemeLength("cap", 64f)
        compose.setContent {
            input = rememberTextFieldState()
            TWTheme(lengths = mapOf("cap" to if (changed.value) 48f else 64f)) {
                androidx.compose.runtime.CompositionLocalProvider(
                    androidx.compose.ui.platform.LocalLayoutDirection provides
                        if (changed.value) androidx.compose.ui.unit.LayoutDirection.Rtl else androidx.compose.ui.unit.LayoutDirection.Ltr) {
                    Column {
                        Box(Modifier.width(200.dp).height(100.dp)) {
                            BasicTextField(input, Modifier.wFraction(.5f).maxW(cap).h(20).maxH(cap)
                                .variant(changed.value) { minW(20) }.testTag("boundedInput"))
                        }
                        BasicText("alpha beta gamma delta", Modifier.w(20).maxW(16).testTag("boundedText"), style = TextStyle(fontSize = 20.sp))
                        BasicText("alpha beta gamma delta", Modifier.width(64.dp).testTag("nativeBoundedText"), style = TextStyle(fontSize = 20.sp))
                        Box(Modifier.w(20).maxW(16).h(4).testTag("boundedParent")) {
                            Box(Modifier.w(4).h(2).testTag("independentChild"))
                        }
                    }
                }
            }
        }
        compose.onNodeWithTag("boundedInput").assertWidthIsEqualTo(64.dp).assertHeightIsEqualTo(64.dp)
        compose.onNodeWithTag("boundedInput").performClick().performTextInput("Kott")
        compose.onNodeWithTag("boundedInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (value in listOf(true, false, true)) {
            compose.runOnIdle { changed.value = value }
            compose.onNodeWithTag("boundedInput").assertWidthIsEqualTo((if (value) 80 else 64).dp)
                .assertHeightIsEqualTo((if (value) 48 else 64).dp).assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        val bounded = compose.onNodeWithTag("boundedText").getUnclippedBoundsInRoot()
        val native = compose.onNodeWithTag("nativeBoundedText").getUnclippedBoundsInRoot()
        assertEquals(native.right - native.left, bounded.right - bounded.left)
        assertEquals(native.bottom - native.top, bounded.bottom - bounded.top)
        compose.onNodeWithTag("boundedParent").assertWidthIsEqualTo(64.dp)
        compose.onNodeWithTag("independentChild").assertWidthIsEqualTo(16.dp)
        compose.onNodeWithTag("boundedInput").performTextInput("XX")
        compose.onNodeWithTag("boundedInput").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun nativeSizeBoundsClampFixedAndFractionalSizesInEitherOrder() {
        compose.setContent {
            Column {
                val cases = listOf(
                    Modifier.w(20).maxW(16), Modifier.maxW(16).w(20),
                    Modifier.w(4).minW(8), Modifier.minW(8).w(4),
                    Modifier.maxW(5).minW(10), Modifier.minW(10).maxW(5),
                    Modifier.wFraction(.5f).maxW(16), Modifier.maxW(16).wFraction(.5f))
                cases.forEachIndexed { index, modifier ->
                    Box(Modifier.width(200.dp).height(12.dp)) {
                        Box(modifier.h(2).bg(Color.Red).testTag("boundedWidth$index"))
                    }
                }
                val heights = listOf(Modifier.h(20).maxH(16), Modifier.maxH(16).h(20),
                    Modifier.h(4).minH(8), Modifier.minH(8).h(4),
                    Modifier.maxH(5).minH(10), Modifier.minH(10).maxH(5),
                    Modifier.hFraction(.5f).maxH(16), Modifier.maxH(16).hFraction(.5f))
                Row {
                    heights.forEachIndexed { index, modifier ->
                        Box(Modifier.width(12.dp).height(200.dp)) {
                            Box(modifier.w(2).bg(Color.Red).testTag("boundedHeight$index"))
                        }
                    }
                }
            }
        }
        val expected = listOf(64, 64, 32, 32, 40, 40, 64, 64)
        expected.forEachIndexed { index, value ->
            compose.onNodeWithTag("boundedWidth$index").assertWidthIsEqualTo(value.dp)
            compose.onNodeWithTag("boundedHeight$index").assertHeightIsEqualTo(value.dp)
        }
    }

    @Test fun fractionalSizesUseParentBoundsAndPreserveIntrinsicFallback() {
        val fraction = mutableStateOf(.5f)
        compose.setContent {
            Column {
                Box(Modifier.width(200.dp).height(160.dp)) {
                    Box(Modifier.wFraction(fraction.value).hFraction(.25f).testTag("fractionSize"))
                }
                Box(Modifier.width(200.dp).height(80.dp).horizontalScroll(rememberScrollState())) {
                    BasicText("Native size", Modifier.wFraction(.5f).testTag("fractionIntrinsic"))
                }
                BasicText("Native size", Modifier.testTag("fractionNatural"))
            }
        }
        compose.onNodeWithTag("fractionSize").assertWidthIsEqualTo(100.dp).assertHeightIsEqualTo(40.dp)
        compose.runOnIdle { fraction.value = .25f }
        compose.onNodeWithTag("fractionSize").assertWidthIsEqualTo(50.dp)
        compose.runOnIdle { fraction.value = 1.5f }
        compose.onNodeWithTag("fractionSize").assertWidthIsEqualTo(300.dp).assertHeightIsEqualTo(40.dp)
        compose.runOnIdle { fraction.value = 0f }
        compose.onNodeWithTag("fractionSize").assertWidthIsEqualTo(0.dp)
        val natural = compose.onNodeWithTag("fractionNatural").getUnclippedBoundsInRoot()
        val intrinsic = compose.onNodeWithTag("fractionIntrinsic").getUnclippedBoundsInRoot()
        assertEquals(natural.right - natural.left, intrinsic.right - intrinsic.left)
    }

    @Test fun gridSafeDistributionKeepsNativeInputFocusAndSelection() {
        val active = mutableStateOf(false)
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            state = rememberTextFieldState()
            CompositionLocalProvider(LocalLayoutDirection provides if (active.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val columns = if (active.value) List(2) { TW.GridTrack.Points(120f) } else listOf(TW.GridTrack.Points(40f), TW.GridTrack.Points(80f))
                val rows = List(2) { TW.GridTrack.Points(if (active.value) 40f else 20f) }
                androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(columns, rows,
                    justifyContent = TW.Justify.Center, alignContent = TW.Justify.Center,
                    justifySafe = active.value, alignSafe = active.value), modifier = Modifier.width(200.dp).height(60.dp), content = {
                        Box(Modifier.gridItem(row = 1, column = 1))
                        BasicTextField(state, Modifier.wFraction(if (active.value) 1.5f else .5f).gridItem(row = 2, column = 2).testTag("distributedInput"))
                    })
            }
        }
        compose.onNodeWithTag("distributedInput").performTextInput("Kept")
        compose.onNodeWithTag("distributedInput").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (enabled in listOf(true, false, true)) {
            compose.runOnIdle { active.value = enabled }
            compose.onNodeWithTag("distributedInput").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), state.selection) }
        }
        compose.onNodeWithTag("distributedInput").performTextInput("XX")
        compose.onNodeWithTag("distributedInput").assertTextEquals("KXXt")
    }

    @Test fun textStyleVariantsComposeNativeEnvironmentWidthsAndInputFocus() {
        val dark = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val width = mutableStateOf(150f)
        val minimum = mutableStateOf(150f)
        val brand = mutableStateOf(Color.Red)
        var actualLayout: androidx.compose.ui.text.TextLayoutResult? = null
        var referenceLayout: androidx.compose.ui.text.TextLayoutResult? = null
        val threshold = TW.ThemeBreakpoint("compact", 120f)
        val ink = TW.ThemeColor("ink", Color.Yellow)
        val source = MutableInteractionSource()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kott")
            TWPreflight(dark.value) {
                TWTheme(colors = mapOf("ink" to brand.value), breakpoints = mapOf("md" to minimum.value, "lg" to 200f, "compact" to 160f)) {
                    CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                        val base = TextStyle.Default.fontMono().text(TW.TextSize.Base).textCenter().text(Color.Blue)
                        val actual = base.dark { text(ink) }.rtl { underlineText() }
                            .ltr { tracking(.05f) }
                            .at(TW.Breakpoint.Md, until = TW.Breakpoint.Lg, width = width.value) { font(TW.Weight.Bold) }
                            .below(threshold, width = width.value) { italicText() }
                            .at(minWidth = 100f, maxWidth = 180f, width = width.value) { leadingEm(1.5f) }
                            .portrait(width.value, 160f) { fontFeatures(mapOf("zero" to 1)) }
                            .motionReduce { lineThrough() }.motionSafe { tracking(.1f) }
                        var reference = base
                        if (dark.value) reference = reference.text(brand.value)
                        if (rtl.value) reference = reference.underlineText() else reference = reference.tracking(.05f)
                        if (width.value >= minimum.value && width.value < 200f) reference = reference.font(TW.Weight.Bold)
                        if (width.value < 160f) reference = reference.italicText()
                        if (width.value >= 100f && width.value < 180f) reference = reference.leadingEm(1.5f)
                        if (width.value <= 160f) reference = reference.fontFeatures(mapOf("zero" to 1))
                        reference = if (motionScale.value == 0f) reference.lineThrough() else reference.tracking(.1f)
                        Column {
                            BasicText("I", Modifier.width(40.dp).height(32.dp).testTag("styleVariant"), style = actual,
                                onTextLayout = { actualLayout = it })
                            BasicText("I", Modifier.width(40.dp).height(32.dp).testTag("styleReference"), style = reference,
                                onTextLayout = { referenceLayout = it })
                            BasicTextField(input, Modifier.width(160.dp).testTag("styleInput"),
                                textStyle = actual.focus(source) { font(TW.Weight.Bold) }, interactionSource = source)
                        }
                    }
                }
            }
        }
        compose.onNodeWithTag("styleInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (phase in 0..4) {
            compose.runOnIdle {
                dark.value = phase % 2 == 1; rtl.value = phase % 2 == 0
                width.value = listOf(150f, 160f, 180f, 200f, 100f)[phase]
                minimum.value = if (phase < 2) 150f else 180f
                brand.value = if (phase < 3) Color.Red else Color.Green
                motionScale.value = if (phase % 2 == 0) 0f else 1f
            }
            assertEquals(captureCenterColor("styleReference"), captureCenterColor("styleVariant"))
            compose.runOnIdle {
                assertEquals(requireNotNull(referenceLayout).layoutInput.style, requireNotNull(actualLayout).layoutInput.style)
            }
            compose.onNodeWithTag("styleInput").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("styleInput").performTextInput("XX")
        compose.onNodeWithTag("styleInput").assertTextEquals("KXXt")
    }

    @Test fun childConditionsFollowNativeCollectionReorderingAndKeepInput() {
        val items = mutableStateOf(listOf(1, 2, 3))
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            Column {
                items.value.forEachIndexed { index, id ->
                    androidx.compose.runtime.key(id) {
                        val condition = TW.ChildCondition.All(listOf(TW.ChildCondition.Odd, TW.ChildCondition.Not(TW.ChildCondition.Last)))
                        Box(Modifier.width(20.dp).height(20.dp).bg(Color.Blue)
                            .atChild(condition, index, items.value.size) { bg(Color.Red) }.testTag("position$id"))
                        BasicText("I", Modifier.width(20.dp).height(20.dp).testTag("positionText$id"),
                            style = TextStyle.Default.fontMono().text(TW.TextSize.Base).textCenter().text(Color.Blue)
                                .atChild(condition, index, items.value.size) { text(Color.Red) })
                        if (id == 2) {
                            input = rememberTextFieldState("Kott")
                            BasicTextField(input, Modifier.width(150.dp)
                                .atChild(TW.ChildCondition.First, index, items.value.size) { p(1) }
                                .divideY(Color.Red, index, items.value.size, width = 2f, reverse = items.value.size == 1)
                                .spaceY(TW.ThemeLength("inputGutter", 8f), index, items.value.size,
                                    reverse = items.value.first() == 2, negative = items.value.first() == 2)
                                .testTag("positionInput"))
                        }
                    }
                }
                BasicText("I", Modifier.width(20.dp).height(20.dp).testTag("positionReferenceRed"),
                    style = TextStyle.Default.fontMono().text(TW.TextSize.Base).textCenter().text(Color.Red))
                BasicText("I", Modifier.width(20.dp).height(20.dp).testTag("positionReferenceBlue"),
                    style = TextStyle.Default.fontMono().text(TW.TextSize.Base).textCenter().text(Color.Blue))
            }
        }
        compose.onNodeWithTag("positionInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (order in listOf(listOf(1, 2, 3), listOf(3, 2, 1), listOf(2, 1, 3), listOf(2))) {
            compose.runOnIdle { items.value = order }
            order.forEachIndexed { index, id ->
                val active = index % 2 == 0 && index != order.lastIndex
                assertEquals(if (active) Color.Red else Color.Blue, captureCenterColor("position$id"))
                assertEquals(captureCenterColor(if (active) "positionReferenceRed" else "positionReferenceBlue"),
                    captureCenterColor("positionText$id"))
            }
            compose.onNodeWithTag("positionInput").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("positionInput").performTextInput("XX")
        compose.onNodeWithTag("positionInput").assertTextEquals("KXXt")
    }

    @Test fun conditionalUtilitiesKeepNativeInputFocusAndSelection() {
        val active = mutableStateOf(false)
        val background = stripeBitmap()
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (active.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                TWPreflight(dark = active.value) {
                    androidx.compose.ui.layout.Layout(measurePolicy = TW.grid(columns = listOf(TW.GridTrack.MinMax(if (active.value) 120f else 160f, 2f), if (active.value) TW.GridTrack.MaxContent else TW.GridTrack.Fr(1f)), rows = listOf(TW.GridTrack.MinMax(if (active.value) 48f else 64f, 2f), if (active.value) TW.GridTrack.MaxContent else TW.GridTrack.Fr(1f))), modifier = Modifier.w(if (active.value) 40 else 80).h(if (active.value) 40 else 60).queryContainer(name = "input", size = true).queryViewport(), content = {
                        state = rememberTextFieldState()
                        BasicTextField(state, Modifier.w(40)
                            .gridItem(row = if (active.value) 2 else 1, column = if (active.value) 2 else 1)
                            .autoMargins(if (active.value) setOf(TW.Edge.Start, TW.Edge.End, TW.Edge.Top, TW.Edge.Bottom) else emptySet())
                            .variant(active.value) { p(1) }
                            .relativeInset(start = if (active.value) 1 else 0, bottom = if (active.value) -1 else 0)
                            .dark { bg(Color.Red) }
                            .rtl { pl(1) }.ltr { pr(1) }
                            .borderS(Color.Red, 6f, if (active.value) TW.LineStyle.Dotted else TW.LineStyle.None)
                            .bgLinear(listOf(-1f to Color.Black, (if (active.value) 2f else 1f) to Color.White), 90, interpolation = if (active.value) TW.GradientInterpolation.Srgb else TW.GradientInterpolation.Oklab)
                            .bgImage(background, TW.BackgroundSize.Dimensions(width = if (active.value) TW.BackgroundDimension.Points(16f) else TW.BackgroundDimension.Fraction(.5f)),
                                repeatX = if (active.value) TW.BackgroundAxisRepeat.Space else TW.BackgroundAxisRepeat.Round,
                                repeatY = if (active.value) TW.BackgroundAxisRepeat.Round else TW.BackgroundAxisRepeat.NoRepeat)
                            .motionReduce { opacityPercent(75) }.motionSafe { opacityPercent(100) }
                            .at(TW.Breakpoint.Md, until = TW.Breakpoint.Lg, width = if (active.value) 768f else 1024f) { py(1) }
                            .at(minWidth = 700f, maxWidth = 900f, width = if (active.value) 700f else 900f) { px(1) }
                            .atContainer(minWidth = 100f, maxWidth = 200f, minHeight = 100f, maxHeight = 200f, name = "input") { py(1) }
                            .at(minWidth = 150f, maxWidth = 200f) { py(1) }
                            .portrait { px(1) }
                            .portrait(width = if (active.value) 100f else 200f, height = 100f) { px(1) }
                            .testTag("input"), textStyle = TextStyle.Default.text(TW.TextSize.Base)
                                .fontFamily(if (active.value) TW.FontFamily.Mono else TW.FontFamily.Serif)
                                .textDecoration(underline = active.value, lineThrough = !active.value))
                    })
                }
            }
        }
        compose.onNodeWithTag("input").performTextInput("Kept")
        compose.onNodeWithTag("input").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (enabled in listOf(true, false, true)) {
            compose.runOnIdle { active.value = enabled; motionScale.value = if (enabled) 0f else 1f }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), state.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun insetShadowTokensUseReferenceValuesInRenderedOutput() {
        val tokens = listOf(TW.InsetShadow.Xxs to 242f, TW.InsetShadow.Xs to 244f, TW.InsetShadow.Sm to 245f)
        compose.setContent {
            Row {
                tokens.forEach { (token, _) ->
                    Box(Modifier.size(10).bg(Color.White).insetShadow(token).testTag(token.name))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        tokens.forEach { (token, expected) ->
            val bounds = compose.onNodeWithTag(token.name).fetchSemanticsNode().boundsInRoot
            val top = captureColorAt(Offset(bounds.left + 20 * density, bounds.top))
            assertEquals(expected, top.red * 255, 2f)
            assertEquals(Color.White, captureCenterColor(token.name))
        }
    }

    @Test fun insetShadowsRespectSpreadPhysicalOffsetAndContent() {
        var clicks = 0
        val x = mutableStateOf(4f)
        val spread = mutableStateOf(0f)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                Column {
                    Box(Modifier.size(10).bg(Color.White).insetShadow(
                        layers = listOf(TW.ShadowLayer(x.value, 0f, 0f, spread.value, 1f)), color = Color.Blue,
                        radius = TW.Radius.Xs).testTag("offset"))
                    Box(Modifier.size(10).bg(Color.White).insetShadow(
                        layers = listOf(TW.ShadowLayer(0f, 0f, 0f, 4f, 1f)), color = Color.Blue,
                        radius = TW.Radius.Full).testTag("rounded"))
                    Box(Modifier.size(10).bg(Color.White).insetShadow(
                        layers = listOf(TW.ShadowLayer(0f, 0f, 0f, 100f, 1f))).testTag("content"),
                        contentAlignment = androidx.compose.ui.Alignment.Center) {
                        Box(Modifier.size(2).clickable { clicks++ }.bg(Color.Blue))
                    }
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(tag: String, x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        assertEquals(Color.Blue, at("offset", 1, 20))
        assertEquals(Color.White, at("offset", 5, 20))
        assertEquals(Color.White, at("rounded", 0, 0))
        assertEquals(Color.Blue, at("rounded", 1, 20))
        assertEquals(Color.White, at("rounded", 20, 20))
        assertEquals(Color.Blue, at("content", 20, 20))
        assertEquals(Color.Black, at("content", 5, 20))
        compose.onNodeWithTag("content").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
            .performTouchInput { click(center) }
        compose.runOnIdle { assertEquals(1, clicks) }
        compose.runOnIdle { x.value = -8f; spread.value = -4f }
        assertEquals(Color.White, at("offset", 1, 20))
        assertEquals(Color.Blue, at("offset", 38, 20))
        compose.onNodeWithTag("offset").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
    }

    @Test fun insetShadowsBlurAndCompositeOpacity() {
        val half = TW.ShadowLayer(0f, 0f, 0f, 100f, .5f)
        compose.setContent {
            Column {
                Box(Modifier.size(20).bg(Color.White).insetShadow(
                    layers = listOf(TW.ShadowLayer(0f, 0f, 8f, 0f, 1f))).testTag("blurred"))
                Box(Modifier.size(10).bg(Color.White).insetShadow(layers = listOf(half, half)).testTag("layered"))
                Box(Modifier.size(10).bg(Color.White).insetShadow(layers = listOf(half),
                    color = Color.Black.copy(alpha = .5f)).testTag("alpha"))
                Box(Modifier.size(10).bg(Color.White).insetShadow(
                    layers = listOf(TW.ShadowLayer(0f, 0f, 0f, -4f, 1f))).testTag("negative"))
                Box(Modifier.size(10).bg(Color.White).insetShadow(TW.InsetShadow.None).testTag("none"))
                Box(Modifier.size(10).bg(Color.White).insetShadow(
                    layers = listOf(TW.ShadowLayer(40f, 40f, 0f, -20f, 1f)),
                    radius = TW.Radius.Xs).testTag("smallCorner"))
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(x: Int): Color {
            val bounds = compose.onNodeWithTag("blurred").fetchSemanticsNode().boundsInRoot
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + 40 * density))
        }
        assertEquals(187f, at(2).red * 255, 13f)
        assertEquals(242f, at(6).red * 255, 13f)
        assertEquals(64f, captureCenterColor("layered").red * 255, 2f)
        assertEquals(191f, captureCenterColor("alpha").red * 255, 2f)
        assertEquals(Color.White, captureCenterColor("negative"))
        assertEquals(Color.White, captureCenterColor("none"))
        val smallCorner = compose.onNodeWithTag("smallCorner").fetchSemanticsNode().boundsInRoot
        assertEquals(Color.White, captureColorAt(Offset(smallCorner.left + 24 * density, smallCorner.top + 24 * density)))
        assertEquals(Color.Black, captureColorAt(Offset(smallCorner.left + 21 * density, smallCorner.top + 21 * density)))
    }

    @Test fun nativeBlendModesAndIsolationUseTheCorrectBackdrop() {
        val modes = listOf(
            androidx.compose.ui.graphics.BlendMode.SrcOver to listOf(204, 77, 26),
            androidx.compose.ui.graphics.BlendMode.Multiply to listOf(41, 31, 20),
            androidx.compose.ui.graphics.BlendMode.Screen to listOf(214, 148, 209),
            androidx.compose.ui.graphics.BlendMode.Difference to listOf(153, 26, 179),
            androidx.compose.ui.graphics.BlendMode.Darken to listOf(51, 77, 26),
            androidx.compose.ui.graphics.BlendMode.Lighten to listOf(204, 102, 204),
            androidx.compose.ui.graphics.BlendMode.Overlay to listOf(82, 61, 163),
            androidx.compose.ui.graphics.BlendMode.Hardlight to listOf(173, 61, 41),
            androidx.compose.ui.graphics.BlendMode.Softlight to listOf(89, 78, 171),
            androidx.compose.ui.graphics.BlendMode.ColorDodge to listOf(255, 146, 227),
            androidx.compose.ui.graphics.BlendMode.ColorBurn to listOf(0, 0, 0),
            androidx.compose.ui.graphics.BlendMode.Exclusion to listOf(173, 117, 189),
            androidx.compose.ui.graphics.BlendMode.Hue to listOf(179, 70, 26),
            androidx.compose.ui.graphics.BlendMode.Saturation to listOf(43, 103, 222),
            androidx.compose.ui.graphics.BlendMode.Color to listOf(193, 65, 14),
            androidx.compose.ui.graphics.BlendMode.Luminosity to listOf(62, 113, 215)
        )
        var clicks = 0
        compose.setContent {
            Column {
                modes.chunked(4).forEachIndexed { row, entries ->
                    Row {
                        entries.forEachIndexed { column, (mode, _) ->
                            Box(Modifier.size(5).bg(Color(.2f, .4f, .8f)).testTag("blend${row * 4 + column}")) {
                                Box(Modifier.size(5).blendMode(mode).bg(Color(.8f, .3f, .1f)))
                            }
                        }
                    }
                }
                Box(Modifier.size(5).bg(Color(.2f, .4f, .8f)).testTag("isolated")) {
                    Box(Modifier.size(5).isolate()) {
                        Box(Modifier.size(5).blendMode(androidx.compose.ui.graphics.BlendMode.Multiply)
                            .clickable { clicks++ }.bg(Color(.8f, .3f, .1f)))
                    }
                }
            }
        }
        fun check(tag: String, expected: List<Int>) {
            val actual = captureCenterColor(tag)
            listOf(actual.red, actual.green, actual.blue).forEachIndexed { channel, value ->
                org.junit.Assert.assertTrue("$tag channel $channel: $value", kotlin.math.abs(value * 255 - expected[channel]) <= 2)
            }
            assertEquals(1f, actual.alpha)
        }
        modes.forEachIndexed { index, (_, expected) -> check("blend$index", expected) }
        check("isolated", listOf(204, 77, 26))
        compose.onNodeWithTag("isolated").performTouchInput { click(center) }
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @Test fun blendAndIsolationDoNotClipOverflow() {
        compose.setContent {
            Column {
                listOf(Modifier.isolate(), Modifier.blendMode(androidx.compose.ui.graphics.BlendMode.Multiply))
                    .forEachIndexed { index, effect ->
                        Box(Modifier.size(15).bg(Color.White).testTag("overflow$index")) {
                            Box(Modifier.size(5).then(effect).drawBehind {
                                drawRect(Color.Red, size = androidx.compose.ui.geometry.Size(size.width * 2, size.height * 2))
                            })
                        }
                    }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        repeat(2) { index ->
            val bounds = compose.onNodeWithTag("overflow$index").fetchSemanticsNode().boundsInRoot
            assertEquals(Color.Red, captureColorAt(Offset(bounds.left + 30 * density, bounds.top + 30 * density)))
        }
    }

    @Test fun blendChangesKeepNativeInputAndFocus() {
        val mode = mutableStateOf(androidx.compose.ui.graphics.BlendMode.Multiply)
        compose.setContent {
            val state = rememberTextFieldState()
            Column {
                Box(Modifier.size(5).isolate().bg(Color(.2f, .4f, .8f)).testTag("blend")) {
                    Box(Modifier.size(5).blendMode(mode.value).bg(Color(.8f, .3f, .1f, .5f)))
                }
                BasicTextField(state, Modifier.isolate().blendMode(mode.value).w(40).testTag("input"))
            }
        }
        fun check(expected: List<Int>) {
            val actual = captureCenterColor("blend")
            listOf(actual.red, actual.green, actual.blue, actual.alpha).forEachIndexed { channel, value ->
                assertEquals(expected[channel].toFloat(), value * 255, 2f)
            }
        }
        check(listOf(46, 66, 112, 255))
        compose.onNodeWithTag("input").performTextInput("Kept")
        compose.onNodeWithTag("input").assertIsFocused()
        compose.runOnIdle { mode.value = androidx.compose.ui.graphics.BlendMode.Screen }
        check(listOf(133, 125, 207, 255))
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept").performTextInput(" state")
        compose.onNodeWithTag("input").assertTextEquals("Kept state")
    }

    @Test fun invisibleKeepsLayoutAndLetsClicksReachContentBehindIt() {
        val hidden = mutableStateOf(false)
        var front = 0
        var back = 0
        compose.setContent {
            Box(Modifier.size(10).testTag("canvas")) {
                Box(Modifier.size(10).clickable { back++ }.bg(Color.Blue))
                Box(Modifier.size(10).invisible(hidden.value).clickable { front++ }.bg(Color.Red))
            }
        }
        compose.onNodeWithTag("canvas").performTouchInput { click(center) }
        compose.runOnIdle { assertEquals(1, front); hidden.value = true }
        compose.onNodeWithTag("canvas").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
        assertEquals(Color.Blue, captureCenterColor("canvas"))
        compose.onNodeWithTag("canvas").performTouchInput { click(center) }
        compose.runOnIdle { assertEquals(1, front); assertEquals(1, back) }
    }

    @Test fun invisibleClearsFocusWithoutDiscardingInputState() {
        val hidden = mutableStateOf(false)
        compose.setContent {
            val state = rememberTextFieldState()
            BasicTextField(state, Modifier.invisible(hidden.value).w(40).testTag("input"))
        }
        compose.onNodeWithTag("input").performTextInput("Kept")
        compose.onNodeWithTag("input").assertIsFocused()
        compose.runOnIdle { hidden.value = true }
        compose.onNodeWithTag("input").assertIsNotFocused()
        assertEquals(true, compose.onNodeWithTag("input").fetchSemanticsNode().config
            .contains(androidx.compose.ui.semantics.SemanticsProperties.HideFromAccessibility))
        compose.runOnIdle { hidden.value = false }
        assertEquals(false, compose.onNodeWithTag("input").fetchSemanticsNode().config
            .contains(androidx.compose.ui.semantics.SemanticsProperties.HideFromAccessibility))
        compose.onNodeWithTag("input").assertTextEquals("Kept").performTextInput(" state")
        compose.onNodeWithTag("input").assertTextEquals("Kept state")
    }

    @Test fun gradientMasksUseAlphaAndPhysicalAngles() {
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                val stops = listOf(0f to Color.Black, 1f to Color.Transparent)
                Column(Modifier.bg(Color.White)) {
                    Box(Modifier.size(10).maskLinear(stops, 90).bg(Color.Red).testTag("linear"))
                    Box(Modifier.w(20).h(10).maskRadial(stops).bg(Color.Red).testTag("radial"))
                    Box(Modifier.size(10).maskConic(listOf(0f to Color.White, .5f to Color.White,
                        .5f to Color.Transparent, 1f to Color.Transparent)).bg(Color.Red).testTag("conic"))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(tag: String, x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        assertEquals(true, at("linear", 5, 20).green < .2f)
        assertEquals(true, at("linear", 35, 20).green > .8f)
        assertEquals(.5f, at("linear", 20, 20).green, .04f)
        assertEquals(at("radial", 60, 20).green, at("radial", 40, 30).green, .025f)
        assertEquals(Color.Red, at("conic", 30, 20))
        assertEquals(Color.White, at("conic", 10, 20))
    }

    @Test fun shapeMasksKeepTheOriginalHitArea() {
        var clicks = 0
        compose.setContent {
            Box(Modifier.size(10).bg(Color.White).testTag("canvas")) {
                Box(Modifier.size(10).mask(androidx.compose.foundation.shape.CircleShape)
                    .clickable { clicks++ }.bg(Color.Red))
            }
        }
        val bounds = compose.onNodeWithTag("canvas").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        assertEquals(Color.White, captureColorAt(Offset(bounds.left + 2 * density, bounds.top + 2 * density)))
        assertEquals(Color.Red, captureCenterColor("canvas"))
        compose.onNodeWithTag("canvas").performTouchInput { click(Offset(2 * density, 2 * density)) }
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @Test fun imagePaintersCanMaskContent() {
        val bitmap = Bitmap.createBitmap(2, 1, Bitmap.Config.ARGB_8888).apply {
            setPixel(0, 0, android.graphics.Color.BLACK)
            setPixel(1, 0, android.graphics.Color.TRANSPARENT)
        }
        val painter = androidx.compose.ui.graphics.painter.BitmapPainter(bitmap.asImageBitmap())
        compose.setContent {
            Box(Modifier.size(10).bg(Color.White).testTag("canvas")) {
                Box(Modifier.size(10).maskImage(painter).bg(Color.Red))
            }
        }
        val bounds = compose.onNodeWithTag("canvas").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        assertEquals(Color.Red, captureColorAt(Offset(bounds.left + 5 * density, bounds.top + 20 * density)))
        assertEquals(Color.White, captureColorAt(Offset(bounds.left + 35 * density, bounds.top + 20 * density)))
    }

    @Test fun maskCompositesFollowTopToBottomLayerOrder() {
        val mode = mutableStateOf(TW.MaskComposite.Add)
        val alpha = mutableStateOf(1f)
        compose.setContent {
            Box(Modifier.size(10).bg(Color.White).testTag("canvas")) {
                Box(Modifier.size(10).maskLayers(listOf(
                    MaskLayer(mode.value) { drawRect(Color.White.copy(alpha = alpha.value),
                        size = androidx.compose.ui.geometry.Size(size.width * .75f, size.height)) },
                    MaskLayer(TW.MaskComposite.Intersect) { drawRect(Color.White.copy(alpha = alpha.value),
                        topLeft = Offset(size.width * .25f, 0f),
                        size = androidx.compose.ui.geometry.Size(size.width * .75f, size.height)) }
                )).bg(Color.Red))
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        for (operation in TW.MaskComposite.entries) {
            for (opacity in listOf(1f, .5f)) {
                compose.runOnIdle { mode.value = operation; alpha.value = opacity }
                val bounds = compose.onNodeWithTag("canvas").fetchSemanticsNode().boundsInWindow
                val samples = listOf(5, 20, 35).map {
                    1 - captureColorAt(Offset(bounds.left + it * density, bounds.top + 20 * density)).green
                }
                val expected = when (operation) {
                    TW.MaskComposite.Add -> listOf(opacity, opacity + opacity * (1 - opacity), opacity)
                    TW.MaskComposite.Subtract -> listOf(opacity, opacity * (1 - opacity), 0f)
                    TW.MaskComposite.Intersect -> listOf(0f, opacity * opacity, 0f)
                    TW.MaskComposite.Exclude -> listOf(opacity, 2 * opacity * (1 - opacity), opacity)
                }
                samples.zip(expected).forEach { (actual, target) -> assertEquals(target, actual, .02f) }
            }
        }
    }

    @Test fun maskLayersAcceptNativeShapesBrushesAndPainters() {
        val bitmap = Bitmap.createBitmap(2, 1, Bitmap.Config.ARGB_8888).apply {
            setPixel(0, 0, android.graphics.Color.BLACK)
            setPixel(1, 0, android.graphics.Color.TRANSPARENT)
        }
        val painter = androidx.compose.ui.graphics.painter.BitmapPainter(bitmap.asImageBitmap())
        val brush = androidx.compose.ui.graphics.Brush.linearGradient(listOf(Color.White.copy(alpha = .5f), Color.White.copy(alpha = .5f)))
        compose.setContent {
            Column(Modifier.bg(Color.White)) {
                Box(Modifier.size(10).maskLayers(listOf(MaskLayer(androidx.compose.foundation.shape.CircleShape)))
                    .bg(Color.Red).testTag("shape"))
                Box(Modifier.size(10).maskLayers(listOf(MaskLayer(brush))).bg(Color.Red).testTag("brush"))
                Box(Modifier.size(10).maskLayers(listOf(MaskLayer(painter))).bg(Color.Red).testTag("image"))
                Box(Modifier.size(10).maskLayers(emptyList()).bg(Color.Red).testTag("empty"))
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(tag: String, x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        assertEquals(Color.White, at("shape", 2, 2))
        assertEquals(Color.Red, captureCenterColor("shape"))
        assertEquals(.5f, captureCenterColor("brush").green, .02f)
        assertEquals(Color.Red, at("image", 5, 20))
        assertEquals(Color.White, at("image", 35, 20))
        assertEquals(Color.Red, captureCenterColor("empty"))
    }

    @Test fun perspectiveRotationUsesPointDistanceAndNativeHitTesting() {
        var clicks = 0
        compose.setContent {
            Box(Modifier.size(20).bg(Color.White).testTag("canvas")) {
                Box(Modifier.absoluteOffset(20.dp, 20.dp).size(10).rotateX(60, perspective = 100)
                    .clickable { clicks++ }.bg(Color.Red))
            }
        }
        val bounds = compose.onNodeWithTag("canvas").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        fun at(x: Int, y: Int) = captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        assertEquals(Color.White, at(21, 33))
        assertEquals(Color.Red, at(18, 50))
        compose.onNodeWithTag("canvas").performTouchInput { click(Offset(18 * density, 50 * density)) }
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @Test fun orthographicRotationDoesNotAddPerspective() {
        compose.setContent {
            Box(Modifier.size(20).bg(Color.White).testTag("canvas")) {
                Box(Modifier.absoluteOffset(20.dp, 20.dp).size(10).rotateX(60).bg(Color.Red))
            }
        }
        val bounds = compose.onNodeWithTag("canvas").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        assertEquals(Color.Red, captureColorAt(Offset(bounds.left + 21 * density, bounds.top + 33 * density)))
        assertEquals(Color.White, captureColorAt(Offset(bounds.left + 18 * density, bounds.top + 50 * density)))
    }

    @Test fun yAxisPerspectiveRotationKeepsNativeHitTesting() {
        var clicks = 0
        compose.setContent {
            Box(Modifier.size(20).bg(Color.White).testTag("canvas")) {
                Box(Modifier.absoluteOffset(20.dp, 20.dp).size(10).rotateY(60, perspective = 100)
                    .clickable { clicks++ }.bg(Color.Red))
            }
        }
        val bounds = compose.onNodeWithTag("canvas").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        fun at(x: Int, y: Int) = captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        assertEquals(Color.Red, at(30, 18))
        assertEquals(Color.White, at(47, 21))
        compose.onNodeWithTag("canvas").performTouchInput { click(Offset(30 * density, 18 * density)) }
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @OptIn(androidx.compose.foundation.layout.ExperimentalFlexBoxApi::class)
    @Test fun nativeFlexAllocatesFractionalBasisAndGrowWeights() {
        val fractional = mutableStateOf(true)
        compose.setContent {
            androidx.compose.foundation.layout.FlexBox(Modifier.w(25), config = TW.flex(gapX = 2)) {
                Box(Modifier.h(5).flex {
                    if (fractional.value) flex(basis = TW.FlexBasis.Fraction(0.2)) else flex()
                }.testTag("first"))
                Box(Modifier.h(5).flex {
                    if (fractional.value) flex(3.0, basis = TW.FlexBasis.Fraction(0.2)) else flex(3.0)
                }.testTag("second"))
            }
        }
        for (useFraction in listOf(true, false, true)) {
            compose.runOnIdle { fractional.value = useFraction }
            compose.onNodeWithTag("first").assertWidthIsEqualTo((if (useFraction) 33 else 23).dp)
            compose.onNodeWithTag("second").assertWidthIsEqualTo((if (useFraction) 59 else 69).dp)
        }
    }

    @Test fun nativeRowWeightSurvivesTailwindParentDataInEitherOrder() {
        val before = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kept")
            val subgrid = rememberSubgridState()
            val metadata = Modifier.autoMargins(emptySet()).flexItem().gridItem()
                .subgridRows(subgrid).subgridColumns(subgrid)
            Row(Modifier.width(100.dp).height(20.dp)) {
                Box(Modifier.weight(1f).height(20.dp).testTag("weightedSibling"))
                BasicTextField(input, Modifier.then(if (before.value) metadata else Modifier)
                    .weight(3f).then(if (before.value) Modifier else metadata)
                    .height(20.dp).testTag("weightedInput"))
            }
        }
        compose.onNodeWithTag("weightedInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (first in listOf(false, true, false)) {
            compose.runOnIdle { before.value = first }
            compose.onNodeWithTag("weightedSibling").assertWidthIsEqualTo(25.dp)
            compose.onNodeWithTag("weightedInput").assertWidthIsEqualTo(75.dp)
                .assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("weightedInput").performTextInput("XX")
        compose.onNodeWithTag("weightedInput").assertTextEquals("KXXt")
    }

    @OptIn(androidx.compose.foundation.layout.ExperimentalFlexBoxApi::class)
    @Test fun nativeFlexPresetsKeepNativeFixedWidthMinimumAndInput() {
        val mode = mutableStateOf(0)
        val parentWidth = mutableStateOf(100)
        val nativeWidth = mutableStateOf(true)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kept")
            androidx.compose.foundation.layout.FlexBox(
                Modifier.width(parentWidth.value.dp).height(20.dp).testTag("presetParent"),
                config = TW.flex(items = TW.Align.Start)
            ) {
                val width = if (nativeWidth.value) Modifier.width(20.dp) else Modifier.w(5)
                Box(width.height(20.dp).flex { flexInitial() }.testTag("presetSibling"))
                BasicTextField(input, width.height(20.dp).flex {
                    when (mode.value) {
                        0 -> flexAuto()
                        1 -> flexInitial()
                        else -> flexNone()
                    }
                }.testTag("presetInput"))
            }
        }
        compose.onNodeWithTag("presetInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (standard in listOf(true, false, true)) for (available in listOf(100, 60, 30, 100))
            for (preset in listOf(0, 1, 2, 0)) {
            compose.runOnIdle { nativeWidth.value = standard; parentWidth.value = available; mode.value = preset }
            val expectedInput = if (preset == 0) maxOf(20, available - 20) else 20
            compose.onNodeWithTag("presetInput").assertWidthIsEqualTo(expectedInput.dp)
                .assertIsFocused().assertTextEquals("Kept")
            compose.onNodeWithTag("presetSibling").assertWidthIsEqualTo(20.dp)
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("presetInput").performTextInput("XX")
        compose.onNodeWithTag("presetInput").assertTextEquals("KXXt")
    }

    @OptIn(androidx.compose.foundation.layout.ExperimentalFlexBoxApi::class)
    @Test fun nativeFlexOrderShrinkAndSelfAlignmentKeepInputIdentity() {
        val reordered = mutableStateOf(false)
        val reverseFlow = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val alignment = mutableStateOf(TW.Align.Center)
        val metadataBefore = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kept")
            val subgrid = rememberSubgridState()
            val metadata = Modifier.autoMargins(emptySet()).flexItem().gridItem()
                .subgridRows(subgrid).subgridColumns(subgrid)
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                androidx.compose.foundation.layout.FlexBox(
                    Modifier.width(60.dp).height(60.dp).testTag("nativeFlex"),
                    config = TW.flex(direction = if (reverseFlow.value) TW.FlexDirection.RowReverse else TW.FlexDirection.Row, items = TW.Align.Start)
                ) {
                    Box(Modifier.height(20.dp).flex {
                        flex(0.0, basis = TW.FlexBasis.Spacing(10.0))
                        order(if (reordered.value) 2 else 0)
                    }.testTag("sibling"))
                    BasicTextField(input, Modifier.height(20.dp)
                        .then(if (metadataBefore.value) metadata else Modifier).flex {
                        flex(0.0, basis = TW.FlexBasis.Spacing(10.0)); order(1)
                        selfAlign(alignment.value)
                    }.then(if (metadataBefore.value) Modifier else metadata).testTag("nativeInput"))
                }
            }
        }
        compose.onNodeWithTag("nativeInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (rightToLeft in listOf(false, true)) for (reversedFlow in listOf(false, true))
            for (before in listOf(false, true)) for (reverse in listOf(false, true, false))
            for (align in listOf(TW.Align.Start, TW.Align.Center, TW.Align.End)) {
            compose.runOnIdle { rtl.value = rightToLeft; reverseFlow.value = reversedFlow
                metadataBefore.value = before; reordered.value = reverse; alignment.value = align }
            val parent = compose.onNodeWithTag("nativeFlex").getUnclippedBoundsInRoot()
            val sibling = compose.onNodeWithTag("sibling").getUnclippedBoundsInRoot()
            val field = compose.onNodeWithTag("nativeInput").getUnclippedBoundsInRoot()
            assertEquals(30.dp, sibling.right - sibling.left)
            assertEquals(30.dp, field.right - field.left)
            assertEquals((if (reverse xor reversedFlow xor rightToLeft) 0 else 30).dp, field.left - parent.left)
            assertEquals((when (align) { TW.Align.Start -> 0; TW.Align.End -> 40; else -> 20 }).dp,
                field.top - parent.top)
            compose.onNodeWithTag("nativeInput").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("nativeInput").performTextInput("XX")
        compose.onNodeWithTag("nativeInput").assertTextEquals("KXXt")
    }

    @OptIn(androidx.compose.foundation.layout.ExperimentalFlexBoxApi::class)
    @Test fun nativeFlexUsesTailwindBasisAndAxisGaps() {
        compose.setContent {
            androidx.compose.foundation.layout.FlexBox(
                Modifier.w(25).testTag("flex"),
                config = TW.flex(wrap = TW.FlexWrap.Wrap, gapX = 2, gapY = 3)
            ) {
                repeat(3) { index ->
                    Box(Modifier.h(5).flex { basis(TW.FlexBasis.Spacing(10.0)) }
                        .testTag("item$index"))
                }
            }
        }
        compose.onNodeWithTag("flex").assertWidthIsEqualTo(100.dp).assertHeightIsEqualTo(52.dp)
        val first = compose.onNodeWithTag("item0").getUnclippedBoundsInRoot()
        val second = compose.onNodeWithTag("item1").getUnclippedBoundsInRoot()
        val third = compose.onNodeWithTag("item2").getUnclippedBoundsInRoot()
        assertEquals(48.dp, second.left - first.left)
        assertEquals(32.dp, third.top - first.top)
    }

    @Test fun fixedSizeIncludesPaddingByDefaultAndExcludesItWithContentBox() {
        compose.setContent {
            Column {
                Box(Modifier.testTag("borderBox").p(2).w(10).h(5))
                Box(Modifier.testTag("contentBox").p(2).w(10).h(5).boxContent())
            }
        }
        compose.onNodeWithTag("borderBox").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(20.dp)
        compose.onNodeWithTag("contentBox").assertWidthIsEqualTo(56.dp).assertHeightIsEqualTo(36.dp)
    }

    @Test fun rowGapAffectsLayout() {
        compose.setContent {
            Row(modifier = Modifier.testTag("row"), horizontalArrangement = TW.gap(3)) {
                Box(Modifier.size(5))
                Box(Modifier.size(5))
            }
        }
        compose.onNodeWithTag("row").assertWidthIsEqualTo(52.dp).assertHeightIsEqualTo(20.dp)
    }

    @Test fun backgroundUsesGeneratedColor() {
        compose.setContent {
            Box(Modifier.testTag("color").size(5).bg(Palette.blue500))
        }
        val color = captureCenterColor("color")
        assertEquals(43f/255, color.red, 0.01f)
        assertEquals(127f/255, color.green, 0.01f)
        assertEquals(1f, color.blue, 0.01f)
    }

    @Test fun axisScalingUsesPercentAndExplicitOrigin() {
        compose.setContent {
            Box(Modifier.size(10).bg(Color.White).testTag("canvas")) {
                Box(Modifier.size(10).scaleX(50,
                    androidx.compose.ui.graphics.TransformOrigin(0f, 0f)).bg(Color.Red))
            }
        }
        val bounds = compose.onNodeWithTag("canvas").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        fun at(x: Int, y: Int) = captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        assertEquals(Color.Red, at(5, 5))
        assertEquals(Color.White, at(30, 5))
        assertEquals(Color.Red, at(5, 35))
    }

    @Test fun skewTransformsDrawingAndNativeHitTesting() {
        var clicks = 0
        compose.setContent {
            Box(Modifier.size(20).bg(Color.White).testTag("canvas")) {
                Box(Modifier.size(10).skewX(45).clickable { clicks++ }.bg(Color.Red))
            }
        }
        val bounds = compose.onNodeWithTag("canvas").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        fun at(x: Int, y: Int) = captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        assertEquals(Color.Red, at(5, 5))
        assertEquals(Color.White, at(5, 35))
        assertEquals(Color.Red, at(50, 35))
        compose.onNodeWithTag("canvas").performTouchInput { click(Offset(50 * density, 35 * density)) }
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @Test fun colorFiltersPreserveOverflowAndExplicitClipping() {
        val amount = mutableStateOf(100)
        compose.setContent {
            Column {
                listOf(false, true).forEachIndexed { index, clipped ->
                    Box(Modifier.size(15).bg(Color.White).testTag("filterOverflow$index")) {
                        Box(Modifier.size(5).then(if (clipped) Modifier.clip(androidx.compose.ui.graphics.RectangleShape) else Modifier)
                            .invert(amount.value).drawBehind {
                                drawRect(Color.Red, size = androidx.compose.ui.geometry.Size(size.width * 2, size.height * 2))
                            })
                    }
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        for (value in listOf(100, 0, 100)) {
            compose.runOnIdle { amount.value = value }
            repeat(2) { index ->
                val bounds = compose.onNodeWithTag("filterOverflow$index").fetchSemanticsNode().boundsInWindow
                val expected = if (index == 1) Color.White else if (value == 100) Color.Cyan else Color.Red
                assertEquals(expected, captureColorAt(Offset(bounds.left + 30 * density, bounds.top + 30 * density)))
            }
        }
    }

    @Test fun colorFiltersChangePixelsAndRetainNativeActions() {
        var clicks = 0
        compose.setContent {
            Column {
                Box(Modifier.size(5).invert().bg(Color.Red).testTag("inverted")
                    .clickable { clicks++ })
                Box(Modifier.size(5).grayscalePercent().bg(Color.Red).testTag("gray"))
                Box(Modifier.size(5).contrastPercent(0).bg(Color.Red).testTag("neutral"))
                Box(Modifier.size(5).saturate(100).hueRotate(360).bg(Color.Red).testTag("identity"))
                Box(Modifier.size(5).hueRotate(180).bg(Color.Red).testTag("hue"))
                Box(Modifier.size(5).invert(50).bg(Color.Red).testTag("halfInvert"))
            }
        }
        assertEquals(Color.Cyan, captureCenterColor("inverted"))
        val halfInvert = captureCenterColor("halfInvert")
        assertEquals(.5f, halfInvert.red, .01f)
        assertEquals(halfInvert.red, halfInvert.green, .01f)
        assertEquals(halfInvert.green, halfInvert.blue, .01f)
        val gray = captureCenterColor("gray")
        assertEquals(.213f, gray.red, .01f)
        assertEquals(gray.red, gray.green, .01f)
        assertEquals(gray.green, gray.blue, .01f)
        val neutral = captureCenterColor("neutral")
        assertEquals(.5f, neutral.red, .01f)
        assertEquals(neutral.red, neutral.green, .01f)
        assertEquals(Color.Red, captureCenterColor("identity"))
        val hue = captureCenterColor("hue")
        assertEquals(0f, hue.red, .01f)
        assertEquals(.426f, hue.green, .01f)
        assertEquals(.426f, hue.blue, .01f)
        compose.onNodeWithTag("inverted").performClick()
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @Test fun sepiaMatchesCSSMatrixAndUpdatesWithoutLosingActions() {
        val amount = mutableStateOf(0)
        var clicks = 0
        compose.setContent {
            Column {
                Box(Modifier.size(5).sepia(amount.value).bg(Color(.2f, .4f, .6f))
                    .testTag("sepia").clickable { clicks++ })
                Box(Modifier.size(5).sepia().bg(Color.White).testTag("clamped"))
                Box(Modifier.size(5).sepia().bg(Color(.2f, .4f, .6f, .5f)).testTag("alpha"))
            }
        }
        listOf(0, 50, 100, 200).forEach { percent ->
            compose.runOnIdle { amount.value = percent }
            val fraction = percent.coerceAtMost(100) / 100f
            val actual = captureCenterColor("sepia")
            assertEquals(.2f + fraction * (.4996f - .2f), actual.red, .01f)
            assertEquals(.4f + fraction * (.445f - .4f), actual.green, .01f)
            assertEquals(.6f + fraction * (.3466f - .6f), actual.blue, .01f)
            compose.onNodeWithTag("sepia").performClick()
        }
        compose.runOnIdle { assertEquals(4, clicks) }
        val white = captureCenterColor("clamped")
        assertEquals(1f, white.red, .01f)
        assertEquals(1f, white.green, .01f)
        assertEquals(.937f, white.blue, .01f)
        // The translucent source remains composited over the native white window.
        val alpha = captureCenterColor("alpha")
        assertEquals(.7498f, alpha.red, .02f)
        assertEquals(.7225f, alpha.green, .02f)
        assertEquals(.6733f, alpha.blue, .02f)
    }

    @Test fun brightnessMultipliesChannelsIncludingAboveOneHundredPercent() {
        compose.setContent {
            Column {
                val color = Color(.2f, .4f, .6f)
                Box(Modifier.size(5).brightnessPercent(50).bg(color).testTag("half"))
                Box(Modifier.size(5).brightnessPercent(200).bg(color).testTag("double"))
                Box(Modifier.size(5).brightnessPercent(0).bg(color).testTag("black"))
            }
        }
        val half = captureCenterColor("half")
        assertEquals(.1f, half.red, .01f)
        assertEquals(.2f, half.green, .01f)
        assertEquals(.3f, half.blue, .01f)
        val double = captureCenterColor("double")
        assertEquals(.4f, double.red, .01f)
        assertEquals(.8f, double.green, .01f)
        assertEquals(1f, double.blue, .01f)
        assertEquals(Color.Black, captureCenterColor("black"))
    }

    @Test fun buttonPreservesNativeActions() {
        var clicks = 0
        compose.setContent {
            Box(Modifier.testTag("button").size(10).clickable(role = Role.Button) { clicks++ }) {
                BasicText("Save", style = TextStyle.Default.preflight())
            }
        }
        compose.onNodeWithTag("button").assertIsEnabled().performClick()
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @Test fun disabledButtonDoesNotInvokeAction() {
        var clicks = 0
        compose.setContent {
            Box(Modifier.testTag("button").size(10).clickable(enabled = false, role = Role.Button) { clicks++ }) { BasicText("Save", style = TextStyle.Default.preflight()) }
        }
        compose.onNodeWithTag("button").assertIsNotEnabled().performTouchInput { click() }
        compose.runOnIdle { assertEquals(0, clicks) }
    }

    @Test fun plainInputRetainsEditing() {
        compose.setContent {
            val state = rememberTextFieldState()
            BasicTextField(state, Modifier.testTag("input").w(40), textStyle = TextStyle.Default.preflight())
        }
        compose.onNodeWithTag("input").performTextInput("Native")
        compose.onNodeWithTag("input").assertTextEquals("Native")
    }

    @Test fun preflightStyleUsesEnvironmentAndKeepsExplicitOverrides() {
        var base = TextStyle.Default
        var custom = TextStyle.Default
        compose.setContent {
            TWPreflight(dark = true) {
                base = TextStyle.Default.preflight()
                custom = TextStyle(color = Palette.blue500, fontSize = 24.sp).preflight()
                BasicText("Native", style = base)
            }
        }
        compose.runOnIdle {
            assertEquals(Color.Unspecified, base.color)
            assertEquals(16.sp, base.fontSize)
            assertEquals(1.5f, base.lineHeight.value, .001f)
            assertEquals(Palette.blue500, custom.color)
            assertEquals(24.sp, custom.fontSize)
        }
    }

    @Test fun explicitDarkThemeControlsVariants() {
        compose.setContent {
            TWPreflight(dark = true) {
                Box(Modifier.testTag("dark").size(5).dark { bg(Palette.white) })
            }
        }
        val pixel = captureCenterColor("dark")
        assertEquals(1f, pixel.red, 0.01f)
        assertEquals(1f, pixel.green, 0.01f)
        assertEquals(1f, pixel.blue, 0.01f)
    }


    @Test fun gridUsesEqualColumnsAndExplicitGap() {
        compose.setContent {
            LazyVerticalGrid(columns = GridCells.Fixed(2), modifier = Modifier.w(32).h(20),
                horizontalArrangement = TW.gap(2), verticalArrangement = TW.gap(2)) {
                items(4) { index -> Box(Modifier.h(5).testTag("cell$index")) }
            }
        }
        compose.onNodeWithTag("cell0").assertWidthIsEqualTo(60.dp)
        val first = compose.onNodeWithTag("cell0").getUnclippedBoundsInRoot()
        val second = compose.onNodeWithTag("cell1").getUnclippedBoundsInRoot()
        val third = compose.onNodeWithTag("cell2").getUnclippedBoundsInRoot()
        assertEquals(68.dp, second.left - first.left)
        assertEquals(28.dp, third.top - first.top)
    }

    @OptIn(androidx.compose.foundation.layout.ExperimentalGridApi::class)
    @Test fun nativeGridSupportsExplicitPlacementAndTwoAxisSpans() {
        val before = mutableStateOf(false)
        compose.setContent {
            val subgrid = rememberSubgridState()
            val metadata = Modifier.autoMargins(emptySet()).flexItem().gridItem()
                .subgridRows(subgrid).subgridColumns(subgrid)
            androidx.compose.foundation.layout.Grid(
                config = { gridCols(3); gridRows(2); gapX(2); gapY(3) },
                modifier = Modifier.w(34).h(23)
            ) {
                Box(Modifier.wFull().hFull().then(if (before.value) metadata else Modifier).gridItem(row = 1, column = 1,
                    columnSpan = 2, rowSpan = 2).then(if (before.value) Modifier else metadata).testTag("span"))
                Box(Modifier.wFull().hFull().gridItem(row = 1, column = 3).testTag("top"))
                Box(Modifier.wFull().hFull().testTag("auto"))
            }
        }
        for (first in listOf(false, true, false)) {
            compose.runOnIdle { before.value = first }
            compose.onNodeWithTag("span").assertWidthIsEqualTo(88.dp).assertHeightIsEqualTo(92.dp)
            compose.onNodeWithTag("top").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
            val top = compose.onNodeWithTag("top").getUnclippedBoundsInRoot()
            val auto = compose.onNodeWithTag("auto").getUnclippedBoundsInRoot()
            assertEquals(top.left, auto.left)
            assertEquals(52.dp, auto.top - top.top)
        }
    }

    @Test fun nativeScrollCanRevealOffscreenContent() {
        compose.setContent {
            Column(Modifier.h(20).w(20).verticalScroll(rememberScrollState())) {
                repeat(5) { index -> Box(Modifier.size(10).testTag("item$index")) }
            }
        }
        compose.onNodeWithTag("item4").performScrollTo().assertIsDisplayed()
    }

    @Test fun logicalBordersFollowRTLAndPhysicalBordersStayFixed() {
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                Column {
                    Box(Modifier.testTag("logical").size(10).borderS(Color.Red, 4f).bg(Color.White))
                    Box(Modifier.testTag("physical").size(10).borderL(Color.Red, 4f).bg(Color.White))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(tag: String, x: Int): Color {
            val viewport = compose.onNodeWithTag(tag)
            viewport.assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
            val bounds = viewport.fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + 20 * density))
        }
        assertEquals(Color.Red, at("logical", 38))
        assertEquals(Color.White, at("logical", 2))
        assertEquals(Color.Red, at("physical", 2))
        assertEquals(Color.White, at("physical", 38))
    }

    @Test fun imagePositionsAnimateAndRespectReducedMotionWithoutReplacingInput() {
        val active = mutableStateOf(false)
        val bitmap = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888).apply { eraseColor(android.graphics.Color.BLACK) }
        val image = bitmap.asImageBitmap()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kept")
            val amount = androidx.compose.animation.core.animateFloatAsState(
                targetValue = if (active.value) 20f else 0f,
                animationSpec = TW.transition(duration = 1000, ease = TW.Ease.Linear))
            val position = TW.objectPosition(offsetX = amount.value)
            Column {
                Box(Modifier.size(120.dp).bg(Color.White).testTag("animatedImageCanvas")) {
                    Image(image, "Moving image", Modifier.absoluteOffset(40.dp, 40.dp).size(40.dp),
                        contentScale = androidx.compose.ui.layout.ContentScale.FillBounds, alignment = position)
                }
                Box(Modifier.size(120.dp).bg(Color.White).testTag("animatedBackgroundCanvas")) {
                    Box(Modifier.absoluteOffset(40.dp, 40.dp).size(40.dp).bgImage(image,
                        TW.BackgroundSize.Points(40f, 40f), position, TW.BackgroundRepeat.NoRepeat))
                }
                BasicTextField(input, Modifier.testTag("imageAnimationInput"))
            }
        }
        compose.onNodeWithTag("imageAnimationInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        compose.waitForIdle()
        compose.mainClock.autoAdvance = false
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        fun check(first: Color, second: Color) {
            val density = compose.activity.resources.displayMetrics.density
            for (tag in listOf("animatedImageCanvas", "animatedBackgroundCanvas")) {
                val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
                assertEquals(first, captureColorAt(Offset(bounds.left + 45.5f*density, bounds.top + 60.5f*density)))
                assertEquals(second, captureColorAt(Offset(bounds.left + 55.5f*density, bounds.top + 60.5f*density)))
            }
            compose.onNodeWithTag("imageAnimationInput").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        check(Color.Black, Color.Black)
        compose.runOnIdle { active.value = true }
        repeat(3) { advance(16) }
        advance(500)
        check(Color.White, Color.Black)
        advance(600)
        check(Color.White, Color.White)
        compose.runOnIdle { motionScale.value = 0f; active.value = false }
        repeat(3) { advance(16) }
        check(Color.Black, Color.Black)
        compose.onNodeWithTag("imageAnimationInput").performTextInput("XX")
        advance(16)
        compose.onNodeWithTag("imageAnimationInput").assertTextEquals("KXXt")
    }

    @Test fun customCornerRadiusAnimatesWithoutReplacingNativeInput() {
        val active = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kept")
            val radius = androidx.compose.animation.core.animateFloatAsState(
                targetValue = if (active.value) 20f else 0f,
                animationSpec = TW.transition(duration = 1000, ease = TW.Ease.Linear))
            Box(Modifier.size(120.dp).bg(Color.White).testTag("roundedTransitionCanvas")) {
                BasicTextField(input, Modifier.absoluteOffset(40.dp, 40.dp).size(40.dp)
                    .rounded(radius.value).bg(Color.Black).testTag("roundedTransitionInput"),
                    textStyle = TextStyle(fontSize = 10.sp))
            }
        }
        compose.onNodeWithTag("roundedTransitionInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        compose.waitForIdle()
        compose.mainClock.autoAdvance = false
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        fun at(point: Float): Color {
            val bounds = compose.onNodeWithTag("roundedTransitionCanvas").fetchSemanticsNode().boundsInWindow
            val density = compose.activity.resources.displayMetrics.density
            return captureColorAt(Offset(bounds.left + point*density, bounds.top + point*density))
        }
        assertEquals(Color.Black, at(75f))
        assertEquals(Color.Black, at(79f))
        compose.runOnIdle { active.value = true }
        repeat(3) { advance(16) }
        advance(500)
        assertEquals(Color.Black, at(75f))
        assertEquals(Color.White, at(79f))
        compose.onNodeWithTag("roundedTransitionInput").assertIsFocused().assertTextEquals("Kept")
        compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        advance(600)
        assertEquals(Color.White, at(75f))
        assertEquals(Color.White, at(79f))
        compose.runOnIdle { motionScale.value = 0f; active.value = false }
        repeat(3) { advance(16) }
        assertEquals(Color.Black, at(75f))
        assertEquals(Color.Black, at(79f))
        compose.onNodeWithTag("roundedTransitionInput").assertIsFocused().performTextInput("XX")
        advance(16)
        compose.onNodeWithTag("roundedTransitionInput").assertTextEquals("KXXt")
    }

    @Test fun outlinesAndRingsAnimateFromZeroWithoutReplacingNativeInput() {
        val active = mutableStateOf(false)
        val kind = mutableStateOf(0)
        var currentAmount = 0f
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kept")
            val amount = androidx.compose.animation.core.animateFloatAsState(
                targetValue = if (active.value) 8f else 0f,
                animationSpec = TW.transition(duration = 1000, ease = TW.Ease.Linear))
            currentAmount = amount.value
            val paint = when (kind.value) {
                0 -> Modifier.outline(Color.Red, width = amount.value, offset = amount.value)
                1 -> Modifier.ring(Color.Red, width = amount.value)
                else -> Modifier.ring(Color.Red, width = amount.value, inset = true)
            }
            Box(Modifier.size(120.dp, 100.dp).bg(Color.White).testTag("transitionOutlineCanvas")) {
                BasicTextField(input, Modifier.absoluteOffset(40.dp, 40.dp).size(40.dp, 20.dp)
                    .then(paint).testTag("transitionOutlineInput"), textStyle = TextStyle(fontSize = 10.sp))
            }
        }
        compose.onNodeWithTag("transitionOutlineInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        compose.waitForIdle()
        compose.mainClock.autoAdvance = false
        fun advance(milliseconds: Long) {
            compose.mainClock.advanceTimeBy(milliseconds)
            compose.runOnUiThread { effects.scheduler.runCurrent() }
            compose.waitForIdle()
        }
        fun at(x: Float): Color {
            val bounds = compose.onNodeWithTag("transitionOutlineCanvas").fetchSemanticsNode().boundsInWindow
            val density = compose.activity.resources.displayMetrics.density
            return captureColorAt(Offset(bounds.left + x*density, bounds.top + 50.5f*density))
        }
        for (mode in 0..2) {
            val points = when (mode) { 0 -> 33.5f to 25.5f; 1 -> 37.5f to 33.5f; else -> 78.5f to 73.5f }
            compose.runOnIdle { kind.value = mode; motionScale.value = 1f }
            repeat(3) { advance(16) }
            assertEquals(Color.White, at(points.first))
            assertEquals(Color.White, at(points.second))
            compose.runOnIdle { active.value = true }
            repeat(3) { advance(16) }
            advance(500)
            assertEquals("mode=$mode amount=$currentAmount first", Color.Red, at(points.first))
            assertEquals("mode=$mode amount=$currentAmount second", Color.White, at(points.second))
            compose.onNodeWithTag("transitionOutlineInput").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
            advance(600)
            assertEquals(if (mode == 0) Color.White else Color.Red, at(points.first))
            assertEquals(Color.Red, at(points.second))
            compose.runOnIdle { motionScale.value = 0f; active.value = false }
            repeat(3) { advance(16) }
            assertEquals(Color.White, at(points.first))
            assertEquals(Color.White, at(points.second))
        }
        compose.onNodeWithTag("transitionOutlineInput").assertIsFocused().performTextInput("XX")
        advance(16)
        compose.onNodeWithTag("transitionOutlineInput").assertTextEquals("KXXt")
    }

    @Test fun oversizedRingsKeepTheirInnerOrOuterPlacementAndPaintAlphaOnce() {
        val width = mutableStateOf(0f)
        val inset = mutableStateOf(false)
        val scale = mutableStateOf(1f)
        compose.setContent {
            CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(scale.value)) {
                Box(Modifier.size(36.dp, 26.dp).bg(Color.White).testTag("ringCanvas")) {
                    Box(Modifier.absoluteOffset(8.dp, 8.dp).size(20.dp, 10.dp)
                        .ring(Color.Red.copy(alpha = .5f), width.value, inset.value).bg(Color.White))
                }
            }
        }
        for (density in listOf(1f, 2f)) for (inside in listOf(false, true)) for (line in listOf(0f, 2f, 5f, 8f, 20f)) {
            compose.runOnIdle { scale.value = density; inset.value = inside; width.value = line }
            val bounds = compose.onNodeWithTag("ringCanvas").fetchSemanticsNode().boundsInWindow
            val body = androidx.compose.ui.geometry.Rect(8f, 8f, 28f, 18f)
            val outer = if (inside) body else androidx.compose.ui.geometry.Rect(8-line, 8-line, 28+line, 18+line)
            val inner = if (inside) androidx.compose.ui.geometry.Rect(8+line, 8+line, 28-line, 18-line) else body
            val hasInner = !inside || (20 > 2*line && 10 > 2*line)
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    for (y in 0 until 26) for (x in 0 until 36) {
                        val point = Offset(x + .5f, y + .5f)
                        val painted = line > 0 && outer.contains(point) && !(hasInner && inner.contains(point))
                        val color = bitmap.getPixel((bounds.left + point.x*density).toInt(), (bounds.top + point.y*density).toInt())
                        assertEquals("inset=$inside width=$line density=$density pixel=$point",
                            if (painted) 127f else 255f, android.graphics.Color.green(color).toFloat(), 1f)
                    }
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun negativeOutlineChangesKeepNativeInputFocusSelectionAndEditing() {
        val offset = mutableStateOf(3f)
        val style = mutableStateOf(TW.LineStyle.Solid)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kept")
            BasicTextField(input, Modifier.width(160.dp).height(40.dp)
                .outline(Color.Red, 4f, offset.value, style = style.value).testTag("outlineInput"))
        }
        compose.onNodeWithTag("outlineInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (line in TW.LineStyle.entries) for (amount in listOf(-100f, -4f, 3f)) {
            compose.runOnIdle { offset.value = amount; style.value = line }
            compose.onNodeWithTag("outlineInput").assertWidthIsEqualTo(160.dp).assertHeightIsEqualTo(40.dp)
                .assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("outlineInput").performTextInput("XX")
        compose.onNodeWithTag("outlineInput").assertTextEquals("KXXt")
    }

    @Test fun negativeOutlineOffsetsKeepTheMinimumOuterSizeOnBothAxes() {
        val offset = mutableStateOf(-100f)
        val line = mutableStateOf(4f)
        val scale = mutableStateOf(1f)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(
                androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(scale.value),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr
            ) {
                Box(Modifier.size(64.dp, 44.dp).bg(Color.White).testTag("outlineCanvas"),
                    contentAlignment = androidx.compose.ui.AbsoluteAlignment.TopLeft) {
                    Box(Modifier.absoluteOffset(12.dp, 12.dp).size(40.dp, 20.dp)
                        .outline(Color.Red, line.value, offset.value).bg(Color.White).testTag("outlineBody"))
                }
            }
        }
        for (density in listOf(1f, 2f)) for (rightToLeft in listOf(false, true))
            for (width in listOf(2f, 4f)) for (amount in listOf(-100f, -12f, -4f, 0f, 3f)) {
                compose.runOnIdle { scale.value = density; rtl.value = rightToLeft; line.value = width; offset.value = amount }
                compose.onNodeWithTag("outlineBody").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(20.dp)
                val bounds = compose.onNodeWithTag("outlineCanvas").fetchSemanticsNode().boundsInWindow
                val x = amount.coerceAtLeast(-20f)
                val y = amount.coerceAtLeast(-10f)
                val outer = androidx.compose.ui.geometry.Rect(12 - x - width, 12 - y - width,
                    52 + x + width, 32 + y + width)
                val inner = androidx.compose.ui.geometry.Rect(12 - x, 12 - y, 52 + x, 32 + y)
                compose.runOnIdle {
                    val view = compose.activity.window.decorView
                    val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                    try {
                        view.draw(Canvas(bitmap))
                        val samples = (0 until 64).map { Offset(it + .5f, 22.5f) } +
                            (0 until 44).map { Offset(32.5f, it + .5f) } + listOf(
                                Offset(outer.left + .5f, outer.top + .5f),
                                Offset(outer.right - .5f, outer.top + .5f),
                                Offset(outer.left + .5f, outer.bottom - .5f),
                                Offset(outer.right - .5f, outer.bottom - .5f))
                        for (point in samples) {
                            val red = outer.contains(point) && !inner.contains(point)
                            val color = bitmap.getPixel((bounds.left + point.x * density).toInt(),
                                (bounds.top + point.y * density).toInt())
                            assertEquals("width=$width offset=$amount density=$density rtl=$rightToLeft pixel=$point",
                                if (red) android.graphics.Color.RED else android.graphics.Color.WHITE, color)
                        }
                    } finally { bitmap.recycle() }
                }
            }
    }

    @Test fun outlineDrawsOutsideWithGapAndDoesNotChangeLayout() {
        compose.setContent {
            Box(Modifier.testTag("canvas").size(16).bg(Color.White)) {
                Box(Modifier.absoluteOffset(12.dp, 12.dp).size(10)
                    .outline(Color.Red, width = 4f, offset = 2f).bg(Color.Blue).testTag("outlined"))
            }
        }
        compose.onNodeWithTag("outlined").assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
        val bounds = compose.onNodeWithTag("canvas").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        fun at(x: Int) = captureColorAt(Offset(bounds.left + x * density, bounds.top + 32 * density))
        assertEquals(Color.Red, at(8))
        assertEquals(Color.White, at(11))
        assertEquals(Color.Blue, at(15))
    }

    @Test fun translucentBorderCornersArePaintedOnlyOnce() {
        val style = mutableStateOf(TW.LineStyle.Solid)
        compose.setContent {
            Box(Modifier.testTag("border").size(10).borderEdges(setOf(TW.Edge.Top, TW.Edge.Left),
                Color.Red.copy(alpha = .5f), 6f, style.value).bg(Color.White))
        }
        val viewport = compose.onNodeWithTag("border")
        viewport.assertWidthIsEqualTo(40.dp).assertHeightIsEqualTo(40.dp)
        val bounds = viewport.fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        for (line in TW.LineStyle.entries.filter { it != TW.LineStyle.None }) {
            compose.runOnIdle { style.value = line }
            val color = captureColorAt(Offset(bounds.left + density, bounds.top + density))
            assertEquals(1f, color.red, .01f)
            // A native closed dashed path may leave this corner unpainted (SDK31).
            // BorderSideDeclarationTest separately checks strict full arrays against native phase/coverage.
            if (line != TW.LineStyle.Dashed) {
                assertEquals("corner green style=$line", .5f, color.green, .01f)
                assertEquals("corner blue style=$line", .5f, color.blue, .01f)
            }
            val nativePixels = compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    val w = bounds.width.roundToInt(); val h = bounds.height.roundToInt()
                    IntArray(w*h).also { bitmap.getPixels(it,0,w,bounds.left.roundToInt(),bounds.top.roundToInt(),w,h) }
                } finally { bitmap.recycle() }
            }
            assertTrue("native paint must be present style=$line",nativePixels.any { android.graphics.Color.green(it)<255 })
            assertTrue("half-alpha paint cannot be applied twice style=$line",nativePixels.all {
                android.graphics.Color.red(it)==255 && android.graphics.Color.green(it)>=127 && android.graphics.Color.blue(it)>=127
            })
        }
    }

    @Test fun insetRingAndDoubleBorderPaintSeparateBands() {
        compose.setContent {
            Column {
                Box(Modifier.size(10).ring(Color.Red, 4f, inset = true).bg(Color.White).testTag("ring"))
                Box(Modifier.testTag("double").size(10).border(Color.Red, 6f, style = TW.LineStyle.Double).bg(Color.White))
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(tag: String, x: Int): Color {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + 20 * density))
        }
        assertEquals(Color.Red, at("ring", 2))
        assertEquals(Color.White, at("ring", 6))
        assertEquals(Color.Red, at("double", 1))
        assertEquals(Color.White, at("double", 3))
        assertEquals(Color.Red, at("double", 5))
    }

    @Test fun zeroWidthEdgeBordersKeepContentAndLayout() {
        val style = mutableStateOf(TW.LineStyle.Solid)
        compose.setContent {
            Box(Modifier.w(20).h(10).borderEdges(setOf(TW.Edge.Top, TW.Edge.Bottom, TW.Edge.Left, TW.Edge.Right),
                Color.Red, 0f, style.value).bg(Color.White).testTag("zeroBorder"))
        }
        for (line in TW.LineStyle.entries) {
            compose.runOnIdle { style.value = line }
            compose.onNodeWithTag("zeroBorder").assertWidthIsEqualTo(80.dp).assertHeightIsEqualTo(40.dp)
            val bounds = compose.onNodeWithTag("zeroBorder").fetchSemanticsNode().boundsInWindow
            val density = compose.activity.resources.displayMetrics.density
            assertEquals(Color.White, captureColorAt(Offset(bounds.left + density, bounds.top + density)))
            assertEquals(Color.White, captureCenterColor("zeroBorder"))
        }
    }

    @Test fun edgeBorderStylesRespectEveryEdgeAndRTL() {
        val edge = mutableStateOf(TW.Edge.Top)
        val style = mutableStateOf(TW.LineStyle.Solid)
        val rtl = mutableStateOf(false)
        var clicks = 0
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.testTag("edgeViewport")) {
                    Box(Modifier.w(20).h(10).borderEdges(setOf(edge.value), Color.Red, 6f, style.value)
                        .bg(Color.White).testTag("edge").clickable { clicks++ })
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        for (rightToLeft in listOf(false, true)) for (selected in TW.Edge.entries) for (line in TW.LineStyle.entries) {
            compose.runOnIdle { rtl.value = rightToLeft; edge.value = selected; style.value = line }
            val viewport = compose.onNodeWithTag("edgeViewport")
            viewport.assertWidthIsEqualTo(80.dp).assertHeightIsEqualTo(40.dp)
            val bounds = viewport.fetchSemanticsNode().boundsInWindow
            fun at(x: Int, y: Int) = captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
            val horizontal = selected == TW.Edge.Top || selected == TW.Edge.Bottom
            val left = selected == TW.Edge.Left || selected == TW.Edge.Start && !rightToLeft || selected == TW.Edge.End && rightToLeft
            val across = if (horizontal) { if (selected == TW.Edge.Top) 3 else 37 } else if (left) 3 else 77
            val samples = (1..(if (horizontal) 77 else 37) step 4).map { along ->
                if (horizontal) at(along, across) else at(across, along)
            }
            when (line) {
                TW.LineStyle.Solid -> org.junit.Assert.assertTrue("solid edge=$selected rtl=$rightToLeft bounds=$bounds samples=$samples", samples.all { it == Color.Red })
                TW.LineStyle.None, TW.LineStyle.Double -> org.junit.Assert.assertTrue("gap edge=$selected rtl=$rightToLeft style=$line bounds=$bounds samples=$samples", samples.all { it == Color.White })
                TW.LineStyle.Dashed, TW.LineStyle.Dotted -> {
                    org.junit.Assert.assertTrue("colored edge=$selected rtl=$rightToLeft style=$line samples=$samples", samples.any { it.red > .99f && it.green < .1f })
                    org.junit.Assert.assertTrue("gap edge=$selected rtl=$rightToLeft style=$line samples=$samples", samples.any { it == Color.White })
                }
            }
            if (line == TW.LineStyle.Double) {
                val outer = if (horizontal) { if (selected == TW.Edge.Top) 1 else 39 } else if (left) 1 else 79
                assertEquals(Color.Red, if (horizontal) at(20, outer) else at(outer, 20))
            }
            assertEquals(Color.White, at(40, 20))
        }
        compose.onNodeWithTag("edge").performClick()
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @Test fun dashedAndDottedBordersContainGaps() {
        compose.setContent {
            Column {
                Box(Modifier.testTag("dashed").w(20).h(10).border(Color.Red, 2f, style = TW.LineStyle.Dashed)
                    .bg(Color.White))
                Box(Modifier.testTag("dotted").w(20).h(10).border(Color.Red, 2f, style = TW.LineStyle.Dotted)
                    .bg(Color.White))
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        for (tag in listOf("dashed", "dotted")) {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            val samples = (4..74).map { captureColorAt(Offset(bounds.left + it * density, bounds.top + density)) }
            assertEquals(true, samples.any { it.red > .9f && it.green < .4f && it.blue < .4f })
            assertEquals(true, samples.contains(Color.White))
        }
    }

    @Test fun cornerShapesKeepPhysicalCornersAndMirrorLogicalCorners() {
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                Column(Modifier.bg(Color.White)) {
                    Box(Modifier.size(10).clip(TW.roundedShape(topLeft = TW.Radius.Full))
                        .bg(Color.Red).testTag("physical"))
                    Box(Modifier.size(10).clip(TW.logicalRoundedShape(topStart = TW.Radius.Full))
                        .bg(Color.Red).testTag("logical"))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(tag: String, x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        assertEquals(Color.White, at("physical", 2, 2))
        assertEquals(Color.White, at("physical", 12, 4))
        assertEquals(Color.Red, at("physical", 37, 2))
        assertEquals(Color.Red, at("physical", 2, 37))
        assertEquals(Color.Red, at("logical", 2, 2))
        assertEquals(Color.White, at("logical", 37, 2))
        assertEquals(Color.Red, at("logical", 37, 37))
    }

    @Test fun gradientsUsePhysicalAnglesAndPreserveAspectRatio() {
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                val stops = listOf(0f to Color.Black, 1f to Color.White)
                Column {
                    Box(Modifier.w(20).h(10).bgLinear(stops, 90).testTag("horizontal"))
                    Box(Modifier.w(20).h(10).bgLinear(stops, 45).testTag("diagonal"))
                    Box(Modifier.w(20).h(10).bgRadial(stops).testTag("radial"))
                    Box(Modifier.w(20).h(10).bgRadial(stops, shape = TW.RadialShape.Circle).testTag("circle"))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(tag: String, x: Int, y: Int): Color {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + y * density))
        }
        assertEquals(true, at("horizontal", 5, 20).red < .12f)
        assertEquals(true, at("horizontal", 74, 20).red > .88f)
        assertEquals(at("diagonal", 20, 10).red, at("diagonal", 40, 30).red, .015f)
        assertEquals(at("radial", 60, 20).red, at("radial", 40, 30).red, .025f)
        assertEquals(true, at("radial", 40, 20).red < .08f)
        assertEquals(at("circle", 50, 20).red, at("circle", 40, 30).red, .025f)
    }

    @Test fun conicGradientStartsAtTopAndTurnsClockwise() {
        compose.setContent {
            Box(Modifier.size(10).bgConic(listOf(0f to Color.Red, .5f to Color.Red,
                .5f to Color.Blue, 1f to Color.Blue)).testTag("conic"))
        }
        val bounds = compose.onNodeWithTag("conic").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        assertEquals(Color.Red, captureColorAt(Offset(bounds.left + 30 * density, bounds.top + 20 * density)))
        assertEquals(Color.Blue, captureColorAt(Offset(bounds.left + 10 * density, bounds.top + 20 * density)))
    }

    @Test fun marginsChangeOuterSizeAndAllowNegativeOverlap() {
        compose.setContent {
            Column {
                Box(Modifier.testTag("positive").m(2).size(10))
                Box(Modifier.testTag("negative").m(-2).size(10))
                Row(Modifier.testTag("overlap")) {
                    Box(Modifier.mr(-2).size(10).bg(Color.Red))
                    Box(Modifier.size(10).bg(Color.Blue).testTag("blue"))
                }
            }
        }
        compose.onNodeWithTag("positive").assertWidthIsEqualTo(56.dp).assertHeightIsEqualTo(56.dp)
        compose.onNodeWithTag("negative").assertWidthIsEqualTo(24.dp).assertHeightIsEqualTo(24.dp)
        compose.onNodeWithTag("overlap").assertWidthIsEqualTo(72.dp).assertHeightIsEqualTo(40.dp)
        val row = compose.onNodeWithTag("overlap").getUnclippedBoundsInRoot()
        val blue = compose.onNodeWithTag("blue").getUnclippedBoundsInRoot()
        assertEquals(32.dp, blue.left - row.left)
    }

    @Test fun marginsResolvePhysicalAndLogicalDirectionsInRTL() {
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                Column {
                    Box(Modifier.bg(Color.White).testTag("physical")) {
                        Box(Modifier.ml(2).size(10).bg(Color.Red))
                    }
                    Box(Modifier.bg(Color.White).testTag("logical")) {
                        Box(Modifier.ms(2).size(10).bg(Color.Red))
                    }
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        fun at(tag: String, x: Int): Color {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return captureColorAt(Offset(bounds.left + x * density, bounds.top + 20 * density))
        }
        assertEquals(Color.White, at("physical", 2))
        assertEquals(Color.Red, at("physical", 10))
        assertEquals(Color.Red, at("logical", 2))
        assertEquals(Color.White, at("logical", 46))
    }

    @Test fun numeralFeaturesChangeNativeTextAdvances() {
        compose.setContent {
            Column {
                // Compare advances without per-glyph pixel hinting changing their widths.
                val style = TextStyle(fontSize = 24.sp, textMotion = androidx.compose.ui.text.style.TextMotion.Animated)
                BasicText("1111", Modifier.testTag("oneTabular"), style.tabularNums())
                BasicText("8888", Modifier.testTag("eightTabular"), style.tabularNums())
                BasicText("1111", Modifier.testTag("oneProportional"), style.proportionalNums())
                BasicText("8888", Modifier.testTag("eightProportional"), style.proportionalNums())
            }
        }
        val oneTabular = compose.onNodeWithTag("oneTabular").getUnclippedBoundsInRoot()
        val eightTabular = compose.onNodeWithTag("eightTabular").getUnclippedBoundsInRoot()
        val oneProportional = compose.onNodeWithTag("oneProportional").getUnclippedBoundsInRoot()
        val eightProportional = compose.onNodeWithTag("eightProportional").getUnclippedBoundsInRoot()
        assertEquals(oneTabular.right - oneTabular.left, eightTabular.right - eightTabular.left)
        assertEquals(true, oneProportional.right - oneProportional.left < eightProportional.right - eightProportional.left)
        assertEquals(oneTabular.bottom - oneTabular.top, oneProportional.bottom - oneProportional.top)
    }

    @Test fun textSizeAndLeadingControlActualLineBoxes() {
        var compactBaselines = emptyList<Float>()
        compose.setContent {
            Column {
                BasicText("A\nA\nA", Modifier.testTag("base"), TextStyle.Default.text(TW.TextSize.Base))
                BasicText("A\nA\nA", Modifier.testTag("spacing"), TextStyle.Default.text(TW.TextSize.Base).leading(8))
                BasicText("A\nA\nA", Modifier.testTag("multiplier"), TextStyle.Default.text(TW.TextSize.Base).leadingEm(2f))
                BasicText("A\nA\nA", Modifier.testTag("none"), TextStyle.Default.text(TW.TextSize.Base).leading(TW.Leading.None),
                    onTextLayout = { result -> compactBaselines = (0..2).map { result.getLineBaseline(it) } })
            }
        }
        compose.onNodeWithTag("base").assertHeightIsEqualTo(72.dp)
        compose.onNodeWithTag("spacing").assertHeightIsEqualTo(96.dp)
        compose.onNodeWithTag("multiplier").assertHeightIsEqualTo(96.dp)
        val density = compose.activity.resources.displayMetrics.density
        compose.runOnIdle {
            assertEquals(16 * density, compactBaselines[1] - compactBaselines[0], .5f)
            assertEquals(16 * density, compactBaselines[2] - compactBaselines[1], .5f)
        }
    }

    @Test fun gridAutoTrackMinimumKeepsNativeWordsUnbrokenUnderOverflow() {
        compose.setContent {
            val style = TextStyle(fontSize = 20.sp).fontMono()
            Column {
                BasicText("Alpha", Modifier.testTag("longestWord"), style)
                androidx.compose.ui.layout.Layout(
                    content = {
                        BasicText("Alpha beta", Modifier.gridItem(stretchWidth = true).testTag("wordCell"), style)
                        Box(Modifier)
                    },
                    modifier = Modifier.width(40.dp),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Auto, TW.GridTrack.Fr(1f)),
                        rows = listOf(TW.GridTrack.Points(80f)))
                )
            }
        }
        val word = compose.onNodeWithTag("longestWord").getUnclippedBoundsInRoot()
        val cell = compose.onNodeWithTag("wordCell").getUnclippedBoundsInRoot()
        assertEquals(true, word.right - word.left > 40.dp)
        assertEquals(true, cell.right - cell.left >= word.right - word.left - 1.dp)
    }

    @Test fun emTrackingScalesWithTheNativeFontSize() {
        val widths = mutableMapOf<String, Float>()
        compose.setContent {
            val density = androidx.compose.ui.platform.LocalDensity.current.density
            Column {
                for (scale in listOf(1f, 2f)) {
                    CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides
                        androidx.compose.ui.unit.Density(density, fontScale = scale)) {
                        for (spacing in listOf(0f, .25f, -.1f)) {
                            BasicText("HHHHHH", style = TextStyle.Default.text(TW.TextSize.Base).tracking(spacing),
                                onTextLayout = { widths["$scale/$spacing"] = it.getLineRight(0) - it.getLineLeft(0) })
                        }
                    }
                }
            }
        }
        compose.runOnIdle {
            for (scale in listOf(1f, 2f)) {
                assertEquals(true, widths.getValue("$scale/0.25") > widths.getValue("$scale/0.0"))
                assertEquals(true, widths.getValue("$scale/-0.1") < widths.getValue("$scale/0.0"))
            }
            val normal = widths.getValue("1.0/0.25") - widths.getValue("1.0/0.0")
            val large = widths.getValue("2.0/0.25") - widths.getValue("2.0/0.0")
            assertEquals(true, large > normal)
        }
    }

    @Test fun defaultLineHeightScalesWithNativeFontScale() {
        var expectedLarge = 0.dp
        compose.setContent {
            val density = androidx.compose.ui.platform.LocalDensity.current.density
            Column {
                BasicText("A\nA\nA", Modifier.testTag("normal"), TextStyle.Default.text(TW.TextSize.Base))
                CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides
                    androidx.compose.ui.unit.Density(density, fontScale = 2f)) {
                    expectedLarge = with(androidx.compose.ui.platform.LocalDensity.current) {
                        (16.sp.toPx() * 1.5f * 3).toDp()
                    }
                    BasicText("A\nA\nA", Modifier.testTag("large"), TextStyle.Default.text(TW.TextSize.Base))
                }
            }
        }
        compose.onNodeWithTag("normal").assertHeightIsEqualTo(72.dp)
        compose.onNodeWithTag("large").assertHeightIsEqualTo(expectedLarge)
        compose.runOnIdle { assertEquals(true, expectedLarge > 72.dp) }
    }

    @Test fun physicalLeftPaddingStaysLeftInRTL() {
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                Box(Modifier.testTag("outer").pl(3)) { Box(Modifier.size(5).testTag("inner")) }
            }
        }
        val outer = compose.onNodeWithTag("outer").getUnclippedBoundsInRoot()
        val inner = compose.onNodeWithTag("inner").getUnclippedBoundsInRoot()
        assertEquals(12.dp, inner.left - outer.left)
    }

    @Test fun translationUsesPhysicalDirectionInRTL() {
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                Box(Modifier.testTag("outer").w(20).h(10)) {
                    // Measure the translated content, rather than the outer offset wrapper.
                    Box(Modifier.translateX(1).size(5).testTag("inner"))
                }
            }
        }
        val outer = compose.onNodeWithTag("outer").getUnclippedBoundsInRoot()
        val inner = compose.onNodeWithTag("inner").getUnclippedBoundsInRoot()
        assertEquals(64.dp, inner.left - outer.left)
    }

    @Test fun nativePointerDrivesPressedVariant() {
        compose.setContent {
            val source = remember { MutableInteractionSource() }
            Box(Modifier.testTag("pressed").size(10).bg(Palette.blue500)
                .pressed(source) { motionSafe { bg(Palette.red500) } }
                .clickable(interactionSource = source, indication = null, role = Role.Button) {})
        }
        compose.onNodeWithTag("pressed").performTouchInput { down(center) }
        val pressed = captureCenterColor("pressed")
        assertEquals(Palette.red500.red, pressed.red, 0.01f)
        assertEquals(Palette.red500.green, pressed.green, 0.01f)
        compose.onNodeWithTag("pressed").performTouchInput { up() }
        val released = captureCenterColor("pressed")
        assertEquals(Palette.blue500.red, released.red, 0.01f)
        assertEquals(Palette.blue500.green, released.green, 0.01f)
    }

    @Test fun boxShadowPaintsOutsideWithoutFillingInterior() {
        compose.setContent {
            Box(Modifier.testTag("shadowCanvas").size(30).bg(Palette.white)) {
                Box(Modifier.absoluteOffset(40.dp, 40.dp).size(10).shadow(TW.Shadow.Md))
            }
        }
        val bounds = compose.onNodeWithTag("shadowCanvas").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        val outside = captureColorAt(Offset(bounds.left + 38 * density, bounds.top + 60 * density))
        assertEquals(true, outside.red < 1f)
        assertEquals(outside.red, outside.green, 0.01f)
        val inside = captureColorAt(Offset(bounds.left + 60 * density, bounds.top + 60 * density))
        assertEquals(1f, inside.red, 0f)
        compose.onNodeWithTag("shadowCanvas").assertWidthIsEqualTo(120.dp).assertHeightIsEqualTo(120.dp)
    }

    @Test fun shadowNoneAddsNoPaint() {
        compose.setContent {
            Box(Modifier.testTag("shadowCanvas").size(30).bg(Palette.white)) {
                Box(Modifier.absoluteOffset(40.dp, 40.dp).size(10).shadow(TW.Shadow.None))
            }
        }
        assertEquals(Color.White, captureCenterColor("shadowCanvas"))
    }

    @Test fun hardShadowUsesPhysicalOffsetAndExplicitColor() {
        compose.setContent {
            Box(Modifier.testTag("shadowCanvas").size(30).bg(Palette.white)) {
                Box(Modifier.absoluteOffset(40.dp, 40.dp).size(10).shadow(
                    layers = listOf(TW.ShadowLayer(4f, 0f, 0f, 0f, 1f)), color = Palette.blue500))
            }
        }
        val bounds = compose.onNodeWithTag("shadowCanvas").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        assertEquals(Color(Palette.blue500.toArgb()), captureColorAt(Offset(bounds.left + 82 * density, bounds.top + 60 * density)))
        assertEquals(Color.White, captureCenterColor("shadowCanvas"))
    }

    private fun captureCenterColor(tag: String, useUnmergedTree: Boolean = false): Color =
        captureColorAt(compose.onNodeWithTag(tag, useUnmergedTree = useUnmergedTree).fetchSemanticsNode().boundsInWindow.center)

    // PixelCopy under Robolectric/API 37 can return a stale window buffer.
    // Render the actual view tree with native graphics for deterministic pixel assertions.
    private fun captureColorAt(center: Offset): Color = compose.runOnIdle {
        val view = compose.activity.window.decorView
        val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
        try {
            view.draw(Canvas(bitmap))
            Color(bitmap.getPixel(center.x.roundToInt(), center.y.roundToInt()))
        } finally {
            bitmap.recycle()
        }
    }
}
