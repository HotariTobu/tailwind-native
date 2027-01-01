package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.MutatePriority
import androidx.compose.foundation.OverscrollEffect
import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.ScrollScope
import androidx.compose.foundation.gestures.Scrollable2DState
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.gestures.scrollable
import androidx.compose.foundation.gestures.scrollable2D
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.input.indirect.IndirectPointerEvent
import androidx.compose.ui.input.indirect.IndirectPointerInputModifierNode
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyInputModifierNode
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.MeasuredSizeAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.node.SemanticsModifierNode
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.relocation.BringIntoViewModifierNode
import androidx.compose.ui.relocation.bringIntoView
import androidx.compose.ui.semantics.SemanticsPropertyReceiver
import androidx.compose.ui.unit.IntSize
import kotlin.math.abs
import kotlin.math.sign
import kotlinx.coroutines.CancellationException

/**
 * Native two-axis input with a gesture-start touch policy. Layout and overscroll rendering follow
 * the standard [scrollable2D] contract.
 */
public fun Modifier.scrollable2D(
    state: Scrollable2DState,
    touchAction: TW.TouchAction,
    enabled: Boolean = true,
    overscrollEffect: OverscrollEffect? = null,
    flingBehavior: FlingBehavior? = null,
    interactionSource: MutableInteractionSource? = null,
): Modifier =
    then(
        TWTouch2DElement(
            state,
            touchAction,
            enabled,
            overscrollEffect,
            flingBehavior,
            interactionSource,
        ),
    )

private data class TWTouch2DElement(
    val state: Scrollable2DState,
    val action: TW.TouchAction,
    val enabled: Boolean,
    val overscroll: OverscrollEffect?,
    val fling: FlingBehavior?,
    val interactions: MutableInteractionSource?,
) : ModifierNodeElement<TWTouch2DNode>() {
    override fun create() = TWTouch2DNode(state, action, enabled, overscroll, fling, interactions)

    override fun update(node: TWTouch2DNode) {
        node.update(state, action, enabled, overscroll, fling, interactions)
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "touchAction2D"
        properties["action"] = action
    }
}

private class TWAxisScrollState(val native: Scrollable2DState, val horizontal: Boolean) :
    ScrollableState {
    private fun vector(value: Float) = if (horizontal) Offset(value, 0f) else Offset(0f, value)

    private fun component(value: Offset) = if (horizontal) value.x else value.y

    override val isScrollInProgress
        get() = native.isScrollInProgress

    override val canScrollForward
        get() = native.canScroll(vector(1f))

    override val canScrollBackward
        get() = native.canScroll(vector(-1f))

    override fun dispatchRawDelta(delta: Float) = component(native.dispatchRawDelta(vector(delta)))

    override suspend fun scroll(
        scrollPriority: MutatePriority,
        block: suspend ScrollScope.() -> Unit,
    ) {
        native.scroll(scrollPriority) {
            val scope = this
            block(
                object : ScrollScope {
                    override fun scrollBy(pixels: Float) = component(scope.scrollBy(vector(pixels)))
                },
            )
        }
    }
}

/** Native 2D FlingBehavior uses magnitude inputs, consumed distances and residual velocities. */
private class TWAxis2DFling(private val native: FlingBehavior) : FlingBehavior {
    override suspend fun ScrollScope.performFling(initialVelocity: Float): Float {
        val axis = this
        val direction = sign(initialVelocity)
        val magnitude =
            object : ScrollScope {
                override fun scrollBy(pixels: Float) = abs(axis.scrollBy(abs(pixels) * direction))
            }
        return with(native) { abs(magnitude.performFling(abs(initialVelocity))) * direction }
    }
}

