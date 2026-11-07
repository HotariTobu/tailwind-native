package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.TraversableNode.Companion.TraverseDescendantsAction
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.node.traverseAncestors
import androidx.compose.ui.node.traverseDescendants
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.offset

/** Padding declarations share one box at their first position on this native layout.
 * Native padding and other modifiers retain their original positions and behavior. */
internal fun Modifier.paddingDeclaration(
    left: Dp? = null, top: Dp? = null, right: Dp? = null, bottom: Dp? = null,
    start: Dp? = null, end: Dp? = null,
): Modifier {
    require(listOfNotNull(left,top,right,bottom,start,end).all { it.value.isFinite() && it >= 0.dp }) { "Padding must be finite and nonnegative" }
    return elementDeclaration(TWResolvedElementRecord.Padding(TWElementPadding(left,top,right,bottom,start,end)))
}

private data class TWPadding(
    val left: Dp? = null, val top: Dp? = null, val right: Dp? = null, val bottom: Dp? = null,
    val start: Dp? = null, val end: Dp? = null,
) {
    init { require(listOfNotNull(left, top, right, bottom, start, end).all { it >= 0.dp }) { "Padding must be nonnegative" } }
    fun applying(next: TWPadding, direction: LayoutDirection): TWPadding = copy(
        left = (if (direction == LayoutDirection.Ltr) next.start else next.end) ?: next.left ?: left,
        top = next.top ?: top,
        right = (if (direction == LayoutDirection.Ltr) next.end else next.start) ?: next.right ?: right,
        bottom = next.bottom ?: bottom,
    )
}
private data class TWPaddingElement(val padding: TWPadding) : ModifierNodeElement<TWPaddingNode>() {
    override fun create() = TWPaddingNode(padding)
    override fun update(node: TWPaddingNode) { node.padding = padding }
    override fun InspectorInfo.inspectableProperties() { name = "paddingDeclaration"; properties["padding"] = padding }
}
private object TWPaddingKey
private class TWPaddingNode(var padding: TWPadding) : Modifier.Node(), LayoutModifierNode, TraversableNode {
    override val traverseKey: Any get() = TWPaddingKey

    private fun effective(direction: LayoutDirection): TWPadding {
        val owner = requireLayoutCoordinates().parentLayoutCoordinates
        var first = true
        traverseAncestors(TWPaddingKey) { candidate ->
            if (candidate.requireLayoutCoordinates().parentLayoutCoordinates === owner) first = false
            false
        }
        if (!first) return TWPadding()
        var value = TWPadding().applying(padding, direction)
        traverseDescendants(TWPaddingKey) { candidate ->
            if (candidate.requireLayoutCoordinates().parentLayoutCoordinates !== owner)
                TraverseDescendantsAction.SkipSubtreeAndContinueTraversal
            else {
                value = value.applying((candidate as TWPaddingNode).padding, direction)
                TraverseDescendantsAction.ContinueTraversal
            }
        }
        return value
    }

    override fun MeasureScope.measure(measurable: Measurable, constraints: Constraints): MeasureResult {
        val value = effective(layoutDirection)
        val left = (value.left ?: 0.dp).roundToPx()
        val top = (value.top ?: 0.dp).roundToPx()
        val horizontal = left + (value.right ?: 0.dp).roundToPx()
        val vertical = top + (value.bottom ?: 0.dp).roundToPx()
        val child = measurable.measure(constraints.offset(-horizontal, -vertical))
        return layout(constraints.constrainWidth(child.width + horizontal), constraints.constrainHeight(child.height + vertical)) {
            child.place(left, top)
        }
    }
    private fun IntrinsicMeasureScope.intrinsic(measurable: IntrinsicMeasurable, available: Int, horizontal: Boolean, maximum: Boolean): Int {
        val value = effective(layoutDirection)
        val width = (value.left ?: 0.dp).roundToPx() + (value.right ?: 0.dp).roundToPx()
        val height = (value.top ?: 0.dp).roundToPx() + (value.bottom ?: 0.dp).roundToPx()
        val inner = if (available == Constraints.Infinity) available else (available - if (horizontal) height else width).coerceAtLeast(0)
        val result = if (horizontal) {
            if (maximum) measurable.maxIntrinsicWidth(inner) else measurable.minIntrinsicWidth(inner)
        } else {
            if (maximum) measurable.maxIntrinsicHeight(inner) else measurable.minIntrinsicHeight(inner)
        }
        return if (result == Constraints.Infinity) result else result + if (horizontal) width else height
    }
    override fun IntrinsicMeasureScope.minIntrinsicWidth(measurable: IntrinsicMeasurable, height: Int) = intrinsic(measurable, height, true, false)
    override fun IntrinsicMeasureScope.maxIntrinsicWidth(measurable: IntrinsicMeasurable, height: Int) = intrinsic(measurable, height, true, true)
    override fun IntrinsicMeasureScope.minIntrinsicHeight(measurable: IntrinsicMeasurable, width: Int) = intrinsic(measurable, width, false, false)
    override fun IntrinsicMeasureScope.maxIntrinsicHeight(measurable: IntrinsicMeasurable, width: Int) = intrinsic(measurable, width, false, true)
}
