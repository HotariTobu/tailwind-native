package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.AlignmentLine
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalCursorBlinkEnabled
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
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
class OutsideListMarkerTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun outsideDecimalMarkersPreserveNativeBodyLayoutInputAndSelectionAcrossRTLAndFontScaling() {
        val index = mutableStateOf<Int?>(null)
        val scale = mutableStateOf(1f)
        val rtl = mutableStateOf(false)
        val focus = FocusRequester()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        var marker: TextLayoutResult? = null
        var baseline = 0
        var bodyLayout: (() -> TextLayoutResult?)? = null
        var nativeBodyLayout: (() -> TextLayoutResult?)? = null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, scale.value),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr,
                LocalCursorBlinkEnabled provides false) {
                input = rememberTextFieldState("Kept")
                val style = TextStyle(color = Color.Blue, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                marker = TW.listDecimal(index.value ?: 1, style.copy(color = Color.Red))
                Box(Modifier.size(320.dp, 200.dp).bg(Color.White), contentAlignment = AbsoluteAlignment.TopLeft) {
                    BasicTextField(input, Modifier.absoluteOffset(100.dp, 40.dp).size(120.dp, 80.dp)
                        .listOutside(if (index.value == null) null else marker)
                        .onGloballyPositioned { baseline = it[FirstBaseline].takeUnless { it == AlignmentLine.Unspecified } ?: it.size.height }
                        .focusRequester(focus).testTag("input"),
                        textStyle = style, onTextLayout = { bodyLayout = it })
                    BasicTextField(rememberTextFieldState("Kept"), Modifier.absoluteOffset(100.dp, 120.dp).size(120.dp, 80.dp).testTag("nativeInput"),
                        textStyle = style, onTextLayout = { nativeBodyLayout = it })
                    BasicText("${index.value ?: 1}.\u00A0", Modifier.absoluteOffset(y = 140.dp).testTag("native"),
                        style.copy(color = Color.Red), softWrap = false, maxLines = 1)
                }
            }
        }
        compose.runOnIdle { compose.activity.window.decorView.dispatchWindowFocusChanged(true); focus.requestFocus() }
        compose.onNodeWithTag("input").assertIsFocused()
        fun capture(rect: Rect): IntArray = compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                check(rect.left >= 0 && rect.top >= 0 && rect.right <= bitmap.width && rect.bottom <= bitmap.height) {
                    "capture $rect outside ${bitmap.width}x${bitmap.height}"
                }
                IntArray(rect.width.roundToInt() * rect.height.roundToInt()).also {
                    bitmap.getPixels(it, 0, rect.width.roundToInt(), rect.left.roundToInt(), rect.top.roundToInt(), rect.width.roundToInt(), rect.height.roundToInt())
                }
            } finally { bitmap.recycle() }
        }
        var normalMarkerHeight = 0
        for (isRtl in listOf(false, true)) for (fontScale in listOf(1f, 1.5f)) {
            compose.runOnIdle { rtl.value = isRtl; scale.value = fontScale; index.value = null }
            compose.waitForIdle()
            val body = compose.onNodeWithTag("input").fetchSemanticsNode().boundsInWindow
            val bodyPixels = capture(body)
            val nativeBodyPixels = capture(compose.onNodeWithTag("nativeInput").fetchSemanticsNode().boundsInWindow)
            fun blueIndices(pixels: IntArray) = pixels.indices.filter {
                android.graphics.Color.blue(pixels[it]) > 200 && android.graphics.Color.red(pixels[it]) < 100
            }
            val bodyInk = blueIndices(bodyPixels)
            assertEquals("native input glyph pixels must be preserved", blueIndices(nativeBodyPixels), bodyInk)
            compose.runOnIdle {
                val layout = requireNotNull(bodyLayout?.invoke())
                assertEquals(fontScale, layout.layoutInput.density.fontScale, .001f)
                val height = layout.getBoundingBox(0).height
                val native = requireNotNull(nativeBodyLayout?.invoke())
                val nativeHeight = native.getBoundingBox(0).height
                assertEquals(nativeHeight, height, .001f)
                // Match the native input's cached metrics. This does not establish
                // that BasicTextField refreshes them when only local Density changes.
                val markerHeight = requireNotNull(marker).size.height
                if (fontScale == 1f) normalMarkerHeight = markerHeight
                else assertTrue("marker glyphs must actually enlarge", markerHeight > normalMarkerHeight)
            }
            for (number in listOf(1, 12, -34, 1234, null, 1)) {
                compose.runOnIdle { index.value = number }
                compose.waitForIdle()
                val bounds = compose.onNodeWithTag("input").fetchSemanticsNode().boundsInWindow
                assertEquals(body, bounds)
                assertArrayEquals("marker must not change body pixels", bodyPixels, capture(bounds))
                compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
                compose.runOnIdle { assertEquals(TextRange(4), input.selection) }
                if (number != null) {
                    val layout = requireNotNull(marker)
                    assertEquals("$number.\u00A0", layout.layoutInput.text.text)
                    val x = if (isRtl) bounds.right else bounds.left - layout.size.width
                    val top = bounds.top + baseline - layout.firstBaseline
                    val region = Rect(x, top, x + layout.size.width, top + layout.size.height)
                    val pixels = capture(region)
                    val native = capture(compose.onNodeWithTag("native").fetchSemanticsNode().boundsInWindow)
                    fun red(pixel: Int) = android.graphics.Color.red(pixel) > 200 && android.graphics.Color.blue(pixel) < 100
                    val actualInk = pixels.count(::red)
                    val nativeInk = native.count(::red)
                    assertTrue("native marker must actually paint", actualInk > 3)
                    assertTrue("marker must match the native text's ink area", kotlin.math.abs(actualInk - nativeInk) <= nativeInk / 5 + 3)
                    assertTrue("marker must be entirely outside body", if (isRtl) region.left >= bounds.right else region.right <= bounds.left)
                }
            }
        }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (number in listOf(12, null, -34)) {
            compose.runOnIdle { index.value = number }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt").assertIsFocused()
    }
}
