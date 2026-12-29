package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.gestures.Orientation
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.PointerId
import androidx.compose.ui.input.pointer.PointerType
import kotlin.math.abs

internal fun PointerEvent.twIsDirectTouch(): Boolean {
    val indirect =
        type == PointerEventType.Scroll ||
            type == PointerEventType.PanStart ||
            type == PointerEventType.PanMove ||
            type == PointerEventType.PanEnd
    return !indirect &&
        changes.any {
            it.type == PointerType.Touch ||
                it.type == PointerType.Stylus ||
                it.type == PointerType.Eraser
        }
}

/** Shared admission snapshot; original events and native gesture recognition stay unchanged. */
internal class TWTouchGesture {
    var action: TW.TouchAction? = null
        private set

    var allowed = false
        private set

    private var policiesOpen = false
    private var viewportAxis: Orientation? = null
    private var initialAxis: Orientation? = null
    private var primary: PointerId? = null
    private var movement = Offset.Zero
    private var slop = 0f

    fun prepare(
        event: PointerEvent,
        pass: PointerEventPass,
        action: TW.TouchAction,
        viewportAxis: Orientation?,
        slop: Float,
    ) {
        if (
            pass != PointerEventPass.Initial ||
                this.action != null ||
                event.changes.none { it.pressed }
        )
            return
        this.action = action
        this.viewportAxis = viewportAxis
        policiesOpen = true
        configure(action)
        primary = event.changes.first { it.pressed }.id
        movement = Offset.Zero
        this.slop = slop
    }

    private fun configure(action: TW.TouchAction) {
        allowed =
            when (viewportAxis) {
                Orientation.Horizontal -> action.horizontal
                Orientation.Vertical -> action.vertical
                null -> action.horizontal || action.vertical
            }
        initialAxis =
            when (action) {
                TW.TouchAction.PanX,
                TW.TouchAction.PanLeft,
                TW.TouchAction.PanRight -> Orientation.Horizontal
                TW.TouchAction.PanY,
                TW.TouchAction.PanUp,
                TW.TouchAction.PanDown -> Orientation.Vertical
                else -> null
            }
    }

    fun restrict(action: TW.TouchAction) {
        if (!policiesOpen) return
        val effective = this.action?.intersectPan(action) ?: return
        this.action = effective
        configure(effective)
    }

    fun sealPolicies(pass: PointerEventPass) {
        if (pass == PointerEventPass.Main) policiesOpen = false
    }

    /** Returns true only when the owning native handler's pending recognition must be cancelled. */
    fun rejectsInitialDirection(event: PointerEvent, pass: PointerEventPass): Boolean {
        if (pass != PointerEventPass.Initial || !allowed || initialAxis == null) return false
        event.changes
            .firstOrNull { it.id == primary }
            ?.let { change ->
                if (!change.pressed && change.previousPressed) {
                    primary = event.changes.firstOrNull { it.pressed }?.id
                } else {
                    movement += change.position - change.previousPosition
                }
            }
        val distance = movement.getDistance()
        if (distance <= 0f || distance < slop) return false
        val horizontal = abs(movement.x) > abs(movement.y)
        // CSS pan directions name scrolling; physical contact motion has the opposite sign.
        val directionAllowed =
            when (action) {
                TW.TouchAction.PanLeft -> movement.x > 0f
                TW.TouchAction.PanRight -> movement.x < 0f
                TW.TouchAction.PanUp -> movement.y > 0f
                TW.TouchAction.PanDown -> movement.y < 0f
                else -> true
            }
        if (horizontal == (initialAxis == Orientation.Horizontal) && directionAllowed) {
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
        policiesOpen = false
        viewportAxis = null
        allowed = false
        initialAxis = null
        primary = null
        movement = Offset.Zero
    }
}
