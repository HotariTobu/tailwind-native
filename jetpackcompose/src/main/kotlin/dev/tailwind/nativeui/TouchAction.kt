package dev.tailwind.nativeui

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.ScrollableDefaults
import androidx.compose.foundation.gestures.scrollable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.overscroll
import androidx.compose.foundation.rememberOverscrollEffect
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.IntSize

/** Default direct-touch panning of an explicitly supplied native single-axis viewport.
 * Custom child gestures, text selection, mouse/trackpad input, keyboard and accessibility
 * retain their native handlers. These viewports do not provide default pinch or double-tap zoom.
 */
enum class TouchAction(internal val horizontal: Boolean, internal val vertical: Boolean) {
    Auto(true, true), None(false, false), PanX(true, false), PanY(false, true),
    PanXY(true, true), PinchZoom(false, false), Manipulation(true, true)
}

/** Native vertical scrolling with a gesture-start direct-touch policy; does not affect ancestors. */
fun Modifier.verticalScroll(
    state: ScrollState,
    touchAction: TouchAction,
    enabled: Boolean = true,
    flingBehavior: FlingBehavior? = null,
    reverseScrolling: Boolean = false,
): Modifier = nativeTouchScroll(state, touchAction, Orientation.Vertical, enabled, flingBehavior, reverseScrolling)

/** Native horizontal scrolling with a gesture-start direct-touch policy; does not affect ancestors. */
fun Modifier.horizontalScroll(
    state: ScrollState,
    touchAction: TouchAction,
    enabled: Boolean = true,
    flingBehavior: FlingBehavior? = null,
    reverseScrolling: Boolean = false,
): Modifier = nativeTouchScroll(state, touchAction, Orientation.Horizontal, enabled, flingBehavior, reverseScrolling)

private fun Modifier.nativeTouchScroll(
    state: ScrollState,
    action: TouchAction,
    orientation: Orientation,
    enabled: Boolean,
    flingBehavior: FlingBehavior?,
    reverseScrolling: Boolean,
): Modifier = composed {
    val effect = rememberOverscrollEffect()
    val direction = ScrollableDefaults.reverseDirection(LocalLayoutDirection.current, orientation, reverseScrolling)
    val source = checkNotNull(state.interactionSource as? MutableInteractionSource)
    val input = Modifier.scrollable(state, orientation, effect, enabled, direction, flingBehavior, source)
        .foldIn<Modifier>(Modifier) { chain, element ->
            check(element is ModifierNodeElement<*>)
            chain.then(TWTouchScrollElement(element, if (orientation == Orientation.Horizontal) action.horizontal else action.vertical))
        }
    val layout = if (orientation == Orientation.Vertical) {
        Modifier.verticalScroll(state, overscrollEffect = null, enabled = false, reverseScrolling = reverseScrolling)
    } else {
        Modifier.horizontalScroll(state, overscrollEffect = null, enabled = false, reverseScrolling = reverseScrolling)
    }
    this.then(if (effect == null) Modifier else Modifier.overscroll(effect)).then(input).then(layout)
}

private data class TWTouchScrollElement(
    val native: ModifierNodeElement<*>,
    val touchAllowed: Boolean,
) : ModifierNodeElement<TWTouchScrollNode>() {
    override fun create() = TWTouchScrollNode(native, touchAllowed)
    override fun update(node: TWTouchScrollNode) { node.update(native, touchAllowed) }
    override fun InspectorInfo.inspectableProperties() { name = "touchAction"; properties["panAllowed"] = touchAllowed }
}

private class TWTouchScrollNode(element: ModifierNodeElement<*>, var touchAllowed: Boolean) :
    DelegatingNode(), PointerInputModifierNode {
    private val native = delegate(element.create())
    private val pointer = native as PointerInputModifierNode
    private var gestureAllowed: Boolean? = null

    @Suppress("UNCHECKED_CAST")
    fun update(element: ModifierNodeElement<*>, touchAllowed: Boolean) {
        // The element and node come from the same public scrollable factory on every update.
        (element as ModifierNodeElement<Modifier.Node>).update(native)
        this.touchAllowed = touchAllowed
    }

    override fun onPointerEvent(pointerEvent: PointerEvent, pass: PointerEventPass, bounds: IntSize) {
        val indirect = pointerEvent.type == PointerEventType.Scroll || pointerEvent.type == PointerEventType.PanStart ||
            pointerEvent.type == PointerEventType.PanMove || pointerEvent.type == PointerEventType.PanEnd
        val direct = !indirect && pointerEvent.changes.any {
            it.type == PointerType.Touch || it.type == PointerType.Stylus || it.type == PointerType.Eraser
        }
        if (direct && pass == PointerEventPass.Initial && gestureAllowed == null && pointerEvent.changes.any { it.pressed }) {
            gestureAllowed = touchAllowed
        }
        if (!direct || gestureAllowed == true) pointer.onPointerEvent(pointerEvent, pass, bounds)
        if (direct && pass == PointerEventPass.Final && pointerEvent.changes.none { it.pressed }) gestureAllowed = null
    }

    override fun onCancelPointerInput() {
        gestureAllowed = null
        pointer.onCancelPointerInput()
    }
}
