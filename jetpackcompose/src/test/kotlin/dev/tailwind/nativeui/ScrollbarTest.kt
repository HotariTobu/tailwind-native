package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.ViewConfiguration
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.staggeredgrid.LazyVerticalStaggeredGrid
import androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridCells
import androidx.compose.foundation.lazy.staggeredgrid.rememberLazyStaggeredGridState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import kotlinx.coroutines.launch
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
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
class ScrollbarTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private fun pixels(tag: String): IntArray {
        val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                val width = bounds.width.roundToInt()
                val height = bounds.height.roundToInt()
                IntArray(width * height).also {
                    bitmap.getPixels(it, 0, width, bounds.left.roundToInt(), bounds.top.roundToInt(), width, height)
                }
            } finally {
                bitmap.recycle()
            }
        }
    }

    @Test fun verticalScrollbarMatchesNativePaintAndPreservesEditingAndScrollActions() {
        val actual = mutableStateOf(false)
        val width = mutableStateOf(TW.ScrollbarWidth.Auto)
        val position = mutableStateOf(0)
        val thumbStart = mutableStateOf(0f)
        val field = mutableStateOf(false)
        val thickness = ViewConfiguration.get(compose.activity).scaledScrollBarSize.toFloat()
        assertTrue(thickness > 0f)
        lateinit var scroll: androidx.compose.foundation.ScrollState
        lateinit var text: androidx.compose.foundation.text.input.TextFieldState
        lateinit var move: (Int) -> Unit
        compose.setContent {
            scroll = rememberScrollState()
            text = rememberTextFieldState("Kott")
            val scope = rememberCoroutineScope()
            move = { scope.launch { scroll.scrollTo(it) } }
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val bar = if (actual.value) Modifier.scrollbar(scroll, Orientation.Vertical, width.value, Color.Blue, Color.Red)
                else Modifier.drawWithContent {
                    drawContent()
                    val w = when (width.value) {
                        TW.ScrollbarWidth.Auto -> thickness
                        TW.ScrollbarWidth.Thin -> thickness / 2f
                        TW.ScrollbarWidth.None -> return@drawWithContent
                    }
                    // Independent physical fixture: a 200 px strip inside an 80 px viewport.
                    drawRect(Color.Red, Offset(80f - w, 0f), Size(w, 80f))
                    drawRoundRect(Color.Blue, Offset(80f - w, thumbStart.value), Size(w, 32f), CornerRadius(w / 2))
                }
                Column(Modifier.size(80.dp).testTag("scroll").then(bar).verticalScroll(scroll)) {
                    Box(Modifier.size(80.dp, 200.dp).background(Color.White)) {
                        if (field.value) BasicTextField(text, Modifier.width(48.dp).testTag("input"))
                    }
                }
            }
        }
        for ((offset, start) in listOf(0 to 0f, 60 to 24f, 120 to 48f)) {
            for (selected in TW.ScrollbarWidth.entries) {
                compose.runOnIdle { position.value = offset; thumbStart.value = start; width.value = selected; actual.value = false; move(offset) }
                val expected = pixels("scroll")
                compose.runOnIdle { actual.value = true }
                assertArrayEquals("offset=$offset width=$selected", expected, pixels("scroll"))
                compose.runOnIdle { assertEquals(position.value, scroll.value); assertEquals(120, scroll.maxValue) }
            }
        }
        compose.runOnIdle { move(0); field.value = true; width.value = TW.ScrollbarWidth.Thin }
        val input = compose.onNodeWithTag("input")
        input.performClick().performTextInputSelection(TextRange(1, 3))
        compose.runOnIdle { width.value = TW.ScrollbarWidth.None }
        input.assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { assertEquals(TextRange(1, 3), text.selection) }
        input.performTextInput("XX")
        input.assertTextEquals("KXXt")
        compose.onNodeWithTag("scroll").performSemanticsAction(SemanticsActions.ScrollBy) { it(0f, 60f) }
        compose.waitUntil { scroll.value > 0 }
    }

    @Test fun horizontalDirectionUsesTheOriginalVisualOffsetOnce() {
        val rtl = mutableStateOf(false)
        val reverse = mutableStateOf(false)
        val thickness = ViewConfiguration.get(compose.activity).scaledScrollBarSize
        compose.setContent {
            val scroll = rememberScrollState(30)
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides
                if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Row(Modifier.size(80.dp).testTag("horizontal")
                    .scrollbar(scroll, Orientation.Horizontal, thumb = Color.Blue, track = Color.Red)
                    .horizontalScroll(scroll, reverseScrolling = reverse.value)) {
                    Box(Modifier.size(200.dp, 80.dp).background(Color.White))
                }
            }
        }
        // Visual travel is 48 px and the native scroll range is 120 px. Offset 30 maps to 12 px.
        for (rightToLeft in listOf(false, true)) for (reversed in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft; reverse.value = reversed }
            val data = pixels("horizontal")
            val y = 80 - (thickness + 1) / 2
            val start = if (rightToLeft xor reversed) 36 else 12
            assertEquals(Color.Blue.toArgb(), data[y * 80 + start + 16])
            assertEquals(Color.Red.toArgb(), data[y * 80 + if (start == 12) 75 else 5])
            assertEquals(Color.White.toArgb(), data[(79 - thickness) * 80 + 40])
        }
    }

    @Test fun lazyOwnersUseTheirExistingAccessibleScrollActionsAndHideWhenContentFits() {
        val count = mutableStateOf(30)
        compose.setContent {
            val list = rememberLazyListState()
            val grid = rememberLazyGridState()
            val staggered = rememberLazyStaggeredGridState()
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Row {
                    LazyColumn(Modifier.size(80.dp).testTag("list").background(Color.White)
                        .scrollbar(list, Orientation.Vertical, thumb = Color.Blue), state = list) {
                        items(count.value) { Box(Modifier.height(20.dp)) }
                    }
                    LazyVerticalGrid(GridCells.Fixed(2), Modifier.size(80.dp).testTag("grid").background(Color.White)
                        .scrollbar(grid, Orientation.Vertical, thumb = Color.Blue), state = grid) {
                        items(count.value) { Box(Modifier.height(20.dp)) }
                    }
                    LazyVerticalStaggeredGrid(StaggeredGridCells.Fixed(2), Modifier.size(80.dp).testTag("staggered").background(Color.White)
                        .scrollbar(staggered, Orientation.Vertical, thumb = Color.Blue), state = staggered) {
                        items(count.value) { Box(Modifier.height((20 + it % 2 * 4).dp)) }
                    }
                }
            }
        }
        val blue = Color.Blue.toArgb()
        for (tag in listOf("list", "grid", "staggered")) {
            val before = pixels(tag)
            assertTrue("$tag has a visible thumb", before.any { it == blue })
            compose.onNodeWithTag(tag).performScrollToIndex(15)
            val after = pixels(tag)
            assertTrue("$tag thumb follows the existing lazy state", after.indexOfFirst { it == blue } > before.indexOfFirst { it == blue })
        }
        compose.runOnIdle { count.value = 2 }
        for (tag in listOf("list", "grid", "staggered")) assertFalse(pixels(tag).any { it == blue })
    }
}
