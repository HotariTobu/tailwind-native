package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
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
class SubgridRowsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun selectedRowsAndBothAxesUpdateWithoutReplacingNativeInput() {
        val first = mutableStateOf(30f)
        val enabled = mutableStateOf(true)
        val both = mutableStateOf(false)
        val parentRTL = mutableStateOf(false)
        val childRTL = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            CompositionLocalProvider(LocalLayoutDirection provides if (parentRTL.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.size(136.dp).testTag("root"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(20f), TW.GridTrack.Points(30f), TW.GridTrack.Points(70f)),
                        rows = listOf(TW.GridTrack.Points(20f), TW.GridTrack.Points(first.value), TW.GridTrack.Points(100 - first.value)), gap = 2), content = {
                        val state = rememberSubgridState(enabled.value)
                        CompositionLocalProvider(LocalLayoutDirection provides if (childRTL.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                            Layout(modifier = Modifier.subgridRows(state)
                                .then(if (both.value) Modifier.subgridColumns(state) else Modifier)
                                .gridItem(row = 2, column = 2, rowSpan = 2, columnSpan = 2, stretchWidth = true, stretchHeight = true),
                                measurePolicy = TW.grid(columns = 1, rows = 1, subgridRows = state, subgridColumns = if (both.value) state else null), content = {
                                    BasicTextField(input, Modifier.gridItem(row = 1, column = 1, stretchWidth = true, stretchHeight = true).testTag("first"))
                                    Box(Modifier.gridItem(row = 2, column = if (both.value) 2 else 1, stretchWidth = true, stretchHeight = true).testTag("second"))
                                })
                        }
                    })
            }
        }
        compose.onNodeWithTag("first").performClick().performTextInput("Kott")
        compose.onNodeWithTag("first").performTextInputSelection(TextRange(1, 3))
        for (axes in listOf(false, true)) for (parent in listOf(false, true)) for (child in listOf(false, true)) for (height in listOf(30f, 60f, 30f)) {
            compose.runOnIdle { both.value = axes; parentRTL.value = parent; childRTL.value = child; first.value = height }
            val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
            val a = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            val b = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            assertEquals(28.dp, a.top - root.top)
            assertEquals(height.dp, a.bottom - a.top)
            assertEquals(8.dp, b.top - a.bottom)
            assertEquals((100 - height).dp, b.bottom - b.top)
            assertEquals(root.bottom, b.bottom)
            if (axes) {
                val leftWidth = if (parent) 70 else 30
                assertEquals((if (child == parent) 30 else 70).dp, a.right - a.left)
                assertEquals((if (child == parent) 70 else 30).dp, b.right - b.left)
                val left = if (child) b else a
                assertEquals(root.left + (if (parent) 0 else 28).dp, left.left)
                assertEquals(leftWidth.dp, left.right - left.left)
            }
            compose.onNodeWithTag("first").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.runOnIdle { enabled.value = false; both.value = false }
        val fallback = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
        assertEquals(108.dp, fallback.bottom - fallback.top)
        compose.onNodeWithTag("first").assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { enabled.value = true }
        compose.onNodeWithTag("first").assertIsFocused()
        compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        compose.onNodeWithTag("first").performTextInput("XX")
        compose.onNodeWithTag("first").assertTextEquals("KXXt")
    }

    @Test fun inheritedRowsClampAreasAndResolveNegativeAbsoluteLines() {
        val row = mutableStateOf(3)
        val span = mutableStateOf(3)
        val absolute = mutableStateOf(false)
        compose.setContent {
            Layout(modifier = Modifier.size(40.dp, 108.dp).testTag("root"),
                measurePolicy = TW.grid(columns = 1, rows = listOf(TW.GridTrack.Points(30f), TW.GridTrack.Points(70f)), gapY = 2), content = {
                    val state = rememberSubgridState()
                    Layout(modifier = Modifier.subgridRows(state).gridItem(rowSpan = 2, stretchWidth = true, stretchHeight = true),
                        measurePolicy = TW.grid(columns = 1, rows = 1, subgridRows = state), content = {
                            Box((if (absolute.value) Modifier.absolute(top = 0, bottom = 0, start = 0, end = 0)
                                .gridItem(row = -2, column = 1, rowEnd = -1, columnEnd = -1)
                            else Modifier.gridItem(row = row.value, rowSpan = span.value, stretchWidth = true, stretchHeight = true)).testTag("area"))
                        })
                })
        }
        for (values in listOf(listOf(3, 3, 38, 70), listOf(2, 3, 38, 70), listOf(-5, 2, 0, 30), listOf(-4, 4, 0, 108))) {
            compose.runOnIdle { row.value = values[0]; span.value = values[1] }
            val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
            val area = compose.onNodeWithTag("area").getUnclippedBoundsInRoot()
            assertEquals(values[2].dp, area.top - root.top)
            assertEquals(values[3].dp, area.bottom - area.top)
        }
        compose.runOnIdle { absolute.value = true }
        val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
        val area = compose.onNodeWithTag("area").getUnclippedBoundsInRoot()
        assertEquals(38.dp, area.top - root.top)
        assertEquals(70.dp, area.bottom - area.top)
    }

    @Test fun fractionalRowsAndChangingGuttersAreInherited() {
        val gap = mutableStateOf(1)
        compose.setContent {
            Layout(modifier = Modifier.size(40.dp, 108.dp).testTag("root"),
                measurePolicy = TW.grid(columns = 1, rows = listOf(TW.GridTrack.Fr(1f), TW.GridTrack.Fr(3f)), gapY = gap.value), content = {
                    val state = rememberSubgridState()
                    Layout(modifier = Modifier.subgridRows(state).gridItem(rowSpan = 2, stretchWidth = true, stretchHeight = true),
                        measurePolicy = TW.grid(columns = 1, rows = 1, subgridRows = state), content = {
                            Box(Modifier.gridItem(row = 1, stretchWidth = true, stretchHeight = true).testTag("first"))
                            Box(Modifier.gridItem(row = 2, stretchWidth = true, stretchHeight = true).testTag("second"))
                        })
                })
        }
        for (spacing in listOf(1, 3, 1)) {
            compose.runOnIdle { gap.value = spacing }
            val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
            val a = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            val b = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            assertEquals(root.top, a.top)
            assertEquals(((108 - spacing * 4) / 4).dp, a.bottom - a.top)
            assertEquals((spacing * 4).dp, b.top - a.bottom)
            assertEquals(root.bottom, b.bottom)
        }
    }
}
