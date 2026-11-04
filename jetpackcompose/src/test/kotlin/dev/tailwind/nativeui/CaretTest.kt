package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalCursorBlinkEnabled
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt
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
class CaretTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeCaretColorsThemeAndCurrentColorWithoutChangingTextOrEditing() {
        val mode = mutableStateOf(3)
        val theme = mutableStateOf(Color.Blue)
        val token = TW.ThemeColor("caret", Color.Red)
        val focus = FocusRequester()
        var windowFocused = false
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalCursorBlinkEnabled provides false) {
                TWTheme(colors = mapOf("caret" to theme.value)) {
                    windowFocused = androidx.compose.ui.platform.LocalWindowInfo.current.isWindowFocused
                    input = rememberTextFieldState("Kept")
                    val style = TextStyle(color = Color.Magenta, fontSize = 20.sp)
                    val brush = when (mode.value) {
                        4 -> androidx.compose.ui.graphics.SolidColor(Color.Red)
                        0 -> TW.caret(Color.Red)
                        1 -> TW.caret(token)
                        5 -> TW.caret(token.opacityPercent(50f))
                        2 -> TW.caretAuto(style)
                        6 -> TW.caretAuto()
                        else -> TW.caret(Color.Transparent)
                    }
                    BasicTextField(input, Modifier.size(200.dp, 60.dp).bg(Color.White).focusRequester(focus).testTag("input"),
                        textStyle = style, cursorBrush = brush)
                }
            }
        }
        compose.runOnIdle { compose.activity.window.decorView.dispatchWindowFocusChanged(true) }
        compose.runOnIdle { focus.requestFocus() }
        compose.waitForIdle()
        fun capture(): IntArray {
            val bounds = compose.onNodeWithTag("input").fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    IntArray(200 * 60).also {
                        bitmap.getPixels(it, 0, 200, bounds.left.roundToInt(), bounds.top.roundToInt(), 200, 60)
                    }
                } finally { bitmap.recycle() }
            }
        }
        compose.onNodeWithTag("input").assertIsFocused()
        compose.runOnIdle { assertTrue("cursor host window must be focused", windowFocused); assertEquals(TextRange(4), input.selection) }
        val baseline = capture()
        assertTrue("native text must actually be painted", baseline.any { it != android.graphics.Color.WHITE })
        for ((kind, color) in listOf(4 to Color.Red, 0 to Color.Red, 1 to Color.Blue, 1 to Color.Green, 5 to Color.Green, 2 to Color.Magenta, 6 to Color.Black, 3 to Color.Transparent)) {
            compose.runOnIdle { mode.value = kind; theme.value = color }
            compose.waitForIdle()
            val pixels = capture()
            val changed = pixels.indices.filter { pixels[it] != baseline[it] }
            if (kind == 3) assertTrue(changed.isEmpty()) else {
                assertTrue("native cursor must actually be painted: mode=$kind, changed=${changed.size}", changed.size > 10)
                val columns = changed.map { it % 200 }
                assertTrue("only the cursor, not the text or background, changes", columns.max() - columns.min() <= 3)
                val alpha = if (kind == 5) .5f else 1f
                fun channel(value: Float) = ((value * alpha + 1f - alpha) * 255).roundToInt()
                assertTrue(changed.any { index ->
                    val pixel = pixels[index]
                    kotlin.math.abs(android.graphics.Color.red(pixel) - channel(color.red)) <= 2 &&
                        kotlin.math.abs(android.graphics.Color.green(pixel) - channel(color.green)) <= 2 &&
                        kotlin.math.abs(android.graphics.Color.blue(pixel) - channel(color.blue)) <= 2
                })
            }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(TextRange(4), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        compose.waitForIdle()
        val selectedBaseline = capture()
        assertTrue("native selection must actually be painted", selectedBaseline.indices.count {
            selectedBaseline[it] != baseline[it]
        } > 10)
        for (kind in listOf(0, 1, 2, 5, 6, 3)) {
            compose.runOnIdle { mode.value = kind }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
            assertTrue("caret styling must preserve the native selection highlight: mode=$kind",
                selectedBaseline.contentEquals(capture()))
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("KXXt")
    }
}
