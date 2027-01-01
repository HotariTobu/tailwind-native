package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.CacheDrawModifierNode
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.nativePaint
import androidx.compose.ui.layout.AlignmentLine
import androidx.compose.ui.layout.HorizontalAlignmentLine
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.VerticalAlignmentLine
import androidx.compose.ui.modifier.ModifierLocalModifierNode
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.GlobalPositionAwareModifierNode
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.ParentDataModifierNode
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.TraversableNode.Companion.TraverseDescendantsAction
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.node.invalidateMeasurement
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.node.requireLayoutDirection
import androidx.compose.ui.node.traverseAncestors
import androidx.compose.ui.node.traverseDescendants
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt

internal data class TWBoxInsets(
    val top: Dp = 0.dp,
    val right: Dp = 0.dp,
    val bottom: Dp = 0.dp,
    val left: Dp = 0.dp,
)

internal data class TWElementGeometry(
    val contentBox: Rect,
    val paddingBox: Rect,
    val borderBox: Rect,
)

internal data class TWElementPadding(
    val left: Dp? = null,
    val top: Dp? = null,
    val right: Dp? = null,
    val bottom: Dp? = null,
    val start: Dp? = null,
    val end: Dp? = null,
)

internal sealed interface TWResolvedElementRecord {
    data class Sizing(val value: TWSizing) : TWResolvedElementRecord

    data class Padding(val value: TWElementPadding) : TWResolvedElementRecord

    data class BoxSizing(val value: TW.BoxSizing) : TWResolvedElementRecord

    data class BorderInsets(val value: TWBoxInsets) : TWResolvedElementRecord

    data class Background(val value: Color) : TWResolvedElementRecord

    data class Decoration(val operation: TWElementDecorationOperation) : TWResolvedElementRecord

    data class Filter(val value: TWElementFilterDeclaration) : TWResolvedElementRecord

    data class Opacity(val alpha: Float) : TWResolvedElementRecord

    data class Blend(val mode: BlendMode) : TWResolvedElementRecord

    data object Isolate : TWResolvedElementRecord

    data class Mask(val layers: List<TWElementMaskLayer>) : TWResolvedElementRecord

    data class ShapeFill(val value: TWElementShapeFill) : TWResolvedElementRecord

    data class ShapeStroke(val value: TWElementShapeStroke) : TWResolvedElementRecord
}

private data class TWElementState(
    var sizing: TWSizing = TWSizing(),
    var padding: TWBoxInsets = TWBoxInsets(),
    var border: TWBoxInsets = TWBoxInsets(),
    var boxSizing: TW.BoxSizing = TW.BoxSizing.Border,
    var background: Color? = null,
    var filters: TWElementFilters? = null,
    var opacity: Float = 1f,
    var blendMode: BlendMode = BlendMode.SrcOver,
    var isolated: Boolean = false,
    var mask: List<TWElementMaskLayer> = emptyList(),
    var shapeFill: TWElementShapeFill? = null,
    var shapeStroke: TWElementShapeStroke? = null,
    val decorations: MutableList<TWElementDecorationOperation> = mutableListOf(),
) {
    constructor(records: List<TWResolvedElementRecord>, direction: LayoutDirection) : this() {
        var hasBorderDecoration = false
        for (record in records) when (record) {
            is TWResolvedElementRecord.Sizing -> sizing = sizing.merged(record.value)
            is TWResolvedElementRecord.Padding ->
                record.value.let { next ->
                    padding =
                        TWBoxInsets(
                            top = next.top ?: padding.top,
                            bottom = next.bottom ?: padding.bottom,
                            left =
                                (if (direction == LayoutDirection.Ltr) next.start else next.end)
                                    ?: next.left
                                    ?: padding.left,
                            right =
                                (if (direction == LayoutDirection.Ltr) next.end else next.start)
                                    ?: next.right
                                    ?: padding.right,
                        )
                }
            is TWResolvedElementRecord.Opacity -> opacity = record.alpha
            is TWResolvedElementRecord.Blend -> blendMode = record.mode
            TWResolvedElementRecord.Isolate -> isolated = true
            is TWResolvedElementRecord.Mask -> mask = record.layers
            is TWResolvedElementRecord.ShapeFill -> shapeFill = record.value
            is TWResolvedElementRecord.ShapeStroke -> shapeStroke = record.value
            is TWResolvedElementRecord.Filter ->
                filters = (filters ?: TWElementFilters()).merged(record.value)
            is TWResolvedElementRecord.BorderInsets -> {
                border = record.value
                hasBorderDecoration = false
            }
            is TWResolvedElementRecord.BoxSizing -> boxSizing = record.value
            is TWResolvedElementRecord.Background -> {
                background = record.value
                decorations.add(TWElementDecorationOperation.Background(record.value))
            }
            is TWResolvedElementRecord.Decoration -> {
                decorations.add(record.operation)
                if (record.operation is TWElementDecorationOperation.Border) {
                    hasBorderDecoration = true
                }
            }
        }
        if (hasBorderDecoration) {
            decorations.resolveElementDecorations(direction).borderInsets(direction)?.let {
                border = it
            }
        }
    }
}

