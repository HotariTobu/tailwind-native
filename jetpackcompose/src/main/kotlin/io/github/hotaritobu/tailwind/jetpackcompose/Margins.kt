package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.offset

private enum class TWMarginEdges {
    All,
    Horizontal,
    Vertical,
    Top,
    Bottom,
    Start,
    End,
    Left,
    Right,
}

private data class TWMarginEntry(val edges: TWMarginEdges, val value: Dp)

public fun Modifier.m(value: Number): Modifier = margin(TWMarginEdges.All, value)

public fun Modifier.mx(value: Number): Modifier = margin(TWMarginEdges.Horizontal, value)

public fun Modifier.my(value: Number): Modifier = margin(TWMarginEdges.Vertical, value)

public fun Modifier.mbs(value: Number): Modifier = mt(value)

public fun Modifier.mbe(value: Number): Modifier = mb(value)

public fun Modifier.mt(value: Number): Modifier = margin(TWMarginEdges.Top, value)

public fun Modifier.mb(value: Number): Modifier = margin(TWMarginEdges.Bottom, value)

public fun Modifier.ms(value: Number): Modifier = margin(TWMarginEdges.Start, value)

public fun Modifier.me(value: Number): Modifier = margin(TWMarginEdges.End, value)

public fun Modifier.ml(value: Number): Modifier = margin(TWMarginEdges.Left, value)

public fun Modifier.mr(value: Number): Modifier = margin(TWMarginEdges.Right, value)

private fun Modifier.margin(edges: TWMarginEdges, value: Number): Modifier {
    val entry = TWMarginEntry(edges, TW.signedSpacing(value))
    var merged = false
    val rebuilt =
        foldIn<Modifier>(Modifier) { acc, element ->
            if (element is TWMarginElement) {
                merged = true
                acc.then(TWMarginElement(element.entries + entry))
            } else {
                acc.then(element)
            }
        }
    return if (merged) rebuilt else then(TWMarginElement(listOf(entry)))
}

private data class TWMarginElement(val entries: List<TWMarginEntry>) :
    ModifierNodeElement<TWMarginNode>() {
    override fun create() = TWMarginNode(entries)

    override fun update(node: TWMarginNode) {
        node.entries = entries
    }

    override fun androidx.compose.ui.platform.InspectorInfo.inspectableProperties() {
        name = "margin"
        properties["entries"] = entries
    }
}

private class TWMarginNode(var entries: List<TWMarginEntry>) : Modifier.Node(), LayoutModifierNode {
    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): MeasureResult {
        var top = 0.dp
        var bottom = 0.dp
        var left = 0.dp
        var right = 0.dp
        val rtl = layoutDirection == LayoutDirection.Rtl
        for (entry in entries) {
            val v = entry.value
            when (entry.edges) {
                TWMarginEdges.All -> {
                    top = v
                    bottom = v
                    left = v
                    right = v
                }
                TWMarginEdges.Horizontal -> {
                    left = v
                    right = v
                }
                TWMarginEdges.Vertical -> {
                    top = v
                    bottom = v
                }
                TWMarginEdges.Top -> top = v
                TWMarginEdges.Bottom -> bottom = v
                TWMarginEdges.Start -> if (rtl) right = v else left = v
                TWMarginEdges.End -> if (rtl) left = v else right = v
                TWMarginEdges.Left -> left = v
                TWMarginEdges.Right -> right = v
            }
        }
        val l = left.roundToPx()
        val r = right.roundToPx()
        val t = top.roundToPx()
        val b = bottom.roundToPx()
        val horizontal = Math.addExact(l, r)
        val vertical = Math.addExact(t, b)
        val child =
            measurable.measure(
                constraints.offset(
                    horizontal = Math.negateExact(horizontal),
                    vertical = Math.negateExact(vertical),
                ),
            )
        return layout(
            Math.addExact(child.width, horizontal).coerceAtLeast(0),
            Math.addExact(child.height, vertical).coerceAtLeast(0),
        ) {
            child.place(l, t)
        }
    }
}

/** Signed spacing between collection children; source indices are unchanged by reverse layout. */
public fun Modifier.spaceX(
    value: Number,
    index: Int,
    count: Int,
    reverse: Boolean = false,
): Modifier {
    val units = TW.signedSpacing(value).value / TW.spacing(1).value
    val amount = if (TW.matchesChild(TW.ChildCondition.Last, index, count)) 0f else units
    return if (reverse) ms(amount) else me(amount)
}

public fun Modifier.spaceY(
    value: Number,
    index: Int,
    count: Int,
    reverse: Boolean = false,
): Modifier {
    val units = TW.signedSpacing(value).value / TW.spacing(1).value
    val amount = if (TW.matchesChild(TW.ChildCondition.Last, index, count)) 0f else units
    return if (reverse) mt(amount) else mb(amount)
}

/** Auto margins resolved by Tailwind Native's grid and flex measure policies. */
public fun Modifier.autoMargins(edges: Set<TW.Edge>): Modifier = then(AutoMargins(edges.toSet()))

internal data class TWLayoutData(
    val grid: GridCell? = null,
    val flex: TWFlexCell? = null,
    val autoMargins: Set<TW.Edge>? = null,
    val absolute: TWAbsolutePosition? = null,
    val subgridRows: TWSubgridState? = null,
    val subgridColumns: TWSubgridState? = null,
    val subgridEdgeInsets: TWSubgridEdgeInsets? = null,
    val sizing: TWSizing? = null,
    val columnFragment: TWColumnFragment? = null,
    val floatChild: TWFloatChildData? = null,
    val tableCell: TWTableCellData? = null,
    val displayNone: Boolean = false,
    val overflowHidden: Boolean = false,
)

private data class AutoMargins(val edges: Set<TW.Edge>) :
    androidx.compose.ui.layout.ParentDataModifier {
    override fun androidx.compose.ui.unit.Density.modifyParentData(parentData: Any?): Any {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        return (parentData ?: TWLayoutData()).copy(autoMargins = edges)
    }
}
