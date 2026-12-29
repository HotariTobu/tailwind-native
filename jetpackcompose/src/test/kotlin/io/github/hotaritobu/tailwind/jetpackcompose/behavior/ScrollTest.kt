package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import androidx.compose.ui.unit.width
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
class ScrollTest {
    @get:Rule val composeRule = createComposeRule()

    @Test
    fun scrollPaddingResolvesSpacingScaleAndPrecedence() {
        val uniform = TW.scrollPadding(4)
        assertEquals(16.dp, uniform.calculateTopPadding())
        assertEquals(16.dp, uniform.calculateBottomPadding())
        assertEquals(16.dp, uniform.calculateLeftPadding(LayoutDirection.Ltr))
        assertEquals(16.dp, uniform.calculateRightPadding(LayoutDirection.Ltr))

        val axes = TW.scrollPadding(x = 4, y = 2)
        assertEquals(8.dp, axes.calculateTopPadding())
        assertEquals(8.dp, axes.calculateBottomPadding())
        assertEquals(16.dp, axes.calculateLeftPadding(LayoutDirection.Ltr))
        assertEquals(16.dp, axes.calculateRightPadding(LayoutDirection.Ltr))

        val edges = TW.scrollPadding(top = 1, end = 2, bottom = 3, start = 4)
        assertEquals(4.dp, edges.calculateTopPadding())
        assertEquals(12.dp, edges.calculateBottomPadding())
        assertEquals(16.dp, edges.calculateLeftPadding(LayoutDirection.Ltr))
        assertEquals(8.dp, edges.calculateRightPadding(LayoutDirection.Ltr))
        assertEquals(8.dp, edges.calculateLeftPadding(LayoutDirection.Rtl))
        assertEquals(16.dp, edges.calculateRightPadding(LayoutDirection.Rtl))
    }

    @Test
    fun scrollMarginSupportsSignedAndNegativeValues() {
        val negativeUniform = TW.scrollMargin(-4)
        assertEquals((-16).dp, negativeUniform.calculateTopPadding())
        assertEquals((-16).dp, negativeUniform.calculateBottomPadding())
        assertEquals((-16).dp, negativeUniform.calculateLeftPadding(LayoutDirection.Ltr))
        assertEquals((-16).dp, negativeUniform.calculateRightPadding(LayoutDirection.Ltr))

        val mixed = TW.scrollMargin(x = -2, y = 4)
        assertEquals(16.dp, mixed.calculateTopPadding())
        assertEquals(16.dp, mixed.calculateBottomPadding())
        assertEquals((-8).dp, mixed.calculateLeftPadding(LayoutDirection.Ltr))
        assertEquals((-8).dp, mixed.calculateRightPadding(LayoutDirection.Ltr))

        val directional = TW.scrollMargin(top = -1, end = 5, bottom = -3, start = -2)
        assertEquals((-4).dp, directional.calculateTopPadding())
        assertEquals((-12).dp, directional.calculateBottomPadding())
        assertEquals((-8).dp, directional.calculateLeftPadding(LayoutDirection.Ltr))
        assertEquals(20.dp, directional.calculateRightPadding(LayoutDirection.Ltr))
        assertEquals(20.dp, directional.calculateLeftPadding(LayoutDirection.Rtl))
        assertEquals((-8).dp, directional.calculateRightPadding(LayoutDirection.Rtl))
    }

