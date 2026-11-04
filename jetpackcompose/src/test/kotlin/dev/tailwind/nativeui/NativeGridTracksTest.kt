@file:OptIn(androidx.compose.foundation.layout.ExperimentalGridApi::class)
package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Grid
import androidx.compose.foundation.layout.GridTrackSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class NativeGridTracksTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun mixedNativeTracksKeepTailwindSizingGapsAndEditingWhileResizing() {
        val width = mutableStateOf(300)
        val gap = mutableStateOf(8)
        val weight = mutableStateOf(2)
        val focus = FocusRequester()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides LayoutDirection.Ltr) {
                input = rememberTextFieldState("Kept")
                Grid(config = {
                    column(20.dp)
                    column(GridTrackSize.MaxContent)
                    column(minmax(0.dp, 1.fr))
                    column(minmax(0.dp, weight.value.fr))
                    row(40.dp)
                    gapX(gap.value / 4f)
                }, modifier = Modifier.width(width.value.dp).height(40.dp).testTag("grid")) {
                    Box(Modifier.wFull().hFull().testTag("fixed"))
                    Box(Modifier.w(10).hFull().testTag("content"))
                    BasicTextField(input, Modifier.wFull().hFull().focusRequester(focus).testTag("input"))
                    Box(Modifier.wFull().hFull().testTag("flex"))
                }
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (available in listOf(300, 180))
            for (gutter in listOf(8, 12)) for (factor in listOf(2, 3)) {
                compose.runOnIdle { width.value = available; gap.value = gutter; weight.value = factor }
                val parent = compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
                val free = available - 60 - 3 * gutter
                val firstFlex = free.toFloat() / (1 + factor)
                val lengths = listOf(20f, 40f, firstFlex, free - firstFlex)
                var offset = 0f
                for ((index, tag) in listOf("fixed", "content", "input", "flex").withIndex()) {
                    val bounds = compose.onNodeWithTag(tag).getUnclippedBoundsInRoot()
                    val expectedLeft = offset
                    assertEquals("$available $gutter $factor $tag width", lengths[index],
                        (bounds.right - bounds.left).value, 1f)
                    assertEquals("$available $gutter $factor $tag position", expectedLeft,
                        (bounds.left - parent.left).value, 1f)
                    offset += lengths[index] + gutter
                }
                compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
                compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
            }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("KXXt")
    }
    @Test fun flexibleTrackMinimumDoesNotConsumeSpaceBeforeFractionDistribution() {
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                androidx.compose.ui.layout.Layout(
                    content = {
                        Box(Modifier.wFull().hFull().testTag("fixed"))
                        Box(Modifier.w(10).hFull().testTag("content"))
                        Box(Modifier.wFull().hFull().testTag("one"))
                        Box(Modifier.wFull().hFull().testTag("two"))
                    },
                    modifier = Modifier.width(300.dp).height(40.dp).testTag("parent"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(20f), TW.GridTrack.MaxContent,
                        TW.GridTrack.Fr(1f), TW.GridTrack.MinMax(20f, 2f)),
                        rows = listOf(TW.GridTrack.Points(40f)), gapX = 2)
                )
            }
        }
        for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            var offset = 0f
            for ((tag, expected) in listOf("fixed" to 20f, "content" to 40f, "one" to 72f, "two" to 144f)) {
                val bounds = compose.onNodeWithTag(tag).getUnclippedBoundsInRoot()
                assertEquals(tag, expected, (bounds.right - bounds.left).value, .01f)
                assertEquals(tag, if (rightToLeft) 300 - offset - expected else offset,
                    (bounds.left - parent.left).value, .01f)
                offset += expected + 8
            }
        }
    }

}
