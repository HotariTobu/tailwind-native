package dev.tailwind.nativeui

import android.view.inputmethod.EditorInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.InterceptPlatformTextInput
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
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.awaitCancellation
import kotlin.math.roundToInt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@Composable private fun DisplayBaselineBlock(modifier: Modifier, baseline: Int) {
    Layout(content = { Box(Modifier) }, modifier = modifier) { measurables, constraints ->
        val child = measurables.single().measure(constraints)
        layout(child.width, child.height, alignmentLines = mapOf(FirstBaseline to baseline.dp.roundToPx())) { child.place(0, 0) }
    }
}

@Composable private fun DisplayLocalInput(modifier: Modifier, report: (TextFieldState) -> Unit) {
    val state = rememberTextFieldState("Kept")
    report(state)
    BasicTextField(state, modifier)
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@OptIn(ExperimentalComposeUiApi::class)
class DisplayTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun hiddenChildDoesNotContributeGapBaselineGrowOrOrder() {
        val hidden = mutableStateOf(true)
        val reverseModifiers = mutableStateOf(false)
        compose.setContent {
            Layout(modifier = Modifier.width(140.dp).wrapContentHeight(unbounded = true).testTag("parent"),
                measurePolicy = TW.flexLayout(gap = 2, items = TW.Align.Baseline), content = {
                    DisplayBaselineBlock(Modifier.size(20.dp).testTag("first"), 10)
                    val hiddenModifier = if (reverseModifiers.value) Modifier.displayNone(hidden.value).flexItem(grow = 100.0, order = -10)
                        else Modifier.flexItem(grow = 100.0, order = -10).displayNone(hidden.value)
                    DisplayBaselineBlock(Modifier.size(30.dp, 100.dp).then(hiddenModifier).testTag("hidden"), 90)
                    DisplayBaselineBlock(Modifier.size(20.dp).testTag("last"), 15)
                })
        }
        for (reverse in listOf(false, true)) {
            compose.runOnIdle { reverseModifiers.value = reverse }
            for (none in listOf(true, false, true)) {
                compose.runOnIdle { hidden.value = none }
                val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
                val first = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
                val last = compose.onNodeWithTag("last").getUnclippedBoundsInRoot()
                assertEquals((if (none) 0 else 92).dp, first.left - parent.left)
                assertEquals((if (none) 28 else 120).dp, last.left - parent.left)
                assertEquals((if (none) 5 else 80).dp, first.top - parent.top)
                assertEquals((if (none) 0 else 75).dp, last.top - parent.top)
                assertEquals((if (none) 25 else 100).dp, parent.bottom - parent.top)
            }
        }
    }

    @Test fun nativeBaselineGrowthSizesTheContainerAndStretchedSiblings() {
        val hidden = mutableStateOf(true)
        compose.setContent {
            Layout(modifier = Modifier.width(140.dp).wrapContentHeight(unbounded = true).testTag("parent"),
                measurePolicy = TW.flexLayout(gap = 2, items = TW.Align.Baseline), content = {
                    DisplayBaselineBlock(Modifier.size(20.dp), 10)
                    DisplayBaselineBlock(Modifier.size(20.dp), 15)
                    Box(Modifier.width(20.dp).flexItem(alignment = TW.Align.Stretch).testTag("stretch"))
                    DisplayBaselineBlock(Modifier.size(30.dp, 100.dp).displayNone(hidden.value), 90)
                })
        }
        for (none in listOf(true, false, true)) {
            compose.runOnIdle { hidden.value = none }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val stretch = compose.onNodeWithTag("stretch").getUnclippedBoundsInRoot()
            assertEquals((if (none) 25 else 100).dp, parent.bottom - parent.top)
            assertEquals(parent.bottom - parent.top, stretch.bottom - stretch.top)
        }
    }

    @Test fun removingTheNativeInputRetainsItsLocalRememberedStateAndExcludesFocusAndAccessibility() {
        val hidden = mutableStateOf(false)
        val grid = mutableStateOf(false)
        val requester = FocusRequester()
        var focused = false
        lateinit var current: TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            Layout(modifier = Modifier.size(200.dp, 100.dp).testTag("parent"),
                measurePolicy = if (grid.value) TW.grid(2, gap = 2) else TW.flexLayout(gap = 2), content = {
                    Box(Modifier.size(20.dp).testTag("first"))
                    InterceptPlatformTextInput(interceptor) {
                        DisplayLocalInput(Modifier.w(20).h(8).focusRequester(requester)
                            .onFocusChanged { focused = it.isFocused }.displayNone(hidden.value).testTag("input")) { current = it }
                    }
                    Box(Modifier.size(20.dp).testTag("last"))
                })
        }
        compose.runOnIdle { requester.requestFocus() }
        compose.onNodeWithTag("input").assertIsFocused()
        val original = current
        val connection = compose.runOnIdle { requireNotNull(request).createInputConnection(EditorInfo()) }
        compose.runOnIdle {
            assertTrue(connection.setSelection(1, 3))
            assertTrue(connection.setComposingText("仮", 1))
        }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("K仮t", current.text.toString()) }
        for (asGrid in listOf(false, true)) {
            compose.runOnIdle { grid.value = asGrid }
            repeat(3) {
                compose.runOnIdle { hidden.value = true }
                compose.waitForIdle()
                val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
                val last = compose.onNodeWithTag("last").getUnclippedBoundsInRoot()
                assertEquals((if (asGrid) 104 else 28).dp, last.left - parent.left)
                assertEquals(0.dp, last.top - parent.top)
                compose.runOnIdle {
                    assertFalse(focused)
                    assertSame(original, current)
                    assertEquals("K仮t", current.text.toString())
                    requester.requestFocus()
                }
                compose.runOnIdle { assertFalse(focused) }
                val nodes = compose.onAllNodesWithTag("input", useUnmergedTree = true).fetchSemanticsNodes()
                nodes.forEach { assertTrue(it.config.getOrNull(SemanticsProperties.HideFromAccessibility) != null) }
                compose.runOnIdle { hidden.value = false }
                compose.waitForIdle()
                compose.runOnIdle { assertSame(original, current); requester.requestFocus() }
                compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K仮t")
            }
        }
        val resumed = compose.runOnIdle { requireNotNull(request).createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(resumed.setSelection(1, 2)); assertTrue(resumed.commitText("XX", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun hiddenChildrenDoNotContributeToNativeIntrinsicMeasurement() {
        compose.setContent {
            Layout(modifier = Modifier.width(IntrinsicSize.Max).wrapContentHeight(unbounded = true).testTag("parent"),
                measurePolicy = TW.flexLayout(gap = 2), content = {
                    Box(Modifier.size(20.dp))
                    Box(Modifier.size(200.dp).displayNone())
                    Box(Modifier.size(30.dp))
                })
        }
        val bounds = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
        assertEquals(58.dp, bounds.right - bounds.left)
        assertEquals(30.dp, bounds.bottom - bounds.top)
    }

    @Test fun allHiddenChildrenProduceZeroNativeIntrinsicDimensionsAndCanBeRestored() {
        val hidden = mutableStateOf(true)
        compose.setContent {
            Layout(modifier = Modifier.width(IntrinsicSize.Max).wrapContentHeight(unbounded = true).testTag("parent"),
                measurePolicy = TW.flexLayout(gap = 2), content = {
                    Box(Modifier.size(20.dp).displayNone().displayNone(hidden.value))
                    Box(Modifier.size(30.dp).displayNone().displayNone(hidden.value))
                })
        }
        for (none in listOf(true, false, true, false)) {
            compose.runOnIdle { hidden.value = none }
            val bounds = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            assertEquals((if (none) 0 else 58).dp, bounds.right - bounds.left)
            assertEquals((if (none) 0 else 30).dp, bounds.bottom - bounds.top)
        }
    }

    @Test fun hiddenAbsoluteChildDoesNotPaintOrInterceptPhysicalPointerInputAndCanBeRestored() {
        val hidden = mutableStateOf(true)
        var under = 0
        var over = 0
        compose.setContent {
            Layout(modifier = Modifier.size(80.dp).testTag("parent"), measurePolicy = TW.flexLayout(), content = {
                Box(Modifier.size(80.dp).bg(Color.Red).clickable { under++ })
                Box(Modifier.size(80.dp).absolute(top = 0, left = 0).displayNone(hidden.value)
                    .z(10).bg(Color.Blue).clickable { over++ })
            })
        }
        for (none in listOf(true, false, true)) {
            compose.runOnIdle { hidden.value = none }
            val bounds = compose.onNodeWithTag("parent").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    assertEquals(if (none) android.graphics.Color.RED else android.graphics.Color.BLUE,
                        bitmap.getPixel(bounds.center.x.roundToInt(), bounds.center.y.roundToInt()))
                } finally { bitmap.recycle() }
            }
            val oldUnder = under
            val oldOver = over
            compose.onNodeWithTag("parent").performTouchInput { click(center) }
            compose.runOnIdle {
                assertEquals(oldUnder + if (none) 1 else 0, under)
                assertEquals(oldOver + if (none) 0 else 1, over)
            }
        }
    }
}
