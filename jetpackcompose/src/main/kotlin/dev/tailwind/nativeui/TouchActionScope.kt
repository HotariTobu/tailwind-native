package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.findNearestAncestor
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.unit.IntSize

/** Restricts direct-touch starts on this content within an enclosing touch-aware viewport.
 * Stock Foundation viewports do not consume this metadata. Child gestures remain native. */
fun Modifier.touchAction(action: TouchAction): Modifier = then(TWTouchPolicyElement(action))

internal object TWTouchOwnerKey
internal interface TWTouchOwner : TraversableNode {
    override val traverseKey: Any get() = TWTouchOwnerKey
    fun restrictTouchStart(action: TouchAction)
}

private data class TWTouchPolicyElement(val action: TouchAction) : ModifierNodeElement<TWTouchPolicyNode>() {
    override fun create() = TWTouchPolicyNode(action)
    override fun update(node: TWTouchPolicyNode) { node.action = action }
    override fun InspectorInfo.inspectableProperties() { name = "touchAction"; properties["action"] = action }
}
private class TWTouchPolicyNode(var action: TouchAction) : Modifier.Node(), PointerInputModifierNode {
    override fun onPointerEvent(pointerEvent: PointerEvent, pass: PointerEventPass, bounds: IntSize) {
        if (pass == PointerEventPass.Initial && pointerEvent.twIsDirectTouch() &&
            pointerEvent.changes.any { it.pressed && !it.previousPressed }) {
            (findNearestAncestor(TWTouchOwnerKey) as? TWTouchOwner)?.restrictTouchStart(action)
        }
    }
    override fun onCancelPointerInput() = Unit
}

internal val TouchAction.panDirections: Int get() = when (this) {
    TouchAction.None, TouchAction.PinchZoom -> 0
    TouchAction.PanLeft -> 1
    TouchAction.PanRight -> 2
    TouchAction.PanUp -> 4
    TouchAction.PanDown -> 8
    TouchAction.PanX -> 3
    TouchAction.PanY -> 12
    else -> 15
}
internal fun TouchAction.intersectPan(other: TouchAction): TouchAction = when (panDirections and other.panDirections) {
    0 -> TouchAction.None
    1 -> TouchAction.PanLeft
    2 -> TouchAction.PanRight
    3 -> TouchAction.PanX
    4 -> TouchAction.PanUp
    8 -> TouchAction.PanDown
    12 -> TouchAction.PanY
    else -> this
}
