package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.GlobalPositionAwareModifierNode
import androidx.compose.ui.node.LayoutAwareModifierNode
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.findNearestAncestor
import androidx.compose.ui.node.invalidatePlacement
import androidx.compose.ui.node.requireDensity
import androidx.compose.ui.node.requireLayoutDirection
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import kotlin.math.roundToInt

private object ScrollViewportKey

private object PositionContainerKey

private class ScrollViewportNode : Modifier.Node(), LayoutAwareModifierNode, TraversableNode {
    override val traverseKey: Any
        get() = ScrollViewportKey

    var coordinates: LayoutCoordinates? = null

    override fun onPlaced(coordinates: LayoutCoordinates) {
        this.coordinates = coordinates
    }

    override fun onDetach() {
        coordinates = null
    }
}

private data object ScrollViewportElement : ModifierNodeElement<ScrollViewportNode>() {
    override fun create() = ScrollViewportNode()

    override fun update(node: ScrollViewportNode) = Unit

    override fun InspectorInfo.inspectableProperties() {
        name = "scrollViewport"
    }
}

private class PositionContainerNode : Modifier.Node(), LayoutAwareModifierNode, TraversableNode {
    override val traverseKey: Any
        get() = PositionContainerKey

    var coordinates: LayoutCoordinates? = null

    override fun onPlaced(coordinates: LayoutCoordinates) {
        this.coordinates = coordinates
    }

    override fun onDetach() {
        coordinates = null
    }
}

private data object PositionContainerElement : ModifierNodeElement<PositionContainerNode>() {
    override fun create() = PositionContainerNode()

    override fun update(node: PositionContainerNode) = Unit

    override fun InspectorInfo.inspectableProperties() {
        name = "positionContainer"
    }
}

private data class StickyElement(val position: TWAbsolutePosition?) :
    ModifierNodeElement<StickyNode>() {
    override fun create() = StickyNode(position)

    override fun update(node: StickyNode) {
        if (node.position != position) {
            node.position = position
            node.invalidatePlacement()
        }
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "sticky"
        properties["position"] = position
    }
}

private class StickyNode(var position: TWAbsolutePosition?) :
    Modifier.Node(), LayoutModifierNode, GlobalPositionAwareModifierNode {
    private var lastOffset: IntOffset = IntOffset.Zero

    private fun computeOffset(
        own: LayoutCoordinates?,
        density: Density,
        rtl: Boolean,
    ): IntOffset {
        val pos = position ?: return IntOffset.Zero
        val attachedOwn = own?.takeIf { it.isAttached } ?: return IntOffset.Zero
        val port =
            (findNearestAncestor(ScrollViewportKey) as? ScrollViewportNode)?.coordinates?.takeIf {
                it.isAttached
            } ?: return IntOffset.Zero
        val parent =
            (findNearestAncestor(PositionContainerKey) as? PositionContainerNode)
                ?.coordinates
                ?.takeIf { it.isAttached }
        return with(density) {
            val viewStart = attachedOwn.localPositionOf(port, Offset.Zero)
            val parentStart = parent?.let { attachedOwn.localPositionOf(it, Offset.Zero) }
            val edges = pos.horizontal(rtl)
            IntOffset(
                stickyAxis(
                        attachedOwn.size.width.toFloat(),
                        viewStart.x,
                        viewStart.x + port.size.width,
                        parentStart?.x,
                        parentStart?.x?.plus(parent.size.width),
                        edges.first?.toPx(),
                        edges.second?.toPx(),
                        rtl,
                    )
                    .roundToInt(),
                stickyAxis(
                        attachedOwn.size.height.toFloat(),
                        viewStart.y,
                        viewStart.y + port.size.height,
                        parentStart?.y,
                        parentStart?.y?.plus(parent.size.height),
                        pos.top?.toPx(),
                        pos.bottom?.toPx(),
                    )
                    .roundToInt(),
            )
        }
    }

    override fun onGloballyPositioned(coordinates: LayoutCoordinates) {
        if (!isAttached || position == null) return
        val next =
            computeOffset(
                coordinates,
                requireDensity(),
                requireLayoutDirection() == LayoutDirection.Rtl,
            )
        if (next != lastOffset) {
            invalidatePlacement()
        }
    }

    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): MeasureResult {
        val child = measurable.measure(constraints)
        val pos = position
        if (pos == null) {
            lastOffset = IntOffset.Zero
            return layout(child.width, child.height) { child.place(0, 0) }
        }
        val rtl = layoutDirection == LayoutDirection.Rtl
        return layout(child.width, child.height) {
            val offset = computeOffset(coordinates, this@measure, rtl)
            lastOffset = offset
            child.place(offset.x, offset.y)
        }
    }
}

/** Apply before the native scrolling modifier to mark its viewport bounds. */
public fun Modifier.scrollViewport(): Modifier = then(ScrollViewportElement)

/** Marks the parent bounds that constrain sticky descendants. */
public fun Modifier.positionContainer(): Modifier = then(PositionContainerElement)

/** Insets use signed spacing units; an unspecified axis keeps its normal position. */
public fun Modifier.sticky(
    top: Number? = null,
    right: Number? = null,
    bottom: Number? = null,
    left: Number? = null,
    start: Number? = null,
    end: Number? = null,
    enabled: Boolean = true,
): Modifier {
    val position =
        if (enabled)
            TWAbsolutePosition(
                top?.let(TW::signedSpacing),
                right?.let(TW::signedSpacing),
                bottom?.let(TW::signedSpacing),
                left?.let(TW::signedSpacing),
                start?.let(TW::signedSpacing),
                end?.let(TW::signedSpacing),
            )
        else null
    return then(StickyElement(position))
}

internal fun stickyAxis(
    size: Float,
    viewportStart: Float,
    viewportEnd: Float,
    containerStart: Float?,
    containerEnd: Float?,
    before: Float?,
    after: Float?,
    reversed: Boolean = false,
): Float {
    if (before == null && after == null) return 0f
    var low = viewportStart + (before ?: 0f)
    var high = viewportEnd - (after ?: 0f) - size
    if (high < low) {
        if (reversed) low = high else high = low
    }
    var offset = 0f
    if (before != null) offset = maxOf(offset, low)
    if (after != null) offset = minOf(offset, high)
    if (offset > 0 && containerEnd != null) offset = minOf(offset, maxOf(0f, containerEnd - size))
    if (offset < 0 && containerStart != null) offset = maxOf(offset, minOf(0f, containerStart))
    return offset
}
