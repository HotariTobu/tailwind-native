package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.gestures.Scrollable2DState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.abs

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w800dp-h1200dp-xhdpi")
class TouchAction2DTest {
    @get:Rule
    val composeRule = createComposeRule()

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
                modifier = Modifier
                    .size(200.dp)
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
                modifier = Modifier
                    .size(200.dp)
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
                modifier = Modifier
                    .size(200.dp)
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
                modifier = Modifier
                    .size(200.dp)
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
                modifier = Modifier
                    .size(200.dp)
                    .scrollable2D(state, touchAction = TW.TouchAction.Auto),
            ) {
                Box(
                    modifier = Modifier
                        .size(200.dp)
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
}
