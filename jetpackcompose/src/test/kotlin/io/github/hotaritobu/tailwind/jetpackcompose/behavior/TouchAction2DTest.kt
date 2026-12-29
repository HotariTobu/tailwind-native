package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.gestures.Scrollable2DState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.compose.ui.unit.dp
import kotlin.math.abs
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
class TouchAction2DTest {
    @get:Rule val composeRule = createComposeRule()

    @Test
    fun scrollable2DAutoAllowsBothAxes() {
        var total = Offset.Zero

        composeRule.setContent {
            val state = remember {
                Scrollable2DState { delta ->
                    total += delta
                    delta
                }
            }
            Box(
                modifier =
                    Modifier.size(200.dp)
                        .scrollable2D(state, touchAction = TW.TouchAction.Auto)
                        .testTag("surface"),
            )
        }

        composeRule.waitForIdle()
        composeRule.onNodeWithTag("surface").performTouchInput {
            swipe(start = Offset(100f, 100f), end = Offset(180f, 180f), durationMillis = 120)
        }
        composeRule.waitForIdle()

        assertTrue("Expected horizontal scroll delta, got $total", total.x > 0f)
        assertTrue("Expected vertical scroll delta, got $total", total.y > 0f)
    }

    @Test
    fun scrollable2DPanXRestrictsToHorizontalAxis() {
        var total = Offset.Zero

        composeRule.setContent {
            val state = remember {
                Scrollable2DState { delta ->
                    total += delta
                    delta
                }
            }
            Box(
                modifier =
                    Modifier.size(200.dp)
                        .scrollable2D(state, touchAction = TW.TouchAction.PanX)
                        .testTag("surface"),
            )
        }

        composeRule.waitForIdle()
        composeRule.onNodeWithTag("surface").performTouchInput {
            swipe(start = Offset(100f, 100f), end = Offset(200f, 130f), durationMillis = 120)
        }
        composeRule.waitForIdle()

        assertTrue("Expected horizontal scroll delta, got $total", total.x > 0f)
        assertEquals(0f, total.y, 0.01f)
    }

    @Test
    fun scrollable2DPanYRestrictsToVerticalAxis() {
        var total = Offset.Zero

        composeRule.setContent {
            val state = remember {
                Scrollable2DState { delta ->
                    total += delta
                    delta
                }
            }
            Box(
                modifier =
                    Modifier.size(200.dp)
                        .scrollable2D(state, touchAction = TW.TouchAction.PanY)
                        .testTag("surface"),
            )
        }

        composeRule.waitForIdle()
        composeRule.onNodeWithTag("surface").performTouchInput {
            swipe(start = Offset(100f, 100f), end = Offset(130f, 200f), durationMillis = 120)
        }
        composeRule.waitForIdle()

        assertEquals(0f, total.x, 0.01f)
        assertTrue("Expected vertical scroll delta, got $total", total.y > 0f)
    }

    @Test
    fun scrollable2DNoneBlocksTouchDrag() {
        var total = Offset.Zero

        composeRule.setContent {
            val state = remember {
                Scrollable2DState { delta ->
                    total += delta
                    delta
                }
            }
            Box(
                modifier =
                    Modifier.size(200.dp)
                        .scrollable2D(state, touchAction = TW.TouchAction.None)
                        .testTag("surface"),
            )
        }

        composeRule.waitForIdle()
        composeRule.onNodeWithTag("surface").performTouchInput {
            swipe(start = Offset(100f, 100f), end = Offset(180f, 180f), durationMillis = 120)
        }
        composeRule.waitForIdle()

        assertEquals(0f, abs(total.x) + abs(total.y), 0.01f)
    }

    @Test
    fun descendantTouchActionNoneRestrictsAncestorScrollable2D() {
        var total = Offset.Zero

        composeRule.setContent {
            val state = remember {
                Scrollable2DState { delta ->
                    total += delta
                    delta
                }
            }
            Box(
                modifier =
                    Modifier.size(200.dp).scrollable2D(state, touchAction = TW.TouchAction.Auto),
            ) {
                Box(
                    modifier =
                        Modifier.size(200.dp)
                            .touchAction(TW.TouchAction.None)
                            .testTag("child-none"),
                )
            }
        }

        composeRule.waitForIdle()
        composeRule.onNodeWithTag("child-none").performTouchInput {
            swipe(start = Offset(100f, 100f), end = Offset(180f, 180f), durationMillis = 120)
        }
        composeRule.waitForIdle()

        assertEquals(0f, abs(total.x) + abs(total.y), 0.01f)
    }

