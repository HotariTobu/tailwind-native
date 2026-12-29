package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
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
class OverscrollTest {
    @get:Rule val composeRule = createComposeRule()

    @Test
    fun overscrollAutoChainsNestedScrollToOuterContainer() {
        lateinit var outerState: ScrollState
        lateinit var innerState: ScrollState

        composeRule.setContent {
            outerState = rememberScrollState()
            innerState = rememberScrollState()
            val innerOverscroll = TW.overscrollAuto()
            Column(
                modifier =
                    Modifier.size(width = 240.dp, height = 240.dp).verticalScroll(outerState),
            ) {
                Box(
                    modifier =
                        Modifier.size(width = 240.dp, height = 160.dp)
                            .then(innerOverscroll.modifier)
                            .verticalScroll(innerState, overscrollEffect = innerOverscroll.effect)
                            .testTag("inner"),
                ) {
                    Box(Modifier.size(width = 240.dp, height = 220.dp))
                }
                Box(Modifier.size(width = 240.dp, height = 400.dp))
            }
        }

        composeRule.waitForIdle()
        // Swipe upward well past inner's remaining scroll range (60dp) so leftover scroll chains to
        // outer.
        composeRule.onNodeWithTag("inner").performTouchInput {
            swipe(start = Offset(120f, 280f), end = Offset(120f, 20f), durationMillis = 150)
        }
        composeRule.waitForIdle()

        assertTrue(
            "Expected outer container to scroll via chaining with overscrollAuto, got ${outerState.value}",
            outerState.value > 0,
        )
    }

    @Test
    fun overscrollContainBlocksNestedScrollChaining() {
        lateinit var outerState: ScrollState
        lateinit var innerState: ScrollState

        composeRule.setContent {
            outerState = rememberScrollState()
            innerState = rememberScrollState()
            val innerOverscroll = TW.overscrollContain()
            Column(
                modifier =
                    Modifier.size(width = 240.dp, height = 240.dp).verticalScroll(outerState),
            ) {
                Box(
                    modifier =
                        Modifier.size(width = 240.dp, height = 160.dp)
                            .then(innerOverscroll.modifier)
                            .verticalScroll(innerState, overscrollEffect = innerOverscroll.effect)
                            .testTag("inner"),
                ) {
                    Box(Modifier.size(width = 240.dp, height = 220.dp))
                }
                Box(Modifier.size(width = 240.dp, height = 400.dp))
            }
        }

        composeRule.waitForIdle()
        composeRule.onNodeWithTag("inner").performTouchInput {
            swipe(start = Offset(120f, 280f), end = Offset(120f, 20f), durationMillis = 150)
        }
        composeRule.waitForIdle()

        assertTrue("Expected inner container to scroll to its boundary", innerState.value > 0)
        assertEquals(
            "Expected overscrollContain to block chaining to outer container",
            0,
            outerState.value,
        )
    }

    @Test
    fun overscrollNoneBlocksChainingAndDisablesOverscrollEffect() {
        lateinit var outerState: ScrollState
        lateinit var innerState: ScrollState
        var capturedEffect: Any? = Unit

        composeRule.setContent {
            outerState = rememberScrollState()
            innerState = rememberScrollState()
            val innerOverscroll = TW.overscrollNone()
            capturedEffect = innerOverscroll.effect
            Column(
                modifier =
                    Modifier.size(width = 240.dp, height = 240.dp).verticalScroll(outerState),
            ) {
                Box(
                    modifier =
                        Modifier.size(width = 240.dp, height = 160.dp)
                            .then(innerOverscroll.modifier)
                            .verticalScroll(innerState, overscrollEffect = innerOverscroll.effect)
                            .testTag("inner"),
                ) {
                    Box(Modifier.size(width = 240.dp, height = 220.dp))
                }
                Box(Modifier.size(width = 240.dp, height = 400.dp))
            }
        }

        composeRule.waitForIdle()
        assertNull("Expected overscrollNone to disable native OverscrollEffect", capturedEffect)

        composeRule.onNodeWithTag("inner").performTouchInput {
            swipe(start = Offset(120f, 280f), end = Offset(120f, 20f), durationMillis = 150)
        }
        composeRule.waitForIdle()

        assertTrue("Expected inner container to scroll to its boundary", innerState.value > 0)
        assertEquals(
            "Expected overscrollNone to block chaining to outer container",
            0,
            outerState.value,
        )
    }
}
