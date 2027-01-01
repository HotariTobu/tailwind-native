package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.requireDensity
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.node.requireLayoutDirection
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.relocation.BringIntoViewModifierNode
import androidx.compose.ui.relocation.bringIntoView
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.job

/**
 * Expand this target's native reveal requests without changing its layout bounds. Place before
 * `bringIntoViewRequester` in the modifier chain: native requests travel to ancestors. Descendants
 * do not inherit this target's margins.
 */
public fun Modifier.scrollMargin(margin: PaddingValues): Modifier =
    then(TWScrollMarginElement(margin))

private data class TWScrollMarginElement(val margin: PaddingValues) :
    ModifierNodeElement<TWScrollMarginNode>() {
    override fun create() = TWScrollMarginNode(margin)

    override fun update(node: TWScrollMarginNode) {
        node.margin = margin
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "scrollMargin"
        properties["margin"] = margin
    }
}

private class TWScrollMarginNode(var margin: PaddingValues) :
    Modifier.Node(), BringIntoViewModifierNode {
    override suspend fun bringIntoView(
        childCoordinates: LayoutCoordinates,
        boundsProvider: () -> Rect?,
    ) {
        fun liveRect(): Rect? {
            if (!isAttached || !childCoordinates.isAttached) return null
            val own = requireLayoutCoordinates()
            val rect = boundsProvider() ?: return null
            val corners =
                listOf(rect.topLeft, rect.topRight, rect.bottomLeft, rect.bottomRight).map {
                    own.localPositionOf(childCoordinates, it)
                }
            val sameTarget =
                childCoordinates === own ||
                    childCoordinates.parentLayoutCoordinates === own.parentLayoutCoordinates
            val direction = requireLayoutDirection()
            return with(requireDensity()) {
                val left =
                    corners.minOf { it.x } -
                        (if (sameTarget) margin.calculateLeftPadding(direction).toPx() else 0f)
                val top =
                    corners.minOf { it.y } -
                        (if (sameTarget) margin.calculateTopPadding().toPx() else 0f)
                val right =
                    corners.maxOf { it.x } +
                        (if (sameTarget) margin.calculateRightPadding(direction).toPx() else 0f)
                val bottom =
                    corners.maxOf { it.y } +
                        (if (sameTarget) margin.calculateBottomPadding().toPx() else 0f)
                Rect(left, top, maxOf(left, right), maxOf(top, bottom))
            }
        }
        var lastLiveRect = liveRect() ?: return
        try {
            coroutineScope {
                val request = coroutineContext.job
                // Never throw from a provider sampled by the parent's shared animation coroutine.
                bringIntoView {
                    val current = liveRect()
                    if (current != null) {
                        lastLiveRect = current
                    } else {
                        // Remove only this request's continuation from the native parent's queue.
                        request.cancel(TWScrollMarginTargetGone())
                    }
                    lastLiveRect
                }
            }
        } catch (_: TWScrollMarginTargetGone) {
            // A vanished child ends this request; unrelated caller cancellation still propagates.
        }
    }
}

private class TWScrollMarginTargetGone :
    CancellationException("Reveal target is no longer available")
