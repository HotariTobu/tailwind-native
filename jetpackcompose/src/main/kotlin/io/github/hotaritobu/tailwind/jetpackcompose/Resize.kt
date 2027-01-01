package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerId
import androidx.compose.ui.input.pointer.changedToDown
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.ParentDataModifier
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.GlobalPositionAwareModifierNode
import androidx.compose.ui.node.LayoutAwareModifierNode
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.ParentDataModifierNode
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.node.SemanticsModifierNode
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.node.invalidateMeasurement
import androidx.compose.ui.node.invalidateParentData
import androidx.compose.ui.node.invalidateSemantics
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.node.traverseAncestors
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.SemanticsPropertyReceiver
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

private val ResizeGripInsets = listOf(4.dp, 8.dp, 12.dp)

private val TW.Resize.horizontal
    get() = this == TW.Resize.Both || this == TW.Resize.X || this == TW.Resize.Inline
private val TW.Resize.vertical
    get() = this == TW.Resize.Both || this == TW.Resize.Y || this == TW.Resize.Block

private object ResizeTraversalKey

private data class ResizeElement(
    val mode: TW.Resize,
    val minSize: DpSize,
    val maxSize: DpSize,
) : ModifierNodeElement<ResizeNode>() {
    override fun create(): ResizeNode = ResizeNode(mode, minSize, maxSize)

    override fun update(node: ResizeNode) {
        node.update(mode, minSize, maxSize)
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "resize"
        properties["mode"] = mode
        properties["minSize"] = minSize
        properties["maxSize"] = maxSize
    }
}

