package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.ParentDataModifier
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import kotlin.math.roundToInt

internal data class TWAbsolutePosition(
    val top: Dp?,
    val right: Dp?,
    val bottom: Dp?,
    val left: Dp?,
    val start: Dp?,
    val end: Dp?,
) {
    fun horizontal(rtl: Boolean): Pair<Dp?, Dp?> =
        (if (rtl) end ?: left else start ?: left) to (if (rtl) start ?: right else end ?: right)
}

/** Absolute inset positioning within TW.flexLayout and TW.grid; values use signed spacing units. */
fun Modifier.absolute(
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
    return composed {
        val edges = position?.horizontal(LocalLayoutDirection.current == LayoutDirection.Rtl)
        var result: Modifier = Modifier
        if (edges?.first != null && edges.second != null) result = result.fillMaxWidth()
        if (position?.top != null && position.bottom != null) result = result.fillMaxHeight()
        result.then(AbsoluteData(position))
    }
}

private data class AbsoluteData(val position: TWAbsolutePosition?) : ParentDataModifier {
    override fun Density.modifyParentData(parentData: Any?): Any? {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        return (parentData ?: TWLayoutData()).copy(absolute = position)
    }
}

internal data class TWAbsoluteMeasured(val child: Placeable, val x: Int, val y: Int)

private fun absoluteOffset(
    length: Int,
    size: Int,
    before: Int?,
    after: Int?,
    autoBefore: Boolean,
    autoAfter: Boolean,
    rtl: Boolean,
    vertical: Boolean = false,
): Int {
    if (before != null && after != null) {
        val free = length - before - after - size
        if (autoBefore || autoAfter) {
            val leading =
                if (autoBefore && autoAfter) {
                    if (vertical || free >= 0) free / 2 else if (rtl) free else 0
                } else if (autoBefore) free else 0
            return before + leading
        }
        return if (rtl && !vertical) length - after - size else before
    }
    if (before != null) return before
    if (after != null) return length - after - size
    return if (rtl && !vertical) length - size else 0
}

internal fun MeasureScope.measureAbsolute(
    measurable: Measurable,
    width: Int,
    height: Int,
    autoMargins: Set<TW.Edge>? = null,
    staticPosition: ((IntSize) -> IntOffset)? = null,
): TWAbsoluteMeasured {
    val data = measurable.parentData as TWLayoutData
    val position = requireNotNull(data.absolute)
    val sizing = data.flex ?: TWFlexCell()
    sizing.widthFraction?.context?.resolve(false, width)
    sizing.heightFraction?.context?.resolve(false, height)
    val rtl = layoutDirection == LayoutDirection.Rtl
    val horizontal = position.horizontal(rtl)
    val left = horizontal.first?.roundToPx()
    val right = horizontal.second?.roundToPx()
    val top = position.top?.roundToPx()
    val bottom = position.bottom?.roundToPx()
    val availableWidth = (width - (left ?: 0) - (right ?: 0)).coerceAtLeast(0)
    val availableHeight = (height - (top ?: 0) - (bottom ?: 0)).coerceAtLeast(0)
    val minW = sizing.minWidth.roundToPx()
    val minH = sizing.minHeight.roundToPx()
    val maxW =
        if (sizing.maxWidth == Dp.Infinity) Constraints.Infinity
        else sizing.maxWidth.roundToPx().coerceAtLeast(minW)
    val maxH =
        if (sizing.maxHeight == Dp.Infinity) Constraints.Infinity
        else sizing.maxHeight.roundToPx().coerceAtLeast(minH)
    val preferredWidth =
        sizing.widthFraction?.let { (width * it.value).roundToInt() }
            ?: if (sizing.width != null)
                measurable.safeMaxIntrinsicWidth(Constraints.Infinity, availableWidth)
            else null
    val fixedWidth =
        (preferredWidth ?: if (left != null && right != null) availableWidth else null)?.coerceIn(
            minW,
            maxW,
        )
    val lowW = fixedWidth ?: minW
    val shrinkW =
        if (fixedWidth != null) fixedWidth
        else
            measurable
                .safeMaxIntrinsicWidth(Constraints.Infinity, availableWidth)
                .coerceAtMost(availableWidth)
    val highW = fixedWidth ?: minOf(shrinkW, maxW).coerceAtLeast(lowW)
    val preferredHeight =
        sizing.heightFraction?.let { (height * it.value).roundToInt() }
            ?: if (sizing.height != null) measurable.safeMaxIntrinsicHeight(highW, availableHeight)
            else null
    val fixedHeight =
        (preferredHeight ?: if (top != null && bottom != null) availableHeight else null)?.coerceIn(
            minH,
            maxH,
        )
    val child =
        measurable.measure(Constraints(lowW, highW, fixedHeight ?: minH, fixedHeight ?: maxH))
    val margins = data.autoMargins ?: autoMargins ?: emptySet()
    var x =
        absoluteOffset(
            width,
            child.measuredWidth,
            left,
            right,
            TW.Edge.Left in margins || (if (rtl) TW.Edge.End else TW.Edge.Start) in margins,
            TW.Edge.Right in margins || (if (rtl) TW.Edge.Start else TW.Edge.End) in margins,
            rtl,
        )
    var y =
        absoluteOffset(
            height,
            child.measuredHeight,
            top,
            bottom,
            TW.Edge.Top in margins,
            TW.Edge.Bottom in margins,
            false,
            true,
        )
    staticPosition?.invoke(IntSize(child.measuredWidth, child.measuredHeight))?.let {
        if (left == null && right == null) x = it.x
        if (top == null && bottom == null) y = it.y
    }
    return TWAbsoluteMeasured(
        child,
        x + (child.measuredWidth - child.width) / 2,
        y + (child.measuredHeight - child.height) / 2,
    )
}

