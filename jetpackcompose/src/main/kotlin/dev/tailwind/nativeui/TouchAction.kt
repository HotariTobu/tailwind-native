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
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.unit.IntSize

/** Default direct-touch panning of an explicitly supplied native single-axis viewport.
 * Custom child gestures, text selection, mouse/trackpad input, keyboard and accessibility
 * retain their native handlers. Directional values constrain only the initial physical
 * scroll direction, independently of layout direction; an admitted gesture may reverse.
 * These viewports do not provide default pinch or double-tap zoom.
 */
enum class TouchAction(internal val horizontal: Boolean, internal val vertical: Boolean) {
    Auto(true, true), None(false, false), PanX(true, false), PanY(false, true),
    PanLeft(true, false), PanRight(true, false), PanUp(false, true), PanDown(false, true),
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
            chain.then(TWTouchScrollElement(element, action, orientation))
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
    val action: TouchAction,
    val orientation: Orientation,
) : ModifierNodeElement<TWTouchScrollNode>() {
    override fun create() = TWTouchScrollNode(native, action, orientation)
    override fun update(node: TWTouchScrollNode) { node.update(native, action, orientation) }
    override fun InspectorInfo.inspectableProperties() { name = "touchAction"; properties["action"] = action }
}

private class TWTouchScrollNode(element: ModifierNodeElement<*>, private var action: TouchAction,
    private var orientation: Orientation) : DelegatingNode(), PointerInputModifierNode, CompositionLocalConsumerModifierNode, TWTouchOwner {
    private val native = delegate(element.create())
    private val pointer = native as PointerInputModifierNode
    private val gesture = TWTouchGesture()

    @Suppress("UNCHECKED_CAST")
    fun update(element: ModifierNodeElement<*>, action: TouchAction, orientation: Orientation) {
        // The element and node come from the same public scrollable factory on every update.
        (element as ModifierNodeElement<Modifier.Node>).update(native)
        this.action = action
        this.orientation = orientation
    }

    override fun restrictTouchStart(action: TouchAction) { gesture.restrict(action) }

    override fun onPointerEvent(pointerEvent: PointerEvent, pass: PointerEventPass, bounds: IntSize) {
        if (!pointerEvent.twIsDirectTouch()) {
            pointer.onPointerEvent(pointerEvent, pass, bounds)
            return
        }
        gesture.prepare(pointerEvent, pass, action, orientation, currentValueOf(LocalViewConfiguration).touchSlop)
        gesture.sealPolicies(pass)
        if (gesture.rejectsInitialDirection(pointerEvent, pass)) pointer.onCancelPointerInput()
        if (gesture.allowed) pointer.onPointerEvent(pointerEvent, pass, bounds)
        gesture.finish(pointerEvent, pass)
    }

    override fun onCancelPointerInput() {
        gesture.reset()
        pointer.onCancelPointerInput()
    }
}
