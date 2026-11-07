package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertArrayEquals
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
class ElementMaskTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun latestMaskUsesTheBorderBoxAndRemovalRestoresOverflowPaint() {
        val mode = mutableStateOf(0)
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Box(Modifier.size(64.dp, 48.dp).background(Color.White).testTag("target")) {
                if (mode.value >= 2) {
                    // Native paint is sized directly; neither branch uses the utility mask or box painter.
                    val removed = mode.value == 3
                    Box(Modifier.offset(12.dp, 12.dp).size(40.dp, 24.dp).drawBehind {
                        drawRect(Color.Red, topLeft = Offset(if (removed) 0f else 20f, 0f),
                            size = Size(if (removed) 40f else 20f, 24f))
                        if (removed) drawRect(Color.Blue, Offset(-4f, 0f), Size(4f, 8f))
                    })
                } else {
                    val mask = Modifier.mask { drawRect(Color.White, size = Size(size.width / 2, size.height)) }
                        .mask { drawRect(Color.White, Offset(size.width / 2, 0f), Size(size.width / 2, size.height)) }
                    val removal = if (mode.value == 1) Modifier.maskNone() else Modifier
                    Box(Modifier.offset(12.dp, 12.dp).w(10).then(mask).p(2).bg(Color.Red).h(6).then(removal)
                        .drawBehind { drawRect(Color.Blue, Offset(-12f, -8f), Size(4f, 8f)) })
                }
            }
        } }
        for (removed in listOf(false, true)) {
            compose.runOnIdle { mode.value = if (removed) 3 else 2 }
            val expected = pixels()
            assertEquals(android.graphics.Color.RED, expected[20 * 64 + 40])
            assertEquals(if (removed) android.graphics.Color.RED else android.graphics.Color.WHITE, expected[20 * 64 + 15])
            assertEquals(if (removed) android.graphics.Color.BLUE else android.graphics.Color.WHITE, expected[15 * 64 + 10])
            compose.runOnIdle { mode.value = if (removed) 1 else 0 }
            assertArrayEquals("removed=$removed", expected, pixels())
        }
    }

    @Test fun maskAppliesToTheCompleteFilterResultInEitherDeclarationOrder() {
        val order = mutableStateOf(0)
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Box(Modifier.size(64.dp, 48.dp).background(Color.White).testTag("target")) {
                if (order.value == 2) {
                    Box(Modifier.offset(12.dp, 12.dp).size(40.dp, 24.dp)
                        .drawBehind { drawRect(Color.Blue, Offset(24f, 4f), Size(8f, 8f)) })
                } else {
                    val mask = Modifier.mask { drawRect(Color.White, Offset(20f, 0f), Size(20f, size.height)) }
                    val filter = Modifier.dropShadow(Color.Blue, x = 20)
                    val declarations = if (order.value == 0) mask.then(filter) else filter.then(mask)
                    Box(Modifier.offset(12.dp, 12.dp).size(40.dp, 24.dp).then(declarations)
                        .drawBehind { drawRect(Color.Red, Offset(4f, 4f), Size(8f, 8f)) })
                }
            }
        } }
        compose.runOnIdle { order.value = 2 }
        val expected = pixels()
        assertEquals(android.graphics.Color.BLUE, expected[20 * 64 + 40])
        assertEquals(android.graphics.Color.WHITE, expected[20 * 64 + 20])
        for (index in 0..1) {
            compose.runOnIdle { order.value = index }
            assertArrayEquals("order=$index", expected, pixels())
        }
    }

    @OptIn(ExperimentalComposeUiApi::class)
    @Test fun invisibleMaskRegionKeepsNativeHitTestingAndTheOriginalInputSession() {
        val mode = mutableStateOf(0)
        lateinit var state: TextFieldState
        var producer: Any? = null
        var platform: View? = null
        var request: PlatformTextInputMethodRequest? = null
        var starts = 0
        val interceptor = PlatformTextInputInterceptor { current, _ -> request = current; starts++; awaitCancellation() }
        compose.setContent { InterceptPlatformTextInput(interceptor) {
            platform = LocalView.current
            producer = remember { Any() }; state = rememberTextFieldState("Kept")
            val mask = when (mode.value) {
                0 -> Modifier.mask { drawRect(Color.White, Offset(size.width / 2, 0f), Size(size.width / 2, size.height)) }
                1 -> Modifier.mask(TW.MaskMode.Luminance) { drawRect(Color.White.copy(alpha = .5f)) }
                else -> Modifier.maskNone()
            }
            BasicTextField(state, Modifier.size(180.dp, 48.dp).then(mask).testTag("original"))
        } }
        val node = compose.onNodeWithTag("original")
        node.performTouchInput { click(Offset(5f, center.y)) }.assertIsFocused()
        val original = node.fetchSemanticsNode()
        val originalRequest = compose.runOnIdle { requireNotNull(request) }
        val originalState = state; val originalProducer = producer
        val connection = compose.runOnIdle { originalRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setSelection(1, 3)); assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        for (value in listOf(1, 2, 0, 1)) {
            compose.runOnIdle { mode.value = value }
            node.assertIsFocused()
            val current = node.fetchSemanticsNode()
            assertEquals(original.id, current.id)
            assertEquals(original.boundsInWindow, current.boundsInWindow)
            compose.runOnIdle {
                assertSame(originalRequest, request); assertEquals(1, starts)
                assertSame(originalState, state); assertSame(originalProducer, producer)
                assertEquals("K仮t", state.text.toString()); assertEquals(TextRange(1, 2), state.composition)
                assertEquals("K仮", connection.getTextBeforeCursor(100, 0).toString())
                val ax = requireNotNull(platform!!.accessibilityNodeProvider.createAccessibilityNodeInfo(current.id))
                assertTrue(ax.isEditable); assertEquals("android.widget.EditText", ax.className.toString())
                assertEquals("K仮t", ax.text.toString())
            }
        }
        compose.runOnIdle { assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        assertEquals("K確t", state.text.toString())
    }

    private fun pixels(): IntArray {
        val bounds = compose.onNodeWithTag("target").fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                IntArray(64 * 48).also { bitmap.getPixels(it, 0, 64, bounds.left.toInt(), bounds.top.toInt(), 64, 48) }
            } finally { bitmap.recycle() }
        }
    }
}
