package io.github.hotaritobu.tailwind.jetpackcompose

import android.text.Layout as AndroidTextLayout
import android.text.SpannedString
import android.text.TextPaint
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.MultiContentMeasurePolicy
import androidx.compose.ui.layout.SubcomposeLayout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import kotlin.math.ceil
import kotlin.math.floor

private class FloatSourceIdentity(val source: SpannedString) {
    override fun equals(other: Any?) = other is FloatSourceIdentity && other.source === source

    override fun hashCode() = System.identityHashCode(source)
}

private data class FloatColumnsMeasureKey(
    val width: Int,
    val cap: Int?,
    val gap: Int,
    val preferred: Int?,
    val direction: LayoutDirection,
    val children: List<TWFloatColumnChild>,
)

private class FloatColumnsMeasureCache {
    private var key: FloatColumnsMeasureKey? = null
    private var value: TWFloatColumnsPlan? = null

    fun plan(next: FloatColumnsMeasureKey, make: () -> TWFloatColumnsPlan): TWFloatColumnsPlan {
        if (key != next) {
            value = make()
            key = next
        }
        return checkNotNull(value)
    }
}

private class FloatFlowHolder {
    var flow: TWParagraphColumnFlow? = null
}

/**
 * Flow one original styled paragraph around original children in native columns. Float and clear
 * apply to those children before the paragraph in source order. The paragraph's native owner
 * retains selection, links and accessibility when it reflows.
 */
