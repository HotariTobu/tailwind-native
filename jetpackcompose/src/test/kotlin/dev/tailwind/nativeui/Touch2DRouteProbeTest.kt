package dev.tailwind.nativeui

import android.view.inputmethod.EditorInfo
import androidx.compose.foundation.MutatePriority
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.ScrollScope
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.gestures.Scrollable2DState
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.rememberScrollable2DState
import androidx.compose.foundation.gestures.scrollable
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
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyInputModifierNode
import androidx.compose.ui.input.indirect.IndirectPointerEvent
import androidx.compose.ui.input.indirect.IndirectPointerInputModifierNode
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.MeasuredSizeAwareModifierNode
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.node.SemanticsModifierNode
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.relocation.BringIntoViewModifierNode
import androidx.compose.ui.relocation.bringIntoView
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsPropertyReceiver
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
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

/** Test-local composition of the original native 2D node and native 1D recognizers. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
class Touch2DRouteProbeTest {
    @get:Rule val compose = createComposeRule()

    private class AxisState(val native: Scrollable2DState, val horizontal: Boolean) : ScrollableState {
        private fun vector(value: Float) = if (horizontal) Offset(value, 0f) else Offset(0f, value)
        private fun component(value: Offset) = if (horizontal) value.x else value.y
        override val isScrollInProgress get() = native.isScrollInProgress
        override val canScrollForward get() = native.canScroll(vector(1f))
        override val canScrollBackward get() = native.canScroll(vector(-1f))
        override fun dispatchRawDelta(delta: Float) = component(native.dispatchRawDelta(vector(delta)))
        override suspend fun scroll(scrollPriority: MutatePriority, block: suspend ScrollScope.() -> Unit) {
            native.scroll(scrollPriority) {
                val scope = this
                block(object : ScrollScope {
                    override fun scrollBy(pixels: Float) = component(scope.scrollBy(vector(pixels)))
                })
            }
        }
    }
    private companion object {
        fun nativeNode(modifier: Modifier): Modifier.Node = modifier.foldIn<Modifier.Node?>(null) { previous, element ->
            check(previous == null && element is ModifierNodeElement<*>)
            element.create()
        } ?: error("Empty native modifier")
    }
    private data class Element(val state: Scrollable2DState, val action: TouchAction) : ModifierNodeElement<Gate>() {
        override fun create() = Gate(state, action)
        override fun update(node: Gate) = Unit // Frozen fixture, not a production update implementation.
        override fun InspectorInfo.inspectableProperties() { name = "native2DTouchProbe" }
    }
    private class Gate(state: Scrollable2DState, val action: TouchAction) : DelegatingNode(),
        PointerInputModifierNode, SemanticsModifierNode, KeyInputModifierNode,
        BringIntoViewModifierNode, CompositionLocalConsumerModifierNode,
        MeasuredSizeAwareModifierNode, IndirectPointerInputModifierNode {
        private val original = delegate(nativeNode(Modifier.scrollable2D(state)))
        private val x = delegate(nativeNode(Modifier.scrollable(AxisState(state, true), Orientation.Horizontal)))
        private val y = delegate(nativeNode(Modifier.scrollable(AxisState(state, false), Orientation.Vertical)))
        private val semantics = original as SemanticsModifierNode
        private var started = false
        private var rejected = false
        private var movement = Offset.Zero
        private fun directHandler(): PointerInputModifierNode = when (action) {
            TouchAction.PanX -> x
            TouchAction.PanY -> y
            else -> original
        } as PointerInputModifierNode
        override fun onPointerEvent(pointerEvent: PointerEvent, pass: PointerEventPass, bounds: IntSize) {
            val indirect = pointerEvent.type == PointerEventType.Scroll || pointerEvent.type == PointerEventType.PanStart ||
                pointerEvent.type == PointerEventType.PanMove || pointerEvent.type == PointerEventType.PanEnd
            val direct = !indirect && pointerEvent.changes.any { it.type == PointerType.Touch || it.type == PointerType.Stylus || it.type == PointerType.Eraser }
            if (!direct) { (original as PointerInputModifierNode).onPointerEvent(pointerEvent, pass, bounds); return }
            val handler = directHandler()
            if (action != TouchAction.None && action != TouchAction.PinchZoom) {
                if (pass == PointerEventPass.Initial && !started && !rejected && (action == TouchAction.PanX || action == TouchAction.PanY)) {
                    val change = pointerEvent.changes.first()
                    movement += change.position - change.previousPosition
                    if (movement.getDistance() >= currentValueOf(LocalViewConfiguration).touchSlop) {
                        started = true
                        rejected = (abs(movement.x) > abs(movement.y)) != (action == TouchAction.PanX)
                        if (rejected) handler.onCancelPointerInput()
                    }
                }
                if (!rejected) handler.onPointerEvent(pointerEvent, pass, bounds)
            }
            if (pass == PointerEventPass.Final && pointerEvent.changes.none { it.pressed }) {
                started = false; rejected = false; movement = Offset.Zero
            }
        }
        override fun onCancelPointerInput() {
            (original as PointerInputModifierNode).onCancelPointerInput()
            (x as PointerInputModifierNode).onCancelPointerInput()
            (y as PointerInputModifierNode).onCancelPointerInput()
        }
        override val shouldClearDescendantSemantics get() = semantics.shouldClearDescendantSemantics
        override val shouldMergeDescendantSemantics get() = semantics.shouldMergeDescendantSemantics
        override val isImportantForBounds get() = semantics.isImportantForBounds
        override fun SemanticsPropertyReceiver.applySemantics() { with(semantics) { this@applySemantics.applySemantics() } }
        override fun onPreKeyEvent(event: KeyEvent) = (original as? KeyInputModifierNode)?.onPreKeyEvent(event) ?: false
        override fun onKeyEvent(event: KeyEvent) = (original as? KeyInputModifierNode)?.onKeyEvent(event) ?: false
        override fun onRemeasured(size: IntSize) {
            // Auxiliary recognizers provide direct pointer recognition, not a new viewport
            // resize/automatic-focus-scroll policy. Keep the original 2D lifecycle only.
            (original as? MeasuredSizeAwareModifierNode)?.onRemeasured(size)
        }
        override fun onIndirectPointerEvent(event: IndirectPointerEvent, pass: PointerEventPass) {
            (original as IndirectPointerInputModifierNode).onIndirectPointerEvent(event, pass)
        }
        override fun onCancelIndirectPointerInput() {
            (original as IndirectPointerInputModifierNode).onCancelIndirectPointerInput()
        }
        override suspend fun bringIntoView(childCoordinates: LayoutCoordinates, boundsProvider: () -> Rect?) {
            val own = requireLayoutCoordinates()
            this.bringIntoView {
                val bounds = boundsProvider() ?: throw CancellationException("Detached native relocation request")
                if (!own.isAttached || !childCoordinates.isAttached) throw CancellationException("Detached native coordinates")
                val matrix = Matrix()
                own.transformFrom(childCoordinates, matrix)
                matrix.map(bounds)
            }
        }
    }

    private fun exercise(action: TouchAction, delta: Offset, native: Boolean = false, accessibility: Boolean = false): Pair<Offset, Int> {
        var position by mutableStateOf(Offset.Zero)
        var longPresses = 0
        compose.setContent {
            val state = rememberScrollable2DState { position += it; it }
            Box(Modifier.size(180.dp).clipToBounds().testTag("viewport").then(
                if (native) Modifier.scrollable2D(state) else Modifier.then(Element(state, action)))) {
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
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; requestCount++; awaitCancellation() }
        compose.setContent {
            input = rememberTextFieldState("native")
            val state = rememberScrollable2DState { position += it; it }
            InterceptPlatformTextInput(interceptor) {
                Box(Modifier.size(viewport).clipToBounds().then(
                    if (native) Modifier.scrollable2D(state) else Modifier.then(Element(state, TouchAction.PanX)))) {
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
        compose.onNodeWithTag("input").assertIsFocused()
        compose.runOnIdle {
            assertSame(originalRequest, request)
            assertEquals(1, requestCount)
            assertEquals("仮ative", input.text.toString())
            assertEquals(TextRange(1), input.selection)
            assertEquals("仮", connection.getTextBeforeCursor(100, 0).toString())
            assertEquals("Native 2D baseline does not add one-axis relocation", Offset.Zero, position)
            assertTrue(connection.commitText("確", 1))
        }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("確ative", input.text.toString()) }
    }
    @Test fun original2DInputCompositionSurvivesNativeReflowWithoutExtraRelocation() = originalInput(true)
    @Test fun routed2DInputCompositionSurvivesReflowWithoutAuxiliaryRelocation() = originalInput(false)
}
