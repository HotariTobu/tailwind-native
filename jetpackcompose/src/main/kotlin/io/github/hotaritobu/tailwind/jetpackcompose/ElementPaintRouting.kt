package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.unit.LayoutDirection

/** A paint station in a native layout-coordinator interval of one element. */
internal data class TWElementPaintSlot(
    val index: Int,
    val decorations: List<TWElementDecorationOperation>,
    val borderSides: Set<Int>,
    val shapeFill: Boolean,
    val shapeStroke: Boolean,
)

private enum class TWPaintChannel {
    Background,
    BackgroundLayer,
    OuterShadow,
    InsetShadow,
    Outline,
    OuterRing,
    InsetRing,
}

internal fun TWResolvedElementRecord.canAnchorElementPaint(): Boolean =
    when (this) {
        is TWResolvedElementRecord.Background,
        is TWResolvedElementRecord.ShapeFill,
        is TWResolvedElementRecord.ShapeStroke -> true
        is TWResolvedElementRecord.Decoration -> operation !is TWElementDecorationOperation.Corners
        else -> false
    }

/**
 * Resolve each owned channel once. Backgrounds use the surviving writer's native interval. Shadow
 * values replace each other at the first live shadow interval, preserving its order relative to
 * caller elevation. Corner geometry is shared.
 */
internal fun elementPaintSlots(
    records: List<TWResolvedElementRecord>,
    startsInterval: List<Boolean>,
    direction: LayoutDirection,
): List<TWElementPaintSlot> {
    val winners = mutableMapOf<TWPaintChannel, Pair<Int, TWElementDecorationOperation>>()
    fun replaceAtFirstSlot(
        channel: TWPaintChannel,
        slot: Int,
        operation: TWElementDecorationOperation,
    ) {
        val firstSlot = winners[channel]?.first ?: slot
        winners[channel] = firstSlot to operation
    }
    val allDecorations = mutableListOf<TWElementDecorationOperation>()
    val physicalEdges = listOf(TW.Edge.Top, TW.Edge.Right, TW.Edge.Bottom, TW.Edge.Left)
    val borderSlots = mutableMapOf<Int, Int>()
    var anchor: Int? = null
    var fill: Int? = null
    var stroke: Int? = null
    var overflow: Int? = null
    var replaced: Int? = null

    for ((index, record) in records.withIndex()) {
        if (startsInterval[index]) anchor = null
        if (anchor == null && record.canAnchorElementPaint()) anchor = index
        val operation =
            when (record) {
                is TWResolvedElementRecord.Background ->
                    TWElementDecorationOperation.Background(record.value)
                is TWResolvedElementRecord.Decoration -> record.operation
                is TWResolvedElementRecord.ShapeFill -> {
                    fill = anchor
                    null
                }
                is TWResolvedElementRecord.ShapeStroke -> {
                    stroke = anchor
                    null
                }
                else -> null
            } ?: continue
        allDecorations += operation
        val slot = anchor ?: continue
        when (operation) {
            is TWElementDecorationOperation.Background,
            is TWElementDecorationOperation.BackgroundColor ->
                winners[TWPaintChannel.Background] = slot to operation
            is TWElementDecorationOperation.BackgroundLayer ->
                winners[TWPaintChannel.BackgroundLayer] = slot to operation
            is TWElementDecorationOperation.OuterShadow ->
                replaceAtFirstSlot(TWPaintChannel.OuterShadow, slot, operation)
            is TWElementDecorationOperation.InsetShadow ->
                replaceAtFirstSlot(TWPaintChannel.InsetShadow, slot, operation)
            // Preserve the first outline's order relative to native drawing modifiers.
            is TWElementDecorationOperation.Outline ->
                replaceAtFirstSlot(TWPaintChannel.Outline, index, operation)
            is TWElementDecorationOperation.Ring ->
                replaceAtFirstSlot(
                    if (operation.inset) TWPaintChannel.InsetRing else TWPaintChannel.OuterRing,
                    index,
                    operation,
                )
            is TWElementDecorationOperation.Overflow ->
                overflow = if (operation.hidden) slot else null
            TWElementDecorationOperation.ReplacedContent -> replaced = slot
            is TWElementDecorationOperation.Corners -> Unit
            is TWElementDecorationOperation.Border -> {
                for (edge in operation.edges ?: physicalEdges) {
                    val physical =
                        when (edge) {
                            TW.Edge.Start ->
                                if (direction == LayoutDirection.Ltr) TW.Edge.Left
                                else TW.Edge.Right
                            TW.Edge.End ->
                                if (direction == LayoutDirection.Ltr) TW.Edge.Right
                                else TW.Edge.Left
                            else -> edge
                        }
                    borderSlots[physicalEdges.indexOf(physical)] = slot
                }
            }
        }
    }

    val corners = listOf(TWCorner.TL, TWCorner.TR, TWCorner.BR, TWCorner.BL)
    val radii = allDecorations.resolveElementDecorations(direction).cornerRadii
    val cornerOperations =
        corners.zip(radii).map { (corner, radius) ->
            TWElementDecorationOperation.Corners(setOf(corner), radius)
        }
    val decorationsBySlot = winners.values.groupBy({ it.first }, { it.second })
    val bordersBySlot = borderSlots.entries.groupBy({ it.value }, { it.key })
    val borders =
        allDecorations.filterIsInstance<TWElementDecorationOperation.Border>().map {
            it.copy(radius = null)
        }
    val slots =
        (decorationsBySlot.keys +
                bordersBySlot.keys +
                listOfNotNull(fill, stroke, overflow, replaced))
            .sorted()
    // Foreground clipping is applied after the last owned decoration so it never
    // clips an outer shadow or border belonging to this same element.
    val clipSlot = if (overflow != null) slots.lastOrNull() else null
    val replacedClipSlot =
        if (replaced != null && radii.any { it != TW.Radius.None }) slots.lastOrNull() else null
    return slots.map { index ->
        val borderSides = bordersBySlot[index].orEmpty().toSet()
        // Each slot paints only its sides using the element's complete border contour.
        val decorations =
            cornerOperations +
                decorationsBySlot[index].orEmpty() +
                borders.takeIf { borderSides.isNotEmpty() }.orEmpty() +
                (if (index == clipSlot) listOf(TWElementDecorationOperation.Overflow(true))
                else emptyList()) +
                (if (index == replacedClipSlot) listOf(TWElementDecorationOperation.ReplacedContent)
                else emptyList())
        TWElementPaintSlot(index, decorations, borderSides, index == fill, index == stroke)
    }
}
