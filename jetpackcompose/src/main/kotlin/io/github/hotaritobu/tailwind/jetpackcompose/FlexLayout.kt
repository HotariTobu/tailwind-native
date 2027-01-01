package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.ParentDataModifier
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt

internal data class TWFlexCell(
    val grow: Double = 0.0,
    val shrink: Double = 1.0,
    val basis: TW.FlexBasis = TW.FlexBasis.Auto,
    val order: Int = 0,
    val alignment: TW.Align? = null,
    val alignmentSafe: Boolean? = null,
    val width: Dp? = null,
    val height: Dp? = null,
    val minWidth: Dp = 0.dp,
    val minHeight: Dp = 0.dp,
    val minWidthExplicit: Boolean = false,
    val minHeightExplicit: Boolean = false,
    val maxWidth: Dp = Dp.Infinity,
    val maxHeight: Dp = Dp.Infinity,
    val widthFraction: TWFraction? = null,
    val heightFraction: TWFraction? = null,
    val widthIntrinsic: TWIntrinsic? = null,
    val heightIntrinsic: TWIntrinsic? = null,
    val widthAllocation: TWFractionContext? = null,
    val heightAllocation: TWFractionContext? = null,
) : ParentDataModifier {
    override fun Density.modifyParentData(parentData: Any?): Any {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        val data = parentData ?: TWLayoutData()
        return data.copy(
            flex = data.sizing?.let { this@TWFlexCell.withSizing(it) } ?: this@TWFlexCell,
        )
    }
}

/** Item sizing and placement for the standard Layout composable using TW.flexLayout. */
public fun Modifier.flexItem(
    grow: Double = 0.0,
    shrink: Double = 1.0,
    basis: TW.FlexBasis = TW.FlexBasis.Auto,
    order: Int = 0,
    alignment: TW.Align? = null,
    safe: Boolean = false,
): Modifier {
    require(grow.isFinite() && grow >= 0 && shrink.isFinite() && shrink >= 0) {
        "Invalid flex factors"
    }
    val item =
        TWFlexCell(grow, shrink, basis, order, alignment, if (alignment != null) safe else null)
            .withSizing(this.sizing())
    return then(item)
}

internal data class TWFlexLength(
    val basis: Double,
    val grow: Double,
    val shrink: Double,
    val minimum: Double = 0.0,
    val maximum: Double = Double.POSITIVE_INFINITY,
)

internal fun flexLengths(items: List<TWFlexLength>, available: Double, gap: Double): List<Double> {
    val bases = items.map { it.basis.coerceAtLeast(0.0) }
    val sizes =
        items
            .mapIndexed { i, item -> bases[i].coerceIn(item.minimum, item.maximum) }
            .toMutableList()
    val gaps = gap * (items.size - 1).coerceAtLeast(0)
    val growing = sizes.sum() + gaps < available
    val active =
        items.indices
            .filter {
                (if (growing) items[it].grow else items[it].shrink) > 0 &&
                    (if (growing) bases[it] <= sizes[it] else bases[it] >= sizes[it])
            }
            .toMutableSet()
    val initialFree =
        available - items.indices.sumOf { if (it in active) bases[it] else sizes[it] } - gaps
    while (active.isNotEmpty()) {
        var free =
            available -
                items.indices.filter { it !in active }.sumOf { sizes[it] } -
                active.sumOf { bases[it] } -
                gaps
        val factors = active.sumOf { if (growing) items[it].grow else items[it].shrink }
        if (factors < 1 && kotlin.math.abs(initialFree * factors) < kotlin.math.abs(free))
            free = initialFree * factors
        val total = active.sumOf { if (growing) items[it].grow else items[it].shrink * bases[it] }
        if (total <= 0) break
        val violations = active.associateWith {
            val item = items[it]
            val target =
                bases[it] + free * (if (growing) item.grow else item.shrink * bases[it]) / total
            sizes[it] = target.coerceIn(item.minimum, item.maximum)
            sizes[it] - target
        }
        val violation = violations.values.sum()
        if (kotlin.math.abs(violation) < 0.000001) break
        val frozen = active.filter {
            if (violation > 0) violations.getValue(it) > 0 else violations.getValue(it) < 0
        }
        if (frozen.isEmpty()) break
        active.removeAll(frozen.toSet())
    }
    return sizes
}

