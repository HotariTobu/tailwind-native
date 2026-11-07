package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.hardware.input.InputManager
import android.os.Build
import android.os.Handler
import android.view.InputDevice
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.InterceptPlatformTextInput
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
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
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
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadow.api.Shadow
import org.robolectric.shadows.InputDeviceBuilder
import org.robolectric.shadows.ShadowInputManager
import org.robolectric.shadows.ShadowInputDevice
import org.robolectric.util.ReflectionHelpers
import kotlin.math.roundToInt

/** Robolectric's device inventory mutators do not deliver OS device-change callbacks. */
@Implements(InputManager::class)
class PointerInputManagerShadow : ShadowInputManager() {
    private val listeners = linkedMapOf<InputManager.InputDeviceListener, Handler?>()
    val listenerCount: Int get() = listeners.size
    @Implementation
    fun registerInputDeviceListener(listener: InputManager.InputDeviceListener, handler: Handler?) {
        listeners[listener] = handler
    }
    @Implementation
    fun unregisterInputDeviceListener(listener: InputManager.InputDeviceListener) { listeners.remove(listener) }
    fun added(id: Int) { listeners.toMap().forEach { (listener, handler) ->
        requireNotNull(handler).post { listener.onInputDeviceAdded(id) }
    } }
    fun removed(id: Int) { listeners.toMap().forEach { (listener, handler) ->
        requireNotNull(handler).post { listener.onInputDeviceRemoved(id) }
    } }
    fun changed(id: Int) { listeners.toMap().forEach { (listener, handler) ->
        requireNotNull(handler).post { listener.onInputDeviceChanged(id) }
    } }
}

