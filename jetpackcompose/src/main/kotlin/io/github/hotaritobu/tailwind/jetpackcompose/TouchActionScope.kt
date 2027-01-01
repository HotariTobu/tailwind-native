package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.findNearestAncestor
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.unit.IntSize

/**
 * Restricts direct-touch starts on this content within an enclosing touch-aware viewport. Stock
 * Foundation viewports do not consume this metadata. Child gestures remain native.
 */
public fun Modifier.touchAction(action: TW.TouchAction): Modifier =
    then(TWTouchPolicyElement(action))

internal object TWTouchOwnerKey

internal interface TWTouchOwner : TraversableNode {
    override val traverseKey: Any
        get() = TWTouchOwnerKey

    fun restrictTouchStart(action: TW.TouchAction)
}

private data class TWTouchPolicyElement(val action: TW.TouchAction) :
    ModifierNodeElement<TWTouchPolicyNode>() {
    override fun create() = TWTouchPolicyNode(action)

    override fun update(node: TWTouchPolicyNode) {
        node.action = action
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "touchAction"
        properties["action"] = action
    }
}

private class TWTouchPolicyNode(var action: TW.TouchAction) :
    Modifier.Node(), PointerInputModifierNode {
    override fun onPointerEvent(
        pointerEvent: PointerEvent,
        pass: PointerEventPass,
        bounds: IntSize,
    ) {
        if (
            pass == PointerEventPass.Initial &&
                pointerEvent.twIsDirectTouch() &&
                pointerEvent.changes.any { it.pressed && !it.previousPressed }
        ) {
            (findNearestAncestor(TWTouchOwnerKey) as? TWTouchOwner)?.restrictTouchStart(action)
        }
    }

    override fun onCancelPointerInput() = Unit
}

internal val TW.TouchAction.panDirections: Int
    get() =
        when (this) {
            TW.TouchAction.None,
            TW.TouchAction.PinchZoom -> 0
            TW.TouchAction.PanLeft -> 1
            TW.TouchAction.PanRight -> 2
            TW.TouchAction.PanUp -> 4
            TW.TouchAction.PanDown -> 8
            TW.TouchAction.PanX -> 3
            TW.TouchAction.PanY -> 12
            else -> 15
        }

internal fun TW.TouchAction.intersectPan(other: TW.TouchAction): TW.TouchAction =
    when (panDirections and other.panDirections) {
        0 -> TW.TouchAction.None
        1 -> TW.TouchAction.PanLeft
        2 -> TW.TouchAction.PanRight
        3 -> TW.TouchAction.PanX
        4 -> TW.TouchAction.PanUp
        8 -> TW.TouchAction.PanDown
        12 -> TW.TouchAction.PanY
        else -> this
    }
