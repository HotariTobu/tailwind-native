package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import androidx.compose.ui.unit.width
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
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
class LayoutAndRuntimeTest {
    @get:Rule val composeRule = createComposeRule()

    @Test
    fun stickyUpdatesInSameFrameWithoutRecomposition() {
        lateinit var scrollState: ScrollState
        lateinit var scope: CoroutineScope
        var headerCompositions = 0

        composeRule.setContent {
            scrollState = rememberScrollState()
            scope = rememberCoroutineScope()
            Column(
                modifier =
                    Modifier.size(width = 300.dp, height = 200.dp)
                        .scrollViewport()
                        .verticalScroll(scrollState)
                        .testTag("viewport"),
            ) {
                Column(modifier = Modifier.fillMaxWidth().positionContainer()) {
                    Box(
                        modifier =
                            Modifier.fillMaxWidth().height(40.dp).sticky(top = 0).testTag("sticky"),
                    ) {
                        SideEffect { headerCompositions++ }
                    }
                    Box(modifier = Modifier.fillMaxWidth().height(400.dp))
                }
            }
        }

        composeRule.waitForIdle()
        val initialCompositions = headerCompositions
        val viewportTop = composeRule.onNodeWithTag("viewport").getUnclippedBoundsInRoot().top

        composeRule.runOnIdle { scope.launch { scrollState.scrollTo(150) } }
        composeRule.waitForIdle()

        val stickyBounds = composeRule.onNodeWithTag("sticky").getUnclippedBoundsInRoot()
        assertEquals(viewportTop.value, stickyBounds.top.value, 1f)
        assertEquals(
            "Sticky placement should not trigger recomposition on scroll",
            initialCompositions,
            headerCompositions,
        )
    }

    @Test
    fun displayNoneMeasuresZeroInStandardContainersAndExcludedFromColumns() {
        composeRule.setContent {
            Column {
                Row(modifier = Modifier.testTag("row")) {
                    Box(modifier = Modifier.testTag("hidden-item").displayNone().size(40.dp))
                    Box(modifier = Modifier.size(50.dp).testTag("visible-item"))
                }
                Layout(
                    modifier = Modifier.size(width = 200.dp, height = 100.dp),
                    measurePolicy = TW.columns(count = 2),
                    content = {
                        Box(modifier = Modifier.size(100.dp, 60.dp).displayNone())
                        Box(modifier = Modifier.size(100.dp, 40.dp).testTag("col-visible"))
                    },
                )
            }
        }

        composeRule.waitForIdle()
        val rowBounds = composeRule.onNodeWithTag("row").getUnclippedBoundsInRoot()
        val visibleBounds = composeRule.onNodeWithTag("visible-item").getUnclippedBoundsInRoot()
        assertEquals(50f, rowBounds.width.value, 0.5f)
        assertEquals(50f, rowBounds.height.value, 0.5f)
        assertEquals(0f, visibleBounds.left.value, 0.5f)

        val colVisibleBounds = composeRule.onNodeWithTag("col-visible").getUnclippedBoundsInRoot()
        assertEquals(0f, colVisibleBounds.left.value, 0.5f)
    }

    @Test
    fun translateUsesGraphicsLayerWithoutShiftingSiblingLayout() {
        composeRule.setContent {
            Row {
                Box(
                    modifier =
                        Modifier.size(40.dp).translateX(10).translateY(5).testTag("translated"),
                )
                Box(modifier = Modifier.size(40.dp).testTag("sibling"))
            }
        }

        composeRule.waitForIdle()
        val translatedBounds = composeRule.onNodeWithTag("translated").getUnclippedBoundsInRoot()
        val siblingBounds = composeRule.onNodeWithTag("sibling").getUnclippedBoundsInRoot()
        // translateX(10) = 40dp, translateY(5) = 20dp
        assertEquals(40f, translatedBounds.left.value, 1f)
        assertEquals(20f, translatedBounds.top.value, 1f)
        // Sibling stays at x = 40dp (unshifted layout slot of the first 40dp box)
        assertEquals(40f, siblingBounds.left.value, 1f)
        assertEquals(0f, siblingBounds.top.value, 1f)
    }

