package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.ParentDataModifier
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.node.traverseAncestors
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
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

private class ResizeGeometry {
    var coordinates: LayoutCoordinates? = null
    var size = IntSize.Zero
    var referenceSize = IntSize.Zero
    var active by mutableStateOf(true)
    var constraints = Constraints()
    var authored = TWSizingDeclaration()
    var minimum = Offset.Zero
    var maximum = Offset(Float.POSITIVE_INFINITY, Float.POSITIVE_INFINITY)

    fun window(position: Offset): Offset? =
        coordinates?.takeIf { it.isAttached }?.localToWindow(position)
}

private data class ResizeMeasureElement(
    val geometry: ResizeGeometry,
    val width: Dp?,
    val height: Dp?,
    val refresh: () -> Unit,
) : ModifierNodeElement<ResizeMeasureNode>() {
    override fun create() = ResizeMeasureNode(this)

    override fun update(node: ResizeMeasureNode) {
        node.element = this
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "resizeMeasure"
    }
}

private object ResizeTraversalKey

private class ResizeMeasureNode(var element: ResizeMeasureElement) :
    Modifier.Node(), LayoutModifierNode, TraversableNode {
    override val traverseKey: Any
        get() = ResizeTraversalKey

    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): MeasureResult {
        val geometry = element.geometry
        val owner = requireLayoutCoordinates().parentLayoutCoordinates
        var active = true
        traverseAncestors(ResizeTraversalKey) { candidate ->
            if (candidate.requireLayoutCoordinates().parentLayoutCoordinates === owner)
                active = false
            false
        }
        geometry.active = active
        if (!active) {
            val child = measurable.measure(constraints)
            return layout(child.width, child.height) { child.placeRelative(0, 0) }
        }
        val declarations = ownedSizingDeclarations()
        geometry.authored =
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
        geometry.constraints = constraints
        element.refresh()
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
                element.width,
                (geometry.size.width - geometry.referenceSize.width).coerceAtLeast(0),
                constraints.minWidth,
                constraints.maxWidth,
                geometry.minimum.x,
                geometry.maximum.x,
            )
        val height =
            axis(
                element.height,
                (geometry.size.height - geometry.referenceSize.height).coerceAtLeast(0),
                constraints.minHeight,
                constraints.maxHeight,
                geometry.minimum.y,
                geometry.maximum.y,
            )
        val child =
            measurable.measure(Constraints(width.first, width.last, height.first, height.last))
        geometry.size = IntSize(child.width, child.height)
        element.refresh()
        return layout(child.width, child.height) { child.placeRelative(0, 0) }
    }
}

// This immutable declaration remains visible to later sizing utilities. The
// composed factory still allocates gesture and size state separately per location.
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
fun Modifier.resize(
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

// Stays composed: allocates per-location resize geometry and user-size state shared across a
// split modifier chain bracketing arbitrary user modifiers (`original`).
private fun Modifier.materializeResize(
    mode: TW.Resize,
    minSize: DpSize,
    maxSize: DpSize,
): Modifier {
    val original = this
    return Modifier.composed {
        val density = LocalDensity.current
        val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
        val geometry = remember { ResizeGeometry() }
        var userWidth by remember { mutableStateOf<Dp?>(null) }
        var userHeight by remember { mutableStateOf<Dp?>(null) }
        val grip = with(density) { 16.dp.toPx() }
        fun inside(point: Offset): Boolean =
            geometry.active &&
                mode != TW.Resize.None &&
                point.y >= geometry.size.height - grip &&
                point.y <= geometry.size.height &&
                if (rtl) point.x >= 0 && point.x <= grip
                else point.x >= geometry.size.width - grip && point.x <= geometry.size.width
        fun change(
            target: Offset,
            horizontal: Boolean = mode.horizontal,
            vertical: Boolean = mode.vertical,
        ) {
            with(density) {
                if (horizontal)
                    userWidth = target.x.coerceIn(geometry.minimum.x, geometry.maximum.x).toDp()
                if (vertical)
                    userHeight = target.y.coerceIn(geometry.minimum.y, geometry.maximum.y).toDp()
            }
        }
        fun refreshLimits() {
            val constraints = geometry.constraints
            val declared = geometry.authored
            val lowWidth = maxOf(minSize.width, declared.minWidth ?: 0.dp)
            val lowHeight = maxOf(minSize.height, declared.minHeight ?: 0.dp)
            val highWidth = maxOf(lowWidth, minOf(maxSize.width, declared.maxWidth ?: Dp.Infinity))
            val highHeight =
                maxOf(lowHeight, minOf(maxSize.height, declared.maxHeight ?: Dp.Infinity))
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
                    (geometry.size.width - geometry.referenceSize.width).coerceAtLeast(0),
                )
            val y =
                bounds(
                    lowHeight,
                    highHeight,
                    constraints.minHeight,
                    constraints.maxHeight,
                    (geometry.size.height - geometry.referenceSize.height).coerceAtLeast(0),
                )
            geometry.minimum = Offset(x.first, y.first)
            geometry.maximum = Offset(x.second, y.second)
        }
        val sized =
            original
                .sizing(
                    TWSizing(
                        width = if (geometry.active) userWidth else null,
                        height = if (geometry.active) userHeight else null,
                    ),
                )
                .recordSizingBox { geometry.referenceSize = it }
        Modifier.onGloballyPositioned {
                geometry.coordinates = it
                refreshLimits()
            }
            .onSizeChanged { geometry.size = it }
            .pointerInput(mode, rtl, minSize, maxSize) {
                awaitEachGesture {
                    val down = awaitFirstDown(pass = PointerEventPass.Initial)
                    if (!inside(down.position)) return@awaitEachGesture
                    val start = geometry.window(down.position) ?: return@awaitEachGesture
                    val initial =
                        Offset(
                            geometry.referenceSize.width.toFloat(),
                            geometry.referenceSize.height.toFloat(),
                        )
                    down.consume()
                    while (true) {
                        val event = awaitPointerEvent(PointerEventPass.Initial)
                        val pointer = event.changes.firstOrNull { it.id == down.id } ?: break
                        if (!pointer.pressed) {
                            pointer.consume()
                            break
                        }
                        val current = geometry.window(pointer.position) ?: break
                        val delta = current - start
                        change(
                            Offset(initial.x + delta.x * if (rtl) -1 else 1, initial.y + delta.y),
                        )
                        pointer.consume()
                    }
                }
            }
            .drawWithContent {
                drawContent()
                if (geometry.active && mode != TW.Resize.None) {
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
            .then(ResizeMeasureElement(geometry, userWidth, userHeight, ::refreshLimits))
            .then(sized)
            .then(
                if (!geometry.active || mode == TW.Resize.None) Modifier
                else
                    Modifier.semantics {
                        val step = with(density) { 10.dp.toPx() }
                        fun action(label: String, horizontal: Boolean, amount: Float) =
                            CustomAccessibilityAction(label) {
                                change(
                                    Offset(
                                        geometry.referenceSize.width +
                                            if (horizontal) amount else 0f,
                                        geometry.referenceSize.height +
                                            if (horizontal) 0f else amount,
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
                    },
            )
    }
}
