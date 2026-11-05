package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.text.BasicSecureTextField
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.TextObfuscationMode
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
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Density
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
class PreflightNativeBaselineTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun foundationInputsHaveNativeGlyphBoundsAndTransparentUndecoratedPixels() {
        val text = "H".repeat(16) // Wider than the native empty-field intrinsic reference width.
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                TWPreflight {
                    val style = TextStyle.Default.preflight()
                    Column(Modifier.fillMaxSize().bg(Color(0.2f, 0.4f, 0.6f))) {
                        BasicTextField(rememberTextFieldState(text), Modifier.testTag("basic"), textStyle = style)
                        BasicText(text, Modifier.testTag("basic-reference"), style = style)
                        BasicSecureTextField(rememberTextFieldState(text), Modifier.testTag("secure"),
                            textStyle = style, textObfuscationMode = TextObfuscationMode.Hidden,
                            textObfuscationCharacter = 'H')
                        BasicText(text, Modifier.testTag("secure-reference"), style = style)
                    }
                }
            }
        }
        compose.waitForIdle()
        val pairs = listOf("basic" to "basic-reference", "secure" to "secure-reference").map { (actual, reference) ->
            compose.onNodeWithTag(actual).fetchSemanticsNode().boundsInWindow to
                compose.onNodeWithTag(reference).fetchSemanticsNode().boundsInWindow
        }
        compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                for ((actual, reference) in pairs) {
                    assertEquals("No decorative horizontal inset or extra width", reference.width, actual.width, .01f)
                    assertEquals("No decorative vertical inset or extra height", reference.height, actual.height, .01f)
                    var glyphs = 0
                    var backing = 0
                    for (y in 0 until reference.height.roundToInt()) for (x in 0 until reference.width.roundToInt()) {
                        val expected = bitmap.getPixel(reference.left.roundToInt() + x, reference.top.roundToInt() + y)
                        val value = bitmap.getPixel(actual.left.roundToInt() + x, actual.top.roundToInt() + y)
                        assertEquals("Native glyph/inset/background pixel $x,$y", expected, value)
                        if (expected == android.graphics.Color.rgb(51, 102, 153)) backing++
                        if (android.graphics.Color.red(expected) < 20 && android.graphics.Color.green(expected) < 20 && android.graphics.Color.blue(expected) < 20) glyphs++
                    }
                    assertTrue("The reference actually paints glyphs", glyphs > 0)
                    assertTrue("The native transparent backing is visible", backing > 0)
                }
            } finally { bitmap.recycle() }
        }
        assertTrue(compose.onNodeWithTag("secure").fetchSemanticsNode().config.contains(SemanticsProperties.Password))
    }

    @Test fun originalBasicInputKeepsFocusAccessibilityAndTheImeComposition() = keepsNativeInput(false)

    @Test fun originalSecureInputKeepsFocusPasswordAccessibilityAndTheImeComposition() = keepsNativeInput(true)

    private fun keepsNativeInput(secure: Boolean) {
        val dark = mutableStateOf(false)
        val scale = mutableStateOf(1f)
        lateinit var state: TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            state = rememberTextFieldState("Kept")
            CompositionLocalProvider(LocalDensity provides Density(1f, scale.value)) {
                TWPreflight(dark.value) {
                    InterceptPlatformTextInput(interceptor) {
                        val style = TextStyle.Default.preflight()
                        if (secure) BasicSecureTextField(state, Modifier.testTag("input"), textStyle = style)
                        else BasicTextField(state, Modifier.testTag("input"), textStyle = style)
                    }
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        val originalNode = compose.onNodeWithTag("input").fetchSemanticsNode().id
        val originalState = state
        val originalRequest = compose.runOnIdle { requireNotNull(request) }
        val connection: InputConnection = compose.runOnIdle { originalRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        for (fontScale in listOf(1f, 1.5f, 1f)) for (theme in listOf(false, true)) {
            compose.runOnIdle { dark.value = theme; scale.value = fontScale }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused()
            val node = compose.onNodeWithTag("input").fetchSemanticsNode()
            assertEquals(originalNode, node.id)
            assertTrue(node.config.contains(SemanticsActions.SetText))
            assertEquals(secure, node.config.contains(SemanticsProperties.Password))
            assertTrue("Actual native marked range remains exposed", node.config.getOrNull(SemanticsProperties.TextCompositionRange) != null)
            compose.runOnIdle {
                assertSame(originalState, state)
                assertSame(originalRequest, request)
                assertEquals("K仮t", state.text.toString())
                assertEquals(TextRange(2), state.selection)
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("K変換t", state.text.toString()) }
        compose.runOnIdle { assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertIsFocused()
        compose.runOnIdle { assertEquals("K確t", state.text.toString()) }
    }
}