    @Test
    fun absoluteRespectsExplicitSizeAndAutoMargins() {
        composeRule.setContent {
            Layout(
                modifier = Modifier.size(200.dp, 100.dp),
                measurePolicy = TW.flexLayout(),
                content = {
                    Box(
                        modifier =
                            Modifier.absolute(left = 0, right = 0, top = 0, bottom = 0)
                                .w(10)
                                .h(10)
                                .autoMargins(
                                    setOf(TW.Edge.Left, TW.Edge.Right, TW.Edge.Top, TW.Edge.Bottom),
                                )
                                .testTag("centered-abs"),
                    )
                },
            )
        }

        composeRule.waitForIdle()
        val bounds = composeRule.onNodeWithTag("centered-abs").getUnclippedBoundsInRoot()
        assertEquals(40f, bounds.width.value, 1f)
        assertEquals(40f, bounds.height.value, 1f)
        assertEquals(80f, bounds.left.value, 1f)
        assertEquals(30f, bounds.top.value, 1f)
    }

    @Test
    fun queryContainerContainmentPreventsOscillation() {
        composeRule.setContent {
            Column(modifier = Modifier.size(200.dp, 200.dp)) {
                Box(modifier = Modifier.queryContainer().testTag("container")) {
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .w(30)
                                .atContainer(minWidth = 100f) { w(5) }
                                .testTag("child"),
                    )
                }
            }
        }

        composeRule.waitForIdle()
        val containerBounds = composeRule.onNodeWithTag("container").getUnclippedBoundsInRoot()
        val childBounds = composeRule.onNodeWithTag("child").getUnclippedBoundsInRoot()
        assertEquals(200f, containerBounds.width.value, 1f)
        assertEquals(20f, childBounds.width.value, 1f)
    }

    @Test
    fun flexAutoMinWidthRespectsContentUnlessOverridden() {
        composeRule.setContent {
            Column {
                Layout(
                    modifier = Modifier.size(width = 100.dp, height = 40.dp),
                    measurePolicy = TW.flexLayout(),
                    content = {
                        Box(modifier = Modifier.flexItem(shrink = 1.0).testTag("auto-min")) {
                            Box(modifier = Modifier.size(80.dp, 20.dp))
                        }
                        Box(modifier = Modifier.size(60.dp, 20.dp))
                    },
                )
                Layout(
                    modifier = Modifier.size(width = 100.dp, height = 40.dp),
                    measurePolicy = TW.flexLayout(),
                    content = {
                        Box(
                            modifier = Modifier.minW(0).flexItem(shrink = 1.0).testTag("zero-min"),
                        ) {
                            Box(modifier = Modifier.size(80.dp, 20.dp))
                        }
                        Box(modifier = Modifier.size(60.dp, 20.dp))
                    },
                )
            }
        }

        composeRule.waitForIdle()
        val autoMinWidth = composeRule.onNodeWithTag("auto-min").getUnclippedBoundsInRoot().width
        val zeroMinWidth = composeRule.onNodeWithTag("zero-min").getUnclippedBoundsInRoot().width
        assertEquals(80f, autoMinWidth.value, 1f)
        assertTrue(
            "min-w-0 flex item should shrink below content width (got $zeroMinWidth)",
            zeroMinWidth.value < 80f,
        )
    }

    @Test
    fun transformChainHasStructuralEquality() {
        val a = Modifier.rotateX(30, perspective = 400).rotateY(20)
        val b = Modifier.rotateX(30, perspective = 400).rotateY(20)
        assertEquals(a, b)
        assertEquals(a.hashCode(), b.hashCode())
    }
}
