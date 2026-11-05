package dev.tailwind.nativeui

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.input.pointer.positionChangeIgnoreConsumed
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsDisplayed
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

/** Test-local candidate routes: successful suppression alone must not masquerade as touch-action. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class TouchActionRouteProbeTest {
    @get:Rule val compose = createComposeRule()
    private enum class Route { NoScroll, NativeScroll, ConsumeMain, ParentNestedBlock, ChildNestedBlock, NativeNodeGate }
    private data class Observation(val scroll: Int, val longPresses: Int)

    private fun exercise(route: Route, accessibilityWhileTouching: Boolean = false,
                         initialTouchAllowed: Boolean = false, changedTouchAllowed: Boolean? = null,
                         initialEnabled: Boolean = true, changedEnabled: Boolean? = null): Observation {
        var longPresses = 0
        val touchAllowed = mutableStateOf(initialTouchAllowed)
        val enabled = mutableStateOf(initialEnabled)
        var slop = 0f
        lateinit var state: ScrollState
        val blocker = object : NestedScrollConnection {
            override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset =
                if (source == NestedScrollSource.UserInput) available else Offset.Zero
        }
        compose.setContent {
            val scroll = rememberScrollState()
            val configuration = LocalViewConfiguration.current
            SideEffect { state = scroll; slop = configuration.touchSlop }
            val parent = Modifier.size(200.dp, 160.dp).testTag("viewport")
                .then(if (route == Route.ParentNestedBlock) Modifier.nestedScroll(blocker) else Modifier)
                .then(when (route) {
                    Route.NoScroll -> Modifier
                    Route.NativeNodeGate -> Modifier.verticalScroll(scroll, touchAction = if (touchAllowed.value) TouchAction.Auto else TouchAction.None, enabled = enabled.value)
                    else -> Modifier.verticalScroll(scroll, enabled = enabled.value)
                })
            val surface = Modifier.size(200.dp, 600.dp)
                .then(if (route == Route.ChildNestedBlock) Modifier.nestedScroll(blocker) else Modifier)
                .then(if (route == Route.ConsumeMain) Modifier.pointerInput(Unit) {
                    val threshold = viewConfiguration.touchSlop
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        var distance = Offset.Zero
                        while (true) {
                            val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                            distance += change.positionChangeIgnoreConsumed()
                            if (change.pressed && !change.isConsumed && distance.getDistance() > threshold) change.consume()
                            if (!change.pressed) break
                        }
                    }
                } else Modifier)
                .pointerInput(Unit) { detectTapGestures(onLongPress = { longPresses++ }) }
                .testTag("surface")
            Column(parent) { Box(surface) }
        }
        compose.onNodeWithTag("surface").assertIsDisplayed()
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag("surface").performTouchInput {
            down(center)
        }
        changedTouchAllowed?.let {
            compose.runOnIdle { touchAllowed.value = it }
            compose.mainClock.advanceTimeByFrame()
        }
        changedEnabled?.let {
            compose.runOnIdle { enabled.value = it }
            compose.mainClock.advanceTimeByFrame()
        }
        compose.onNodeWithTag("surface").performTouchInput {
            advanceEventTime(20)
            moveBy(Offset(0f, -(slop * 2 + 1)))
            advanceEventTime(700)
        }
        compose.mainClock.advanceTimeBy(700)
        if (accessibilityWhileTouching) {
            compose.onNodeWithTag("viewport").performSemanticsAction(SemanticsActions.ScrollBy) { it(0f, 80f) }
            compose.mainClock.advanceTimeBy(1000)
        }
        compose.onNodeWithTag("surface").performTouchInput { up() }
        compose.mainClock.autoAdvance = true
        compose.waitForIdle()
        return compose.runOnIdle { Observation(state.value, longPresses) }
    }

    @Test fun explicitNativeNodeRouteAllowsTouchWithNativePanPositive() {
        val result = exercise(Route.NativeNodeGate, initialTouchAllowed = true)
        assertTrue(result.scroll > 0)
        assertEquals(0, result.longPresses)
    }
    @Test fun policyEnabledMidGestureDoesNotStartNativePan() {
        val result = exercise(Route.NativeNodeGate, initialTouchAllowed = false, changedTouchAllowed = true)
        assertEquals(0, result.scroll)
        assertEquals(1, result.longPresses)
    }
    @Test fun policyDisabledMidGestureDoesNotCancelNativePan() {
        val result = exercise(Route.NativeNodeGate, initialTouchAllowed = true, changedTouchAllowed = false)
        assertTrue(result.scroll > 0)
        assertEquals(0, result.longPresses)
    }
    @Test fun nativeDisablingMidGestureStopsPanAndKeepsChildGesture() {
        val result = exercise(Route.NativeScroll, initialEnabled = true, changedEnabled = false)
        assertEquals(0, result.scroll)
        assertEquals(1, result.longPresses)
    }
    @Test fun adaptedDisablingMidGestureMatchesNative() {
        val result = exercise(Route.NativeNodeGate, initialTouchAllowed = true, initialEnabled = true, changedEnabled = false)
        assertEquals(0, result.scroll)
        assertEquals(1, result.longPresses)
    }
    @Test fun nativeEnablingMidGestureKeepsNativeStartBoundary() {
        val result = exercise(Route.NativeScroll, initialEnabled = false, changedEnabled = true)
        assertEquals(0, result.scroll)
        assertEquals(1, result.longPresses)
    }
    @Test fun adaptedEnablingMidGestureMatchesNativeStartBoundary() {
        val result = exercise(Route.NativeNodeGate, initialTouchAllowed = true, initialEnabled = false, changedEnabled = true)
        assertEquals(0, result.scroll)
        assertEquals(1, result.longPresses)
    }
    @Test fun explicitNativeNodeRouteBlocksOnlyItsOwnTouchHandlerAndPreservesChildLongPress() {
        val result = exercise(Route.NativeNodeGate)
        assertEquals(0, result.scroll)
        assertEquals(1, result.longPresses)
    }
    @Test fun explicitNativeNodeRouteRetainsNativeAccessibilityScrollDuringTouch() {
        val result = exercise(Route.NativeNodeGate, accessibilityWhileTouching = true)
        assertTrue(result.scroll > 0)
        assertEquals(1, result.longPresses)
    }
    private fun exerciseWheel(gated: Boolean): Int {
        lateinit var state: ScrollState
        compose.setContent {
            val scroll = rememberScrollState()
            SideEffect { state = scroll }
            Column(Modifier.size(200.dp, 160.dp).testTag("wheel-viewport")
                .then(if (gated) Modifier.verticalScroll(scroll, touchAction = TouchAction.None) else Modifier.verticalScroll(scroll))) {
                Box(Modifier.size(200.dp, 600.dp))
            }
        }
        compose.onNodeWithTag("wheel-viewport").performMouseInput { enter(center); scroll(80f) }
        compose.mainClock.advanceTimeBy(1000)
        compose.waitForIdle()
        return compose.runOnIdle { state.value }
    }
    @Test fun nativeMouseWheelBaselineActuallyScrolls() {
        assertTrue(exerciseWheel(gated = false) > 0)
    }
    @Test fun explicitNativeNodeRoutePreservesNativeMouseWheel() {
        assertTrue(exerciseWheel(gated = true) > 0)
    }
    @Test fun nativeLongPressRemainsPossibleAfterMovementWithoutViewportPan() {
        val result = exercise(Route.NoScroll)
        assertEquals(0, result.scroll)
        assertEquals(1, result.longPresses)
    }
    @Test fun nativeViewportPanCancelsThePendingChildLongPress() {
        val result = exercise(Route.NativeScroll)
        assertTrue(result.scroll > 0)
        assertEquals(0, result.longPresses)
    }
    @Test fun consumingMovementBlocksPanButAlsoCancelsTheChildGesture() {
        val result = exercise(Route.ConsumeMain)
        assertEquals(0, result.scroll)
        assertEquals(0, result.longPresses)
    }
    @Test fun parentNestedScrollBlocksDeltaButStillCancelsTheChildGesture() {
        val result = exercise(Route.ParentNestedBlock)
        assertEquals(0, result.scroll)
        assertEquals(0, result.longPresses)
    }
    @Test fun childNestedScrollCannotControlItsAncestorViewport() {
        val result = exercise(Route.ChildNestedBlock)
        assertTrue(result.scroll > 0)
        assertEquals(0, result.longPresses)
    }
}