private data class FlexAuto(
    val before: Boolean,
    val after: Boolean,
    val crossBefore: Boolean,
    val crossAfter: Boolean,
) {
    val mainCount
        get() = (if (before) 1 else 0) + (if (after) 1 else 0)

    val crossCount
        get() = (if (crossBefore) 1 else 0) + (if (crossAfter) 1 else 0)
}

private fun autoMargins(
    edges: Set<TW.Edge>,
    horizontal: Boolean,
    reverse: Boolean,
    crossReverse: Boolean,
    rtl: Boolean,
): FlexAuto {
    val leading = TW.Edge.Start in edges || (if (rtl) TW.Edge.Right else TW.Edge.Left) in edges
    val trailing = TW.Edge.End in edges || (if (rtl) TW.Edge.Left else TW.Edge.Right) in edges
    val before = if (horizontal) leading else TW.Edge.Top in edges
    val after = if (horizontal) trailing else TW.Edge.Bottom in edges
    val crossBefore = if (horizontal) TW.Edge.Top in edges else leading
    val crossAfter = if (horizontal) TW.Edge.Bottom in edges else trailing
    return FlexAuto(
        if (reverse) after else before,
        if (reverse) before else after,
        if (crossReverse) crossAfter else crossBefore,
        if (crossReverse) crossBefore else crossAfter,
    )
}

private fun flexDistribution(mode: TW.Justify, free: Double, count: Int): Pair<Double, Double> =
    when (mode) {
        TW.Justify.Start,
        TW.Justify.Stretch -> 0.0 to 0.0
        TW.Justify.End -> free to 0.0
        TW.Justify.Center -> free / 2 to 0.0
        TW.Justify.Between -> 0.0 to if (count > 1) free.coerceAtLeast(0.0) / (count - 1) else 0.0
        TW.Justify.Around ->
            (free.coerceAtLeast(0.0) / (2 * count.coerceAtLeast(1))) to
                (free.coerceAtLeast(0.0) / count.coerceAtLeast(1))
        TW.Justify.Evenly ->
            (free.coerceAtLeast(0.0) / (count + 1)) to (free.coerceAtLeast(0.0) / (count + 1))
    }

private fun flexAbsoluteOffset(
    parent: IntSize,
    child: IntSize,
    direction: TW.FlexDirection,
    wrap: TW.FlexWrap,
    justify: TW.Justify,
    alignment: TW.Align,
    rtl: Boolean,
    justifySafe: Boolean,
    alignmentSafe: Boolean,
): IntOffset {
    val horizontal = direction == TW.FlexDirection.Row || direction == TW.FlexDirection.RowReverse
    val reverse =
        direction == TW.FlexDirection.RowReverse || direction == TW.FlexDirection.ColumnReverse
    val mainFree =
        (if (horizontal) parent.width - child.width else parent.height - child.height).toDouble()
    val crossFree =
        (if (horizontal) parent.height - child.height else parent.width - child.width).toDouble()
    val mode = if (justifySafe && mainFree < 0) TW.Justify.Start else justify
    val safe =
        mainFree < 0 &&
            (mode == TW.Justify.Between || mode == TW.Justify.Around || mode == TW.Justify.Evenly)
    var main = flexDistribution(mode, mainFree, 1).first
    if (reverse && !safe) main = mainFree - main
    val crossAlignment =
        if (
            alignmentSafe &&
                crossFree < 0 &&
                (alignment == TW.Align.Center || alignment == TW.Align.End)
        )
            TW.Align.Start
        else alignment
    val cross =
        when (crossAlignment) {
            TW.Align.Center -> crossFree / 2
            TW.Align.Start -> if (wrap == TW.FlexWrap.WrapReverse) crossFree else 0.0
            TW.Align.End -> if (wrap == TW.FlexWrap.WrapReverse) 0.0 else crossFree
            TW.Align.Stretch,
            TW.Align.Baseline -> 0.0
        }
    val logicalX = (if (horizontal) main else cross).roundToInt()
    return IntOffset(
        if (rtl) parent.width - logicalX - child.width else logicalX,
        (if (horizontal) cross else main).roundToInt(),
    )
}

