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
class SubgridColumnsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun sharedColumnsAndGuttersUpdateWithoutReplacingNativeInput() {
        val first = mutableStateOf(30f)
        val enabled = mutableStateOf(true)
        val parentRTL = mutableStateOf(false)
        val childRTL = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            CompositionLocalProvider(LocalLayoutDirection provides if (parentRTL.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.size(136.dp, 40.dp).testTag("parent"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(20f), TW.GridTrack.Points(first.value), TW.GridTrack.Points(100 - first.value)),
                        rows = listOf(TW.GridTrack.Points(40f)), gapX = 2), content = {
                        val columns = rememberSubgridState(enabled.value)
                        CompositionLocalProvider(LocalLayoutDirection provides if (childRTL.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                            Layout(modifier = Modifier.subgridColumns(columns).gridItem(column = 2, columnSpan = 2, stretchWidth = true, stretchHeight = true),
                                measurePolicy = TW.grid(columns = 1, rows = listOf(TW.GridTrack.Points(40f)), subgridColumns = columns),
                                content = {
                                    BasicTextField(input, Modifier.gridItem(column = 1, stretchWidth = true, stretchHeight = true).testTag("first"))
                                    Box(Modifier.gridItem(column = 2, stretchWidth = true, stretchHeight = true).testTag("second"))
                                })
                        }
                    })
            }
        }
        compose.onNodeWithTag("first").performClick().performTextInput("Kott")
        compose.onNodeWithTag("first").performTextInputSelection(TextRange(1, 3))
        for (parent in listOf(false, true)) for (child in listOf(false, true)) for (width in listOf(30f, 60f, 30f)) {
            compose.runOnIdle { parentRTL.value = parent; childRTL.value = child; first.value = width }
            val root = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val a = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            val b = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            val left = if (child) b else a
            val right = if (child) a else b
            assertEquals((if (parent) 100 - width else width).dp, left.right - left.left)
            assertEquals(root.left + (if (parent) 0 else 28).dp, left.left)
            assertEquals(root.right - (if (parent) 28 else 0).dp, right.right)
            assertEquals(8.dp, right.left - left.right)
            compose.onNodeWithTag("first").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.runOnIdle { enabled.value = false }
        val fallback = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
        assertEquals(108.dp, fallback.right - fallback.left)
        compose.onNodeWithTag("first").assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { enabled.value = true }
        compose.onNodeWithTag("first").assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        compose.onNodeWithTag("first").performTextInput("XX")
        compose.onNodeWithTag("first").assertTextEquals("KXXt")
    }
    @Test fun outOfRangeAreasAreClampedToInheritedColumns() {
        val column = mutableStateOf(3)
        val rtl = mutableStateOf(false)
        val span = mutableStateOf(3)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
            Layout(modifier = Modifier.size(108.dp, 40.dp).testTag("root"),
                measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(30f), TW.GridTrack.Points(70f)),
                    rows = listOf(TW.GridTrack.Points(40f)), gapX = 2), content = {
                    val state = rememberSubgridState()
                    Layout(modifier = Modifier.subgridColumns(state).gridItem(columnSpan = 2, stretchWidth = true, stretchHeight = true),
                        measurePolicy = TW.grid(columns = 1, rows = listOf(TW.GridTrack.Points(40f)), subgridColumns = state), content = {
                            Box(Modifier.gridItem(column = column.value, columnSpan = span.value, stretchWidth = true, stretchHeight = true).testTag("area"))
                        })
                })
            }
        }
        for (rightToLeft in listOf(false, true)) for (values in listOf(listOf(3, 3, 38, 70), listOf(2, 3, 38, 70), listOf(-5, 2, 0, 30),
            listOf(-4, 2, 0, 30), listOf(-4, 4, 0, 108))) {
            compose.runOnIdle { column.value = values[0]; span.value = values[1]; rtl.value = rightToLeft }
            val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
            val area = compose.onNodeWithTag("area").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) 108 - values[2] - values[3] else values[2]).dp, area.left - root.left)
            assertEquals(values[3].dp, area.right - area.left)
        }
    }

    @Test fun absoluteChildrenResolveNegativeLinesAgainstInheritedColumns() {
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.size(108.dp, 40.dp).testTag("root"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(30f), TW.GridTrack.Points(70f)),
                        rows = listOf(TW.GridTrack.Points(40f)), gapX = 2), content = {
                        val state = rememberSubgridState()
                        Layout(modifier = Modifier.subgridColumns(state).gridItem(columnSpan = 2, stretchWidth = true, stretchHeight = true),
                            measurePolicy = TW.grid(columns = 1, rows = listOf(TW.GridTrack.Points(40f)), subgridColumns = state), content = {
                                Box(Modifier.absolute(top = 0, bottom = 0, start = 0, end = 0)
                                    .gridItem(row = 1, column = -2, rowEnd = -1, columnEnd = -1).testTag("absolute"))
                            })
                    })
            }
        }
        for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft }
            val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
            val area = compose.onNodeWithTag("absolute").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) 0 else 38).dp, area.left - root.left)
            assertEquals(70.dp, area.right - area.left)
            assertEquals(40.dp, area.bottom - area.top)
        }
    }


    @Test fun clampedColumnsReserveSeparateAutomaticRows() {
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.size(108.dp, 80.dp).testTag("root"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(30f), TW.GridTrack.Points(70f)),
                        rows = listOf(TW.GridTrack.Points(80f)), gapX = 2), content = {
                        val state = rememberSubgridState()
                        Layout(modifier = Modifier.subgridColumns(state).gridItem(columnSpan = 2, stretchWidth = true, stretchHeight = true),
                            measurePolicy = TW.grid(columns = 1, rows = listOf(TW.GridTrack.Points(40f), TW.GridTrack.Points(40f)), subgridColumns = state), content = {
                                Box(Modifier.gridItem(column = 2, stretchWidth = true, stretchHeight = true).testTag("first"))
                                Box(Modifier.gridItem(column = 3, stretchWidth = true, stretchHeight = true).testTag("second"))
                            })
                    })
            }
        }
        for (direction in listOf(false, true)) {
            compose.runOnIdle { rtl.value = direction }
            val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
            for ((tag, top) in listOf("first" to 0, "second" to 40)) {
                val area = compose.onNodeWithTag(tag).getUnclippedBoundsInRoot()
                assertEquals((if (direction) 0 else 38).dp, area.left - root.left)
                assertEquals(top.dp, area.top - root.top)
                assertEquals(70.dp, area.right - area.left)
                assertEquals(40.dp, area.bottom - area.top)
            }
        }
    }
}
