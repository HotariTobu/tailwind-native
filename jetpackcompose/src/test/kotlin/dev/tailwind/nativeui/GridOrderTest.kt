package dev.tailwind.nativeui

import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.click
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class GridOrderTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun stableOrderRunsBeforeDensePackingInBothAxesAndKeepsNativeHitTargets() {
        val vertical = mutableStateOf(false)
        val dense = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val clicks = IntArray(3)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides
                if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val flow = if (vertical.value) {
                    if (dense.value) TW.GridFlow.ColumnDense else TW.GridFlow.Column
                } else if (dense.value) TW.GridFlow.RowDense else TW.GridFlow.Row
                Layout(modifier = Modifier.wrapContentSize(unbounded = true).testTag("grid"), measurePolicy = TW.grid(
                    columns = List(if (vertical.value) 2 else 3) { TW.GridTrack.Points(20f) },
                    rows = List(if (vertical.value) 3 else 2) { TW.GridTrack.Points(20f) }, flow = flow), content = {
                    for (index in 0..2) {
                        Box(Modifier.fillMaxSize().gridItem(rowSpan = if (vertical.value && index < 2) 2 else 1,
                            columnSpan = if (!vertical.value && index < 2) 2 else 1)
                            .flexItem(order = if (index == 1) Int.MIN_VALUE else Int.MAX_VALUE)
                            .background(listOf(Color.Red, Color.Green, Color.Blue)[index])
                            .clickable { clicks[index]++ }.testTag("item$index"))
                    }
                })
            }
        }
        var blueClicks = 0
        for (axis in listOf(false, true)) for (packing in listOf(false, true)) for (direction in listOf(false, true)) {
            compose.runOnIdle { vertical.value = axis; dense.value = packing; rtl.value = direction }
            val grid = compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
            assertEquals((if (axis) 40 else 60).dp, grid.right - grid.left)
            assertEquals((if (axis) 60 else 40).dp, grid.bottom - grid.top)
            val expected = listOf(
                (if (axis) 20 else 0) to (if (axis) 0 else 20),
                0 to 0,
                (if (axis) (if (packing) 0 else 20) else 40) to (if (axis) 40 else if (packing) 0 else 20))
            expected.forEachIndexed { index, (x, y) ->
                val item = compose.onNodeWithTag("item$index").getUnclippedBoundsInRoot()
                val physicalX = if (direction) grid.right - item.right else item.left - grid.left
                assertEquals("item=$index vertical=$axis dense=$packing rtl=$direction", x.dp, physicalX)
                assertEquals(y.dp, item.top - grid.top)
            }
            compose.onNodeWithTag("item2").performTouchInput { click() }
            blueClicks++
            compose.runOnIdle { assertEquals(blueClicks, clicks[2]); assertEquals(0, clicks[0]); assertEquals(0, clicks[1]) }
        }
    }

    @Test fun orderedAutomaticCellsStillRespectExplicitReservationsAndAbsoluteExclusions() {
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides
                if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.wrapContentSize(unbounded = true).testTag("grid"), measurePolicy = TW.grid(
                    columns = List(3) { TW.GridTrack.Points(20f) }, rows = List(2) { TW.GridTrack.Points(20f) }), content = {
                    Box(Modifier.fillMaxSize().flexItem(order = Int.MAX_VALUE).testTag("red"))
                    Box(Modifier.fillMaxSize().gridItem(row = 1, column = 1).testTag("green"))
                    Box(Modifier.fillMaxSize().flexItem(order = Int.MIN_VALUE).testTag("blue"))
                    Box(Modifier.fillMaxSize().testTag("yellow"))
                    Box(Modifier.size(4.dp).gridItem(row = 100, column = 100)
                        .absolute(top = 0, left = 0).flexItem(order = Int.MIN_VALUE).testTag("absolute"))
                })
            }
        }
        for (direction in listOf(false, true)) {
            compose.runOnIdle { rtl.value = direction }
            val grid = compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
            assertEquals(60.dp, grid.right - grid.left); assertEquals(40.dp, grid.bottom - grid.top)
            for ((tag, position) in listOf("red" to (0 to 20), "green" to (0 to 0), "blue" to (20 to 0), "yellow" to (40 to 0))) {
                val cell = compose.onNodeWithTag(tag).getUnclippedBoundsInRoot()
                assertEquals(position.first.dp, if (direction) grid.right - cell.right else cell.left - grid.left)
                assertEquals(position.second.dp, cell.top - grid.top)
            }
        }
    }

    @Test fun orderedChildrenContributeToTheirResolvedIntrinsicAndSubgridColumns() {
        val rtl = mutableStateOf(false)
        val nested = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides
                if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val state = rememberSubgridState()
                val children: @androidx.compose.runtime.Composable () -> Unit = {
                    listOf(10 to 2, 20 to -2, 30 to 0, 40 to 2).forEachIndexed { index, (width, order) ->
                        Box(Modifier.size(width.dp, 10.dp).flexItem(order = order).testTag("item$index"))
                    }
                }
                Layout(modifier = Modifier.wrapContentSize(unbounded = true).testTag("root"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Auto, TW.GridTrack.Auto),
                        rows = if (nested.value) listOf(TW.GridTrack.Points(20f)) else List(2) { TW.GridTrack.Points(10f) }), content = {
                        if (nested.value) {
                            Layout(modifier = Modifier.subgridColumns(state).gridItem(columnSpan = 2),
                                measurePolicy = TW.grid(columns = 1, rows = List(2) { TW.GridTrack.Points(10f) }, subgridColumns = state),
                                content = children)
                        } else children()
                    })
            }
        }
        for (subgrid in listOf(false, true)) for (direction in listOf(false, true)) {
            compose.runOnIdle { nested.value = subgrid; rtl.value = direction }
            val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
            assertEquals("subgrid=$subgrid rtl=$direction", 60.dp, root.right - root.left)
            assertEquals(20.dp, root.bottom - root.top)
        }
    }

    @Test fun changingGridOrderKeepsTheSameNativeInputConnectionSelectionAndComposition() {
        val order = mutableStateOf(1)
        val vertical = mutableStateOf(false)
        val dense = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val requester = FocusRequester()
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        lateinit var input: TextFieldState
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides
                if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                input = rememberTextFieldState("Kott")
                val flow = if (vertical.value) {
                    if (dense.value) TW.GridFlow.ColumnDense else TW.GridFlow.Column
                } else if (dense.value) TW.GridFlow.RowDense else TW.GridFlow.Row
                InterceptPlatformTextInput(interceptor) {
                    Layout(modifier = Modifier.testTag("grid"), measurePolicy = TW.grid(
                        columns = List(2) { TW.GridTrack.Points(120f) }, rows = List(2) { TW.GridTrack.Points(30f) }, flow = flow), content = {
                        BasicTextField(input, Modifier.fillMaxSize().focusRequester(requester)
                            .flexItem(order = order.value).testTag("input"))
                        Box(Modifier.fillMaxSize())
                        Box(Modifier.fillMaxSize())
                    })
                }
            }
        }
        compose.runOnIdle { requester.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        val original = input
        val connection = compose.runOnIdle { requireNotNull(request).createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        for (axis in listOf(false, true)) for (direction in listOf(false, true)) for (packing in listOf(false, true)) {
            for (position in listOf(-1, 1, Int.MIN_VALUE, Int.MAX_VALUE, 0)) {
                compose.runOnIdle { vertical.value = axis; rtl.value = direction; dense.value = packing; order.value = position }
                compose.waitForIdle()
                compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K仮t")
                val node = compose.onNodeWithTag("input").fetchSemanticsNode()
                assertTrue(node.config.getOrNull(SemanticsProperties.TextCompositionRange) != null)
                val grid = compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
                val field = compose.onNodeWithTag("input").getUnclippedBoundsInRoot()
                val expectedX = if (position > 0 && axis) 120.dp else 0.dp
                assertEquals(expectedX, if (direction) grid.right - field.right else field.left - grid.left)
                assertEquals(if (position > 0 && !axis) 30.dp else 0.dp, field.top - grid.top)
                compose.runOnIdle {
                    assertSame(original, input)
                    assertEquals(TextRange(2), input.selection)
                    assertEquals("K仮", connection.getTextBeforeCursor(100, 0).toString())
                }
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("K変換t", input.text.toString()); assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K確t")
    }
}
