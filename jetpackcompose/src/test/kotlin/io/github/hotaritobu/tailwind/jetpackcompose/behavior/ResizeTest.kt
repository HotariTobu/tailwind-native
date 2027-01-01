package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import androidx.compose.ui.unit.width
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w800dp-h1200dp-xhdpi")
class ResizeTest {
    @get:Rule val composeRule = createComposeRule()

    @Test
    fun resizeBothPreservesInitialLayoutAndClampsDragToMinMax() {
        composeRule.setContent {
            Box(modifier = Modifier.size(400.dp)) {
                Box(
                    modifier =
                        Modifier.w(40)
                            .h(20)
                            .resize(
                                TW.Resize.Both,
                                minSize = DpSize(120.dp, 60.dp),
                                maxSize = DpSize(300.dp, 180.dp),
                            )
                            .testTag("resizable"),
                )
            }
        }

        composeRule.waitForIdle()
        val initial = composeRule.onNodeWithTag("resizable").getUnclippedBoundsInRoot()
        assertEquals(160f, initial.width.value, 1f)
        assertEquals(80f, initial.height.value, 1f)

        // Drag bottom-right grip well beyond maxSize -> clamps to 300dp x 180dp.
        composeRule.onNodeWithTag("resizable").performTouchInput {
            val start = Offset(width - 4.dp.toPx(), height - 4.dp.toPx())
            down(start)
            moveBy(Offset(200.dp.toPx(), 200.dp.toPx()))
            up()
        }
        composeRule.waitForIdle()
        val expanded = composeRule.onNodeWithTag("resizable").getUnclippedBoundsInRoot()
        assertEquals(300f, expanded.width.value, 1f)
        assertEquals(180f, expanded.height.value, 1f)

        // Drag bottom-right grip well below minSize -> clamps to 120dp x 60dp.
        composeRule.onNodeWithTag("resizable").performTouchInput {
            val start = Offset(width - 4.dp.toPx(), height - 4.dp.toPx())
            down(start)
            moveBy(Offset(-250.dp.toPx(), -200.dp.toPx()))
            up()
        }
        composeRule.waitForIdle()
        val shrunk = composeRule.onNodeWithTag("resizable").getUnclippedBoundsInRoot()
        assertEquals(120f, shrunk.width.value, 1f)
        assertEquals(60f, shrunk.height.value, 1f)
    }

    @Test
    fun resizeXOnlyChangesWidthOnDrag() {
        composeRule.setContent {
            Box(modifier = Modifier.size(400.dp)) {
                Box(
                    modifier =
                        Modifier.w(40)
                            .h(20)
                            .resize(
                                TW.Resize.X,
                                minSize = DpSize(120.dp, 60.dp),
                                maxSize = DpSize(300.dp, 180.dp),
                            )
                            .testTag("resizable-x"),
                )
            }
        }

        composeRule.waitForIdle()
        composeRule.onNodeWithTag("resizable-x").performTouchInput {
            val start = Offset(width - 4.dp.toPx(), height - 4.dp.toPx())
            down(start)
            moveBy(Offset(80.dp.toPx(), 80.dp.toPx()))
            up()
        }
        composeRule.waitForIdle()

        val bounds = composeRule.onNodeWithTag("resizable-x").getUnclippedBoundsInRoot()
        assertEquals(240f, bounds.width.value, 1f)
        assertEquals(80f, bounds.height.value, 1f)
    }

    @Test
    fun resizeAccessibilityActionsAdjustSize() {
        composeRule.setContent {
            Box(modifier = Modifier.size(400.dp)) {
                Box(
                    modifier =
                        Modifier.w(40)
                            .h(20)
                            .resize(
                                TW.Resize.Both,
                                minSize = DpSize(120.dp, 60.dp),
                                maxSize = DpSize(300.dp, 180.dp),
                            )
                            .testTag("resizable-a11y"),
                )
            }
        }

        composeRule.waitForIdle()
        val actions =
            composeRule
                .onNodeWithTag("resizable-a11y")
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsActions.CustomActions)
                .orEmpty()
        val increaseWidth = actions.first { it.label == "Increase width" }
        val increaseHeight = actions.first { it.label == "Increase height" }

        composeRule.runOnIdle {
            increaseWidth.action()
            increaseHeight.action()
        }
        composeRule.waitForIdle()

        val resized = composeRule.onNodeWithTag("resizable-a11y").getUnclippedBoundsInRoot()
        assertEquals(170f, resized.width.value, 1f)
        assertEquals(90f, resized.height.value, 1f)
    }
}
