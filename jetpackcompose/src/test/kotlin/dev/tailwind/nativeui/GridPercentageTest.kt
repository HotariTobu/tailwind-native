package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.text.TextRange
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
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
class GridPercentageTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun percentagesUseTheContainerBeforeGapsAndFractionDistribution() {
        val rtl = androidx.compose.runtime.mutableStateOf(false)
        val percent = androidx.compose.runtime.mutableStateOf(25f)
        val parentWidth = androidx.compose.runtime.mutableStateOf(200)
        val focus = FocusRequester()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                input = rememberTextFieldState("Kept")
                Layout(content = { repeat(4) {
                    if (it == 3) BasicTextField(input, Modifier.wFull().hFull().focusRequester(focus).testTag("cell$it"))
                    else Box(Modifier.wFull().hFull().testTag("cell$it"))
                } },
                    modifier = Modifier.size(parentWidth.value.dp, 120.dp).testTag("grid"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Percent(percent.value), TW.GridTrack.Fr(1f)),
                        rows = listOf(TW.GridTrack.Percent(25f), TW.GridTrack.Fr(1f)), gap = 2))
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.onNodeWithTag("cell3").performTextInputSelection(TextRange(1, 3))
        for (rightToLeft in listOf(false, true)) for (percentage in listOf(25f, 50f)) for (available in listOf(200, 240)) {
            compose.runOnIdle { rtl.value = rightToLeft; percent.value = percentage; parentWidth.value = available }
            val grid = compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
            for (index in 0..3) {
                val cell = compose.onNodeWithTag("cell$index").getUnclippedBoundsInRoot()
                val fraction = (available * percentage / 100).toInt()
                val width = if (index % 2 == 0) fraction else available - fraction - 8
                val height = if (index < 2) 30 else 82
                val x = if (index % 2 == 0) 0 else fraction + 8
                assertEquals(width.dp, cell.right - cell.left)
                assertEquals(height.dp, cell.bottom - cell.top)
                assertEquals((if (rightToLeft) available - x - width else x).dp, cell.left - grid.left)
                assertEquals((if (index < 2) 0 else 38).dp, cell.top - grid.top)
            }
            compose.onNodeWithTag("cell3").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("cell3").performTextInput("XX")
        compose.onNodeWithTag("cell3").assertIsFocused().assertTextEquals("KXXt")
    }

    @Test fun cyclicPercentagesDeriveIntrinsicSizeThenResolvePlacement() {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                Layout(content = {
                    Box(Modifier.size(20.dp, 10.dp).testTag("first"))
                    Box(Modifier.size(40.dp, 10.dp).testTag("second"))
                }, modifier = Modifier.wrapContentSize(unbounded = true).testTag("grid"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Percent(50f), TW.GridTrack.Points(40f)),
                        rows = listOf(TW.GridTrack.Points(10f))))
                Layout(content = {
                    Box(Modifier.size(10.dp, 20.dp))
                    Box(Modifier.size(10.dp, 40.dp).testTag("verticalSecond"))
                }, modifier = Modifier.wrapContentSize(unbounded = true).testTag("vertical"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(10f)),
                        rows = listOf(TW.GridTrack.Percent(50f), TW.GridTrack.Points(40f))))
                }
            }
        }
        val grid = compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
        val second = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
        assertEquals(60.dp, grid.right - grid.left)
        assertEquals(30.dp, second.left - grid.left)
        val vertical = compose.onNodeWithTag("vertical").getUnclippedBoundsInRoot()
        val verticalSecond = compose.onNodeWithTag("verticalSecond").getUnclippedBoundsInRoot()
        assertEquals(60.dp, vertical.bottom - vertical.top)
        assertEquals(30.dp, verticalSecond.top - vertical.top)
    }
    @Test fun percentagesApplyToImplicitTracksAndMayOverflowTheContainer() {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    Layout(content = { Box(Modifier.wFull().hFull().gridItem(row = 2, column = 2).testTag("implicit")) },
                        modifier = Modifier.size(200.dp, 120.dp).testTag("parent"),
                        measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(10f)),
                            rows = listOf(TW.GridTrack.Points(10f)),
                            autoColumns = listOf(TW.GridTrack.Percent(25f)), autoRows = listOf(TW.GridTrack.Percent(50f))))
                    Layout(content = {
                        Box(Modifier.wFull().hFull().testTag("wide"))
                        Box(Modifier.wFull().hFull().testTag("after"))
                    }, modifier = Modifier.size(100.dp, 10.dp).testTag("overflow"),
                        measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Percent(150f), TW.GridTrack.Points(10f)),
                            rows = listOf(TW.GridTrack.Points(10f))))
                }
            }
        }
        val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
        val implicit = compose.onNodeWithTag("implicit").getUnclippedBoundsInRoot()
        assertEquals(50.dp, implicit.right - implicit.left)
        assertEquals(60.dp, implicit.bottom - implicit.top)
        assertEquals(10.dp, implicit.left - parent.left)
        assertEquals(10.dp, implicit.top - parent.top)
        val overflow = compose.onNodeWithTag("overflow").getUnclippedBoundsInRoot()
        val wide = compose.onNodeWithTag("wide").getUnclippedBoundsInRoot()
        val after = compose.onNodeWithTag("after").getUnclippedBoundsInRoot()
        assertEquals(100.dp, overflow.right - overflow.left)
        assertEquals(150.dp, wide.right - wide.left)
        assertEquals(150.dp, after.left - overflow.left)
    }

}
