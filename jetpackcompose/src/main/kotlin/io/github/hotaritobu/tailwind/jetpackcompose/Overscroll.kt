package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.LocalOverscrollFactory
import androidx.compose.foundation.OverscrollEffect
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.unit.Velocity
import kotlin.coroutines.AbstractCoroutineContextElement
import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.coroutineContext
import kotlinx.coroutines.withContext

/**
 * Pass [modifier] and [effect] to the same native scroll container. Add [modifier] before
 * verticalScroll, horizontalScroll or scrollable2D, or pass it as a LazyColumn modifier.
 */
@Stable
public class TWOverscroll
internal constructor(public val modifier: Modifier, public val effect: OverscrollEffect?)

/** Uses the current native overscroll factory without replacing the scrolling component. */
@Composable
public fun TW.overscroll(behavior: TW.OverscrollBehavior, active: Boolean = true): TWOverscroll =
    overscroll(behavior, behavior, active)

/** Configure horizontal and vertical boundary chaining and native feedback independently. */
@Composable
public fun TW.overscroll(
    horizontal: TW.OverscrollBehavior,
    vertical: TW.OverscrollBehavior,
    active: Boolean = true,
): TWOverscroll {
    val effective = if (active) TWScrollAxes(horizontal, vertical) else TWScrollAxes.Auto
    val current = rememberUpdatedState(effective)
    val boundary = remember { TWScrollBoundary { current.value } }
    val factory = LocalOverscrollFactory.current
    val native =
        remember(factory, effective.horizontalFeedback, effective.verticalFeedback) {
            // A newly forbidden edge must drop any stretch retained by the previous effect.
            if (effective.horizontalFeedback || effective.verticalFeedback)
                factory?.createOverscrollEffect()
            else null
        }
    val controlled = remember(native, boundary) { native?.let { TWAxisOverscroll(it, boundary) } }
    val events = if (effective == TWScrollAxes.Auto) native else controlled
    return remember(events, boundary) { TWOverscroll(Modifier.nestedScroll(boundary), events) }
}

@Composable
public fun TW.overscrollX(behavior: TW.OverscrollBehavior, active: Boolean = true): TWOverscroll =
    overscroll(behavior, TW.OverscrollBehavior.Auto, active)

@Composable
public fun TW.overscrollY(behavior: TW.OverscrollBehavior, active: Boolean = true): TWOverscroll =
    overscroll(TW.OverscrollBehavior.Auto, behavior, active)

@Composable
public fun TW.overscrollAuto(active: Boolean = true): TWOverscroll =
    overscroll(TW.OverscrollBehavior.Auto, active)

@Composable
public fun TW.overscrollContain(active: Boolean = true): TWOverscroll =
    overscroll(TW.OverscrollBehavior.Contain, active)

@Composable
public fun TW.overscrollNone(active: Boolean = true): TWOverscroll =
    overscroll(TW.OverscrollBehavior.None, active)

private data class TWScrollAxes(
    val horizontal: TW.OverscrollBehavior,
    val vertical: TW.OverscrollBehavior,
) {
    val horizontalFeedback
        get() = horizontal != TW.OverscrollBehavior.None

    val verticalFeedback
        get() = vertical != TW.OverscrollBehavior.None

    fun feedback(value: Offset) =
        Offset(if (horizontalFeedback) value.x else 0f, if (verticalFeedback) value.y else 0f)

    fun feedback(value: Velocity) =
        Velocity(if (horizontalFeedback) value.x else 0f, if (verticalFeedback) value.y else 0f)

    fun blocked(value: Offset) =
        Offset(
            if (horizontal == TW.OverscrollBehavior.Auto) 0f else value.x,
            if (vertical == TW.OverscrollBehavior.Auto) 0f else value.y,
        )

    fun blocked(value: Velocity) =
        Velocity(
            if (horizontal == TW.OverscrollBehavior.Auto) 0f else value.x,
            if (vertical == TW.OverscrollBehavior.Auto) 0f else value.y,
        )

    companion object {
        val Auto = TWScrollAxes(TW.OverscrollBehavior.Auto, TW.OverscrollBehavior.Auto)
    }
}

private class TWScrollBoundary(val axes: () -> TWScrollAxes) : NestedScrollConnection {
    class Scroll {
        var blocked = Offset.Zero
    }

    class Fling(val boundary: TWScrollBoundary, val previous: Fling?) :
        AbstractCoroutineContextElement(Key) {
        var blocked = Velocity.Zero

        companion object Key : CoroutineContext.Key<Fling>
    }

    var scroll: Scroll? = null

    override fun onPostScroll(
        consumed: Offset,
        available: Offset,
        source: NestedScrollSource,
    ): Offset {
        val blocked = axes().blocked(available)
        scroll?.let { it.blocked += blocked }
        return blocked
    }

    override suspend fun onPostFling(consumed: Velocity, available: Velocity): Velocity {
        val blocked = axes().blocked(available)
        generateSequence(coroutineContext[Fling]) { it.previous }
            .firstOrNull { it.boundary === this }
            ?.let { it.blocked += blocked }
        return blocked
    }
}

/** Keep discarded boundary input out of the native effect's content-consumption accounting. */
private class TWAxisOverscroll(
    private val native: OverscrollEffect,
    private val boundary: TWScrollBoundary,
) : OverscrollEffect {
    override val node: DelegatableNode
        get() = native.node

    override val isInProgress: Boolean
        get() = native.isInProgress

    override fun applyToScroll(
        delta: Offset,
        source: NestedScrollSource,
        performScroll: (Offset) -> Offset,
    ): Offset {
        val axes = boundary.axes()
        val feedback = axes.feedback(delta)
        val direct = delta - feedback
        val previous = boundary.scroll
        val frame = TWScrollBoundary.Scroll()
        boundary.scroll = frame
        try {
            var content = Offset.Zero
            val consumed =
                native.applyToScroll(feedback, source) {
                    content = performScroll(axes.feedback(it) + direct)
                    axes.feedback(content - frame.blocked)
                }
            return Offset(
                if (!axes.horizontalFeedback) content.x
                else if (frame.blocked.x != 0f) delta.x else consumed.x,
                if (!axes.verticalFeedback) content.y
                else if (frame.blocked.y != 0f) delta.y else consumed.y,
            )
        } finally {
            boundary.scroll = previous
        }
    }

    override suspend fun applyToFling(
        velocity: Velocity,
        performFling: suspend (Velocity) -> Velocity,
    ) {
        val axes = boundary.axes()
        val feedback = axes.feedback(velocity)
        val direct = velocity - feedback
        native.applyToFling(feedback) {
            val frame = TWScrollBoundary.Fling(boundary, coroutineContext[TWScrollBoundary.Fling])
            val consumed = withContext(frame) { performFling(axes.feedback(it) + direct) }
            axes.feedback(consumed - frame.blocked)
        }
    }
}