private class ResizeNode(
    private var mode: TW.Resize,
    private var minSize: DpSize,
    private var maxSize: DpSize,
) :
    Modifier.Node(),
    LayoutModifierNode,
    ParentDataModifierNode,
    GlobalPositionAwareModifierNode,
    DrawModifierNode,
    PointerInputModifierNode,
    SemanticsModifierNode,
    CompositionLocalConsumerModifierNode,
    TraversableNode {

    override val traverseKey: Any
        get() = ResizeTraversalKey

    private var coordinates: LayoutCoordinates? = null
    private var size: IntSize = IntSize.Zero
    var referenceSize: IntSize = IntSize.Zero
    private var active: Boolean = true
    private var constraints: Constraints = Constraints()
    private var authored: TWSizingDeclaration = TWSizingDeclaration()
    private var minimum: Offset = Offset.Zero
    private var maximum: Offset = Offset(Float.POSITIVE_INFINITY, Float.POSITIVE_INFINITY)
    private var userWidth: Dp? = null
    private var userHeight: Dp? = null

    private var activePointerId: PointerId? = null
    private var dragStartWindow: Offset = Offset.Zero
    private var dragInitialSize: Offset = Offset.Zero

    fun update(mode: TW.Resize, minSize: DpSize, maxSize: DpSize) {
        if (this.mode == mode && this.minSize == minSize && this.maxSize == maxSize) return
        this.mode = mode
        this.minSize = minSize
        this.maxSize = maxSize
        if (isAttached) {
            refreshLimits()
            invalidateMeasurement()
            invalidateDraw()
            invalidateSemantics()
        }
    }

    override fun onDetach() {
        activePointerId = null
        coordinates = null
    }

    private fun window(position: Offset): Offset? =
        coordinates?.takeIf { it.isAttached }?.localToWindow(position)

    private fun isRtl(): Boolean = currentValueOf(LocalLayoutDirection) == LayoutDirection.Rtl

    private fun inside(point: Offset): Boolean {
        val grip = with(currentValueOf(LocalDensity)) { 16.dp.toPx() }
        val rtl = isRtl()
        return active &&
            mode != TW.Resize.None &&
            point.y >= size.height - grip &&
            point.y <= size.height &&
            if (rtl) point.x >= 0 && point.x <= grip
            else point.x >= size.width - grip && point.x <= size.width
    }

    private fun change(
        target: Offset,
        horizontal: Boolean = mode.horizontal,
        vertical: Boolean = mode.vertical,
    ) {
        if (!isAttached) return
        val density = currentValueOf(LocalDensity)
        var changed = false
        with(density) {
            if (horizontal) {
                val next = target.x.coerceIn(minimum.x, maximum.x).toDp()
                if (userWidth != next) {
                    userWidth = next
                    changed = true
                }
            }
            if (vertical) {
                val next = target.y.coerceIn(minimum.y, maximum.y).toDp()
                if (userHeight != next) {
                    userHeight = next
                    changed = true
                }
            }
        }
        if (changed) {
            invalidateParentData()
            invalidateMeasurement()
        }
    }

    private fun refreshLimits(density: Density = currentValueOf(LocalDensity)) {
        val declared = authored
        val lowWidth = maxOf(minSize.width, declared.minWidth ?: 0.dp)
        val lowHeight = maxOf(minSize.height, declared.minHeight ?: 0.dp)
        val highWidth = maxOf(lowWidth, minOf(maxSize.width, declared.maxWidth ?: Dp.Infinity))
        val highHeight = maxOf(lowHeight, minOf(maxSize.height, declared.maxHeight ?: Dp.Infinity))
        fun bounds(
            low: Dp,
            high: Dp,
            minimum: Int,
            maximum: Int,
            inset: Int,
        ): Pair<Float, Float> {
            val hardLow = (minimum - inset).coerceAtLeast(0).toFloat()
            val hardHigh =
                if (maximum == Constraints.Infinity) Float.POSITIVE_INFINITY
                else (maximum - inset).coerceAtLeast(0).toFloat()
            val end = min(with(density) { high.toPx() }, hardHigh)
            return min(end, max(with(density) { low.toPx() }, hardLow)) to end
        }
        val x =
            bounds(
                lowWidth,
                highWidth,
                constraints.minWidth,
                constraints.maxWidth,
                (size.width - referenceSize.width).coerceAtLeast(0),
            )
        val y =
            bounds(
                lowHeight,
                highHeight,
                constraints.minHeight,
                constraints.maxHeight,
                (size.height - referenceSize.height).coerceAtLeast(0),
            )
        minimum = Offset(x.first, y.first)
        maximum = Offset(x.second, y.second)
    }

    override fun Density.modifyParentData(parentData: Any?): Any? {
        if (!active || (userWidth == null && userHeight == null)) return parentData
        if (parentData != null && parentData !is TWLayoutData) return parentData
        val override = TWSizing(width = userWidth, height = userHeight)
        val data = parentData ?: TWLayoutData()
        return data.copy(
            flex = (data.flex ?: TWFlexCell()).withSizing(override),
            sizing = (data.sizing ?: TWSizing()).merged(override),
        )
    }

    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): MeasureResult {
        val owner = requireLayoutCoordinates().parentLayoutCoordinates
        var nextActive = true
        traverseAncestors(ResizeTraversalKey) { candidate ->
            if (candidate.requireLayoutCoordinates().parentLayoutCoordinates === owner) {
                nextActive = false
            }
            false
        }
        if (active != nextActive) {
            active = nextActive
            invalidateDraw()
            invalidateSemantics()
        }
        if (!active) {
            val child = measurable.measure(constraints)
            return layout(child.width, child.height) { child.placeRelative(0, 0) }
        }
        val declarations = ownedSizingDeclarations()
        authored =
            (declarations.before + declarations.after).fold(TWSizingDeclaration()) { result, next ->
                result.copy(
                    minWidth =
                        if (TWSizeProperty.MinWidth in next.declared) next.minWidth
                        else result.minWidth,
                    maxWidth =
                        if (TWSizeProperty.MaxWidth in next.declared) next.maxWidth
                        else result.maxWidth,
                    minHeight =
                        if (TWSizeProperty.MinHeight in next.declared) next.minHeight
                        else result.minHeight,
                    maxHeight =
                        if (TWSizeProperty.MaxHeight in next.declared) next.maxHeight
                        else result.maxHeight,
                    declared = result.declared + next.declared,
                )
            }
        this@ResizeNode.constraints = constraints
        refreshLimits(this)
        fun axis(
            value: Dp?,
            inset: Int,
            minimum: Int,
            maximum: Int,
            low: Float,
            high: Float,
        ): IntRange {
            fun bounded(size: Float): Int =
                if (size.isFinite())
                    (size.toDouble() + inset)
                        .coerceIn(minimum.toDouble(), maximum.toDouble())
                        .roundToInt()
                else maximum
            return if (value != null) bounded(value.toPx().coerceIn(low, high)).let { it..it }
            else minimum..maximum
        }
        val width =
            axis(
                userWidth,
                (size.width - referenceSize.width).coerceAtLeast(0),
                constraints.minWidth,
                constraints.maxWidth,
                minimum.x,
                maximum.x,
            )
        val height =
            axis(
                userHeight,
                (size.height - referenceSize.height).coerceAtLeast(0),
                constraints.minHeight,
                constraints.maxHeight,
                minimum.y,
                maximum.y,
            )
        val child =
            measurable.measure(Constraints(width.first, width.last, height.first, height.last))
        size = IntSize(child.width, child.height)
        refreshLimits(this)
        return layout(child.width, child.height) { child.placeRelative(0, 0) }
    }

    override fun onGloballyPositioned(coordinates: LayoutCoordinates) {
        this.coordinates = coordinates
        if (isAttached) refreshLimits()
    }

    override fun ContentDrawScope.draw() {
        drawContent()
        if (active && mode != TW.Resize.None) {
            val rtl = layoutDirection == LayoutDirection.Rtl
            val sign = if (rtl) -1 else 1
            val edge = if (rtl) 0f else size.width
            for (inset in ResizeGripInsets) {
                drawLine(
                    Color.Gray,
                    Offset(edge - sign * inset.toPx(), size.height - 2.dp.toPx()),
                    Offset(edge - sign * 2.dp.toPx(), size.height - inset.toPx()),
                    strokeWidth = 1.dp.toPx(),
                )
            }
        }
    }

    override fun onPointerEvent(
        pointerEvent: PointerEvent,
        pass: PointerEventPass,
        bounds: IntSize,
    ) {
        if (pass != PointerEventPass.Initial || !isAttached) return
        val currentId = activePointerId
        if (currentId == null) {
            val down = pointerEvent.changes.firstOrNull { it.changedToDown() } ?: return
            if (!inside(down.position)) return
            val start = window(down.position) ?: return
            activePointerId = down.id
            dragStartWindow = start
            dragInitialSize = Offset(referenceSize.width.toFloat(), referenceSize.height.toFloat())
            down.consume()
        } else {
            val pointer = pointerEvent.changes.firstOrNull { it.id == currentId }
            if (pointer == null) {
                activePointerId = null
                return
            }
            if (!pointer.pressed) {
                pointer.consume()
                activePointerId = null
                return
            }
            val current = window(pointer.position)
            if (current == null) {
                activePointerId = null
                return
            }
            val rtl = isRtl()
            val delta = current - dragStartWindow
            change(
                Offset(
                    dragInitialSize.x + delta.x * if (rtl) -1 else 1,
                    dragInitialSize.y + delta.y,
                ),
            )
            pointer.consume()
        }
    }

    override fun onCancelPointerInput() {
        activePointerId = null
    }

    override fun SemanticsPropertyReceiver.applySemantics() {
        if (!active || mode == TW.Resize.None || !isAttached) return
        val step = with(currentValueOf(LocalDensity)) { 10.dp.toPx() }
        fun action(label: String, horizontal: Boolean, amount: Float) =
            CustomAccessibilityAction(label) {
                change(
                    Offset(
                        referenceSize.width + if (horizontal) amount else 0f,
                        referenceSize.height + if (horizontal) 0f else amount,
                    ),
                    horizontal,
                    !horizontal,
                )
                true
            }
        customActions = buildList {
            if (mode.horizontal) {
                add(action("Increase width", true, step))
                add(action("Decrease width", true, -step))
            }
            if (mode.vertical) {
                add(action("Increase height", false, step))
                add(action("Decrease height", false, -step))
            }
        }
    }
}