private fun TWElementState.borderSizing(): TWSizing {
    fun selected(value: Dp?, horizontal: Boolean): Dp? = value?.let {
        val p =
            if (horizontal) padding.left.value.toDouble() + padding.right.value
            else padding.top.value.toDouble() + padding.bottom.value
        val b =
            if (horizontal) border.left.value.toDouble() + border.right.value
            else border.top.value.toDouble() + border.bottom.value
        TWBoxAxis.resolve(
                it.value.toDouble(),
                intrinsicContent = 0.0,
                padding = p,
                border = b,
                sizing = boxSizing,
            )
            .borderBox
            .coerceAtMost(Float.MAX_VALUE.toDouble())
            .toFloat()
            .dp
    }
    return sizing.copy(
        width = selected(sizing.width, true),
        height = selected(sizing.height, false),
        minWidth = selected(sizing.minWidth, true),
        maxWidth = selected(sizing.maxWidth, true),
        minHeight = selected(sizing.minHeight, false),
        maxHeight = selected(sizing.maxHeight, false),
    )
}

internal fun Modifier.elementDeclaration(record: TWResolvedElementRecord): Modifier =
    then(TWElementDeclaration(record))

internal interface TWElementRecordElement : Modifier.Element {
    val record: TWResolvedElementRecord
}

private data class TWElementDeclaration(override val record: TWResolvedElementRecord) :
    ModifierNodeElement<TWElementNode>(), TWElementRecordElement {
    override fun create() = TWElementNode(record)

    override fun update(node: TWElementNode) {
        node.updateRecord(record)
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "elementDeclaration"
        properties["record"] = record
    }
}

internal object TWElementScopeKey

/** A common traversal channel shared by own layout and paint consumers. */
internal interface TWElementScopeNode : TraversableNode {
    override val traverseKey: Any
        get() = TWElementScopeKey

    val elementRecord: TWResolvedElementRecord
    val elementGeometry: TWElementGeometry?
}