@OptIn(ExperimentalComposeUiApi::class)
internal class TWTouch2DNode(
    private var state: Scrollable2DState,
    private var action: TW.TouchAction,
    enabled: Boolean,
    overscroll: OverscrollEffect?,
    private var fling: FlingBehavior?,
    interactions: MutableInteractionSource?,
) :
    DelegatingNode(),
    PointerInputModifierNode,
    CompositionLocalConsumerModifierNode,
    SemanticsModifierNode,
    KeyInputModifierNode,
    BringIntoViewModifierNode,
    MeasuredSizeAwareModifierNode,
    IndirectPointerInputModifierNode,
    TWTouchOwner {
    private inner class NativeDelegate(modifier: Modifier) {
        private var element: ModifierNodeElement<*>
        var node: Modifier.Node
            private set

        init {
            var found: ModifierNodeElement<*>? = null
            modifier.foldIn(Unit) { _, item ->
                check(found == null && item is ModifierNodeElement<*>)
                found = item
            }
            val initial = found ?: error("Empty native scrolling modifier")
            element = initial
            node = delegate(initial.create())
        }

        fun update(modifier: Modifier) {
            var found: ModifierNodeElement<*>? = null
            modifier.foldIn(Unit) { _, item ->
                check(found == null && item is ModifierNodeElement<*>)
                found = item
            }
            val next = found ?: error("Empty native scrolling modifier")
            if (next != element) {
                if (next.javaClass == element.javaClass) {
                    @Suppress("UNCHECKED_CAST")
                    (next as ModifierNodeElement<Modifier.Node>).update(node)
                    element = next
                } else {
                    undelegate(node)
                    element = next
                    node = delegate(next.create())
                }
            }
        }
    }

    private var xState = TWAxisScrollState(state, true)
    private var yState = TWAxisScrollState(state, false)
    private var axisFling = fling?.let(::TWAxis2DFling)
    private val delegate2D =
        NativeDelegate(Modifier.scrollable2D(state, enabled, overscroll, fling, interactions))
    private val delegateX =
        NativeDelegate(
            Modifier.axisModifier(
                xState,
                Orientation.Horizontal,
                enabled,
                overscroll,
                interactions,
            ),
        )
    private val delegateY =
        NativeDelegate(
            Modifier.axisModifier(yState, Orientation.Vertical, enabled, overscroll, interactions),
        )
    val native2D: Modifier.Node
        get() = delegate2D.node

    val nativeX: Modifier.Node
        get() = delegateX.node

    val nativeY: Modifier.Node
        get() = delegateY.node

    private val semantics
        get() = native2D as SemanticsModifierNode

    private val gesture = TWTouchGesture()

    private fun Modifier.axisModifier(
        state: ScrollableState,
        orientation: Orientation,
        enabled: Boolean,
        overscroll: OverscrollEffect?,
        interactions: MutableInteractionSource?,
    ): Modifier =
        scrollable(
            state,
            orientation,
            overscroll,
            enabled = enabled,
            flingBehavior = axisFling,
            interactionSource = interactions,
        )

    fun update(
        state: Scrollable2DState,
        action: TW.TouchAction,
        enabled: Boolean,
        overscroll: OverscrollEffect?,
        fling: FlingBehavior?,
        interactions: MutableInteractionSource?,
    ) {
        if (this.state !== state) {
            this.state = state
            xState = TWAxisScrollState(state, true)
            yState = TWAxisScrollState(state, false)
        }
        if (this.fling !== fling) {
            this.fling = fling
            axisFling = fling?.let(::TWAxis2DFling)
        }
        this.action = action
        delegate2D.update(Modifier.scrollable2D(state, enabled, overscroll, fling, interactions))
        delegateX.update(
            Modifier.axisModifier(
                xState,
                Orientation.Horizontal,
                enabled,
                overscroll,
                interactions,
            ),
        )
        delegateY.update(
            Modifier.axisModifier(yState, Orientation.Vertical, enabled, overscroll, interactions),
        )
    }

    private fun pointer(action: TW.TouchAction): PointerInputModifierNode =
        when (action) {
            TW.TouchAction.PanX,
            TW.TouchAction.PanLeft,
            TW.TouchAction.PanRight -> nativeX
            TW.TouchAction.PanY,
            TW.TouchAction.PanUp,
            TW.TouchAction.PanDown -> nativeY
            else -> native2D
        }
            as PointerInputModifierNode

    override fun restrictTouchStart(action: TW.TouchAction) {
        gesture.restrict(action)
    }

    override fun onPointerEvent(
        pointerEvent: PointerEvent,
        pass: PointerEventPass,
        bounds: IntSize,
    ) {
        if (!pointerEvent.twIsDirectTouch()) {
            (native2D as PointerInputModifierNode).onPointerEvent(pointerEvent, pass, bounds)
            return
        }
        gesture.prepare(
            pointerEvent,
            pass,
            action,
            null,
            currentValueOf(LocalViewConfiguration).touchSlop,
        )
        gesture.sealPolicies(pass)
        val handler = pointer(gesture.action ?: action)
        if (gesture.rejectsInitialDirection(pointerEvent, pass)) handler.onCancelPointerInput()
        if (gesture.allowed) handler.onPointerEvent(pointerEvent, pass, bounds)
        gesture.finish(pointerEvent, pass)
    }

    override fun onCancelPointerInput() {
        gesture.reset()
        for (node in listOf(native2D, nativeX, nativeY)) (node as PointerInputModifierNode)
            .onCancelPointerInput()
    }

    override val shouldClearDescendantSemantics
        get() = semantics.shouldClearDescendantSemantics

    override val shouldMergeDescendantSemantics
        get() = semantics.shouldMergeDescendantSemantics

    override val isImportantForBounds
        get() = semantics.isImportantForBounds

    override fun SemanticsPropertyReceiver.applySemantics() {
        with(semantics) { this@applySemantics.applySemantics() }
    }

    override fun onPreKeyEvent(event: KeyEvent) =
        (native2D as? KeyInputModifierNode)?.onPreKeyEvent(event) ?: false

    override fun onKeyEvent(event: KeyEvent) =
        (native2D as? KeyInputModifierNode)?.onKeyEvent(event) ?: false

    override fun onRemeasured(size: IntSize) {
        (native2D as? MeasuredSizeAwareModifierNode)?.onRemeasured(size)
    }

    override fun onIndirectPointerEvent(event: IndirectPointerEvent, pass: PointerEventPass) {
        (native2D as IndirectPointerInputModifierNode).onIndirectPointerEvent(event, pass)
    }

    override fun onCancelIndirectPointerInput() {
        (native2D as IndirectPointerInputModifierNode).onCancelIndirectPointerInput()
    }

    override suspend fun bringIntoView(
        childCoordinates: LayoutCoordinates,
        boundsProvider: () -> Rect?,
    ) {
        (native2D as? BringIntoViewModifierNode)?.let {
            it.bringIntoView(childCoordinates, boundsProvider)
            return
        }
        if (!childCoordinates.isAttached || boundsProvider() == null) return
        val own = requireLayoutCoordinates()
        this.bringIntoView {
            val bounds =
                boundsProvider() ?: throw CancellationException("Detached relocation request")
            if (!own.isAttached || !childCoordinates.isAttached)
                throw CancellationException("Detached coordinates")
            val matrix = Matrix()
            own.transformFrom(childCoordinates, matrix)
            matrix.map(bounds)
        }
    }
}