private data object ResizeReferenceBoxElement : ModifierNodeElement<ResizeReferenceBoxNode>() {
    override fun create(): ResizeReferenceBoxNode = ResizeReferenceBoxNode()

    override fun update(node: ResizeReferenceBoxNode) {}

    override fun InspectorInfo.inspectableProperties() {
        name = "resizeReferenceBox"
    }
}

private class ResizeReferenceBoxNode : Modifier.Node(), LayoutAwareModifierNode {
    override fun onRemeasured(size: IntSize) {
        if (!isAttached) return
        val owner = requireLayoutCoordinates().parentLayoutCoordinates
        traverseAncestors(ResizeTraversalKey) { candidate ->
            if (candidate.requireLayoutCoordinates().parentLayoutCoordinates === owner) {
                (candidate as? ResizeNode)?.referenceSize = size
                true
            } else {
                false
            }
        }
    }
}

// This immutable declaration remains visible to later sizing utilities. Each attached
// ResizeNode allocates its own geometry and user-size state per layout location.
internal data class TWResizeDeclaration(
    val source: Modifier,
    val mode: TW.Resize,
    val minimum: DpSize,
    val maximum: DpSize,
) : ParentDataModifier {
    val factory: Modifier = source.materializeResize(mode, minimum, maximum)

    override fun Density.modifyParentData(parentData: Any?): Any? = parentData

    fun ownsFactory(element: Modifier.Element): Boolean = factory.any { it === element }
}

