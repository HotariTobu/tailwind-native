package dev.tailwind.nativeui

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.rememberScrollable2DState
import androidx.compose.foundation.gestures.scrollable2D
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class TouchDirectionTest {
    @get:Rule val compose = createComposeRule()
    private fun exercise(action: TouchAction, twoDimensional: Boolean, rtl: Boolean = false, reverse: Boolean = false) {
        val horizontal = action.horizontal
        val sign = if (action == TouchAction.PanLeft || action == TouchAction.PanUp) 1f else -1f
        val policies = List(3) { mutableStateOf(action) }
        val values = List(3) { mutableStateOf(Offset.Zero) }
        val scrolls = arrayOfNulls<ScrollState>(3)
        val longPresses = IntArray(3)
        var slop = 0f
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val configuration = LocalViewConfiguration.current
                SideEffect { slop = configuration.touchSlop }
                Column {
                    repeat(3) { index ->
                        val state = rememberScrollState(200)
                        SideEffect { scrolls[index] = state }
                        val state2D = rememberScrollable2DState { values[index].value += it; it }
                        val modifier = if (twoDimensional) {
                            if (index == 0) Modifier.scrollable2D(state2D)
                            else Modifier.scrollable2D(state2D, touchAction = policies[index].value)
                        } else if (horizontal) {
                            if (index == 0) Modifier.horizontalScroll(state, reverseScrolling = reverse)
                            else Modifier.horizontalScroll(state, touchAction = policies[index].value, reverseScrolling = reverse)
                        } else {
                            if (index == 0) Modifier.verticalScroll(state, reverseScrolling = reverse)
                            else Modifier.verticalScroll(state, touchAction = policies[index].value, reverseScrolling = reverse)
                        }
                        Box(Modifier.size(150.dp).testTag("direction$index").then(modifier)) {
                            Box(Modifier.size(700.dp).pointerInput(Unit) {
                                detectTapGestures(onLongPress = { longPresses[index]++ })
                            })
                        }
                    }
                }
            }
        }
        fun position(index: Int) = if (twoDimensional) values[index].value else {
            val v = requireNotNull(scrolls[index]).value.toFloat()
            if (horizontal) Offset(v, 0f) else Offset(0f, v)
        }
        fun vector(value: Float) = if (horizontal) Offset(value, 0f) else Offset(0f, value)
        compose.mainClock.autoAdvance = false
        val initial = compose.runOnIdle { (0..2).map(::position) }
        val afterStart = mutableListOf<Offset>()
        val afterReverse = mutableListOf<Offset>()
        for (index in 0..2) {
            compose.onNodeWithTag("direction$index").performTouchInput {
                down(center)
                advanceEventTime(20); moveBy(vector(-sign * slop / 4))
                advanceEventTime(20); moveBy(vector((if (index == 2) -sign else sign) * slop * 3))
            }
            compose.mainClock.advanceTimeByFrame()
            afterStart.add(compose.runOnIdle { position(index) })
            if (index == 1) {
                compose.runOnIdle { policies[index].value = TouchAction.None }
                compose.mainClock.advanceTimeByFrame()
            }
            compose.onNodeWithTag("direction$index").performTouchInput {
                advanceEventTime(20); moveBy(vector((if (index == 2) sign else -sign) * slop * 4))
                advanceEventTime(700)
            }
            compose.mainClock.advanceTimeBy(700)
            afterReverse.add(compose.runOnIdle { position(index) })
            compose.onNodeWithTag("direction$index").performTouchInput { cancel() }
        }
        compose.runOnIdle {
            assertNotEquals("Original native start positive", initial[0], afterStart[0])
            assertEquals("Allowed start native displacement", afterStart[0], afterStart[1])
            assertNotEquals("Original native reversal positive", afterStart[0], afterReverse[0])
            assertEquals("Reversal retains permission", afterReverse[0], afterReverse[1])
            assertEquals(initial[2], afterStart[2])
            assertEquals("Forbidden start cannot recover", initial[2], afterReverse[2])
            assertEquals("Rejected pan preserves child long press", 1, longPresses[2])
            assertEquals(0, longPresses[1])
            if (twoDimensional) assertEquals(0f, if (horizontal) afterReverse[1].y else afterReverse[1].x)
        }
        compose.mainClock.autoAdvance = true
    }
    @Test fun leftNativeViewport() = exercise(TouchAction.PanLeft, false)
    @Test fun rightNativeViewport() = exercise(TouchAction.PanRight, false)
    @Test fun upNativeViewport() = exercise(TouchAction.PanUp, false)
    @Test fun downNativeViewport() = exercise(TouchAction.PanDown, false)
    @Test fun leftNative2D() = exercise(TouchAction.PanLeft, true)
    @Test fun rightNative2D() = exercise(TouchAction.PanRight, true)
    @Test fun upNative2D() = exercise(TouchAction.PanUp, true)
    @Test fun downNative2D() = exercise(TouchAction.PanDown, true)
    @Test fun physicalLeftIsUnchangedByReversedScroll() = exercise(TouchAction.PanLeft, false, reverse = true)
    @Test fun physicalRightIsUnchangedByRtlReversedScroll() = exercise(TouchAction.PanRight, false, rtl = true, reverse = true)
    @Test fun physicalUpIsUnchangedByReversedScroll() = exercise(TouchAction.PanUp, false, reverse = true)
    @Test fun physicalDownIsUnchangedByReversedScroll() = exercise(TouchAction.PanDown, false, reverse = true)
    @Test fun physicalLeftIsUnchangedByRtl() = exercise(TouchAction.PanLeft, false, true)
    @Test fun physicalRightIsUnchangedByRtl() = exercise(TouchAction.PanRight, false, true)
}
