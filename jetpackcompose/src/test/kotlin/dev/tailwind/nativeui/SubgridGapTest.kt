package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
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
class SubgridGapTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun explicitGapsKeepGutterCentersAndNativeInputState() {
        val gap = mutableStateOf<Int?>(null)
        val parentRTL = mutableStateOf(false)
        val childRTL = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            CompositionLocalProvider(LocalLayoutDirection provides if (parentRTL.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.size(108.dp).testTag("root"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(30f), TW.GridTrack.Points(70f)),
                        rows = listOf(TW.GridTrack.Points(30f), TW.GridTrack.Points(70f)), gap = 2), content = {
                        val state = rememberSubgridState()
                        CompositionLocalProvider(LocalLayoutDirection provides if (childRTL.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                            Layout(modifier = Modifier.subgridColumns(state).subgridRows(state).gridItem(rowSpan = 2, columnSpan = 2, stretchWidth = true, stretchHeight = true),
                                measurePolicy = TW.grid(columns = 1, rows = 1, gap = gap.value, subgridColumns = state, subgridRows = state), content = {
                                    BasicTextField(input, Modifier.gridItem(row = 1, column = 1, stretchWidth = true, stretchHeight = true).testTag("first"))
                                    Box(Modifier.gridItem(row = 2, column = 2, stretchWidth = true, stretchHeight = true).testTag("second"))
                                })
                        }
                    })
            }
        }
        compose.onNodeWithTag("first").performClick().performTextInput("Kott")
        compose.onNodeWithTag("first").performTextInputSelection(TextRange(1, 3))
        for (parent in listOf(false, true)) for (child in listOf(false, true)) for (value in listOf(null, 0, 4, null, 0)) {
            compose.runOnIdle { parentRTL.value = parent; childRTL.value = child; gap.value = value }
            val used = (value ?: 2) * 4
            val delta = (8 - used) / 2
            val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
            val a = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            val b = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            val firstWidth = (if (parent == child) 30 else 70) + delta
            assertEquals(firstWidth.dp, a.right - a.left)
            assertEquals((30 + delta).dp, a.bottom - a.top)
            assertEquals((if (child) 108 - firstWidth else 0).dp, a.left - root.left)
            assertEquals(used.dp, if (child) a.left - b.right else b.left - a.right)
            assertEquals(used.dp, b.top - a.bottom)
            compose.onNodeWithTag("first").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("first").performTextInput("XX")
        compose.onNodeWithTag("first").assertTextEquals("KXXt")
    }

    @Test fun gapDifferencesContributeToParentAutoTracks() {
        val gap = mutableStateOf<Int?>(null)
        compose.setContent {
            Layout(modifier = Modifier.wrapContentSize(unbounded = true).testTag("root"),
                measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Auto, TW.GridTrack.Auto),
                    rows = listOf(TW.GridTrack.Auto, TW.GridTrack.Auto), gap = 2), content = {
                    val state = rememberSubgridState()
                    Layout(modifier = Modifier.subgridColumns(state).subgridRows(state).gridItem(row = 1, column = 1, rowSpan = 2, columnSpan = 2),
                        measurePolicy = TW.grid(columns = 1, rows = 1, gap = gap.value, subgridColumns = state, subgridRows = state), content = {
                            Box(Modifier.size(30.dp).gridItem(row = 1, column = 1))
                            Box(Modifier.size(70.dp).gridItem(row = 2, column = 2).testTag("second"))
                        })
                    Box(Modifier.size(60.dp).gridItem(row = 1, column = 1))
                })
        }
        for (value in listOf(null, 0, 4, null, 0)) {
            compose.runOnIdle { gap.value = value }
            val used = (value ?: 2) * 4
            val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            assertEquals((134 + used / 2).dp, root.right - root.left)
            assertEquals((134 + used / 2).dp, root.bottom - root.top)
            assertEquals((64 + used / 2).dp, child.left - root.left)
            assertEquals((64 + used / 2).dp, child.top - root.top)
            assertEquals(70.dp, child.right - child.left)
            assertEquals(70.dp, child.bottom - child.top)
        }
    }

    @Test fun interiorTrackReceivesBothAdjacentGapAdjustments() {
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.size(166.dp, 20.dp).testTag("root"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(30f), TW.GridTrack.Points(50f), TW.GridTrack.Points(70f)),
                        rows = listOf(TW.GridTrack.Points(20f)), gapX = 2), content = {
                        val state = rememberSubgridState()
                        Layout(modifier = Modifier.subgridColumns(state).gridItem(columnSpan = 3, stretchWidth = true, stretchHeight = true),
                            measurePolicy = TW.grid(columns = 1, rows = listOf(TW.GridTrack.Points(20f)), gapX = 0, subgridColumns = state), content = {
                                Box(Modifier.gridItem(column = 1, stretchWidth = true, stretchHeight = true).testTag("first"))
                                Box(Modifier.gridItem(column = 2, stretchWidth = true, stretchHeight = true).testTag("middle"))
                                Box(Modifier.gridItem(column = 3, stretchWidth = true, stretchHeight = true).testTag("last"))
                            })
                    })
            }
        }
        for (direction in listOf(false, true)) {
            compose.runOnIdle { rtl.value = direction }
            val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
            val a = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            val b = compose.onNodeWithTag("middle").getUnclippedBoundsInRoot()
            val c = compose.onNodeWithTag("last").getUnclippedBoundsInRoot()
            assertEquals(34.dp, a.right - a.left)
            assertEquals(58.dp, b.right - b.left)
            assertEquals(74.dp, c.right - c.left)
            assertEquals((if (direction) 74 else 34).dp, b.left - root.left)
        }
    }

    @Test fun fractionalDistributedGuttersKeepTheLastInheritedTrackAligned() {
        compose.setContent {
            Layout(modifier = Modifier.size(63.dp).testTag("root"),
                measurePolicy = TW.grid(columns = List(3) { TW.GridTrack.Points(20f) }, rows = List(3) { TW.GridTrack.Points(20f) },
                    gap = 0, justifyContent = TW.Justify.Between, alignContent = TW.Justify.Between), content = {
                    val state = rememberSubgridState()
                    Layout(modifier = Modifier.subgridColumns(state).subgridRows(state).gridItem(rowSpan = 3, columnSpan = 3, stretchWidth = true, stretchHeight = true),
                        measurePolicy = TW.grid(columns = 1, rows = 1, subgridColumns = state, subgridRows = state), content = {
                            for (index in 1..3) Box(Modifier.gridItem(row = index, column = index, stretchWidth = true, stretchHeight = true).testTag("item$index"))
                        })
                })
        }
        val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
        for ((index, start) in listOf(1 to 0, 2 to 22, 3 to 43)) {
            val child = compose.onNodeWithTag("item$index").getUnclippedBoundsInRoot()
            assertEquals(start.dp, child.left - root.left)
            assertEquals(start.dp, child.top - root.top)
            assertEquals(20.dp, child.right - child.left)
            assertEquals(20.dp, child.bottom - child.top)
        }
    }
}