/** Controls sibling drawing and hit-test order, without moving nodes in the native view tree. */
fun Modifier.z(value: Int): Modifier =
    foldIn<Modifier>(Modifier) { result, element ->
            if (element is TWZElement) result else result.then(element)
        }
        .then(TWZElement(value))

fun Modifier.zAuto(): Modifier = z(0)

private data class TWZElement(val value: Int) :
    androidx.compose.ui.node.ModifierNodeElement<TWZNode>() {
    override fun create() = TWZNode(value)

    override fun update(node: TWZNode) {
        node.value = value
    }

    override fun androidx.compose.ui.platform.InspectorInfo.inspectableProperties() {
        name = "z"
        properties["value"] = value
    }
}

private class TWZNode(var value: Int) :
    Modifier.Node(), androidx.compose.ui.node.LayoutModifierNode {
    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): androidx.compose.ui.layout.MeasureResult {
        val child = measurable.measure(constraints)
        return layout(child.width, child.height) { child.place(0, 0, zIndex = value.toFloat()) }
    }
}

/**
 * Places a child in a standard Box viewport, outside any scrolling sibling. The native
 * matchParentSize parent data keeps the fixed child out of the Box's size calculation. Apply inside
 * a viewport Box, not inside its scrolling content.
 */
fun Modifier.fixed(
    scope: androidx.compose.foundation.layout.BoxScope,
    top: Number? = null,
    right: Number? = null,
    bottom: Number? = null,
    left: Number? = null,
    start: Number? = null,
    end: Number? = null,
): Modifier {
    val position =
        TWAbsolutePosition(
            top?.let(TW::signedSpacing),
            right?.let(TW::signedSpacing),
            bottom?.let(TW::signedSpacing),
            left?.let(TW::signedSpacing),
            start?.let(TW::signedSpacing),
            end?.let(TW::signedSpacing),
        )
    return with(scope) { matchParentSize() }
        .layout { measurable, constraints ->
            val hasW = constraints.hasBoundedWidth
            val hasH = constraints.hasBoundedHeight
            val edges = position.horizontal(layoutDirection == LayoutDirection.Rtl)
            val left = edges.first?.roundToPx()
            val right = edges.second?.roundToPx()
            val top = position.top?.roundToPx()
            val bottom = position.bottom?.roundToPx()
            val availableWidth =
                if (hasW) (constraints.maxWidth - (left ?: 0) - (right ?: 0)).coerceAtLeast(0)
                else Constraints.Infinity
            val availableHeight =
                if (hasH) (constraints.maxHeight - (top ?: 0) - (bottom ?: 0)).coerceAtLeast(0)
                else Constraints.Infinity
            val child =
                measurable.measure(
                    Constraints(
                        minWidth = if (hasW && left != null && right != null) availableWidth else 0,
                        maxWidth = availableWidth,
                        minHeight =
                            if (hasH && top != null && bottom != null) availableHeight else 0,
                        maxHeight = availableHeight,
                    ),
                )
            val width =
                if (hasW) constraints.maxWidth
                else (child.width + (left ?: 0) + (right ?: 0)).coerceAtLeast(constraints.minWidth)
            val height =
                if (hasH) constraints.maxHeight
                else
                    (child.height + (top ?: 0) + (bottom ?: 0)).coerceAtLeast(constraints.minHeight)
            val x =
                left
                    ?: right?.let { width - it - child.width }
                    ?: if (layoutDirection == LayoutDirection.Rtl) width - child.width else 0
            val y = top ?: bottom?.let { height - it - child.height } ?: 0
            layout(width, height) { child.place(x, y) }
        }
}

internal fun Measurable.safeMaxIntrinsicWidth(height: Int, fallback: Int): Int =
    try {
        maxIntrinsicWidth(height)
    } catch (_: IllegalStateException) {
        fallback
    }

internal fun Measurable.safeMaxIntrinsicHeight(width: Int, fallback: Int): Int =
    try {
        maxIntrinsicHeight(width)
    } catch (_: IllegalStateException) {
        fallback
    }