private class TWElementNode(initial: TWResolvedElementRecord) :
    DelegatingNode(),
    TWElementScopeNode,
    LayoutModifierNode,
    ParentDataModifierNode,
    GlobalPositionAwareModifierNode,
    ModifierLocalModifierNode,
    CompositionLocalConsumerModifierNode {
    private var widthContext: TWFractionContext? = null
    private var heightContext: TWFractionContext? = null
    var record by mutableStateOf(localRecord(initial))
        private set

    fun updateRecord(value: TWResolvedElementRecord) {
        record = localRecord(value)
    }

    private fun allocation(horizontal: Boolean): TWFractionContext {
        val previous = if (horizontal) widthContext else heightContext
        if (previous != null) return previous
        return TWFractionContext().also {
            if (horizontal) widthContext = it else heightContext = it
        }
    }

    private fun localRecord(value: TWResolvedElementRecord): TWResolvedElementRecord {
        if (value !is TWResolvedElementRecord.Sizing) return value
        val size = value.value
        return TWResolvedElementRecord.Sizing(
            size.copy(
                widthFraction = size.widthFraction?.copy(context = allocation(true)),
                heightFraction = size.heightFraction?.copy(context = allocation(false)),
                widthIntrinsic = size.widthIntrinsic?.copy(context = allocation(true)),
                heightIntrinsic = size.heightIntrinsic?.copy(context = allocation(false)),
            ),
        )
    }

    override val elementRecord: TWResolvedElementRecord
        get() = record

    override var elementGeometry: TWElementGeometry? = null
        private set

    private fun first(): Boolean {
        if (!isAttached) return true
        val parent = requireLayoutCoordinates().parentLayoutCoordinates
        var first = true
        traverseAncestors(TWElementScopeKey) { candidate ->
            if (
                candidate.node.isAttached &&
                    candidate.requireLayoutCoordinates().parentLayoutCoordinates === parent
            )
                first = false
            false
        }
        return first
    }

    private fun scopeNodes(): List<TWElementNode> {
        if (!isAttached) return listOf(this)
        val parent = requireLayoutCoordinates().parentLayoutCoordinates
        val nodes = mutableListOf(this)
        traverseDescendants(TWElementScopeKey) { candidate ->
            if (
                !candidate.node.isAttached ||
                    candidate.requireLayoutCoordinates().parentLayoutCoordinates !== parent
            ) {
                TraverseDescendantsAction.SkipSubtreeAndContinueTraversal
            } else {
                nodes += candidate as TWElementNode
                TraverseDescendantsAction.ContinueTraversal
            }
        }
        return nodes
    }

    private fun records(): List<TWResolvedElementRecord> = scopeNodes().map { it.record }

    private val paintX = VerticalAlignmentLine(::minOf)
    private val paintY = HorizontalAlignmentLine(::minOf)
    private val paintOriginLines = mapOf(paintX to 0, paintY to 0)
    private var paintGeometry by mutableStateOf<TWElementGeometry?>(null)

    private fun paintSlots(
        nodes: List<TWElementNode>,
        direction: LayoutDirection,
    ): List<TWElementPaintSlot> {
        val startsInterval = nodes.mapIndexed { index, node ->
            index == 0 ||
                node.requireLayoutCoordinates().parentCoordinates !==
                    nodes[index - 1].requireLayoutCoordinates()
        }
        return elementPaintSlots(nodes.map { it.record }, startsInterval, direction)
    }

    private fun publishPaintGeometry(
        child: androidx.compose.ui.layout.Placeable,
        geometry: TWElementGeometry,
        direction: LayoutDirection,
    ) {
        val nodes = scopeNodes()
        val anchors = paintSlots(nodes, direction).mapTo(mutableSetOf()) { it.index }
        for ((index, node) in nodes.withIndex()) {
            node.paintGeometry =
                when {
                    index !in anchors -> null
                    index == 0 -> geometry
                    else -> {
                        val x = child[node.paintX]
                        val y = child[node.paintY]
                        if (x == AlignmentLine.Unspecified || y == AlignmentLine.Unspecified) null
                        else
                            geometry.translated(
                                -geometry.contentBox.topLeft - Offset(x.toFloat(), y.toFloat()),
                            )
                    }
                }
        }
    }

    override fun onAttach() {
        refreshOwner()
    }

    override fun onDetach() {
        activeFilterPainter?.release()
        activeFilterPainter = null
        hasFixedBackground = false
        refreshOwner()
        widthContext?.clear()
        heightContext?.clear()
    }

    private fun owner(): TWElementNode {
        if (!isAttached) return this
        val parent = requireLayoutCoordinates().parentLayoutCoordinates
        var owner = this
        traverseAncestors(TWElementScopeKey) { candidate ->
            if (
                candidate.node.isAttached &&
                    candidate.requireLayoutCoordinates().parentLayoutCoordinates === parent
            ) {
                if (candidate is TWElementNode) owner = candidate
                true
            } else false
        }
        return owner
    }

    override fun Density.modifyParentData(parentData: Any?): Any? {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        val source = owner()
        val direction = requireLayoutDirection()
        val elementState = TWElementState(source.records(), direction)
        val values =
            elementState
                .borderSizing()
                .copy(
                    widthAllocation = source.allocation(true),
                    heightAllocation = source.allocation(false),
                )
        val topInset = (elementState.padding.top + elementState.border.top).toPx()
        val bottomInset = (elementState.padding.bottom + elementState.border.bottom).toPx()
        val leftInset = (elementState.padding.left + elementState.border.left).toPx()
        val rightInset = (elementState.padding.right + elementState.border.right).toPx()
        val startInset = if (direction == LayoutDirection.Rtl) rightInset else leftInset
        val endInset = if (direction == LayoutDirection.Rtl) leftInset else rightInset
        val edgeInsets = TWSubgridEdgeInsets(topInset, bottomInset, startInset, endInset)
        val data = parentData ?: TWLayoutData()
        data.subgridRows?.setRowInsets(topInset, bottomInset)
        data.subgridColumns?.setColumnInsets(startInset, endInset)
        val overflowHidden =
            (elementState.decorations.lastOrNull { it is TWElementDecorationOperation.Overflow }
                    as? TWElementDecorationOperation.Overflow)
                ?.hidden == true
        return data.copy(
            flex = (data.flex ?: TWFlexCell()).withSizing(values),
            sizing = values,
            subgridEdgeInsets = edgeInsets,
            overflowHidden = overflowHidden,
        )
    }

    private fun refreshOwner() {
        if (!isAttached) return
        val first = owner()
        first.invalidateMeasurement()
        first.invalidatePaint()
        // A retiring first owner cannot invalidate only itself: the surviving nodes
        // previously cached their pass-through draw branch and must become eligible owners.
        val parent = requireLayoutCoordinates().parentLayoutCoordinates
        traverseDescendants(TWElementScopeKey) { candidate ->
            if (
                !candidate.node.isAttached ||
                    candidate.requireLayoutCoordinates().parentLayoutCoordinates !== parent
            )
                TraverseDescendantsAction.SkipSubtreeAndContinueTraversal
            else {
                (candidate as? TWElementNode)?.let {
                    it.invalidateMeasurement()
                    it.invalidatePaint()
                }
                TraverseDescendantsAction.ContinueTraversal
            }
        }
    }

    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): MeasureResult {
        if (!first()) {
            elementGeometry = null
            val child = measurable.measure(constraints)
            val alignmentLines =
                if (record.canAnchorElementPaint()) paintOriginLines else emptyMap()
            return layout(child.width, child.height, alignmentLines) { child.place(0, 0) }
        }
        val state = TWElementState(records(), layoutDirection)
        val p = state.padding
        val b = state.border
        val sizing = state.sizing
        fun pixels(value: Dp) = value.value.toDouble() * density.toDouble()
        val left = pixels(p.left) + pixels(b.left)
        val right = pixels(p.right) + pixels(b.right)
        val top = pixels(p.top) + pixels(b.top)
        val bottom = pixels(p.bottom) + pixels(b.bottom)
        val px = pixels(p.left) + pixels(p.right)
        val py = pixels(p.top) + pixels(p.bottom)
        val bx = pixels(b.left) + pixels(b.right)
        val by = pixels(b.top) + pixels(b.bottom)
        fun limit(value: Double) =
            value.coerceIn(0.0, (Constraints.Infinity - 1).toDouble()).roundToInt()
        fun allocated(horizontal: Boolean): Boolean {
            val context = if (horizontal) widthContext else heightContext
            return (if (horizontal) constraints.hasBoundedWidth
            else constraints.hasBoundedHeight) &&
                (context?.resolution?.allocatedAxis == true ||
                    (if (horizontal) constraints.hasFixedWidth else constraints.hasFixedHeight))
        }
        fun axis(horizontal: Boolean, intrinsic: Int): TWBoxAxis {
            val fixed = if (horizontal) sizing.width else sizing.height
            val fraction = if (horizontal) sizing.widthFraction else sizing.heightFraction
            val maximum = if (horizontal) constraints.maxWidth else constraints.maxHeight
            val context = if (horizontal) widthContext else heightContext
            val reference =
                fraction?.viewportReference
                    ?: context?.resolution?.reference
                    ?: fraction?.context?.resolution?.reference
                    ?: maximum
            val isAllocated = allocated(horizontal)
            val definite =
                if (isAllocated && maximum != Constraints.Infinity) maximum.toDouble()
                else
                    fixed?.let(::pixels)
                        ?: fraction
                            ?.takeIf { reference != Constraints.Infinity }
                            ?.let { reference.toDouble() * it.value }
            return TWBoxAxis.resolve(
                definite,
                minimum =
                    if (isAllocated) null
                    else (if (horizontal) sizing.minWidth else sizing.minHeight)?.let(::pixels),
                maximum =
                    if (isAllocated) null
                    else (if (horizontal) sizing.maxWidth else sizing.maxHeight)?.let(::pixels),
                intrinsicContent = intrinsic.toDouble(),
                padding = if (horizontal) px else py,
                border = if (horizontal) bx else by,
                sizing = if (isAllocated) TW.BoxSizing.Border else state.boxSizing,
                intrinsicKeyword =
                    !isAllocated &&
                        (if (horizontal) sizing.widthIntrinsic else sizing.heightIntrinsic) != null,
            )
        }
        val intrinsicWidth =
            sizing.widthIntrinsic
                ?.takeUnless { allocated(true) }
                ?.let {
                    val cross =
                        if (sizing.height != null) limit(axis(false, 0).content)
                        else constraints.maxHeight
                    if (it.mode == androidx.compose.foundation.layout.IntrinsicSize.Min)
                        measurable.minIntrinsicWidth(cross)
                    else measurable.maxIntrinsicWidth(cross)
                }
        val initialX = axis(true, intrinsicWidth ?: 0)
        val definiteX =
            allocated(true) ||
                sizing.width != null ||
                sizing.widthFraction != null && constraints.hasBoundedWidth ||
                intrinsicWidth != null
        val xInsets = limit(left).toLong() + limit(right).toLong()
        val yInsets = limit(top).toLong() + limit(bottom).toLong()
        fun contentLimit(border: Double, insets: Long) =
            (limit(border).toLong() - insets)
                .coerceAtLeast(0)
                .coerceAtMost((Constraints.Infinity - 1).toLong())
                .toInt()
        val borderBounds = state.borderSizing()
        fun autoRange(horizontal: Boolean, initial: TWBoxAxis, insets: Long): IntRange {
            val nativeMinimum = if (horizontal) constraints.minWidth else constraints.minHeight
            val nativeMaximum = if (horizontal) constraints.maxWidth else constraints.maxHeight
            val authoredMaximum = if (horizontal) borderBounds.maxWidth else borderBounds.maxHeight
            val ownMinimum = contentLimit(initial.borderBox, insets)
            val parentMinimum = (nativeMinimum.toLong() - insets).coerceAtLeast(0).toInt()
            val parentMaximum =
                if (nativeMaximum == Constraints.Infinity) Constraints.Infinity
                else (nativeMaximum.toLong() - insets).coerceAtLeast(0).toInt()
            val ownMaximum =
                authoredMaximum?.let { contentLimit(pixels(it), insets).coerceAtLeast(ownMinimum) }
                    ?: Constraints.Infinity
            val maximum = minOf(parentMaximum, ownMaximum).coerceAtLeast(ownMinimum)
            return minOf(maximum, maxOf(parentMinimum, ownMinimum))..maximum
        }
        val widthRange =
            if (definiteX) contentLimit(initialX.borderBox, xInsets).let { it..it }
            else autoRange(true, initialX, xInsets)
        val offeredWidth = widthRange.last
        val intrinsicHeight =
            sizing.heightIntrinsic
                ?.takeUnless { allocated(false) }
                ?.let {
                    if (it.mode == androidx.compose.foundation.layout.IntrinsicSize.Min)
                        measurable.minIntrinsicHeight(offeredWidth)
                    else measurable.maxIntrinsicHeight(offeredWidth)
                }
        val initialY = axis(false, intrinsicHeight ?: 0)
        val definiteY =
            allocated(false) ||
                sizing.height != null ||
                sizing.heightFraction != null && constraints.hasBoundedHeight ||
                intrinsicHeight != null
        val heightRange =
            if (definiteY) contentLimit(initialY.borderBox, yInsets).let { it..it }
            else autoRange(false, initialY, yInsets)
        val childConstraints =
            Constraints.fitPrioritizingWidth(
                minWidth = widthRange.first,
                maxWidth = widthRange.last,
                minHeight = heightRange.first,
                maxHeight = heightRange.last,
            )
        val child = measurable.measure(childConstraints)
        val finalX = axis(true, intrinsicWidth ?: child.width)
        val finalY = axis(false, intrinsicHeight ?: child.height)
        val native =
            Constraints.fitPrioritizingWidth(0, limit(finalX.borderBox), 0, limit(finalY.borderBox))
        val width = native.maxWidth
        val height = native.maxHeight
        val usedLeft = limit(left).coerceAtMost(width)
        val usedTop = limit(top).coerceAtMost(height)
        val usedRight = limit(right).coerceAtMost(width - usedLeft)
        val usedBottom = limit(bottom).coerceAtMost(height - usedTop)
        val borderLeft = limit(pixels(b.left)).coerceAtMost(width)
        val borderTop = limit(pixels(b.top)).coerceAtMost(height)
        val borderRight = limit(pixels(b.right)).coerceAtMost(width - borderLeft)
        val borderBottom = limit(pixels(b.bottom)).coerceAtMost(height - borderTop)
        // Public Placeable coercion centers a measured box larger than its apparent
        // constrained size. Own CSS boxes overflow from logical start instead.
        val overflowX = (width - constraints.constrainWidth(width)) / 2
        val overflowY = (height - constraints.constrainHeight(height)) / 2
        val originX = if (layoutDirection == LayoutDirection.Ltr) overflowX else -overflowX
        val originY = overflowY
        val geometry =
            TWElementGeometry(
                Rect(
                    (originX + usedLeft).toFloat(),
                    (originY + usedTop).toFloat(),
                    (originX + width - usedRight).toFloat(),
                    (originY + height - usedBottom).toFloat(),
                ),
                Rect(
                    (originX + borderLeft).toFloat(),
                    (originY + borderTop).toFloat(),
                    (originX + width - borderRight).toFloat(),
                    (originY + height - borderBottom).toFloat(),
                ),
                Rect(
                    originX.toFloat(),
                    originY.toFloat(),
                    (originX + width).toFloat(),
                    (originY + height).toFloat(),
                ),
            )
        return layout(width, height) {
            elementGeometry = geometry
            publishPaintGeometry(child, geometry, layoutDirection)
            child.place(originX + usedLeft, originY + usedTop)
        }
    }

    private fun IntrinsicMeasureScope.intrinsicBox(
        measurable: IntrinsicMeasurable,
        available: Int,
        horizontal: Boolean,
        minimum: Boolean,
    ): Int {
        fun native(cross: Int, useMinimum: Boolean) =
            if (horizontal) {
                if (useMinimum) measurable.minIntrinsicWidth(cross)
                else measurable.maxIntrinsicWidth(cross)
            } else {
                if (useMinimum) measurable.minIntrinsicHeight(cross)
                else measurable.maxIntrinsicHeight(cross)
            }
        if (!first()) return native(available, minimum)
        val state = TWElementState(records(), layoutDirection)
        val size = state.sizing
        fun px(value: Dp) = value.value.toDouble() * density
        fun insets(horizontal: Boolean): Pair<Double, Double> =
            if (horizontal)
                (px(state.padding.left) + px(state.padding.right)) to
                    (px(state.border.left) + px(state.border.right))
            else
                (px(state.padding.top) + px(state.padding.bottom)) to
                    (px(state.border.top) + px(state.border.bottom))
        fun bounded(value: Double) =
            value.coerceIn(0.0, (Constraints.Infinity - 1).toDouble()).roundToInt()
        val crossFixed = if (horizontal) size.height else size.width
        val crossFraction = if (horizontal) size.heightFraction else size.widthFraction
        val crossInsets = insets(!horizontal)
        val crossReference =
            crossFraction?.viewportReference ?: crossFraction?.context?.resolution?.reference
        val crossSelected =
            crossFixed?.let(::px)
                ?: crossFraction
                    ?.takeIf { crossReference != null }
                    ?.let { crossReference!!.toDouble() * it.value }
        val cross =
            if (crossSelected != null)
                bounded(
                    TWBoxAxis.resolve(
                            crossSelected,
                            intrinsicContent = 0.0,
                            padding = crossInsets.first,
                            border = crossInsets.second,
                            sizing = state.boxSizing,
                        )
                        .content,
                )
            else if (available == Constraints.Infinity) available
            else bounded(available - crossInsets.first - crossInsets.second)
        val keyword = if (horizontal) size.widthIntrinsic else size.heightIntrinsic
        val natural =
            native(
                cross,
                keyword?.mode == androidx.compose.foundation.layout.IntrinsicSize.Min ||
                    keyword == null && minimum,
            )
        val ownInsets = insets(horizontal)
        val ignoreFixed =
            minimum && allocation(horizontal).resolution?.ignoreFixedForMinIntrinsic == true
        val fixed = if (ignoreFixed) null else if (horizontal) size.width else size.height
        val fraction =
            if (ignoreFixed) null else if (horizontal) size.widthFraction else size.heightFraction
        // Cyclic containing-block percentages do not create intrinsic contributions.
        val selected =
            fixed?.let(::px) ?: fraction?.viewportReference?.let { it.toDouble() * fraction.value }
        return bounded(
            TWBoxAxis.resolve(
                    selected,
                    minimum = (if (horizontal) size.minWidth else size.minHeight)?.let(::px),
                    maximum = (if (horizontal) size.maxWidth else size.maxHeight)?.let(::px),
                    intrinsicContent = natural.toDouble(),
                    padding = ownInsets.first,
                    border = ownInsets.second,
                    sizing = state.boxSizing,
                    intrinsicKeyword = keyword != null,
                )
                .borderBox,
        )
    }

    override fun IntrinsicMeasureScope.minIntrinsicWidth(
        measurable: IntrinsicMeasurable,
        height: Int,
    ) = intrinsicBox(measurable, height, true, true)

    override fun IntrinsicMeasureScope.maxIntrinsicWidth(
        measurable: IntrinsicMeasurable,
        height: Int,
    ) = intrinsicBox(measurable, height, true, false)

    override fun IntrinsicMeasureScope.minIntrinsicHeight(
        measurable: IntrinsicMeasurable,
        width: Int,
    ) = intrinsicBox(measurable, width, false, true)

    override fun IntrinsicMeasureScope.maxIntrinsicHeight(
        measurable: IntrinsicMeasurable,
        width: Int,
    ) = intrinsicBox(measurable, width, false, false)

    override fun onGloballyPositioned(coordinates: LayoutCoordinates) {
        if (!hasFixedBackground) return
        if (first() || paintGeometry != null) invalidatePaint()
    }

    private var hasFixedBackground = false
    private var activeFilterPainter: TWElementFilterPaint? = null

    private fun invalidatePaint() {
        paint.invalidateDrawCache()
    }

    private val paint: CacheDrawModifierNode =
        delegate(
            CacheDrawModifierNode {
                val layoutOwner = owner()
                val nodes = layoutOwner.scopeNodes()
                val isOwner = layoutOwner === this@TWElementNode
                val slots = layoutOwner.paintSlots(nodes, layoutDirection)
                val slot = slots.firstOrNull { nodes[it.index] === this@TWElementNode }
                val geometry = paintGeometry
                if (!isOwner && (slot == null || geometry == null)) {
                    activeFilterPainter?.release()
                    activeFilterPainter = null
                    hasFixedBackground = false
                    return@CacheDrawModifierNode onDrawWithContent { drawContent() }
                }

                val state = TWElementState(nodes.map { it.record }, layoutDirection)
                hasFixedBackground =
                    (slot?.decorations?.hasFixedBackgroundAttachment() == true) ||
                        (isOwner && state.decorations.hasFixedBackgroundAttachment())
                val ownerGeometry =
                    layoutOwner.elementGeometry
                        ?: TWElementGeometry(
                            Rect(0f, 0f, size.width, size.height),
                            Rect(0f, 0f, size.width, size.height),
                            Rect(0f, 0f, size.width, size.height),
                        )
                val origin = if (isOwner) ownerGeometry.contentBox.topLeft else Offset.Zero
                val viewport = if (hasFixedBackground) LocalTWViewportBounds.current else null
                val windowSize =
                    if (hasFixedBackground && viewport == null) {
                        currentValueOf(LocalWindowInfo).containerSize
                    } else {
                        null
                    }
                val painter =
                    if (slot != null && geometry != null) {
                        elementDecorationPaint(
                            slot.decorations,
                            geometry,
                            requireLayoutCoordinates(),
                            slot.borderSides,
                            viewport,
                            windowSize,
                        )
                    } else null
                val shapePainter =
                    if (slot != null && geometry != null && (slot.shapeFill || slot.shapeStroke)) {
                        elementShapePaint(
                            state.shapeFill.takeIf { slot.shapeFill },
                            state.shapeStroke.takeIf { slot.shapeStroke },
                            geometry.contentBox.size,
                        )
                    } else null
                val shapeOffset = geometry?.contentBox?.topLeft?.minus(origin) ?: Offset.Zero
                val clip =
                    painter?.foregroundClip?.let { source ->
                        androidx.compose.ui.graphics.Path().apply {
                            addPath(source)
                            translate(-origin)
                        }
                    }
                var cachedOwnerPaintBounds: Rect? = null
                fun ownerPaintBounds(): Rect =
                    cachedOwnerPaintBounds
                        ?: (if (slots.size == 1 && painter != null) painter.paintBounds
                            else
                                elementDecorationPaint(
                                        state.decorations,
                                        ownerGeometry,
                                        requireLayoutCoordinates(),
                                    )
                                    .paintBounds)
                            .also { cachedOwnerPaintBounds = it }
                activeFilterPainter?.release()
                val filterPainter =
                    if (isOwner)
                        state.filters?.let {
                            elementFilterPaint(it, ownerPaintBounds().translate(-origin))
                        }
                    else null
                activeFilterPainter = filterPainter
                val maskPainter =
                    if (isOwner)
                        elementMaskPaint(
                            state.mask,
                            ownerGeometry.borderBox.translate(-origin),
                        )
                    else null
                val compositePaint =
                    if (isOwner) {
                        val opacity = (state.opacity * 255).roundToInt().coerceIn(0, 255)
                        if (
                            state.isolated || state.blendMode != BlendMode.SrcOver || opacity != 255
                        ) {
                            Paint()
                                .apply { blendMode = state.blendMode }
                                .nativePaint
                                .apply { alpha = opacity }
                        } else null
                    } else null
                val compositeBounds =
                    if (
                        compositePaint != null &&
                            (maskPainter != null || filterPainter != null || clip != null)
                    ) {
                        val base =
                            if (maskPainter != null) ownerGeometry.borderBox.translate(-origin)
                            else ownerPaintBounds().translate(-origin)
                        val pad = if (maskPainter == null) (filterPainter?.padding ?: 0) else 0
                        android.graphics.RectF(
                            base.left - pad,
                            base.top - pad,
                            base.right + pad,
                            base.bottom + pad,
                        )
                    } else null
                onDrawWithContent {
                    val foreground = {
                        shapePainter?.let {
                            translate(shapeOffset.x, shapeOffset.y) { it.fill(this) }
                        }
                        drawContent()
                        shapePainter?.let {
                            translate(shapeOffset.x, shapeOffset.y) { it.stroke(this) }
                        }
                    }
                    val source: () -> Unit = {
                        painter?.let { translate(-origin.x, -origin.y) { it.before(this) } }
                        if (clip == null) foreground() else clipPath(clip) { foreground() }
                        painter?.let { translate(-origin.x, -origin.y) { it.after(this) } }
                    }
                    // Composite the complete filtered and masked native draw chain,
                    // including the paint beneath later caller graphics layers.
                    val canvas = drawContext.canvas.nativeCanvas
                    val layer = compositePaint?.let { canvas.saveLayer(compositeBounds, it) }
                    val filtered = {
                        if (filterPainter == null) source() else filterPainter.draw(this, source)
                    }
                    try {
                        if (maskPainter == null) filtered() else maskPainter(filtered)
                    } finally {
                        if (layer != null) canvas.restoreToCount(layer)
                    }
                }
            },
        )
}