@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37], shadows = [PointerInputManagerShadow::class])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class PointerVariantsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private fun device(id: Int, sources: Int): InputDevice {
        if (Build.VERSION.SDK_INT >= 33) return InputDeviceBuilder.newBuilder()
            .setId(id).setName("Pointer test $id").setDescriptor("pointer-test-$id").setSources(sources).build()
        // Robolectric's current builder requires the API33 InputDevice.Builder, absent on31.
        return ShadowInputDevice.makeInputDeviceNamed("Pointer test $id").also {
            ReflectionHelpers.setField(it, "mId", id)
            ReflectionHelpers.setField(it, "mSources", sources)
        }
    }

    @Test fun anyPointerUsesTheUnionOfAvailableDevicesAndDoesNotConfuseKeyboardWithPointer() {
        val manager = compose.activity.getSystemService(InputManager::class.java)
        val shadow: PointerInputManagerShadow = Shadow.extract(manager)
        manager.inputDeviceIds.forEach { shadow.removeInputDevice(it) }
        val sources = listOf(
            InputDevice.SOURCE_KEYBOARD to TWPointerCapabilities(false, false),
            InputDevice.SOURCE_DPAD to TWPointerCapabilities(false, false),
            InputDevice.SOURCE_TOUCH_NAVIGATION to TWPointerCapabilities(false, false),
            InputDevice.SOURCE_TOUCHSCREEN to TWPointerCapabilities(false, true),
            InputDevice.SOURCE_MOUSE to TWPointerCapabilities(true, false),
            InputDevice.SOURCE_TOUCHPAD to TWPointerCapabilities(true, false),
            InputDevice.SOURCE_STYLUS to TWPointerCapabilities(true, false),
            InputDevice.SOURCE_BLUETOOTH_STYLUS to TWPointerCapabilities(true, false),
            InputDevice.SOURCE_TRACKBALL to TWPointerCapabilities(true, false),
            InputDevice.SOURCE_MOUSE_RELATIVE to TWPointerCapabilities(true, false),
            (InputDevice.SOURCE_MOUSE or InputDevice.SOURCE_TOUCHSCREEN) to TWPointerCapabilities(true, true)
        )
        for ((source, expected) in sources) {
            shadow.addInputDevice(device(100, source))
            assertEquals("source $source", expected, pointerCapabilities(manager))
            shadow.removeInputDevice(100)
        }
        shadow.addInputDevice(device(101, InputDevice.SOURCE_TOUCHSCREEN))
        shadow.addInputDevice(device(102, InputDevice.SOURCE_MOUSE))
        assertEquals(TWPointerCapabilities(true, true), pointerCapabilities(manager))
        shadow.removeInputDevice(102)
        assertEquals(TWPointerCapabilities(false, true), pointerCapabilities(manager))
        shadow.removeInputDevice(101)
        assertTrue(pointerCapabilities(manager).none)
    }

    @Test fun nativeDeviceChangesUpdateUtilitiesWithoutReplacingTheFocusedInput() {
        val manager = compose.activity.getSystemService(InputManager::class.java)
        val shadow: PointerInputManagerShadow = Shadow.extract(manager)
        manager.inputDeviceIds.forEach { shadow.removeInputDevice(it) }
        val shown = mutableStateOf(true)
        lateinit var state: TextFieldState
        var input: (() -> TextLayoutResult?)? = null
        var paragraph: TextLayoutResult? = null
        compose.setContent {
            if (shown.value) {
                state = rememberTextFieldState("Kept")
                val style = TextStyle(color = Color.Blue, fontSize = 20.sp)
                    .pointerNone { copy(color = Color.Yellow) }
                    .pointerCoarse { copy(color = Color.Green) }
                    .pointerFine { copy(color = Color.Red) }
                    .anyPointerFine { copy(fontWeight = FontWeight.Bold) }
                val span = SpanStyle(color = Color.Blue).pointerNone { copy(color = Color.Yellow) }
                    .pointerCoarse { copy(color = Color.Green) }.pointerFine { copy(color = Color.Red) }
                val para = ParagraphStyle().pointerNone { indent(1) }.pointerCoarse { indent(3) }
                    .pointerFine { indent(2) }
                Column {
                    Box(Modifier.size(20.dp).background(Color.Blue)
                        .pointerNone { background(Color.Yellow) }
                        .pointerCoarse { background(Color.Green) }
                        .pointerFine { background(Color.Red) }.testTag("box"))
                    BasicText(buildAnnotatedString { withStyle(para) { withStyle(span) { append("HH") } } },
                        Modifier.width(160.dp).height(50.dp).testTag("text"),
                        TextStyle(fontSize = 20.sp), onTextLayout = { paragraph = it })
                    BasicTextField(state, Modifier.width(160.dp).height(50.dp).testTag("input"),
                        textStyle = style, onTextLayout = { input = it })
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        val original = state
        fun check(expected: Color, indent: Int, anyFine: Boolean) {
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            val box = compose.onNodeWithTag("box").fetchSemanticsNode().boundsInWindow
            val text = compose.onNodeWithTag("text").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                assertSame(original, state)
                assertEquals(TextRange(1, 3), state.selection)
                val style = requireNotNull(input?.invoke()).layoutInput.style
                assertEquals(expected, style.color)
                assertEquals(anyFine, style.fontWeight == FontWeight.Bold)
                val layout = requireNotNull(paragraph)
                assertEquals(with(layout.layoutInput.density) { indent.sp.toPx() }, layout.getBoundingBox(0).left, 1f)
                assertTrue(shadow.listenerCount > 0)
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    assertEquals(expected.toArgb(), bitmap.getPixel(box.center.x.roundToInt(), box.center.y.roundToInt()))
                    var coloredGlyphPixels = 0
                    for (y in text.top.roundToInt() until text.bottom.roundToInt())
                        for (x in text.left.roundToInt() until text.right.roundToInt())
                            if (bitmap.getPixel(x, y) == expected.toArgb()) coloredGlyphPixels++
                    assertTrue("span variant changes actual native glyph pixels", coloredGlyphPixels > 5)
                } finally { bitmap.recycle() }
            }
        }
        check(Color.Yellow, 4, anyFine = false)
        compose.runOnIdle { shadow.addInputDevice(device(100, InputDevice.SOURCE_MOUSE)); shadow.added(100) }
        check(Color.Red, 8, anyFine = true)
        compose.runOnIdle { shadow.addInputDevice(device(101, InputDevice.SOURCE_TOUCHSCREEN)); shadow.added(101) }
        check(Color.Green, 12, anyFine = true)
        compose.runOnIdle { shadow.removeInputDevice(101); shadow.removed(101) }
        check(Color.Red, 8, anyFine = true)
        compose.runOnIdle {
            shadow.removeInputDevice(100)
            shadow.addInputDevice(device(100, InputDevice.SOURCE_KEYBOARD))
            shadow.changed(100)
        }
        check(Color.Yellow, 4, anyFine = false)
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
        compose.runOnIdle { shown.value = false }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals(0, shadow.listenerCount) }
    }
    @Test fun connectingAndRemovingPointersKeepsTheActiveNativeIMEComposition() {
        val manager = compose.activity.getSystemService(InputManager::class.java)
        val shadow: PointerInputManagerShadow = Shadow.extract(manager)
        manager.inputDeviceIds.forEach { shadow.removeInputDevice(it) }
        lateinit var input: TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            input = rememberTextFieldState("Kept")
            InterceptPlatformTextInput(interceptor) {
                BasicTextField(input, Modifier.testTag("input")
                    .anyPointerFine { background(Color.Red) }
                    .anyPointerCoarse { background(Color.Green) }
                    .anyPointerNone { background(Color.Yellow) },
                    textStyle = TextStyle(color = Color.Blue)
                        .pointerCoarse { copy(color = Color.Green) }
                        .pointerFine { copy(color = Color.Red) }
                        .pointerNone { copy(color = Color.Yellow) })
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        val original = input
        val connection = compose.runOnIdle { requireNotNull(request).createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        for (sources in listOf(InputDevice.SOURCE_MOUSE, InputDevice.SOURCE_TOUCHSCREEN,
            InputDevice.SOURCE_MOUSE or InputDevice.SOURCE_TOUCHSCREEN, InputDevice.SOURCE_KEYBOARD)) {
            compose.runOnIdle {
                shadow.removeInputDevice(100)
                shadow.addInputDevice(device(100, sources))
                shadow.changed(100)
            }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K仮t")
            assertTrue(compose.onNodeWithTag("input").fetchSemanticsNode().config
                .getOrNull(SemanticsProperties.TextCompositionRange) != null)
            compose.runOnIdle {
                assertSame(original, input)
                assertEquals(TextRange(2), input.selection)
                assertEquals("K仮", connection.getTextBeforeCursor(100, 0).toString())
                assertEquals("t", connection.getTextAfterCursor(100, 0).toString())
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertTextEquals("K変換t")
        compose.runOnIdle { assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertTextEquals("K確t").assertIsFocused()
    }

}
