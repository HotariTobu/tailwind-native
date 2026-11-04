package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt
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

@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class PreflightInheritanceTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun defaultForegroundUsesNativeResolutionAndNativeGlyphsScaleWithUserSettings() {
        val dark = mutableStateOf(false)
        val scale = mutableStateOf(1f)
        var result: TextLayoutResult? = null
        var reference: TextLayoutResult? = null
        var style = TextStyle.Default
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, scale.value)) {
                TWPreflight(dark.value) {
                    style = TextStyle.Default.preflight()
                    Column(Modifier.size(240.dp, 160.dp).bg(Color(0.2f, 0.4f, 0.6f))) {
                        BasicText("Native", Modifier.testTag("actual"), style = style,
                            onTextLayout = { result = it })
                        BasicText("Native", Modifier.testTag("reference"),
                            style = TextStyle.Default.text(TW.TextSize.Base), onTextLayout = { reference = it })
                    }
                }
            }
        }
        var normalHeight = 0
        for (fontScale in listOf(1f, 1.5f, 1f)) for (theme in listOf(false, true)) {
            compose.runOnIdle { dark.value = theme; scale.value = fontScale }
            compose.waitForIdle()
            val actualBounds = compose.onNodeWithTag("actual").fetchSemanticsNode().boundsInWindow
            val referenceBounds = compose.onNodeWithTag("reference").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                assertEquals(Color.Unspecified, style.color)
                val actual = requireNotNull(result)
                val native = requireNotNull(reference)
                assertEquals(native.size, actual.size)
                assertEquals(fontScale, actual.layoutInput.density.fontScale, .001f)
                if (fontScale == 1f) normalHeight = actual.size.height
                else assertTrue("Actual line box must scale, not only its density metadata", actual.size.height > normalHeight)
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    var darkGlyphs = 0
                    for (y in 0 until native.size.height) for (x in 0 until native.size.width) {
                        val expected = bitmap.getPixel(referenceBounds.left.roundToInt() + x, referenceBounds.top.roundToInt() + y)
                        val value = bitmap.getPixel(actualBounds.left.roundToInt() + x, actualBounds.top.roundToInt() + y)
                        assertEquals("Native foreground/glyph at $x,$y, dark=$theme scale=$fontScale", expected, value)
                        if (android.graphics.Color.red(expected) < 20 && android.graphics.Color.green(expected) < 20 && android.graphics.Color.blue(expected) < 20) darkGlyphs++
                    }
                    assertTrue("The native reference must actually draw glyphs", darkGlyphs > 0)
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun inheritedAndExplicitStylesAndNestedDarkThemeKeepTheNativeImeSession() {
        val changed = mutableStateOf(false)
        val dark = mutableStateOf(true)
        lateinit var input: TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        var inherited = TextStyle.Default
        var explicit = TextStyle.Default
        var inheritedDark: Boolean? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            input = rememberTextFieldState("Kept")
            val parent = TextStyle(color = if (changed.value) Color.Blue else Color.Red,
                fontSize = if (changed.value) 20.sp else 24.sp, fontWeight = FontWeight.Bold,
                textDecoration = TextDecoration.Underline)
            CompositionLocalProvider(LocalTWTextStyle provides parent) {
                TWPreflight(dark.value) {
                    TWPreflight {
                        inherited = TextStyle.Default.preflight()
                        explicit = TextStyle(color = Color.Green, fontSize = 30.sp).preflight()
                        inheritedDark = LocalTWDarkTheme.current
                        InterceptPlatformTextInput(interceptor) {
                            BasicTextField(input, Modifier.size(180.dp, 80.dp).testTag("input"), textStyle = inherited)
                        }
                    }
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        val originalState = input
        val originalRequest = compose.runOnIdle { requireNotNull(request) }
        val connection = compose.runOnIdle { originalRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        for (theme in listOf(true, false, true)) for (value in listOf(true, false)) {
            compose.runOnIdle { dark.value = theme; changed.value = value }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K仮t")
            val composition = compose.onNodeWithTag("input").fetchSemanticsNode().config
                .getOrNull(SemanticsProperties.TextCompositionRange)
            assertTrue("Native marked range must remain", composition != null)
            compose.runOnIdle {
                assertSame(originalState, input)
                assertSame(originalRequest, request)
                assertEquals(theme, inheritedDark)
                assertEquals(if (value) Color.Blue else Color.Red, inherited.color)
                assertEquals(if (value) 20.sp else 24.sp, inherited.fontSize)
                assertEquals(FontWeight.Bold, inherited.fontWeight)
                assertEquals(TextDecoration.Underline, inherited.textDecoration)
                assertEquals(Color.Green, explicit.color)
                assertEquals(30.sp, explicit.fontSize)
                assertEquals("K仮t", input.text.toString())
                assertEquals(TextRange(2), input.selection)
                assertEquals("K仮", connection.getTextBeforeCursor(100, 0).toString())
                assertEquals("t", connection.getTextAfterCursor(100, 0).toString())
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("K変換t", input.text.toString()) }
        compose.runOnIdle { assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K確t")
    }
}
