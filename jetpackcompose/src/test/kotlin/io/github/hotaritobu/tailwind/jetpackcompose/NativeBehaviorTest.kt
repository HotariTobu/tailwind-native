package io.github.hotaritobu.tailwind.jetpackcompose

import android.text.SpannedString
import android.text.TextPaint
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextLayoutResult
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
class NativeBehaviorTest {
    @get:Rule
    val composeRule = createComposeRule()

    @Test
    fun stickyHeaderTracksScrollAndClampsToContainerBottom() {
        lateinit var scrollState: androidx.compose.foundation.ScrollState
        lateinit var scope: CoroutineScope

        composeRule.setContent {
            scrollState = rememberScrollState()
            scope = rememberCoroutineScope()
            Column(
                modifier = Modifier
                    .size(width = 300.dp, height = 200.dp)
                    .scrollViewport()
                    .verticalScroll(scrollState)
                    .testTag("viewport"),
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .positionContainer()
                        .testTag("section-a"),
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(40.dp)
                            .sticky(top = 0)
                            .testTag("sticky-header"),
                    )
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(260.dp),
                    )
                }
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(600.dp),
                )
            }
        }

        composeRule.waitForIdle()
        val viewportBounds = composeRule.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
        val initialHeaderBounds = composeRule.onNodeWithTag("sticky-header").getUnclippedBoundsInRoot()
        assertEquals(
            "Initially sticky header top should equal viewport top",
            viewportBounds.top.value,
            initialHeaderBounds.top.value,
            1f,
        )

        // Scroll 120px (60dp at xhdpi) inside section A (total height 300dp = 600px).
        composeRule.runOnIdle { scope.launch { scrollState.scrollTo(120) } }
        composeRule.waitForIdle()
        val midHeaderBounds = composeRule.onNodeWithTag("sticky-header").getUnclippedBoundsInRoot()
        assertEquals(
            "Sticky header top should remain pinned at viewport top while inside section A",
            viewportBounds.top.value,
            midHeaderBounds.top.value,
            1f,
        )

        // Scroll past section A's end (600px) so the header is pushed upward out of the viewport.
        composeRule.runOnIdle { scope.launch { scrollState.scrollTo(700) } }
        composeRule.waitForIdle()
        val pastHeaderBounds = composeRule.onNodeWithTag("sticky-header").getUnclippedBoundsInRoot()
        val sectionABounds = composeRule.onNodeWithTag("section-a").getUnclippedBoundsInRoot()
        assertTrue(
            "Sticky header should be pushed upward above viewport top (header top=${pastHeaderBounds.top}, viewport top=${viewportBounds.top})",
            pastHeaderBounds.top < viewportBounds.top,
        )
        assertTrue(
            "Sticky header should be completely above viewport top after scrolling past section A (header bottom=${pastHeaderBounds.bottom}, viewport top=${viewportBounds.top})",
            pastHeaderBounds.bottom <= viewportBounds.top,
        )
        assertEquals(
            "Sticky header bottom should clamp to section A's bottom",
            sectionABounds.bottom.value,
            pastHeaderBounds.bottom.value,
            1f,
        )
    }

    @Test
    fun floatLeftRightAndClearBothLayout() {
        composeRule.setContent {
            val paint = remember { TextPaint().apply { textSize = 32f } }
            TW.Float(
                source = remember { SpannedString("Body text flowing alongside floated boxes.") },
                nativePaint = paint,
                modifier = Modifier.width(300.dp),
            ) {
                Box(
                    modifier = Modifier
                        .size(width = 80.dp, height = 60.dp)
                        .floatLeft()
                        .testTag("float-left"),
                )
                Box(
                    modifier = Modifier
                        .size(width = 80.dp, height = 90.dp)
                        .floatRight()
                        .testTag("float-right"),
                )
                Box(
                    modifier = Modifier
                        .size(width = 100.dp, height = 40.dp)
                        .clearBoth()
                        .testTag("clear-both"),
                )
            }
        }

        composeRule.waitForIdle()
        val leftBounds = composeRule.onNodeWithTag("float-left").getUnclippedBoundsInRoot()
        val rightBounds = composeRule.onNodeWithTag("float-right").getUnclippedBoundsInRoot()
        val clearBounds = composeRule.onNodeWithTag("clear-both").getUnclippedBoundsInRoot()

        assertTrue(
            "floatLeft box should be to the left of floatRight box (left.right=${leftBounds.right}, right.left=${rightBounds.left})",
            leftBounds.right <= rightBounds.left,
        )
        assertTrue(
            "clearBoth box should sit at or below floatLeft bottom (clear.top=${clearBounds.top}, left.bottom=${leftBounds.bottom})",
            clearBounds.top >= leftBounds.bottom,
        )
        assertTrue(
            "clearBoth box should sit at or below floatRight bottom (clear.top=${clearBounds.top}, right.bottom=${rightBounds.bottom})",
            clearBounds.top >= rightBounds.bottom,
        )
    }

    @Test
    fun fieldSizingContentExpandsForLongerText() {
        composeRule.setContent {
            var shortLayout by remember { mutableStateOf<TextLayoutResult?>(null) }
            var longLayout by remember { mutableStateOf<TextLayoutResult?>(null) }
            Column {
                BasicTextField(
                    value = "Hi",
                    onValueChange = {},
                    onTextLayout = { shortLayout = it },
                    modifier = Modifier
                        .fieldSizingContent(shortLayout)
                        .testTag("field-short"),
                )
                BasicTextField(
                    value = "Field Sizing Content Auto-Expands",
                    onValueChange = {},
                    onTextLayout = { longLayout = it },
                    modifier = Modifier
                        .fieldSizingContent(longLayout)
                        .testTag("field-long"),
                )
            }
        }

        composeRule.waitForIdle()
        val shortBounds = composeRule.onNodeWithTag("field-short").getUnclippedBoundsInRoot()
        val longBounds = composeRule.onNodeWithTag("field-long").getUnclippedBoundsInRoot()

        assertTrue(
            "fieldSizingContent should be significantly wider for longer text (long=${longBounds.width}, short=${shortBounds.width})",
            longBounds.width > shortBounds.width * 2f,
        )
    }

    @Test
    fun overflowWrapIntrinsicMinimumNormalVsAnywhere() {
        composeRule.setContent {
            var normalLayout by remember { mutableStateOf<TextLayoutResult?>(null) }
            var anywhereLayout by remember { mutableStateOf<TextLayoutResult?>(null) }
            Column {
                BasicText(
                    text = "Supercalifragilistic",
                    onTextLayout = { normalLayout = it },
                    modifier = Modifier
                        .wMin(normalLayout, overflowWrap = TW.OverflowWrap.Normal)
                        .testTag("wrap-normal"),
                )
                BasicText(
                    text = "Supercalifragilistic",
                    onTextLayout = { anywhereLayout = it },
                    modifier = Modifier
                        .wMin(anywhereLayout, overflowWrap = TW.OverflowWrap.Anywhere)
                        .testTag("wrap-anywhere"),
                )
            }
        }

        composeRule.waitForIdle()
        val normalBounds = composeRule.onNodeWithTag("wrap-normal").getUnclippedBoundsInRoot()
        val anywhereBounds = composeRule.onNodeWithTag("wrap-anywhere").getUnclippedBoundsInRoot()

        assertTrue(
            "OverflowWrap.Normal should have greater width than Anywhere (normal=${normalBounds.width}, anywhere=${anywhereBounds.width})",
            normalBounds.width > anywhereBounds.width,
        )
        assertTrue(
            "OverflowWrap.Normal should have smaller height than Anywhere (normal=${normalBounds.height}, anywhere=${anywhereBounds.height})",
            normalBounds.height < anywhereBounds.height,
        )
    }

    @Test
    fun viewportSizingMeasuresConfiguredWindowFractions() {
        composeRule.setContent {
            Column {
                Box(
                    modifier = Modifier
                        .wViewport(0.5f)
                        .height(20.dp)
                        .testTag("vp-half"),
                )
                Box(
                    modifier = Modifier
                        .wViewport(0.25f)
                        .height(20.dp)
                        .testTag("vp-quarter"),
                )
            }
        }

        composeRule.waitForIdle()
        val halfBounds = composeRule.onNodeWithTag("vp-half").getUnclippedBoundsInRoot()
        val quarterBounds = composeRule.onNodeWithTag("vp-quarter").getUnclippedBoundsInRoot()

        assertEquals(
            "wViewport(0.5f) should measure ~400dp on w800dp viewport",
            400f,
            halfBounds.width.value,
            1f,
        )
        assertEquals(
            "wViewport(0.25f) should measure ~200dp on w800dp viewport",
            200f,
            quarterBounds.width.value,
            1f,
        )
    }
}