@Composable
public fun TW.Float(
    source: SpannedString,
    nativePaint: TextPaint,
    modifier: Modifier = Modifier,
    count: Int? = null,
    columnWidth: Dp? = null,
    columnGap: Dp? = null,
    fill: TW.ColumnFill = TW.ColumnFill.Balance,
    fragmentation: TW.ParagraphFragmentation = TW.ParagraphFragmentation(),
    fragmentationRanges: List<TW.ParagraphFragmentationRange> = emptyList(),
    content: @Composable () -> Unit,
) {
    require(count == null || count > 0)
    require(columnWidth == null || (columnWidth.value.isFinite() && columnWidth.value >= 0))
    require(columnGap == null || (columnGap.value.isFinite() && columnGap.value >= 0))
    val cache =
        remember(
            FloatSourceIdentity(source),
            nativePaint,
            count,
            fill,
            fragmentation,
            fragmentationRanges,
        ) {
            FloatColumnsMeasureCache()
        }
    val intrinsicCache =
        remember(
            FloatSourceIdentity(source),
            nativePaint,
            count,
            fill,
            fragmentation,
            fragmentationRanges,
        ) {
            FloatColumnsMeasureCache()
        }
    val flowHolder = remember(FloatSourceIdentity(source)) { FloatFlowHolder() }
    val measurePolicy =
        remember(
            FloatSourceIdentity(source),
            nativePaint,
            count,
            columnWidth,
            columnGap,
            fill,
            fragmentation,
            fragmentationRanges,
            cache,
            intrinsicCache,
            flowHolder,
        ) {
            object : MultiContentMeasurePolicy {
                private fun IntrinsicMeasureScope.resolveGap(): Int =
                    columnGap?.roundToPx() ?: ceil(nativePaint.textSize.toDouble()).toInt()

                private fun IntrinsicMeasureScope.resolvePreferred(): Int? =
                    columnWidth?.roundToPx()

                private fun IntrinsicMeasureScope.intrinsicChildren(
                    originals: List<IntrinsicMeasurable>,
                    colWidthPx: Int,
                ): List<TWFloatColumnChild> = originals.map { child ->
                    val w = child.maxIntrinsicWidth(Constraints.Infinity).coerceAtMost(colWidthPx)
                    val h = child.maxIntrinsicHeight(w)
                    TWFloatColumnChild(
                        w,
                        h,
                        (child.parentData as? TWLayoutData)?.floatChild ?: TWFloatChildData(),
                    )
                }

                private fun IntrinsicMeasureScope.idealWidth(
                    originals: List<IntrinsicMeasurable>,
                    minimum: Boolean,
                ): Int {
                    val gap = resolveGap()
                    val preferred = resolvePreferred()
                    val childMax =
                        originals.maxOfOrNull {
                            if (minimum) it.minIntrinsicWidth(Constraints.Infinity)
                            else it.maxIntrinsicWidth(Constraints.Infinity)
                        } ?: 0
                    val textWidth =
                        if (minimum) 0
                        else
                            ceil(AndroidTextLayout.getDesiredWidth(source, nativePaint).toDouble())
                                .toInt()
                    val single = preferred ?: maxOf(textWidth, childMax)
                    val cols = count ?: 1
                    return (single.toLong() * cols + gap.toLong() * (cols - 1))
                        .coerceIn(0, (Constraints.Infinity - 1).toLong())
                        .toInt()
                }

                override fun IntrinsicMeasureScope.minIntrinsicWidth(
                    measurables: List<List<IntrinsicMeasurable>>,
                    height: Int,
                ): Int = idealWidth(measurables.getOrElse(0) { emptyList() }, minimum = true)

                override fun IntrinsicMeasureScope.maxIntrinsicWidth(
                    measurables: List<List<IntrinsicMeasurable>>,
                    height: Int,
                ): Int = idealWidth(measurables.getOrElse(0) { emptyList() }, minimum = false)

                override fun IntrinsicMeasureScope.minIntrinsicHeight(
                    measurables: List<List<IntrinsicMeasurable>>,
                    width: Int,
                ): Int = maxIntrinsicHeight(measurables, width)

                override fun IntrinsicMeasureScope.maxIntrinsicHeight(
                    measurables: List<List<IntrinsicMeasurable>>,
                    width: Int,
                ): Int {
                    val originals = measurables.getOrElse(0) { emptyList() }
                    val gap = resolveGap()
                    val preferred = resolvePreferred()
                    val resolvedWidth =
                        if (width == Constraints.Infinity) idealWidth(originals, minimum = false)
                        else width.coerceAtLeast(0)
                    val geometry = columnGeometry(resolvedWidth, count, preferred, gap)
                    val children = intrinsicChildren(originals, geometry.width)
                    val key =
                        FloatColumnsMeasureKey(
                            resolvedWidth,
                            null,
                            gap,
                            preferred,
                            layoutDirection,
                            children,
                        )
                    return intrinsicCache
                        .plan(key) {
                            nativeFloatColumnsPlan(
                                source,
                                nativePaint,
                                resolvedWidth,
                                geometry,
                                gap,
                                fill,
                                null,
                                layoutDirection,
                                children,
                                fragmentation,
                                fragmentationRanges,
                            )
                        }
                        .height
                }

                override fun MeasureScope.measure(
                    measurables: List<List<Measurable>>,
                    constraints: Constraints,
                ): MeasureResult {
                    val originals = measurables.getOrElse(0) { emptyList() }
                    val paragraphMeasurables = measurables.getOrElse(1) { emptyList() }
                    val gap = resolveGap()
                    val preferred = resolvePreferred()
                    val single =
                        preferred
                            ?: if (constraints.hasBoundedWidth) 0
                            else
                                maxOf(
                                    ceil(
                                            AndroidTextLayout.getDesiredWidth(source, nativePaint)
                                                .toDouble(),
                                        )
                                        .toInt(),
                                    originals.maxOfOrNull {
                                        it.maxIntrinsicWidth(Constraints.Infinity)
                                    } ?: 0,
                                )
                    val ideal =
                        (single.toLong() * (count ?: 1) + gap.toLong() * ((count ?: 1) - 1))
                            .coerceIn(0, (Constraints.Infinity - 1).toLong())
                            .toInt()
                    val width =
                        constraints.constrainWidth(
                            if (constraints.hasBoundedWidth) constraints.maxWidth else ideal,
                        )
                    val geometry = columnGeometry(width, count, preferred, gap)
                    val placeables = originals.map {
                        it.measure(Constraints(maxWidth = geometry.width))
                    }
                    val children = originals.mapIndexed { index, child ->
                        TWFloatColumnChild(
                            placeables[index].width,
                            placeables[index].height,
                            (child.parentData as? TWLayoutData)?.floatChild ?: TWFloatChildData(),
                        )
                    }
                    val cap = if (constraints.hasBoundedHeight) constraints.maxHeight else null
                    val key =
                        FloatColumnsMeasureKey(
                            width,
                            cap,
                            gap,
                            preferred,
                            layoutDirection,
                            children,
                        )
                    val plan =
                        cache.plan(key) {
                            nativeFloatColumnsPlan(
                                source,
                                nativePaint,
                                width,
                                geometry,
                                gap,
                                fill,
                                cap,
                                layoutDirection,
                                children,
                                fragmentation,
                                fragmentationRanges,
                            )
                        }
                    val flow = plan.flow
                    flowHolder.flow = flow
                    val physical = checkNotNull(flow.physicalBounds)
                    val paragraph =
                        paragraphMeasurables
                            .singleOrNull()
                            ?.measure(
                                Constraints.fixed(physical.width.toInt(), physical.height.toInt()),
                            )
                    return layout(width, constraints.constrainHeight(plan.height)) {
                        paragraph?.place(physical.left.toInt(), physical.top.toInt())
                        for ((index, placement) in plan.children.positions.withIndex()) {
                            val leading = placement.column * (geometry.width.toLong() + gap)
                            val x =
                                if (layoutDirection == LayoutDirection.Rtl)
                                    width.toLong() - geometry.width - leading
                                else leading
                            placeables[index].place((x + placement.x).toInt(), placement.y.toInt())
                        }
                    }
                }
            }
        }
    Layout(
        contents =
            listOf(
                content,
                {
                    SubcomposeLayout { subConstraints ->
                        val flow = flowHolder.flow
                        val placeables =
                            if (flow != null) {
                                subcompose(flow) { ParagraphColumnSurface(flow = flow) }
                                    .map {
                                        it.measure(subConstraints)
                                    }
                            } else {
                                emptyList()
                            }
                        layout(subConstraints.minWidth, subConstraints.minHeight) {
                            placeables.forEach { it.place(0, 0) }
                        }
                    }
                },
            ),
        modifier = modifier,
        measurePolicy = measurePolicy,
    )
}