internal fun Modifier.replayResize(declaration: TWResizeDeclaration): Modifier {
    val updated = declaration.copy(source = this)
    return updated.then(updated.factory)
}

internal fun Modifier.withoutResizeDeclaration(): Modifier {
    val declarations = mutableListOf<TWResizeDeclaration>()
    return foldIn<Modifier>(Modifier) { chain, element ->
        when {
            declarations.any { it.ownsFactory(element) } -> chain
            element is TWResizeDeclaration -> {
                declarations += element
                chain.then(element.source)
            }
            else -> chain.then(element)
        }
    }
}

/**
 * Adds a corner resize grip with per-location size state. Inline/block use native horizontal text
 * flow. minSize/maxSize limit user resizing; an untouched axis keeps its native authored layout.
 */
public fun Modifier.resize(
    mode: TW.Resize = TW.Resize.Both,
    minSize: DpSize = DpSize.Zero,
    maxSize: DpSize = DpSize(Dp.Infinity, Dp.Infinity),
): Modifier {
    require(
        minSize.width.value.isFinite() &&
            minSize.height.value.isFinite() &&
            minSize.width.value >= 0 &&
            minSize.height.value >= 0 &&
            maxSize.width.value >= 0 &&
            maxSize.height.value >= 0,
    ) {
        "Resize limits must be nonnegative; minimum dimensions must be finite"
    }
    val declaration = TWResizeDeclaration(withoutResizeDeclaration(), mode, minSize, maxSize)
    return declaration.then(declaration.factory)
}

private fun Modifier.materializeResize(
    mode: TW.Resize,
    minSize: DpSize,
    maxSize: DpSize,
): Modifier {
    val withReference = insertSizingBoxMarker(ResizeReferenceBoxElement)
    return ResizeElement(mode, minSize, maxSize).then(withReference)
}
