package dev.tailwind.nativeui

import androidx.compose.foundation.gestures.Orientation
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.PointerId
import androidx.compose.ui.input.pointer.PointerType
import kotlin.math.abs

internal fun PointerEvent.twIsDirectTouch(): Boolean {
    val indirect = type == PointerEventType.Scroll || type == PointerEventType.PanStart ||
        type == PointerEventType.PanMove || type == PointerEventType.PanEnd
    return !indirect && changes.any { it.type == PointerType.Touch || it.type == PointerType.Stylus || it.type == PointerType.Eraser }
}

/** Shared admission snapshot; original events and native gesture recognition stay unchanged. */
internal class TWTouchGesture {
    var action: TouchAction? = null
        private set
    var allowed = false
        private set
    private var initialAxis: Orientation? = null
    private var primary: PointerId? = null
    private var movement = Offset.Zero
    private var slop = 0f

    fun prepare(event: PointerEvent, pass: PointerEventPass, action: TouchAction, viewportAxis: Orientation?, slop: Float) {
        if (pass != PointerEventPass.Initial || this.action != null || event.changes.none { it.pressed }) return
        this.action = action
        allowed = when (viewportAxis) {
            Orientation.Horizontal -> action.horizontal
            Orientation.Vertical -> action.vertical
            null -> action.horizontal || action.vertical
        }
        initialAxis = when (action) {
            TouchAction.PanX -> Orientation.Horizontal
            TouchAction.PanY -> Orientation.Vertical
            else -> null
        }
        primary = event.changes.first { it.pressed }.id
        movement = Offset.Zero
        this.slop = slop
    }

    /** Returns true only when the owning native handler's pending recognition must be cancelled. */
    fun rejectsInitialDirection(event: PointerEvent, pass: PointerEventPass): Boolean {
        if (pass != PointerEventPass.Initial || !allowed || initialAxis == null) return false
        event.changes.firstOrNull { it.id == primary }?.let { change ->
            if (!change.pressed && change.previousPressed) {
                primary = event.changes.firstOrNull { it.pressed }?.id
            } else {
                movement += change.position - change.previousPosition
            }
        }
        val distance = movement.getDistance()
        if (distance <= 0f || distance < slop) return false
        val horizontal = abs(movement.x) > abs(movement.y)
        if (horizontal == (initialAxis == Orientation.Horizontal)) {
            initialAxis = null
            return false
        }
        allowed = false
        return true
    }

    fun finish(event: PointerEvent, pass: PointerEventPass) {
        if (pass == PointerEventPass.Final && event.changes.none { it.pressed }) reset()
    }
    fun reset() {
        action = null
        allowed = false
        initialAxis = null
        primary = null
        movement = Offset.Zero
    }
}