private data class FlexLine(
    val indices: List<Int>,
    val lengths: List<Double>,
    var cross: Int,
    var baseline: Int = 0,
) {
    val pixelLengths =
        lengths
            .runningFold(0.0) { total, length -> total + length }
            .zipWithNext { start, end -> end.roundToInt() - start.roundToInt() }
}

/** Flex measure policy for the native Layout composable, including auto margins. */
@Composable
public fun TW.flexLayout(
    direction: TW.FlexDirection = TW.FlexDirection.Row,
    wrap: TW.FlexWrap = TW.FlexWrap.NoWrap,
    gap: Number = 0,
    gapX: Number = gap,
    gapY: Number = gap,
    justify: TW.Justify = TW.Justify.Start,
    items: TW.Align = TW.Align.Stretch,
    contentAlignment: TW.AlignContent = TW.AlignContent.Stretch,
    gapTheme: TW.ThemeLength? = null,
    gapXTheme: TW.ThemeLength? = null,
    gapYTheme: TW.ThemeLength? = null,
    justifySafe: Boolean = false,
    alignSafe: Boolean = false,
    itemsSafe: Boolean = false,
): MeasurePolicy {
    val xGap =
        gapXTheme?.let { TW.length(it).dp }
            ?: gapTheme?.let { TW.length(it).dp }
            ?: TW.spacing(gapX)
    val yGap =
        gapYTheme?.let { TW.length(it).dp }
            ?: gapTheme?.let { TW.length(it).dp }
            ?: TW.spacing(gapY)
    return remember(
        direction,
        wrap,
        xGap,
        yGap,
        justify,
        items,
        contentAlignment,
        justifySafe,
        alignSafe,
        itemsSafe,
    ) {
        object : MeasurePolicy {
                private fun IntrinsicMeasurable.safeMinW(height: Int): Int =
                    try {
                        minIntrinsicWidth(height)
                    } catch (_: IllegalStateException) {
                        0
                    }

                private fun IntrinsicMeasurable.safeMinH(width: Int): Int =
                    try {
                        minIntrinsicHeight(width)
                    } catch (_: IllegalStateException) {
                        0
                    }

                override fun IntrinsicMeasureScope.minIntrinsicWidth(
                    measurables: List<IntrinsicMeasurable>,
                    height: Int,
                ): Int {
                    val items = measurables.filter {
                        (it.parentData as? TWLayoutData)?.absolute == null
                    }
                    val horizontal =
                        direction == TW.FlexDirection.Row ||
                            direction == TW.FlexDirection.RowReverse
                    return if (!horizontal || wrap != TW.FlexWrap.NoWrap) {
                        items.maxOfOrNull { it.safeMinW(height) } ?: 0
                    } else {
                        items.sumOf { it.safeMinW(height) } +
                            xGap.roundToPx() * (items.size - 1).coerceAtLeast(0)
                    }
                }

                override fun IntrinsicMeasureScope.minIntrinsicHeight(
                    measurables: List<IntrinsicMeasurable>,
                    width: Int,
                ): Int {
                    val items = measurables.filter {
                        (it.parentData as? TWLayoutData)?.absolute == null
                    }
                    val horizontal =
                        direction == TW.FlexDirection.Row ||
                            direction == TW.FlexDirection.RowReverse
                    return if (horizontal || wrap != TW.FlexWrap.NoWrap) {
                        items.maxOfOrNull { it.safeMinH(width) } ?: 0
                    } else {
                        items.sumOf { it.safeMinH(width) } +
                            yGap.roundToPx() * (items.size - 1).coerceAtLeast(0)
                    }
                }

                override fun MeasureScope.measure(
                    allMeasurables: List<Measurable>,
                    constraints: Constraints,
                ): MeasureResult {
                    val measurables = allMeasurables.filter {
                        (it.parentData as? TWLayoutData)?.absolute == null
                    }
                    val positioned = allMeasurables.filter {
                        (it.parentData as? TWLayoutData)?.absolute != null
                    }
                    val horizontal =
                        direction == TW.FlexDirection.Row ||
                            direction == TW.FlexDirection.RowReverse
                    val reverse =
                        direction == TW.FlexDirection.RowReverse ||
                            direction == TW.FlexDirection.ColumnReverse
                    val crossReverse = wrap == TW.FlexWrap.WrapReverse
                    val mainMax = if (horizontal) constraints.maxWidth else constraints.maxHeight
                    val crossMax = if (horizontal) constraints.maxHeight else constraints.maxWidth
                    val mainMin = if (horizontal) constraints.minWidth else constraints.minHeight
                    val crossMin = if (horizontal) constraints.minHeight else constraints.minWidth
                    val mainGap = (if (horizontal) xGap else yGap).roundToPx()
                    val crossGap = (if (horizontal) yGap else xGap).roundToPx()
                    val data = measurables.map { it.parentData as? TWLayoutData ?: TWLayoutData() }
                    val cells = data.map { it.flex ?: TWFlexCell() }
                    // Provisional intrinsic queries must not publish a different allocation
                    // into a context observed by the same native measure pass.
                    val allocationContexts =
                        cells
                            .flatMap {
                                listOfNotNull(
                                    it.widthAllocation,
                                    it.heightAllocation,
                                    it.widthIntrinsic?.context,
                                    it.heightIntrinsic?.context,
                                    it.widthFraction?.context,
                                    it.heightFraction?.context,
                                )
                            }
                            .distinct()
                    val allocationQueries = allocationContexts.map { it.beginQuery() }
                    val finalAllocations = linkedMapOf<TWFractionContext, TWFractionResolution>()
                    return try {
                        cells.forEach {
                            it.widthAllocation?.resolve(
                                horizontal,
                                constraints.maxWidth.takeUnless { it == Constraints.Infinity },
                            )
                            it.heightAllocation?.resolve(
                                !horizontal,
                                constraints.maxHeight.takeUnless { it == Constraints.Infinity },
                            )
                            it.widthIntrinsic
                                ?.context
                                ?.resolve(
                                    horizontal,
                                    constraints.maxWidth.takeUnless { it == Constraints.Infinity },
                                )
                            it.heightIntrinsic
                                ?.context
                                ?.resolve(
                                    !horizontal,
                                    constraints.maxHeight.takeUnless { it == Constraints.Infinity },
                                )
                            it.widthFraction
                                ?.context
                                ?.resolve(
                                    horizontal,
                                    constraints.maxWidth.takeUnless { it == Constraints.Infinity },
                                )
                            it.heightFraction
                                ?.context
                                ?.resolve(
                                    !horizontal,
                                    constraints.maxHeight.takeUnless { it == Constraints.Infinity },
                                )
                        }
                        val autos = data.map {
                            autoMargins(
                                it.autoMargins ?: emptySet(),
                                horizontal,
                                reverse,
                                crossReverse,
                                layoutDirection == LayoutDirection.Rtl,
                            )
                        }
                        fun Dp.pixels() =
                            if (this == Dp.Infinity) Double.POSITIVE_INFINITY else toPx().toDouble()
                        val rawMaxima = cells.map {
                            (if (horizontal) it.maxWidth else it.maxHeight).pixels()
                        }
                        val minima = cells.mapIndexed { i, cell ->
                            val explicit =
                                if (horizontal) cell.minWidthExplicit else cell.minHeightExplicit
                            if (explicit) {
                                (if (horizontal) cell.minWidth else cell.minHeight).pixels()
                            } else if (data[i].overflowHidden) {
                                0.0
                            } else {
                                val mainContext =
                                    if (horizontal) {
                                        cell.widthAllocation
                                            ?: cell.widthFraction?.context
                                            ?: cell.widthIntrinsic?.context
                                    } else {
                                        cell.heightAllocation
                                            ?: cell.heightFraction?.context
                                            ?: cell.heightIntrinsic?.context
                                    }
                                val contentSize = run {
                                    val minQuery = mainContext?.beginQuery()
                                    try {
                                        mainContext?.resolve(
                                            true,
                                            (if (horizontal) constraints.maxWidth
                                                else constraints.maxHeight)
                                                .takeUnless { it == Constraints.Infinity },
                                            ignoreFixedForMinIntrinsic = true,
                                        )
                                        (if (horizontal) {
                                                measurables[i].safeMinIntrinsicWidth(crossMax, 0)
                                            } else {
                                                measurables[i].safeMinIntrinsicHeight(crossMax, 0)
                                            })
                                            .toDouble()
                                    } finally {
                                        minQuery?.close()
                                    }
                                }
                                val specifiedSize =
                                    (if (horizontal) cell.widthFraction else cell.heightFraction)
                                        ?.takeIf {
                                            it.viewportReference != null ||
                                                mainMax != Constraints.Infinity
                                        }
                                        ?.let {
                                            (it.viewportReference ?: mainMax) * it.value.toDouble()
                                        } ?: (if (horizontal) cell.width else cell.height)?.pixels()
                                val autoMin =
                                    if (specifiedSize != null) minOf(contentSize, specifiedSize)
                                    else contentSize
                                minOf(autoMin, rawMaxima[i]).coerceAtLeast(0.0)
                            }
                        }
                        val maxima = cells.mapIndexed { i, _ ->
                            rawMaxima[i].coerceAtLeast(minima[i])
                        }
                        val bases = cells.mapIndexed { i, cell ->
                            val fallbackMain = if (mainMax != Constraints.Infinity) mainMax else 0
                            when (val basis = cell.basis) {
                                is TW.FlexBasis.Spacing -> TW.spacing(basis.value).pixels()
                                is TW.FlexBasis.Fraction ->
                                    if (mainMax != Constraints.Infinity) mainMax * basis.value
                                    else
                                        (if (horizontal)
                                                measurables[i].safeMaxIntrinsicWidth(
                                                    crossMax,
                                                    fallbackMain,
                                                )
                                            else
                                                measurables[i].safeMaxIntrinsicHeight(
                                                    crossMax,
                                                    fallbackMain,
                                                ))
                                            .toDouble()
                                TW.FlexBasis.Auto ->
                                    (if (horizontal) cell.widthFraction else cell.heightFraction)
                                        ?.takeIf {
                                            it.viewportReference != null ||
                                                mainMax != Constraints.Infinity
                                        }
                                        ?.let {
                                            (it.viewportReference ?: mainMax) * it.value.toDouble()
                                        }
                                        ?: (if (horizontal)
                                                measurables[i].safeMaxIntrinsicWidth(
                                                    crossMax,
                                                    fallbackMain,
                                                )
                                            else
                                                measurables[i].safeMaxIntrinsicHeight(
                                                    crossMax,
                                                    fallbackMain,
                                                ))
                                            .toDouble()
                            }
                        }
                        val groups = mutableListOf<MutableList<Int>>()
                        var used = 0.0
                        measurables.indices
                            .sortedWith(compareBy<Int> { cells[it].order }.thenBy { it })
                            .forEach { i ->
                                val hypothetical = bases[i].coerceIn(minima[i], maxima[i])
                                if (groups.isEmpty()) groups.add(mutableListOf())
                                if (
                                    wrap != TW.FlexWrap.NoWrap &&
                                        mainMax != Constraints.Infinity &&
                                        groups.last().isNotEmpty() &&
                                        used + mainGap + hypothetical > mainMax
                                ) {
                                    groups.add(mutableListOf())
                                    used = 0.0
                                }
                                if (groups.last().isNotEmpty()) used += mainGap
                                groups.last().add(i)
                                used += hypothetical
                            }
                        val naturalMain =
                            groups.maxOfOrNull { group ->
                                group.sumOf { bases[it].coerceIn(minima[it], maxima[it]) } +
                                    mainGap * (group.size - 1)
                            } ?: 0.0
                        val mainSize =
                            if (
                                mainMax == Constraints.Infinity ||
                                    (!horizontal && mainMin != mainMax)
                            ) {
                                naturalMain.roundToInt().coerceIn(mainMin, mainMax)
                            } else {
                                mainMax
                            }
                        val intrinsicCrossSizes = IntArray(measurables.size)
                        val lines = groups.map { group ->
                            val lengths =
                                flexLengths(
                                    group.map {
                                        TWFlexLength(
                                            bases[it],
                                            cells[it].grow,
                                            cells[it].shrink,
                                            minima[it],
                                            maxima[it],
                                        )
                                    },
                                    mainSize.toDouble(),
                                    mainGap.toDouble(),
                                )
                            val naturalCross =
                                group.indices.maxOfOrNull { offset ->
                                    val i = group[offset]
                                    val cell = cells[i]
                                    val minimum =
                                        (if (horizontal) cell.minHeight else cell.minWidth).pixels()
                                    val maximum =
                                        (if (horizontal) cell.maxHeight else cell.maxWidth)
                                            .pixels()
                                            .coerceAtLeast(minimum)
                                    val fraction =
                                        if (horizontal) cell.heightFraction else cell.widthFraction
                                    (fraction
                                            ?.takeIf {
                                                it.viewportReference != null ||
                                                    crossMax != Constraints.Infinity
                                            }
                                            ?.let {
                                                (it.viewportReference ?: crossMax) *
                                                    it.value.toDouble()
                                            }
                                            ?: (if (horizontal)
                                                    measurables[i].maxIntrinsicHeight(
                                                        lengths[offset].roundToInt(),
                                                    )
                                                else
                                                    measurables[i].maxIntrinsicWidth(
                                                        lengths[offset].roundToInt(),
                                                    ))
                                                .toDouble())
                                        .coerceIn(minimum, maximum)
                                        .roundToInt()
                                        .also { intrinsicCrossSizes[i] = it }
                                } ?: 0
                            FlexLine(group, lengths, naturalCross)
                        }
                        val naturalCross =
                            lines.sumOf { it.cross } + crossGap * (lines.size - 1).coerceAtLeast(0)
                        val fixedCross = crossMin == crossMax
                        var crossSize = naturalCross.coerceIn(crossMin, crossMax)
                        if (wrap == TW.FlexWrap.NoWrap) lines.firstOrNull()?.cross = crossSize
                        else if (
                            contentAlignment == TW.AlignContent.Stretch &&
                                lines.isNotEmpty() &&
                                crossSize > naturalCross
                        ) {
                            val extra = crossSize - naturalCross
                            lines.forEachIndexed { i, line ->
                                line.cross +=
                                    (extra * (i + 1) / lines.size) - (extra * i / lines.size)
                            }
                        }
                        val placeables = arrayOfNulls<Placeable>(measurables.size)
                        lines.forEach { line ->
                            val measureStretched = mutableListOf<() -> Unit>()
                            line.indices.forEachIndexed { offset, i ->
                                val cell = cells[i]
                                val alignment = cell.alignment ?: items
                                val preferred = if (horizontal) cell.height else cell.width
                                val fraction =
                                    if (horizontal) cell.heightFraction else cell.widthFraction
                                val fixedFraction =
                                    (if (horizontal) cell.heightIntrinsic
                                    else cell.widthIntrinsic) != null ||
                                        (fraction != null &&
                                            (fraction.viewportReference != null ||
                                                crossMax != Constraints.Infinity))
                                val minimum =
                                    (if (horizontal) cell.minHeight else cell.minWidth).pixels()
                                val maximum =
                                    (if (horizontal) cell.maxHeight else cell.maxWidth)
                                        .pixels()
                                        .coerceAtLeast(minimum)
                                val stretched =
                                    alignment == TW.Align.Stretch &&
                                        autos[i].crossCount == 0 &&
                                        preferred == null &&
                                        !fixedFraction
                                val measureChild = {
                                    val fixedCross =
                                        (if (preferred != null || fixedFraction)
                                                intrinsicCrossSizes[i].toDouble()
                                            else if (stretched) line.cross.toDouble() else null)
                                            ?.coerceIn(minimum, maximum)
                                            ?.roundToInt()
                                    val main = line.pixelLengths[offset]
                                    val crossLow = fixedCross ?: minimum.roundToInt()
                                    val constrainedCrossHigh =
                                        if (
                                            !horizontal &&
                                                crossMax != Constraints.Infinity &&
                                                intrinsicCrossSizes[i] > crossMax
                                        ) {
                                            crossMax
                                        } else {
                                            Constraints.Infinity
                                        }
                                    val crossHigh =
                                        fixedCross
                                            ?: (if (maximum.isFinite()) {
                                                    minOf(
                                                        maximum.roundToInt(),
                                                        constrainedCrossHigh,
                                                    )
                                                } else {
                                                    constrainedCrossHigh
                                                })
                                                .coerceAtLeast(crossLow)
                                    val childConstraints =
                                        if (horizontal) Constraints(main, main, crossLow, crossHigh)
                                        else Constraints(crossLow, crossHigh, main, main)
                                    fun allocate(
                                        context: TWFractionContext?,
                                        axis: Boolean,
                                        reference: Int?,
                                    ) {
                                        if (context != null) {
                                            context.resolve(axis, reference)
                                            finalAllocations[context] =
                                                TWFractionResolution(axis, reference)
                                        }
                                    }
                                    val maxWidthRef =
                                        constraints.maxWidth.takeUnless {
                                            it == Constraints.Infinity
                                        }
                                    val maxHeightRef =
                                        constraints.maxHeight.takeUnless {
                                            it == Constraints.Infinity
                                        }
                                    allocate(
                                        cell.widthAllocation,
                                        horizontal || fixedCross != null,
                                        maxWidthRef,
                                    )
                                    allocate(
                                        cell.heightAllocation,
                                        !horizontal || fixedCross != null,
                                        maxHeightRef,
                                    )
                                    allocate(cell.widthIntrinsic?.context, horizontal, maxWidthRef)
                                    allocate(
                                        cell.heightIntrinsic?.context,
                                        !horizontal,
                                        maxHeightRef,
                                    )
                                    allocate(cell.widthFraction?.context, horizontal, maxWidthRef)
                                    allocate(
                                        cell.heightFraction?.context,
                                        !horizontal,
                                        maxHeightRef,
                                    )
                                    placeables[i] = measurables[i].measure(childConstraints)
                                }
                                // Baseline ascent/descent can enlarge the line. Measure stretched
                                // siblings
                                // only
                                // after that native information is available, while still measuring
                                // each
                                // child
                                // once.
                                if (stretched) measureStretched.add(measureChild)
                                else measureChild()
                            }
                            if (horizontal) {
                                val baselineItems =
                                    line.indices.filter {
                                        (cells[it].alignment ?: items) == TW.Align.Baseline &&
                                            autos[it].crossCount == 0
                                    }
                                fun baseline(i: Int): Int =
                                    placeables[i]!![FirstBaseline].takeUnless {
                                        it == androidx.compose.ui.layout.AlignmentLine.Unspecified
                                    } ?: placeables[i]!!.measuredHeight
                                line.baseline = baselineItems.maxOfOrNull { baseline(it) } ?: 0
                                val descent =
                                    baselineItems.maxOfOrNull {
                                        placeables[it]!!.measuredHeight - baseline(it)
                                    } ?: 0
                                line.cross = maxOf(line.cross, line.baseline + descent)
                            }
                            measureStretched.forEach { it() }
                        }
                        if (!fixedCross) {
                            crossSize =
                                (lines.sumOf { it.cross } +
                                        crossGap * (lines.size - 1).coerceAtLeast(0))
                                    .coerceIn(crossMin, crossMax)
                        }
                        val width =
                            constraints.constrainWidth(if (horizontal) mainSize else crossSize)
                        val height =
                            constraints.constrainHeight(if (horizontal) crossSize else mainSize)
                        val absolute = positioned.map { measurable ->
                            measureAbsolute(
                                measurable,
                                width,
                                height,
                                staticPosition = { used ->
                                    val alignment =
                                        (measurable.parentData as? TWLayoutData)?.flex?.alignment
                                            ?: items
                                    flexAbsoluteOffset(
                                        IntSize(width, height),
                                        used,
                                        direction,
                                        wrap,
                                        justify,
                                        alignment,
                                        layoutDirection == LayoutDirection.Rtl,
                                        justifySafe,
                                        (measurable.parentData as? TWLayoutData)
                                            ?.flex
                                            ?.alignmentSafe ?: itemsSafe,
                                    )
                                },
                            )
                        }
                        layout(width, height) {
                            finalAllocations.forEach { (context, value) ->
                                context.resolve(value.allocatedAxis, value.reference)
                            }
                            val crossMode =
                                when (contentAlignment) {
                                    TW.AlignContent.Start,
                                    TW.AlignContent.Stretch -> TW.Justify.Start
                                    TW.AlignContent.End -> TW.Justify.End
                                    TW.AlignContent.Center -> TW.Justify.Center
                                    TW.AlignContent.Between -> TW.Justify.Between
                                    TW.AlignContent.Around -> TW.Justify.Around
                                    TW.AlignContent.Evenly -> TW.Justify.Evenly
                                }
                            val usedCross =
                                lines.sumOf { it.cross } +
                                    crossGap * (lines.size - 1).coerceAtLeast(0)
                            val crossFree = (crossSize - usedCross).toDouble()
                            val crossDistribution =
                                flexDistribution(
                                    crossMode,
                                    if (alignSafe) crossFree.coerceAtLeast(0.0) else crossFree,
                                    lines.size,
                                )
                            var linePosition =
                                if (wrap == TW.FlexWrap.NoWrap) 0.0 else crossDistribution.first
                            lines.forEach { line ->
                                val free =
                                    mainSize -
                                        line.lengths.sum() -
                                        mainGap * (line.indices.size - 1)
                                val autoCount = line.indices.sumOf { autos[it].mainCount }
                                val autoShare =
                                    if (free > 0 && autoCount > 0) free / autoCount else 0.0
                                val distribution =
                                    flexDistribution(
                                        justify,
                                        if (autoShare > 0) 0.0
                                        else if (justifySafe) free.coerceAtLeast(0.0) else free,
                                        line.indices.size,
                                    )
                                var position = distribution.first
                                line.indices.forEachIndexed { offset, i ->
                                    val placeable = placeables[i]!!
                                    val auto = autos[i]
                                    val childCross =
                                        if (horizontal) placeable.measuredHeight
                                        else placeable.measuredWidth
                                    val remaining = line.cross - childCross
                                    val cross =
                                        if (auto.crossCount > 0) {
                                            if (remaining > 0)
                                                (if (auto.crossBefore)
                                                    remaining.toDouble() / auto.crossCount
                                                else 0.0)
                                            else if (crossReverse) remaining.toDouble() else 0.0
                                        } else
                                            when (
                                                (cells[i].alignment ?: items).let { alignment ->
                                                    if (
                                                        (cells[i].alignmentSafe ?: itemsSafe) &&
                                                            remaining < 0 &&
                                                            (alignment == TW.Align.Center ||
                                                                alignment == TW.Align.End)
                                                    )
                                                        TW.Align.Start
                                                    else alignment
                                                }
                                            ) {
                                                TW.Align.Start,
                                                TW.Align.Stretch -> 0.0
                                                TW.Align.End -> remaining.toDouble()
                                                TW.Align.Center -> remaining / 2.0
                                                TW.Align.Baseline ->
                                                    if (horizontal)
                                                        (line.baseline -
                                                                (placeable[FirstBaseline]
                                                                    .takeUnless {
                                                                        it ==
                                                                            androidx.compose.ui
                                                                                .layout
                                                                                .AlignmentLine
                                                                                .Unspecified
                                                                    } ?: childCross))
                                                            .toDouble()
                                                    else 0.0
                                            }
                                    if (auto.before) position += autoShare
                                    val m =
                                        if (reverse) mainSize - position - line.lengths[offset]
                                        else position
                                    val n =
                                        if (crossReverse)
                                            crossSize - linePosition - cross - childCross
                                        else linePosition + cross
                                    val x = (if (horizontal) m else n).roundToInt()
                                    val y = (if (horizontal) n else m).roundToInt()
                                    placeable.placeRelative(
                                        x + (placeable.measuredWidth - placeable.width) / 2,
                                        y + (placeable.measuredHeight - placeable.height) / 2,
                                    )
                                    position +=
                                        line.lengths[offset] +
                                            mainGap +
                                            distribution.second +
                                            if (auto.after) autoShare else 0.0
                                }
                                linePosition += line.cross + crossGap + crossDistribution.second
                            }
                            absolute.forEach { it.child.place(it.x, it.y) }
                        }
                    } finally {
                        allocationQueries.asReversed().forEach { it.close() }
                    }
                }
            }
            .displayAware()
    }
}
