package dev.tailwind.nativeui

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Pointer Events 4 §7.2: an initially forbidden direction cannot become viewport pan later. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class TouchPanStartTest {
    @get:Rule val compose = createComposeRule()
    private fun exercise(horizontal: Boolean, policy: Boolean, handover: Boolean = false,
                         noScroll: Boolean = false): Pair<Int, Int> {
        lateinit var state: ScrollState
        var slop = 0f
        var longPresses = 0
        compose.setContent {
            val scroll = rememberScrollState(100)
            val configuration = LocalViewConfiguration.current
            SideEffect { state = scroll; slop = configuration.touchSlop }
            val native = if (horizontal) {
                if (policy) Modifier.horizontalScroll(scroll, touchAction = TouchAction.PanX) else Modifier.horizontalScroll(scroll)
            } else {
                if (policy) Modifier.verticalScroll(scroll, touchAction = TouchAction.PanY) else Modifier.verticalScroll(scroll)
            }
            Box(Modifier.size(150.dp).testTag("viewport").then(if (noScroll) Modifier else native)) {
                Box(Modifier.size(600.dp).pointerInput(Unit) { detectTapGestures(onLongPress = { longPresses++ }) })
            }
        }
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag("viewport").performTouchInput {
            down(center)
            if (handover) {
                advanceEventTime(20)
                down(1, center + Offset(10f, 10f))
                advanceEventTime(20)
                up(0)
            }
            advanceEventTime(20)
            moveBy(if (handover) 1 else 0, if (horizontal) Offset(0f, slop * 2 + 1) else Offset(slop * 2 + 1, 0f))
            advanceEventTime(20)
            moveBy(if (handover) 1 else 0, if (horizontal) Offset(-slop * 3, 0f) else Offset(0f, -slop * 3))
            advanceEventTime(700)
        }
        compose.mainClock.advanceTimeBy(700)
        val result = compose.runOnIdle { state.value to longPresses }
        compose.onNodeWithTag("viewport").performTouchInput { up(if (handover) 1 else 0) }
        compose.mainClock.autoAdvance = true
        return result
    }
    @Test fun nativeVerticalViewportCanStartAfterInitialHorizontalMovement() {
        val (scroll, child) = exercise(horizontal = false, policy = false)
        assertTrue(scroll > 100)
        assertEquals(0, child)
    }
    @Test fun panYDoesNotStartAfterInitialHorizontalMovementAndKeepsChildGesture() {
        val (scroll, child) = exercise(horizontal = false, policy = true)
        assertEquals(100, scroll)
        assertEquals(1, child)
    }
    @Test fun nativeHorizontalViewportCanStartAfterInitialVerticalMovement() {
        val (scroll, child) = exercise(horizontal = true, policy = false)
        assertTrue(scroll > 100)
        assertEquals(0, child)
    }
    @Test fun panXDoesNotStartAfterInitialVerticalMovementAndKeepsChildGesture() {
        val (scroll, child) = exercise(horizontal = true, policy = true)
        assertEquals(100, scroll)
        assertEquals(1, child)
    }
    private fun continueAllowedAxis(horizontal: Boolean) {
        lateinit var state: ScrollState
        var slop = 0f
        compose.setContent {
            val scroll = rememberScrollState(100)
            val configuration = LocalViewConfiguration.current
            SideEffect { state = scroll; slop = configuration.touchSlop }
            val viewport = if (horizontal) Modifier.horizontalScroll(scroll, touchAction = TouchAction.PanX)
                else Modifier.verticalScroll(scroll, touchAction = TouchAction.PanY)
            Box(Modifier.size(150.dp).testTag("viewport").then(viewport)) { Box(Modifier.size(600.dp)) }
        }
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag("viewport").performTouchInput {
            down(center)
            advanceEventTime(20)
            moveBy(if (horizontal) Offset(-slop * 2, 0f) else Offset(0f, -slop * 2))
        }
        compose.mainClock.advanceTimeByFrame()
        val started = compose.runOnIdle { state.value }
        assertTrue(started > 100)
        compose.onNodeWithTag("viewport").performTouchInput {
            advanceEventTime(20)
            moveBy(if (horizontal) Offset(0f, slop * 3) else Offset(slop * 3, 0f))
        }
        compose.mainClock.advanceTimeByFrame()
        compose.runOnIdle { assertEquals(started, state.value) }
        compose.onNodeWithTag("viewport").performTouchInput {
            advanceEventTime(20)
            moveBy(if (horizontal) Offset(slop, 0f) else Offset(0f, slop))
        }
        compose.mainClock.advanceTimeByFrame()
        compose.runOnIdle { assertTrue(state.value < started) }
        compose.onNodeWithTag("viewport").performTouchInput { cancel() }
        compose.mainClock.autoAdvance = true
    }
    @Test fun panXRetainsItsNativeAxisAndAllowsReversalAfterAllowedStart() = continueAllowedAxis(true)
    @Test fun panYRetainsItsNativeAxisAndAllowsReversalAfterAllowedStart() = continueAllowedAxis(false)
    @Test fun nativeChildLongPressSurvivesPrimaryPointerHandoverWithoutViewportPan() {
        val (scroll, child) = exercise(false, false, handover = true, noScroll = true)
        assertEquals(100, scroll)
        assertEquals(1, child)
    }
    @Test fun nativeViewportRecognizesTheRemainingPointerAfterPrimaryHandover() {
        val (scroll, child) = exercise(false, false, handover = true)
        assertTrue(scroll > 100)
        assertEquals(0, child)
    }
    @Test fun panYStillChecksInitialDirectionAfterPrimaryPointerHandover() {
        val (scroll, child) = exercise(false, true, handover = true)
        assertEquals(100, scroll)
        assertEquals(1, child)
    }
    private fun diagonal(horizontal: Boolean, allowedDominant: Boolean, split: Boolean, policy: Boolean = true) {
        lateinit var state: ScrollState
        var slop = 0f
        var longPresses = 0
        compose.setContent {
            val scroll = rememberScrollState(100)
            val configuration = LocalViewConfiguration.current
            SideEffect { state = scroll; slop = configuration.touchSlop }
            val modifier = if (horizontal) {
                if (policy) Modifier.horizontalScroll(scroll, touchAction = TouchAction.PanX) else Modifier.horizontalScroll(scroll)
            } else {
                if (policy) Modifier.verticalScroll(scroll, touchAction = TouchAction.PanY) else Modifier.verticalScroll(scroll)
            }
            Box(Modifier.size(150.dp).testTag("diagonal").then(modifier)) {
                Box(Modifier.size(600.dp).pointerInput(Unit) { detectTapGestures(onLongPress = { longPresses++ }) })
            }
        }
        compose.mainClock.autoAdvance = false
        val allowed = if (allowedDominant) slop * 2.5f else slop * 1.25f
        val cross = if (allowedDominant) slop * 1.25f else slop * 2.5f
        val first = if (horizontal) Offset(-allowed, -cross) else Offset(-cross, -allowed)
        val count = if (split) 10 else 1
        compose.onNodeWithTag("diagonal").performTouchInput {
            down(center)
            repeat(count) { advanceEventTime(10); moveBy(first / count.toFloat()) }
            advanceEventTime(20)
            moveBy(if (horizontal) Offset(-slop, 0f) else Offset(0f, -slop))
            advanceEventTime(700)
        }
        compose.mainClock.advanceTimeBy(700)
        compose.runOnIdle {
            if (allowedDominant || !policy) {
                assertTrue("Native allowed-axis pan must actually occur", state.value > 100)
                assertEquals(0, longPresses)
            } else {
                assertEquals(100, state.value)
                assertEquals(1, longPresses)
            }
        }
        compose.onNodeWithTag("diagonal").performTouchInput { up() }
        compose.mainClock.autoAdvance = true
    }
    @Test fun nativeVerticalPanAcceptsDiagonalEvenWhenHorizontalDominates() = diagonal(false, false, false, false)
    @Test fun nativeHorizontalPanAcceptsDiagonalEvenWhenVerticalDominates() = diagonal(true, false, false, false)
    @Test fun panYRejectsForbiddenDominantDiagonalInOneEvent() = diagonal(false, false, false)
    @Test fun panYRejectsForbiddenDominantDiagonalSplitAcrossEvents() = diagonal(false, false, true)
    @Test fun panYAcceptsAllowedDominantDiagonalInOneEvent() = diagonal(false, true, false)
    @Test fun panYAcceptsAllowedDominantDiagonalSplitAcrossEvents() = diagonal(false, true, true)
    @Test fun panXRejectsForbiddenDominantDiagonalInOneEvent() = diagonal(true, false, false)
    @Test fun panXRejectsForbiddenDominantDiagonalSplitAcrossEvents() = diagonal(true, false, true)
    @Test fun panXAcceptsAllowedDominantDiagonalInOneEvent() = diagonal(true, true, false)
    @Test fun panXAcceptsAllowedDominantDiagonalSplitAcrossEvents() = diagonal(true, true, true)
}