    @Test
    fun singleAxisVerticalScrollHonorsPanYPanXAndNone() {
        lateinit var panYState: ScrollState
        lateinit var panXState: ScrollState
        lateinit var noneState: ScrollState

        composeRule.setContent {
            panYState = rememberScrollState()
            panXState = rememberScrollState()
            noneState = rememberScrollState()
            Row {
                Box(
                    modifier =
                        Modifier.size(200.dp)
                            .verticalScroll(panYState, touchAction = TW.TouchAction.PanY)
                            .testTag("v-pany"),
                ) {
                    Box(Modifier.size(width = 200.dp, height = 800.dp))
                }
                Box(
                    modifier =
                        Modifier.size(200.dp)
                            .verticalScroll(panXState, touchAction = TW.TouchAction.PanX)
                            .testTag("v-panx"),
                ) {
                    Box(Modifier.size(width = 200.dp, height = 800.dp))
                }
                Box(
                    modifier =
                        Modifier.size(200.dp)
                            .verticalScroll(noneState, touchAction = TW.TouchAction.None)
                            .testTag("v-none"),
                ) {
                    Box(Modifier.size(width = 200.dp, height = 800.dp))
                }
            }
        }

        composeRule.waitForIdle()
        composeRule.onNodeWithTag("v-pany").performTouchInput {
            swipe(start = Offset(100f, 300f), end = Offset(100f, 60f), durationMillis = 120)
        }
        composeRule.onNodeWithTag("v-panx").performTouchInput {
            swipe(start = Offset(100f, 300f), end = Offset(100f, 60f), durationMillis = 120)
        }
        composeRule.onNodeWithTag("v-none").performTouchInput {
            swipe(start = Offset(100f, 300f), end = Offset(100f, 60f), durationMillis = 120)
        }
        composeRule.waitForIdle()

        assertTrue(
            "Expected verticalScroll with PanY to scroll, got ${panYState.value}",
            panYState.value > 0,
        )
        assertEquals("Expected verticalScroll with PanX to block vertical drag", 0, panXState.value)
        assertEquals("Expected verticalScroll with None to block vertical drag", 0, noneState.value)
    }

    @Test
    fun singleAxisHorizontalScrollHonorsPanXPanYAndNone() {
        lateinit var panXState: ScrollState
        lateinit var panYState: ScrollState
        lateinit var noneState: ScrollState

        composeRule.setContent {
            panXState = rememberScrollState()
            panYState = rememberScrollState()
            noneState = rememberScrollState()
            Column {
                Box(
                    modifier =
                        Modifier.size(200.dp)
                            .horizontalScroll(panXState, touchAction = TW.TouchAction.PanX)
                            .testTag("h-panx"),
                ) {
                    Box(Modifier.size(width = 800.dp, height = 200.dp))
                }
                Box(
                    modifier =
                        Modifier.size(200.dp)
                            .horizontalScroll(panYState, touchAction = TW.TouchAction.PanY)
                            .testTag("h-pany"),
                ) {
                    Box(Modifier.size(width = 800.dp, height = 200.dp))
                }
                Box(
                    modifier =
                        Modifier.size(200.dp)
                            .horizontalScroll(noneState, touchAction = TW.TouchAction.None)
                            .testTag("h-none"),
                ) {
                    Box(Modifier.size(width = 800.dp, height = 200.dp))
                }
            }
        }

        composeRule.waitForIdle()
        composeRule.onNodeWithTag("h-panx").performTouchInput {
            swipe(start = Offset(300f, 100f), end = Offset(60f, 100f), durationMillis = 120)
        }
        composeRule.onNodeWithTag("h-pany").performTouchInput {
            swipe(start = Offset(300f, 100f), end = Offset(60f, 100f), durationMillis = 120)
        }
        composeRule.onNodeWithTag("h-none").performTouchInput {
            swipe(start = Offset(300f, 100f), end = Offset(60f, 100f), durationMillis = 120)
        }
        composeRule.waitForIdle()

        assertTrue(
            "Expected horizontalScroll with PanX to scroll, got ${panXState.value}",
            panXState.value > 0,
        )
        assertEquals(
            "Expected horizontalScroll with PanY to block horizontal drag",
            0,
            panYState.value,
        )
        assertEquals(
            "Expected horizontalScroll with None to block horizontal drag",
            0,
            noneState.value,
        )
    }
}