private fun List<TWElementDecorationOperation>.hasFixedBackgroundAttachment(): Boolean = any {
    it is TWElementDecorationOperation.BackgroundLayer &&
        it.paint is TWElementBackgroundLayer.Image &&
        it.paint.attachment == TW.BackgroundAttachment.Fixed
}

private fun TWElementGeometry.translated(offset: Offset) =
    TWElementGeometry(
        contentBox.translate(offset),
        paddingBox.translate(offset),
        borderBox.translate(offset),
    )

public fun Modifier.boxSizing(value: TW.BoxSizing): Modifier =
    elementDeclaration(TWResolvedElementRecord.BoxSizing(value))

public fun Modifier.boxBorder(): Modifier = boxSizing(TW.BoxSizing.Border)

public fun Modifier.boxContent(): Modifier = boxSizing(TW.BoxSizing.Content)

/** Scalar metadata reads the same common owner without owning layout or paint. */
internal fun androidx.compose.ui.node.DelegatableNode.elementBorderSizing(
    value: TWSizing,
): TWSizing {
    if (!node.isAttached) return value
    val parent = requireLayoutCoordinates().parentLayoutCoordinates
    var first: TWElementScopeNode? = null
    traverseAncestors(TWElementScopeKey) { candidate ->
        if (
            candidate.node.isAttached &&
                candidate.requireLayoutCoordinates().parentLayoutCoordinates === parent
        ) {
            first = candidate as TWElementScopeNode
            true
        } else false
    }
    val source = first ?: return value
    val records = mutableListOf(source.elementRecord)
    source.traverseDescendants(TWElementScopeKey) { candidate ->
        if (
            candidate.node.isAttached &&
                candidate.requireLayoutCoordinates().parentLayoutCoordinates === parent
        ) {
            records += (candidate as TWElementScopeNode).elementRecord
            TraverseDescendantsAction.ContinueTraversal
        } else TraverseDescendantsAction.SkipSubtreeAndContinueTraversal
    }
    return TWElementState(records, requireLayoutDirection())
        .also { it.sizing = value }
        .borderSizing()
}
