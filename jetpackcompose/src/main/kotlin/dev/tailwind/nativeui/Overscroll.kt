package dev.tailwind.nativeui

import androidx.compose.foundation.OverscrollEffect
import androidx.compose.foundation.rememberOverscrollEffect
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.unit.Velocity

/** Scroll chaining and edge feedback for a standard native scrolling container. */
enum class OverscrollBehavior { Auto, Contain, None }

/** Pass [modifier] and [effect] to the same native scroll container.
 * Add [modifier] before verticalScroll/horizontalScroll, or pass it as a LazyColumn modifier. */
class Overscroll internal constructor(val modifier: Modifier, val effect: OverscrollEffect?)

/** Uses the current native overscroll factory without replacing the scrolling component. */
@Composable
fun TW.overscroll(behavior: OverscrollBehavior, active: Boolean = true): Overscroll {
    val effective = if (active) behavior else OverscrollBehavior.Auto
    val current = rememberUpdatedState(effective)
    val boundary = remember { TWScrollBoundary { current.value } }
    val native = rememberOverscrollEffect()
    val contained = remember(native, boundary) { native?.let { TWContainedOverscroll(it, boundary) } }
    val events = when (effective) {
        OverscrollBehavior.Auto -> native
        OverscrollBehavior.Contain -> contained
        OverscrollBehavior.None -> null
    }
    return remember(events, boundary) {
        Overscroll(Modifier.nestedScroll(boundary), events)
    }
}

@Composable fun TW.overscrollAuto(active: Boolean = true): Overscroll = overscroll(OverscrollBehavior.Auto, active)
@Composable fun TW.overscrollContain(active: Boolean = true): Overscroll = overscroll(OverscrollBehavior.Contain, active)
@Composable fun TW.overscrollNone(active: Boolean = true): Overscroll = overscroll(OverscrollBehavior.None, active)

private class TWScrollBoundary(val behavior: () -> OverscrollBehavior) : NestedScrollConnection {
    class Scroll { var blocked = Offset.Zero }
    class Fling { var blocked = Velocity.Zero }
    var scroll: Scroll? = null
    var fling: Fling? = null

    override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
        if (behavior() == OverscrollBehavior.Auto) return Offset.Zero
        scroll?.let { it.blocked += available }
        return available
    }

    override suspend fun onPostFling(consumed: Velocity, available: Velocity): Velocity {
        if (behavior() == OverscrollBehavior.Auto) return Velocity.Zero
        fling?.let { it.blocked += available }
        return available
    }
}

/** Keep boundary discards out of the native effect's content-consumption accounting. */
private class TWContainedOverscroll(
    private val native: OverscrollEffect,
    private val boundary: TWScrollBoundary,
) : OverscrollEffect {
    override val node: DelegatableNode get() = native.node
    override val isInProgress: Boolean get() = native.isInProgress

    override fun applyToScroll(delta: Offset, source: NestedScrollSource, performScroll: (Offset) -> Offset): Offset {
        val previous = boundary.scroll
        val frame = TWScrollBoundary.Scroll()
        boundary.scroll = frame
        try {
            val consumed = native.applyToScroll(delta, source) { performScroll(it) - frame.blocked }
            return Offset(if (frame.blocked.x != 0f) delta.x else consumed.x,
                if (frame.blocked.y != 0f) delta.y else consumed.y)
        } finally { boundary.scroll = previous }
    }

    override suspend fun applyToFling(velocity: Velocity, performFling: suspend (Velocity) -> Velocity) {
        val previous = boundary.fling
        val frame = TWScrollBoundary.Fling()
        boundary.fling = frame
        try {
            native.applyToFling(velocity) { performFling(it) - frame.blocked }
        } finally { boundary.fling = previous }
    }
}
