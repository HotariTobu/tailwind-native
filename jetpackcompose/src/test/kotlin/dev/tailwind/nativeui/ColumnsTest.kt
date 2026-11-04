package dev.tailwind.nativeui

import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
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
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertTrue
import org.junit.Assert.assertSame
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ColumnsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @Test fun widthCountAndContiguousFragmentationMatchTheColumnModel() {
        assertEquals(TWColumnGeometry(3, 100), columnGeometry(320, 3, null, 10))
        assertEquals(TWColumnGeometry(2, 155), columnGeometry(320, null, 140, 10))
        assertEquals(TWColumnGeometry(2, 155), columnGeometry(320, 4, 140, 10))
        assertEquals(TWColumnGeometry(1, 50), columnGeometry(50, null, 140, 10))
        val blocks = listOf(20, 30, 10, 40, 20).map { TWColumnBlock(it) }
        val balanced = columnRun(blocks, 2, TWColumnFill.Balance, null)
        assertEquals(60, balanced.height)
        assertEquals(listOf(0, 0, 0, 1, 1), balanced.placements.map { it.column })
        assertEquals(listOf(0, 20, 50, 0, 40), balanced.placements.map { it.y })
        val auto = columnRun(blocks, 2, TWColumnFill.Auto, 50)
        assertEquals(listOf(0, 0, 1, 1, 2), auto.placements.map { it.column })
        assertEquals(3, auto.columns)
        assertEquals(120, columnRun(blocks, 2, TWColumnFill.Auto, null).height)
        val forced = blocks.toMutableList()
        forced[1] = forced[1].copy(fragment = TWColumnFragment(before = true))
        forced[2] = forced[2].copy(fragment = TWColumnFragment(after = true))
        assertEquals(listOf(0, 1, 1, 2, 2), columnRun(forced, 2, TWColumnFill.Balance, null).placements.map { it.column })
        val oversized = columnRun(listOf(TWColumnBlock(80), TWColumnBlock(20)), 2, TWColumnFill.Auto, 50)
        assertEquals(80, oversized.height)
        assertEquals(1, oversized.placements[1].column)
    }
    @Test fun standardLayoutFlowsBlocksThenSpansAndRespectsRTL() {
        val rtl = mutableStateOf(false)
        val fill = mutableStateOf(TWColumnFill.Balance)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(content = {
                    listOf(20, 30, 10, 40, 20).forEachIndexed { index, h -> Box(Modifier.fillMaxWidth().height(h.dp).testTag("item$index")) }
                    Box(Modifier.fillMaxWidth().height(10.dp).columnSpanAll().testTag("span"))
                    Box(Modifier.height(20.dp).testTag("after0"))
                    Box(Modifier.height(20.dp).testTag("after1"))
                }, modifier = Modifier.width(210.dp).testTag("parent"), measurePolicy = TW.columns(count = 2, columnGap = 10.dp, fill = fill.value))
            }
        }
        for (direction in listOf(false, true)) for (filling in listOf(TWColumnFill.Balance, TWColumnFill.Auto)) {
            compose.runOnIdle { rtl.value = direction; fill.value = filling }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            listOf(0 to 0, 0 to 20, 0 to 50, 110 to 0, 110 to 40).forEachIndexed { index, (x, y) ->
                val child = compose.onNodeWithTag("item$index").getUnclippedBoundsInRoot()
                assertEquals((if (direction) 110 - x else x).dp, child.left - parent.left)
                assertEquals(y.dp, child.top - parent.top)
            }
            val span = compose.onNodeWithTag("span").getUnclippedBoundsInRoot()
            assertEquals(210.dp, span.right - span.left)
            assertEquals(60.dp, span.top - parent.top)
            val after = compose.onNodeWithTag("after1").getUnclippedBoundsInRoot()
            assertEquals((if (filling == TWColumnFill.Balance) 70 else 90).dp, after.top - parent.top)
        }
    }
    @Test fun boundedColumnsDoNotAskNativeSubcompositionChildrenForUnsupportedIntrinsics() {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(content = {
                    BoxWithConstraints(Modifier.height(20.dp).testTag("subcompose")) {
                        Box(Modifier.width(maxWidth).height(20.dp))
                    }
                    Box(Modifier.height(20.dp))
                }, modifier = Modifier.width(210.dp).testTag("parent"), measurePolicy = TW.columns(count = 2, columnGap = 10.dp))
            }
        }
        val child = compose.onNodeWithTag("subcompose").getUnclippedBoundsInRoot()
        assertEquals(100.dp, child.right - child.left)
        assertEquals(20.dp, child.bottom - child.top)
    }
    @Test fun inactiveAndForeignColumnUtilitiesPreserveNativeRowWeightAndTWMetadata() {
        val mode = mutableStateOf(0)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Row(Modifier.width(300.dp).testTag("row")) {
                    val inactive = Modifier.breakBeforeColumn(false).breakAfterColumn(false).columnSpanAll(false)
                    val utility = when (mode.value) {
                        0 -> Modifier
                        1 -> inactive
                        2 -> Modifier.breakBeforeColumn().breakBeforeColumn(false).columnSpanAll().columnSpanAll(false)
                        else -> Modifier.breakBeforeColumn().columnSpanAll()
                    }
                    Box(Modifier.weight(1f).then(utility).height(20.dp).testTag("first"))
                    Box(utility.then(Modifier.weight(2f)).height(20.dp).testTag("second"))
                }
            }
        }
        for (value in 0..3) {
            compose.runOnIdle { mode.value = value }
            val first = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            val second = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            assertEquals(100.dp, first.right - first.left)
            assertEquals(200.dp, second.right - second.left)
        }
        val density = Density(1f)
        val source = TWLayoutData(flex = TWFlexCell(grow = 1.0), grid = GridCell())
        val modified = Modifier.breakBeforeColumn().columnSpanAll().foldOut<Any?>(source) { element, value ->
            if (element is androidx.compose.ui.layout.ParentDataModifier) with(element) { with(density) { modifyParentData(value) } } else value
        } as TWLayoutData
        assertEquals(source.flex, modified.flex)
        assertEquals(source.grid, modified.grid)
        assertEquals(TWColumnFragment(before = true, spansAll = true), modified.columnFragment)
    }
    @Test fun refragmentationKeepsTheOriginalStandardInputFocusSelectionAndEditing() {
        val columns = mutableStateOf(2)
        val forced = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val requester = FocusRequester()
        val font = mutableStateOf(20)
        val fontScale = mutableStateOf(1f)
        val dark = mutableStateOf(false)
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        lateinit var state: TextFieldState
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, fontScale.value), LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr,
                LocalTWDarkTheme provides dark.value) {
                state = rememberTextFieldState("Kept")
                InterceptPlatformTextInput(interceptor) { Layout(content = {
                    Box(Modifier.height(20.dp))
                    BasicTextField(state, Modifier.height(30.dp).focusRequester(requester).breakBeforeColumn(forced.value)
                        .dark { breakBeforeColumn() }.rtl { columnSpanAll() }.testTag("input"), textStyle = TextStyle(fontSize = 16.sp))
                    Box(Modifier.height(20.dp))
                }, modifier = Modifier.width(310.dp), measurePolicy = TW.columns(count = columns.value, textStyle = TextStyle(fontSize = font.value.sp))) }
            }
        }
        val original = state
        compose.runOnIdle { requester.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (count in listOf(3, 1, 2)) for (direction in listOf(true, false)) for (breaking in listOf(true, false)) {
            compose.runOnIdle { columns.value = count; rtl.value = direction; forced.value = breaking }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertSame(original, state); assertEquals(TextRange(1, 3), state.selection) }
        }
        val connection = compose.runOnIdle { requireNotNull(request).createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        for (count in listOf(3, 1, 2)) for (direction in listOf(true, false)) for (points in listOf(20, 40)) for (scale in listOf(1f, 1.5f)) {
            compose.runOnIdle { columns.value = count; rtl.value = direction; font.value = points; fontScale.value = scale; dark.value = !dark.value }
            compose.onNodeWithTag("input").assertIsFocused()
            compose.runOnIdle {
                assertSame(original, state)
                assertEquals("K仮t", state.text.toString())
                assertEquals("K仮", connection.getTextBeforeCursor(100, 0).toString())
                assertEquals("t", connection.getTextAfterCursor(100, 0).toString())
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)); assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("K確t", state.text.toString()) }
    }
}
