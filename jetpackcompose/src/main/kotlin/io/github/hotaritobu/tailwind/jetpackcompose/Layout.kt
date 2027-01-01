@file:OptIn(androidx.compose.foundation.layout.ExperimentalGridApi::class)

package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.GridConfigurationScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.invalidatePlacement
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp

public fun TW.gap(value: Number): Arrangement.HorizontalOrVertical =
    Arrangement.spacedBy(spacing(value))

public fun GridConfigurationScope.gridCols(count: Int) {
    require(count > 0) { "Grid columns must be positive" }
    repeat(count) { column(minmax(0.dp, 1.fr)) }
}

public fun GridConfigurationScope.gridRows(count: Int) {
    require(count > 0) { "Grid rows must be positive" }
    repeat(count) { row(minmax(0.dp, 1.fr)) }
}

public fun GridConfigurationScope.gap(value: Number) {
    gap(TW.spacing(value))
}

public fun GridConfigurationScope.gapX(value: Number) {
    columnGap(TW.spacing(value))
}

public fun GridConfigurationScope.gapY(value: Number) {
    rowGap(TW.spacing(value))
}

/**
 * Signed spacing units; keeps the original layout slot. Logical edges override their physical
 * counterparts.
 */
public fun Modifier.relativeInset(
    top: Number? = null,
    right: Number? = null,
    bottom: Number? = null,
    left: Number? = null,
    start: Number? = null,
    end: Number? = null,
): Modifier {
    val t = top?.let(TW::signedSpacing)
    val r = right?.let(TW::signedSpacing)
    val b = bottom?.let(TW::signedSpacing)
    val l = left?.let(TW::signedSpacing)
    val s = start?.let(TW::signedSpacing)
    val e = end?.let(TW::signedSpacing)
    return then(TWRelativeInsetElement(t, r, b, l, s, e))
}

private data class TWRelativeInsetElement(
    val top: Dp?,
    val right: Dp?,
    val bottom: Dp?,
    val left: Dp?,
    val start: Dp?,
    val end: Dp?,
) : ModifierNodeElement<TWRelativeInsetNode>() {
    override fun create() = TWRelativeInsetNode(top, right, bottom, left, start, end)

    override fun update(node: TWRelativeInsetNode) {
        if (
            node.top != top ||
                node.right != right ||
                node.bottom != bottom ||
                node.left != left ||
                node.start != start ||
                node.end != end
        ) {
            node.top = top
            node.right = right
            node.bottom = bottom
            node.left = left
            node.start = start
            node.end = end
            node.invalidatePlacement()
        }
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "relativeInset"
        properties["top"] = top
        properties["right"] = right
        properties["bottom"] = bottom
        properties["left"] = left
        properties["start"] = start
        properties["end"] = end
    }
}

private class TWRelativeInsetNode(
    var top: Dp?,
    var right: Dp?,
    var bottom: Dp?,
    var left: Dp?,
    var start: Dp?,
    var end: Dp?,
) : Modifier.Node(), LayoutModifierNode {
    override val shouldAutoInvalidate: Boolean = false

    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): MeasureResult {
        val ltr = layoutDirection == LayoutDirection.Ltr
        val leading = (if (ltr) start else end) ?: left
        val trailing = (if (ltr) end else start) ?: right
        val x =
            if (ltr) leading ?: trailing?.let { -it } ?: 0.dp
            else trailing?.let { -it } ?: leading ?: 0.dp
        val y = top ?: bottom?.let { -it } ?: 0.dp
        val placeable = measurable.measure(constraints)
        return layout(placeable.width, placeable.height) {
            placeable.place(x.roundToPx(), y.roundToPx())
        }
    }
}
