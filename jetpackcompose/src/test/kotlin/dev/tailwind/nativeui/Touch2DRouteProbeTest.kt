package dev.tailwind.nativeui

import android.view.inputmethod.EditorInfo
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.rememberScrollable2DState
import androidx.compose.foundation.gestures.scrollable2D
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.assertSame
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.abs
import kotlin.math.roundToInt

/** Public touch policy compared with unchanged native controls, input and accessibility. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
class Touch2DRouteProbeTest {
    @get:Rule val compose = createComposeRule()

    private fun exercise(action: TouchAction, delta: Offset, native: Boolean = false, accessibility: Boolean = false): Pair<Offset, Int> {
        var position by mutableStateOf(Offset.Zero)
        var longPresses = 0
        compose.setContent {
            val state = rememberScrollable2DState { position += it; it }
            Box(Modifier.size(180.dp).clipToBounds().testTag("viewport").then(
                if (native) Modifier.scrollable2D(state) else Modifier.scrollable2D(state, touchAction = action))) {
                Box(Modifier.offset { IntOffset(position.x.roundToInt(), position.y.roundToInt()) }
                    .wrapContentSize(Alignment.TopStart, unbounded = true).size(500.dp)
                    .pointerInput(Unit) { detectTapGestures(onLongPress = { longPresses++ }) })
            }
        }
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag("viewport").performTouchInput { down(center); advanceEventTime(20); moveBy(delta); advanceEventTime(700) }
        compose.mainClock.advanceTimeBy(700)
        if (accessibility) {
            compose.onNodeWithTag("viewport").performSemanticsAction(SemanticsActions.ScrollBy) { it(40f, 70f) }
            compose.mainClock.advanceTimeBy(1000)
        }
        val result = compose.runOnIdle { position to longPresses }
        compose.onNodeWithTag("viewport").performTouchInput { up() }
        compose.mainClock.autoAdvance = true
        return result
    }
    @Test fun native2DHasRealBothAxisPan() {
        val (offset, child) = exercise(TouchAction.Auto, Offset(-70f, -50f), native = true)
        assertTrue(abs(offset.x) > 0f && abs(offset.y) > 0f); assertEquals(0, child)
    }
    @Test fun original2DHandlerRemainsForAuto() {
        val (offset, child) = exercise(TouchAction.Auto, Offset(-70f, -50f))
        assertTrue(abs(offset.x) > 0f && abs(offset.y) > 0f); assertEquals(0, child)
    }
    @Test fun nativeHorizontalRecognizerOnlyConsumesItsAllowedAxis() {
        val (offset, child) = exercise(TouchAction.PanX, Offset(-70f, -50f))
        assertTrue(abs(offset.x) > 0f); assertEquals(0f, offset.y); assertEquals(0, child)
    }
    @Test fun nativeVerticalRecognizerOnlyConsumesItsAllowedAxis() {
        val (offset, child) = exercise(TouchAction.PanY, Offset(-50f, -70f))
        assertEquals(0f, offset.x); assertTrue(abs(offset.y) > 0f); assertEquals(0, child)
    }
    @Test fun rejectedAxisLeavesOriginalChildGesturePossible() {
        val (offset, child) = exercise(TouchAction.PanX, Offset(0f, -70f))
        assertEquals(Offset.Zero, offset); assertEquals(1, child)
    }
    @Test fun noneStillUsesOriginalNative2DAccessibilityWhileTouchIsHeld() {
        val (offset, child) = exercise(TouchAction.None, Offset(0f, -35f), accessibility = true)
        assertTrue(abs(offset.x) > 0f && abs(offset.y) > 0f); assertEquals(1, child)
    }
    private fun originalInput(native: Boolean) {
        var viewport by mutableStateOf(180.dp)
        var fieldOffset by mutableStateOf(Offset.Zero)
        var position by mutableStateOf(Offset.Zero)
        lateinit var input: TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        var requestCount = 0
        val action = mutableStateOf(TouchAction.PanX)
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; requestCount++; awaitCancellation() }
        compose.setContent {
            input = rememberTextFieldState("native")
            val state = rememberScrollable2DState { position += it; it }
            InterceptPlatformTextInput(interceptor) {
                Box(Modifier.size(viewport).clipToBounds().then(
                    if (native) Modifier.scrollable2D(state) else Modifier.scrollable2D(state, touchAction = action.value))) {
                    Box(Modifier.offset { IntOffset(position.x.roundToInt(), position.y.roundToInt()) }
                        .wrapContentSize(Alignment.TopStart, unbounded = true).size(1000.dp)) {
                        BasicTextField(input, Modifier.size(100.dp, 40.dp).offset {
                            IntOffset(fieldOffset.x.roundToInt(), fieldOffset.y.roundToInt())
                        }.testTag("input"))
                    }
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(0, 1))
        val originalRequest = compose.runOnIdle { requireNotNull(request) }
        val connection = compose.runOnIdle { originalRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.runOnIdle { fieldOffset = Offset(800f, 700f); viewport = 120.dp }
        compose.mainClock.advanceTimeBy(2000)
        compose.waitForIdle()
        for (mode in listOf(TouchAction.PanX, TouchAction.None, TouchAction.Auto, TouchAction.PanY)) {
            compose.runOnIdle { action.value = mode }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused()
            compose.runOnIdle {
                assertSame(originalRequest, request)
                assertEquals(1, requestCount)
                assertEquals("仮ative", input.text.toString())
                assertEquals(TextRange(1), input.selection)
                assertEquals("仮", connection.getTextBeforeCursor(100, 0).toString())
                assertEquals("Native 2D baseline does not add one-axis relocation", Offset.Zero, position)
            }
        }
        compose.runOnIdle { assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("確ative", input.text.toString()) }
    }
    @Test fun original2DInputCompositionSurvivesNativeReflowWithoutExtraRelocation() = originalInput(true)
    @Test fun routed2DInputCompositionSurvivesReflowWithoutAuxiliaryRelocation() = originalInput(false)
}
