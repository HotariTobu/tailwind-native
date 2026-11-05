package dev.tailwind.nativeui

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

/** Expand native bring-into-view requests without changing the target's layout bounds. */
fun Modifier.scrollMargin(margin: PaddingValues): Modifier = then(TWScrollMarginElement(margin))

private data class TWScrollMarginElement(val margin: PaddingValues) : ModifierNodeElement<TWScrollMarginNode>() {
    override fun create() = TWScrollMarginNode(margin)
    override fun update(node: TWScrollMarginNode) { node.margin = margin }
    override fun InspectorInfo.inspectableProperties() { name = "scrollMargin"; properties["margin"] = margin }
}

private class TWScrollMarginNode(var margin: PaddingValues) : Modifier.Node(), BringIntoViewModifierNode {
    override suspend fun bringIntoView(childCoordinates: LayoutCoordinates, boundsProvider: () -> Rect?) {
        // The public node extension forwards to the nearest ancestor, skipping this responder.
        bringIntoView {
            val own = requireLayoutCoordinates()
            if (!own.isAttached || !childCoordinates.isAttached) null else boundsProvider()?.let { rect ->
                val corners = listOf(rect.topLeft, rect.topRight, rect.bottomLeft, rect.bottomRight)
                    .map { own.localPositionOf(childCoordinates, it) }
                val direction = requireLayoutDirection()
                with(requireDensity()) {
                    val left = corners.minOf { it.x } - margin.calculateLeftPadding(direction).toPx()
                    val top = corners.minOf { it.y } - margin.calculateTopPadding().toPx()
                    val right = corners.maxOf { it.x } + margin.calculateRightPadding(direction).toPx()
                    val bottom = corners.maxOf { it.y } + margin.calculateBottomPadding().toPx()
                    Rect(left, top, maxOf(left, right), maxOf(top, bottom))
                }
            }
        }
    }
}
