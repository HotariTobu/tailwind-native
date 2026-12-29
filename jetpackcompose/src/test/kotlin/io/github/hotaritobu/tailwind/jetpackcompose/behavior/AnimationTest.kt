package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.animation.core.VectorConverter
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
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
