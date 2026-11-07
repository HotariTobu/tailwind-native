package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assertWidthIsEqualTo
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.awaitCancellation
import kotlin.math.roundToInt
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
class TransparencyVariantsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val safeInk = Color.Blue
    private val reducedInk = Color.Red
    private val safeBackground = Color.Yellow
    private val reducedBackground = Color.Cyan

    @Test fun scopedPreferenceControlsAllFourNativeReceivers() {
        val reduced = mutableStateOf(true)
        val layouts = mutableMapOf<String, TextLayoutResult>()
        compose.setContent {
            Column {
                Sample("default", layouts)
                TWTransparencyMode(reduced.value) {
                    Sample("outer", layouts)
                    TWTransparencyMode(reduced = false) {
                        Sample("safe", layouts)
                        TWTransparencyMode { Sample("reduced", layouts) }
                    }
                }
            }
        }
        val tags = listOf("default", "outer", "safe", "reduced")
        val ids = tags.associateWith { compose.onNodeWithTag(it).fetchSemanticsNode().id }
        for (outerReduced in listOf(true, false, true)) {
            compose.runOnIdle { reduced.value = outerReduced }
            for (tag in tags) {
                val active = tag == "reduced" || (tag == "outer" && outerReduced)
                val node = compose.onNodeWithTag(tag)
                node.assertWidthIsEqualTo(if (active) 108.dp else 84.dp).assertTextEquals("Ink")
                assertEquals(ids.getValue(tag), node.fetchSemanticsNode().id)
                assertPaint(tag, active)
                compose.runOnIdle {
                    val layout = layouts.getValue(tag)
                    assertEquals(if (active) reducedInk else safeInk, layout.layoutInput.style.color)
                    assertEquals(if (active) FontWeight.Bold else FontWeight.Normal,
                        layout.layoutInput.text.spanStyles.single().item.fontWeight)
                    assertEquals(if (active) TextAlign.Right else TextAlign.Left,
                        layout.layoutInput.text.paragraphStyles.single().item.textAlign)
                    assertEquals(active, layout.getLineLeft(0) > 0f)
                }
            }
        }
    }

    @Composable
    private fun Sample(tag: String, layouts: MutableMap<String, TextLayoutResult>) {
        val span = SpanStyle()
            .transparencySafe { copy(fontWeight = FontWeight.Normal) }
            .transparencyReduce { copy(fontWeight = FontWeight.Bold) }
        val paragraph = ParagraphStyle()
            .transparencySafe { copy(textAlign = TextAlign.Left) }
            .transparencyReduce { copy(textAlign = TextAlign.Right) }
        val text = buildAnnotatedString { withStyle(paragraph) { withStyle(span) { append("Ink") } } }
        BasicText(
            text = text,
            modifier = Modifier.testTag(tag)
                .transparencySafe { width(84.dp).background(safeBackground) }
                .transparencyReduce { width(108.dp).background(reducedBackground) },
            style = variantTextStyle(),
            onTextLayout = { layouts[tag] = it },
        )
    }

    @Composable
    private fun variantTextStyle() = TextStyle(fontSize = 24.sp)
        .transparencyReduce { copy(color = reducedInk) }
        .transparencySafe { copy(color = safeInk) }

    @Test fun preferenceChangesRetainTheFocusedNativeFieldAndMarkedText() {
        val reduced = mutableStateOf(false)
        lateinit var state: TextFieldState
        var layout: (() -> TextLayoutResult?)? = null
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            TWTransparencyMode(reduced.value) {
                state = rememberTextFieldState("Keep")
                InterceptPlatformTextInput(interceptor) {
                    BasicTextField(
                        state = state,
                        modifier = Modifier.width(144.dp).height(46.dp).testTag("field")
                            .transparencyReduce { background(reducedBackground) }
                            .transparencySafe { background(safeBackground) },
                        textStyle = variantTextStyle(),
                        onTextLayout = { layout = it },
                    )
                }
            }
        }
        val field = compose.onNodeWithTag("field")
        field.performClick().performTextInputSelection(TextRange(1, 3))
        val originalState = state
        val id = field.fetchSemanticsNode().id
        val originalRequest = compose.runOnIdle { requireNotNull(request) }
        val connection = compose.runOnIdle { originalRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        for (active in listOf(false, true, false, true)) {
            compose.runOnIdle { reduced.value = active }
            field.assertIsFocused().assertTextEquals("K仮p")
            assertEquals(id, field.fetchSemanticsNode().id)
            assertPaint("field", active)
            compose.runOnIdle {
                assertSame(originalState, state)
                assertSame(originalRequest, request)
                assertEquals(TextRange(1, 2), state.composition)
                assertEquals(TextRange(2), state.selection)
                assertEquals(if (active) reducedInk else safeInk, requireNotNull(layout?.invoke()).layoutInput.style.color)
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        field.assertTextEquals("K変換p")
        compose.runOnIdle { assertTrue(connection.commitText("確", 1)) }
        field.assertIsFocused().assertTextEquals("K確p")
    }

    private fun assertPaint(tag: String, reduced: Boolean) {
        val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
        val left = bounds.left.roundToInt()
        val top = bounds.top.roundToInt()
        val width = bounds.right.roundToInt() - left
        val height = bounds.bottom.roundToInt() - top
        val pixels = compose.runOnIdle {
            // Draw the current attached native hierarchy. On SDK 37 the window
            // capture can still contain the prior frame after layout has updated.
            val decor = compose.activity.window.decorView
            check(decor.isAttachedToWindow && width >= 2 && height >= 2 && left >= 0 && top >= 0 &&
                left + width <= decor.width && top + height <= decor.height)
            val bitmap = Bitmap.createBitmap(decor.width, decor.height, Bitmap.Config.ARGB_8888)
            try {
                decor.draw(Canvas(bitmap))
                IntArray(width * height).also { bitmap.getPixels(it, 0, width, left, top, width, height) }
            } finally { bitmap.recycle() }
        }
        val ink = if (reduced) reducedInk else safeInk
        val background = if (reduced) reducedBackground else safeBackground
        val inkArgb = ink.toArgb()
        assertEquals(background.toArgb(), pixels[(height - 2) * width + width - 2])
        assertTrue("Actual native text draws $ink in $tag", pixels.any { it == inkArgb })
    }
}