internal data class TWFloatColumnsPlan(
    val flow: TWParagraphColumnFlow,
    val children: TWFloatChildrenRun,
    val height: Int,
)

internal fun nativeFloatColumnsPlan(
    source: SpannedString,
    paint: TextPaint,
    width: Int,
    geometry: TWColumnGeometry,
    gap: Int,
    fill: TW.ColumnFill,
    maximum: Int?,
    direction: LayoutDirection,
    originalChildren: List<TWFloatColumnChild>,
    policy: TW.ParagraphFragmentation,
    ranges: List<TW.ParagraphFragmentationRange>,
): TWFloatColumnsPlan {
    data class Trial(val text: TWNativeFloatColumnProjection, val children: TWFloatChildrenRun) {
        val height
            get() = maxOf(text.height, children.height)

        val columns
            get() = maxOf(text.columns, children.columns)
    }
    if (geometry.width == 0) {
        val children = floatColumnChildren(originalChildren, 0, maximum, direction)
        val native =
            nativeSpannedColumnFlow(
                source,
                paint,
                width,
                geometry.count,
                null,
                gap,
                fill,
                maximum,
                direction,
            )
        return TWFloatColumnsPlan(
            native,
            children,
            maxOf(native.run.height.toLong(), children.height)
                .coerceAtMost(Int.MAX_VALUE.toLong())
                .toInt(),
        )
    }
    fun trial(cap: Int?, strict: Boolean): Trial? {
        val children = floatColumnChildren(originalChildren, geometry.width, cap, direction)
        val start = (children.columns - 1).coerceAtLeast(0)
        fun project(bands: List<TWNativeFloatColumnBand>) =
            nativeFloatColumnProjection(
                source,
                paint,
                geometry.width,
                width,
                gap,
                cap,
                bands,
                direction,
                policy,
                ranges,
                strict,
                startColumn = start,
            )
        val projected = project(children.bands)
        if (projected is TWNativeFloatProjectionResult.Ready)
            return Trial(projected.projection, children)
        if (strict || projected != TWNativeFloatProjectionResult.Unstable) return null
        // If native row heights and indent widths cycle, clear the physical
        // bands before retrying. Keep the whole native source and original
        // children; never draw a provisional mismatched-width packet.
        val bottom =
            children.bands.filter { it.column == start }.maxOfOrNull { it.bottom } ?: return null
        val cleared =
            project(listOf(TWNativeFloatColumnBand(start, 0, bottom, left = geometry.width)))
                as? TWNativeFloatProjectionResult.Ready ?: return null
        return Trial(cleared.projection, children)
    }
    val full = checkNotNull(trial(null, strict = false))
    var cap = maximum
    if (fill == TW.ColumnFill.Balance) {
        var low =
            maxOf(
                originalChildren.maxOfOrNull { it.height } ?: 0,
                full.text.rows.maxOfOrNull { it.native.bottom - it.native.top } ?: 0,
            )
        var high = full.height.coerceIn(low.toLong(), Int.MAX_VALUE.toLong()).toInt()
        while (low < high) {
            val middle = low + (high - low) / 2
            val fit = trial(middle, strict = true)
            if (fit != null && fit.columns <= geometry.count && fit.height <= middle) high = middle
            else low = middle + 1
        }
        cap = cap?.let { minOf(it, low) } ?: low
    }
    val result = if (cap == null) full else checkNotNull(trial(cap, strict = false))
    val text = result.text
    val height = result.height.coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
    val lines =
        text.rows.map { row ->
            TWParagraphColumnLine(
                row.native.index,
                row.native.start,
                row.native.end,
                row.column,
                row.native.top.toFloat(),
                row.native.bottom.toFloat(),
                Offset(row.x.toFloat(), row.dy.toFloat()),
            )
        }
    val union =
        text.rows.fold(Rect(0f, 0f, width.toFloat(), height.toFloat())) { bounds, row ->
            unionSpannedBounds(
                bounds,
                Rect(
                    row.x + minOf(0f, row.native.scrollLeft),
                    row.top.toFloat(),
                    row.x + maxOf(geometry.width.toFloat(), row.native.scrollRight),
                    row.bottom.toFloat(),
                ),
            )
        }
    val physical = Rect(floor(union.left), floor(union.top), ceil(union.right), ceil(union.bottom))
    val origin = Offset(-physical.left, -physical.top)
    val run =
        TWColumnRun(
            text.rows.map { TWColumnPlacement(it.column, it.top.toInt()) },
            height,
            result.columns,
        )
    val flow =
        TWParagraphColumnFlow(
            null,
            width,
            geometry,
            run,
            lines.map { it.copy(translation = it.translation + origin) },
            physicalBounds = physical,
            nativeText = TWNativeFloatColumnText(text, origin),
        )
    return TWFloatColumnsPlan(flow, result.children, height)
}
