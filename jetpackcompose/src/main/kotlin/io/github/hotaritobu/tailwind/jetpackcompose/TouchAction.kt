package io.github.hotaritobu.tailwind.jetpackcompose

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
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.unit.IntSize

/**
 * Native vertical scrolling with a gesture-start direct-touch policy; does not affect ancestors.
 */
public fun Modifier.verticalScroll(
    state: ScrollState,
    touchAction: TW.TouchAction,
    enabled: Boolean = true,
    flingBehavior: FlingBehavior? = null,
    reverseScrolling: Boolean = false,
): Modifier =
    nativeTouchScroll(
        state,
        touchAction,
        Orientation.Vertical,
        enabled,
        flingBehavior,
        reverseScrolling,
    )

/**
 * Native horizontal scrolling with a gesture-start direct-touch policy; does not affect ancestors.
 */
public fun Modifier.horizontalScroll(
    state: ScrollState,
    touchAction: TW.TouchAction,
    enabled: Boolean = true,
    flingBehavior: FlingBehavior? = null,
    reverseScrolling: Boolean = false,
): Modifier =
    nativeTouchScroll(
        state,
        touchAction,
        Orientation.Horizontal,
        enabled,
        flingBehavior,
        reverseScrolling,
    )

// Stays composed: requires Compose Foundation's @Composable rememberOverscrollEffect() factory.
private fun Modifier.nativeTouchScroll(
    state: ScrollState,
    action: TW.TouchAction,
    orientation: Orientation,
    enabled: Boolean,
    flingBehavior: FlingBehavior?,
    reverseScrolling: Boolean,
): Modifier = composed {
    val effect = rememberOverscrollEffect()
    val direction =
        ScrollableDefaults.reverseDirection(
            LocalLayoutDirection.current,
            orientation,
            reverseScrolling,
        )
    val source = checkNotNull(state.interactionSource as? MutableInteractionSource)
    val input =
        Modifier.scrollable(state, orientation, effect, enabled, direction, flingBehavior, source)
            .foldIn<Modifier>(Modifier) { chain, element ->
                check(element is ModifierNodeElement<*>)
                chain.then(TWTouchScrollElement(element, action, orientation))
            }
    val layout =
        if (orientation == Orientation.Vertical) {
            Modifier.verticalScroll(
                state,
                overscrollEffect = null,
                enabled = false,
                reverseScrolling = reverseScrolling,
            )
        } else {
            Modifier.horizontalScroll(
                state,
                overscrollEffect = null,
                enabled = false,
                reverseScrolling = reverseScrolling,
            )
        }
    this.then(if (effect == null) Modifier else Modifier.overscroll(effect))
        .then(input)
        .then(layout)
}

private data class TWTouchScrollElement(
    val native: ModifierNodeElement<*>,
    val action: TW.TouchAction,
    val orientation: Orientation,
) : ModifierNodeElement<TWTouchScrollNode>() {
    override fun create() = TWTouchScrollNode(native, action, orientation)

    override fun update(node: TWTouchScrollNode) {
        node.update(native, action, orientation)
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "touchAction"
        properties["action"] = action
    }
}

private class TWTouchScrollNode(
    private var element: ModifierNodeElement<*>,
    private var action: TW.TouchAction,
    private var orientation: Orientation,
) : DelegatingNode(), PointerInputModifierNode, CompositionLocalConsumerModifierNode, TWTouchOwner {
    private var native = delegate(element.create())
    private var pointer = native as? PointerInputModifierNode
    private val gesture = TWTouchGesture()

    fun update(element: ModifierNodeElement<*>, action: TW.TouchAction, orientation: Orientation) {
        if (this.element != element) {
            if (this.element.javaClass == element.javaClass) {
                @Suppress("UNCHECKED_CAST")
                (element as ModifierNodeElement<Modifier.Node>).update(native)
                this.element = element
            } else {
                undelegate(native)
                this.element = element
                native = delegate(element.create())
                pointer = native as? PointerInputModifierNode
            }
        }
        this.action = action
        this.orientation = orientation
    }

    override fun restrictTouchStart(action: TW.TouchAction) {
        gesture.restrict(action)
    }

    override fun onPointerEvent(
        pointerEvent: PointerEvent,
        pass: PointerEventPass,
        bounds: IntSize,
    ) {
        val target = pointer ?: return
        if (!pointerEvent.twIsDirectTouch()) {
            target.onPointerEvent(pointerEvent, pass, bounds)
            return
        }
        gesture.prepare(
            pointerEvent,
            pass,
            action,
            orientation,
            currentValueOf(LocalViewConfiguration).touchSlop,
        )
        gesture.sealPolicies(pass)
        if (gesture.rejectsInitialDirection(pointerEvent, pass)) target.onCancelPointerInput()
        if (gesture.allowed) target.onPointerEvent(pointerEvent, pass, bounds)
        gesture.finish(pointerEvent, pass)
    }

    override fun onCancelPointerInput() {
        gesture.reset()
        pointer?.onCancelPointerInput()
    }
}
