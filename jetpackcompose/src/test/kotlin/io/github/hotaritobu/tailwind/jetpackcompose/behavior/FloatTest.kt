package io.github.hotaritobu.tailwind.jetpackcompose

import android.text.SpannableString
import android.text.Spanned
import android.text.SpannedString
import android.text.TextPaint
import android.text.style.LeadingMarginSpan
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextIndent
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import androidx.compose.ui.unit.sp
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
class FloatTest {
    @get:Rule val composeRule = createComposeRule()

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
                    modifier =
                        Modifier.size(width = 80.dp, height = 60.dp)
                            .floatLeft()
                            .testTag("float-left"),
                )
                Box(
                    modifier =
                        Modifier.size(width = 80.dp, height = 90.dp)
                            .floatRight()
                            .testTag("float-right"),
                )
                Box(
                    modifier =
                        Modifier.size(width = 100.dp, height = 40.dp)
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
    fun paragraphFragmentationAndIndentInTwoColumnFloatBalancesWithoutOverflow() {
        assertEquals(TextIndent(firstLine = 24.sp), TextStyle().indent(6).textIndent)
        assertEquals(TextIndent(firstLine = 24.sp), ParagraphStyle().indent(6).textIndent)

        val rawText =
            "First paragraph demonstrates first-line indentation together with fragmentation rules so short paragraphs stay intact across column breaks.\n" +
                "Second paragraph verifies widows and orphans enforcement when balancing two columns with an explicit paragraph break between blocks."
        val spannable =
            SpannableString(rawText).apply {
                setSpan(
                    LeadingMarginSpan.Standard(24, 0),
                    0,
                    length,
                    Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
                )
            }
        val source = SpannedString(spannable)
        val paint = TextPaint().apply { textSize = 24f }
        val policy = TW.ParagraphFragmentation(avoidInside = true, widows = 2, orphans = 2)

        val widthPx = 960
        val gapPx = 48
        val geometry = columnGeometry(widthPx, count = 2, preferredWidth = null, gap = gapPx)
        val plan =
            nativeFloatColumnsPlan(
                source = source,
                paint = paint,
                width = widthPx,
                geometry = geometry,
                gap = gapPx,
                fill = TW.ColumnFill.Balance,
                maximum = null,
                direction = LayoutDirection.Ltr,
                originalChildren = emptyList(),
                policy = policy,
                ranges = emptyList(),
            )

        assertEquals(2, plan.flow.geometry.count)
        assertTrue("Expected lines in column 0", plan.flow.lines.any { it.column == 0 })
        assertTrue("Expected lines in column 1", plan.flow.lines.any { it.column == 1 })
        assertTrue("Expected positive balanced height", plan.height > 0)
        val physical = checkNotNull(plan.flow.physicalBounds)
        assertTrue(
            "Physical bounds should not overflow container width",
            physical.right <= widthPx + 1f,
        )

        composeRule.setContent {
            TW.Float(
                source = remember { source },
                nativePaint = remember { paint },
                count = 2,
                columnGap = 24.dp,
                fragmentation = policy,
                modifier = Modifier.width(480.dp).testTag("fragmented-float"),
            ) {}
        }

        composeRule.waitForIdle()
        val bounds = composeRule.onNodeWithTag("fragmented-float").getUnclippedBoundsInRoot()
        assertEquals(480f, bounds.width.value, 1f)
        assertTrue("Rendered height should be positive", bounds.height.value > 0f)
    }

    @Test
    fun floatInsideFlexColumnMeasuresIntrinsicsWithoutCrash() {
        composeRule.setContent {
            val paint = remember { TextPaint().apply { textSize = 28f } }
            Layout(
                content = {
                    TW.Float(
                        source =
                            remember {
                                SpannedString(
                                    "Body text flowing inside a flex column without crashing on intrinsic measurement.",
                                )
                            },
                        nativePaint = paint,
                        modifier = Modifier.wFull().testTag("flex-float"),
                    ) {
                        Box(modifier = Modifier.size(width = 72.dp, height = 56.dp).floatLeft())
                    }
                },
                modifier = Modifier.width(320.dp),
                measurePolicy = TW.flexLayout(direction = TW.FlexDirection.Column),
            )
        }

        composeRule.waitForIdle()
        val bounds = composeRule.onNodeWithTag("flex-float").getUnclippedBoundsInRoot()
        assertEquals(320f, bounds.width.value, 1f)
        assertTrue("Expected positive height >= float box height", bounds.height.value >= 56f)
    }
}