    @Test
    fun lazyRowWithSnapAndScrollMarginComposesAndLaysOutCleanly() {
        composeRule.setContent {
            val listState = rememberLazyListState()
            LazyRow(
                state = listState,
                flingBehavior =
                    TW.snap(
                        listState,
                        alignment = TW.SnapAlign.Start,
                        padding = TW.scrollPadding(x = 4),
                    ),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier.size(width = 300.dp, height = 100.dp).testTag("snap-row"),
            ) {
                items(5) { index ->
                    Box(
                        modifier =
                            Modifier.width(120.dp)
                                .height(80.dp)
                                .scrollMargin(TW.scrollMargin(x = 2))
                                .testTag("item-$index"),
                    )
                }
            }
        }

        composeRule.waitForIdle()
        val rowBounds = composeRule.onNodeWithTag("snap-row").getUnclippedBoundsInRoot()
        assertEquals(300f, rowBounds.width.value, 1f)
        assertEquals(100f, rowBounds.height.value, 1f)

        val firstBounds = composeRule.onNodeWithTag("item-0").getUnclippedBoundsInRoot()
        assertEquals(120f, firstBounds.width.value, 1f)
        assertEquals(80f, firstBounds.height.value, 1f)

        val secondBounds = composeRule.onNodeWithTag("item-1").getUnclippedBoundsInRoot()
        assertEquals(120f, secondBounds.width.value, 1f)
        assertEquals(80f, secondBounds.height.value, 1f)
    }

    @Test
    fun overscrollContainAndNoneComposeAndConfigureEffect() {
        var containOverscroll: TWOverscroll? = null
        var noneOverscroll: TWOverscroll? = null

        composeRule.setContent {
            val contain = TW.overscrollContain()
            val none = TW.overscrollNone()
            containOverscroll = contain
            noneOverscroll = none

            Column {
                Column(
                    modifier =
                        Modifier.size(width = 200.dp, height = 100.dp)
                            .then(contain.modifier)
                            .verticalScroll(
                                rememberScrollState(),
                                overscrollEffect = contain.effect,
                            )
                            .testTag("overscroll-contain"),
                ) {
                    Box(modifier = Modifier.size(width = 200.dp, height = 240.dp))
                }
                Column(
                    modifier =
                        Modifier.size(width = 200.dp, height = 100.dp)
                            .then(none.modifier)
                            .verticalScroll(rememberScrollState(), overscrollEffect = none.effect)
                            .testTag("overscroll-none"),
                ) {
                    Box(modifier = Modifier.size(width = 200.dp, height = 240.dp))
                }
            }
        }

        composeRule.waitForIdle()
        assertTrue(containOverscroll != null)
        assertNull("overscrollNone should disable native overscroll effect", noneOverscroll?.effect)

        val containBounds =
            composeRule.onNodeWithTag("overscroll-contain").getUnclippedBoundsInRoot()
        assertEquals(200f, containBounds.width.value, 1f)
        assertEquals(100f, containBounds.height.value, 1f)

        val noneBounds = composeRule.onNodeWithTag("overscroll-none").getUnclippedBoundsInRoot()
        assertEquals(200f, noneBounds.width.value, 1f)
        assertEquals(100f, noneBounds.height.value, 1f)
    }

    @Test
    fun scrollbarAndTouchActionPanYComposeAndLayOutCleanly() {
        var capturedState: androidx.compose.foundation.ScrollState? = null

        composeRule.setContent {
            val scrollState = rememberScrollState()
            capturedState = scrollState

            Column(
                modifier =
                    Modifier.size(width = 240.dp, height = 120.dp)
                        .scrollbar(scrollState, Orientation.Vertical)
                        .verticalScroll(scrollState, TW.TouchAction.PanY)
                        .testTag("scrollbar-pan-y"),
            ) {
                repeat(4) { index ->
                    Box(
                        modifier =
                            Modifier.size(width = 240.dp, height = 80.dp)
                                .touchAction(TW.TouchAction.PanY)
                                .testTag("pan-y-item-$index"),
                    )
                }
            }
        }

        composeRule.waitForIdle()
        val viewportBounds = composeRule.onNodeWithTag("scrollbar-pan-y").getUnclippedBoundsInRoot()
        assertEquals(240f, viewportBounds.width.value, 1f)
        assertEquals(120f, viewportBounds.height.value, 1f)
        val maxScroll = checkNotNull(capturedState).maxValue
        assertTrue("Expected scrollable overflow (maxValue=$maxScroll)", maxScroll > 0)
    }
}
