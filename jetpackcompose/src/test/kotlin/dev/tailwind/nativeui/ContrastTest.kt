package dev.tailwind.nativeui

import android.app.UiModeManager
import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.roundToInt

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ContrastTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun systemContrastUpdatesNativeControlsSpansAndParagraphsWithoutLosingInput() {
        val system = shadowOf(compose.activity.getSystemService(UiModeManager::class.java))
        system.setContrast(0f)
        val shown = mutableStateOf(true)
        lateinit var state: TextFieldState
        var paragraph: TextLayoutResult? = null
        var input: (() -> TextLayoutResult?)? = null
        compose.setContent {
            if (shown.value) {
                state = rememberTextFieldState("Kept")
                val span = SpanStyle(color = Color.Blue).contrastLess { copy(color = Color.Red) }
                    .contrastMore { copy(color = Color.Green) }
                val style = ParagraphStyle().contrastLess { indent(2) }.contrastMore { indent(4) }
                val text = buildAnnotatedString {
                    withStyle(style) { withStyle(span) { append("H") }; append("H\n") }
                    append("HH")
                }
                Column {
                    Box(Modifier.size(20.dp).background(Color.Blue)
                        .contrastLess { background(Color.Red) }.contrastMore { background(Color.Green) }.testTag("box"))
                    BasicText(text, Modifier.width(160.dp).height(80.dp).testTag("text"),
                        TextStyle(color = Color.Blue, fontSize = 20.sp), onTextLayout = { paragraph = it })
                    BasicTextField(state, Modifier.width(160.dp).height(50.dp).testTag("input"),
                        textStyle = TextStyle(color = Color.Blue, fontSize = 20.sp)
                            .contrastLess { copy(color = Color.Red) }.contrastMore { copy(color = Color.Green) },
                        onTextLayout = { input = it })
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        for (contrast in listOf(0f, -1f, -.5f, .5f, 1f, 0f)) {
            compose.runOnIdle { system.setContrast(contrast) }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.onNodeWithTag("text").assertTextEquals("HH\nHH")
            val box = compose.onNodeWithTag("box").fetchSemanticsNode().boundsInWindow
            val text = compose.onNodeWithTag("text").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val expected = if (contrast < 0) Color.Red else if (contrast > 0) Color.Green else Color.Blue
                assertEquals(TextRange(1, 3), state.selection)
                assertEquals(expected, requireNotNull(input?.invoke()).layoutInput.style.color)
                val layout = requireNotNull(paragraph)
                val indent = if (contrast < 0) 8 else if (contrast > 0) 16 else 0
                assertEquals(with(layout.layoutInput.density) { indent.sp.toPx() }, layout.getBoundingBox(0).left, 1f)
                assertEquals(0f, layout.getBoundingBox(3).left, 1f)
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    val expectedPixel = if (contrast < 0) android.graphics.Color.RED else if (contrast > 0) android.graphics.Color.GREEN else android.graphics.Color.BLUE
                    assertEquals(expectedPixel, bitmap.getPixel(box.center.x.roundToInt(), box.center.y.roundToInt()))
                    var selected = 0; var untouched = 0
                    for (y in text.top.roundToInt() until text.bottom.roundToInt())
                        for (x in text.left.roundToInt() until text.right.roundToInt()) {
                            val pixel = bitmap.getPixel(x, y)
                            if (pixel == expectedPixel) selected++
                            if (pixel == android.graphics.Color.BLUE) untouched++
                        }
                    assertTrue("span variant changes actual glyph colors", selected > 5)
                    assertTrue("other characters stay blue", untouched > 5)
                } finally { bitmap.recycle() }
            }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
        compose.runOnIdle { shown.value = false }
        compose.waitForIdle()
        compose.runOnIdle { system.setContrast(-1f); shown.value = true }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals(Color.Red, requireNotNull(input?.invoke()).layoutInput.style.color) }
    }

    @Test @Config(sdk = [31]) fun unavailableSystemContrastDoesNotInventALowerContrastPreference() {
        var calls = 0
        compose.setContent {
            val span = SpanStyle().contrastLess { calls++; this }.contrastMore { calls++; this }
            val paragraph = ParagraphStyle().contrastLess { calls++; this }.contrastMore { calls++; this }
            val text = buildAnnotatedString { withStyle(paragraph) { withStyle(span) { append("Kept") } } }
            BasicText(text, Modifier.contrastLess { calls++; this }.contrastMore { calls++; this }.testTag("text"),
                TextStyle.Default.contrastLess { calls++; this }.contrastMore { calls++; this })
        }
        compose.onNodeWithTag("text").assertTextEquals("Kept")
        compose.runOnIdle { assertEquals(0, calls) }
    }
}
