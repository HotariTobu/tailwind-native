package io.github.hotaritobu.tailwind.jetpackcompose

import android.text.SpannedString
import android.text.TextPaint
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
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
    @get:Rule
    val composeRule = createComposeRule()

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
}
