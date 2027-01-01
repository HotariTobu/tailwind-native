package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.ParentDataModifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.resolveDefaults
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min

internal data class TWColumnFragment(
    val before: Boolean = false,
    val after: Boolean = false,
    val spansAll: Boolean = false,
)

private data class ColumnFragmentModifier(
    val before: Boolean? = null,
    val after: Boolean? = null,
    val spansAll: Boolean? = null,
) : ParentDataModifier {
    override fun Density.modifyParentData(parentData: Any?): Any {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        val data = parentData ?: TWLayoutData()
        val previous = data.columnFragment ?: TWColumnFragment()
        return data.copy(
            columnFragment =
                previous.copy(
                    before = before ?: previous.before,
                    after = after ?: previous.after,
                    spansAll = spansAll ?: previous.spansAll,
                ),
        )
    }
}

private fun Modifier.columnFragment(update: (TWColumnFragment) -> TWColumnFragment): Modifier {
    var previous = TWColumnFragment()
    val rest =
        foldIn<Modifier>(Modifier) { chain, element ->
            if (element is ColumnFragmentModifier) {
                previous =
                    previous.copy(
                        before = element.before ?: previous.before,
                        after = element.after ?: previous.after,
                        spansAll = element.spansAll ?: previous.spansAll,
                    )
                chain
            } else chain.then(element)
        }
    val next = update(previous)
    return if (!next.before && !next.after && !next.spansAll) rest
    else rest.then(ColumnFragmentModifier(next.before, next.after, next.spansAll))
}

public fun Modifier.breakBeforeColumn(active: Boolean = true): Modifier = columnFragment {
    it.copy(before = active)
}

public fun Modifier.breakAfterColumn(active: Boolean = true): Modifier = columnFragment {
    it.copy(after = active)
}

public fun Modifier.columnSpanAll(active: Boolean = true): Modifier = columnFragment {
    it.copy(spansAll = active)
}

internal data class TWColumnGeometry(val count: Int, val width: Int)

internal fun columnGeometry(
    width: Int,
    count: Int?,
    preferredWidth: Int?,
    gap: Int,
): TWColumnGeometry {
    val fit =
        if (preferredWidth != null)
            max(
                1,
                floor((width.toDouble() + gap) / (max(1, preferredWidth).toDouble() + gap)).toInt(),
            )
        else count ?: 1
    val used = max(1, count?.let { min(it, fit) } ?: fit)
    return TWColumnGeometry(
        used,
        max(0, ((width.toLong() - gap.toLong() * (used - 1)) / used).toInt()),
    )
}

internal data class TWColumnBlock(
    val height: Int,
    val fragment: TWColumnFragment = TWColumnFragment(),
)

internal data class TWColumnPlacement(val column: Int, val y: Int)

internal data class TWColumnRun(
    val placements: List<TWColumnPlacement>,
    val height: Int,
    val columns: Int,
)

internal fun columnRun(
    blocks: List<TWColumnBlock>,
    count: Int,
    fill: TW.ColumnFill,
    height: Int?,
): TWColumnRun {
    if (blocks.isEmpty()) return TWColumnRun(emptyList(), 0, 0)
    fun distribute(limit: Long): TWColumnRun {
        var column = 0
        var y = 0L
        var maximum = 0L
        val positions = blocks.mapIndexed { index, block ->
            val forced = index > 0 && (block.fragment.before || blocks[index - 1].fragment.after)
            if (forced || (y > 0 && y + block.height > limit)) {
                maximum = max(maximum, y)
                column++
                y = 0
            }
            val point = TWColumnPlacement(column, y.coerceAtMost(Int.MAX_VALUE.toLong()).toInt())
            y += block.height
            point
        }
        return TWColumnRun(
            positions,
            max(maximum, y).coerceAtMost(Int.MAX_VALUE.toLong()).toInt(),
            column + 1,
        )
    }
    var limit = Long.MAX_VALUE
    if (fill == TW.ColumnFill.Balance) {
        val forced =
            (1 until blocks.size).count {
                blocks[it].fragment.before || blocks[it - 1].fragment.after
            } + 1
        val available = max(count, forced)
        var low = blocks.maxOf { it.height }.toLong()
        var high = blocks.sumOf { it.height.toLong() }
        while (low < high) {
            val middle = low + (high - low) / 2
            if (distribute(middle).columns <= available) high = middle else low = middle + 1
        }
        limit = high
    }
    if (height != null) limit = min(limit, max(0, height).toLong())
    return distribute(limit)
}

/**
 * Use as the measurePolicy of the standard Layout composable; children retain their native state. A
 * null gap is one em resolved from textStyle with native font scaling. Pass the same standard
 * TextStyle supplied to native text children; Material or node-inherited styles are not read here.
 */
@Composable
public fun TW.columns(
    count: Int? = null,
    columnWidth: Dp? = null,
    columnGap: Dp? = null,
    fill: TW.ColumnFill = TW.ColumnFill.Balance,
    textStyle: TextStyle = TextStyle.Default,
): MeasurePolicy {
    require(count == null || count > 0) { "Column count must be positive" }
    require(columnWidth == null || (columnWidth.value.isFinite() && columnWidth.value >= 0)) {
        "Column width must be finite and nonnegative"
    }
    require(columnGap == null || (columnGap.value.isFinite() && columnGap.value >= 0)) {
        "Column gap must be finite and nonnegative"
    }
    val fontSize = resolveDefaults(textStyle, LocalLayoutDirection.current).fontSize
    return remember(count, columnWidth, columnGap, fill, fontSize) {
        MeasurePolicy { measurables, constraints ->
            val gap = columnGap?.roundToPx() ?: fontSize.roundToPx()
            val preferred = columnWidth?.roundToPx()
            val ideal =
                if (!constraints.hasBoundedWidth && preferred == null)
                    measurables.maxOfOrNull { it.maxIntrinsicWidth(Constraints.Infinity) } ?: 0
                else 0
            val idealCount = count ?: 1
            val idealWidth =
                ((preferred ?: ideal).toLong() * idealCount + gap.toLong() * (idealCount - 1))
                    .coerceIn(0, (Constraints.Infinity - 1).toLong())
                    .toInt()
            val width =
                constraints.constrainWidth(
                    if (constraints.hasBoundedWidth) constraints.maxWidth else idealWidth,
                )
            val geometry = columnGeometry(width, count, preferred, gap)
            val fragments = measurables.map {
                (it.parentData as? TWLayoutData)?.columnFragment ?: TWColumnFragment()
            }
            val placeables = measurables.mapIndexed { index, measurable ->
                val childWidth = if (fragments[index].spansAll) width else geometry.width
                measurable.measure(Constraints(maxWidth = childWidth))
            }
            val positions = MutableList(measurables.size) { TWColumnPlacement(0, 0) }
            var y = 0
            var start = 0
            fun flush(end: Int) {
                if (start >= end) return
                val remaining =
                    if (constraints.hasBoundedHeight) max(0, constraints.maxHeight - y) else null
                val blocks =
                    (start until end).map { TWColumnBlock(placeables[it].height, fragments[it]) }
                val run =
                    columnRun(
                        blocks,
                        geometry.count,
                        if (end < measurables.size) TW.ColumnFill.Balance else fill,
                        remaining,
                    )
                run.placements.forEachIndexed { offset, position ->
                    positions[start + offset] = position.copy(y = y + position.y)
                }
                y += run.height
            }
            fragments.forEachIndexed { index, fragment ->
                if (fragment.spansAll) {
                    flush(index)
                    positions[index] = TWColumnPlacement(0, y)
                    y += placeables[index].height
                    start = index + 1
                }
            }
            flush(measurables.size)
            layout(width, constraints.constrainHeight(y)) {
                placeables.forEachIndexed { index, placeable ->
                    val point = positions[index]
                    val x = point.column * (geometry.width + gap)
                    placeable.placeRelative(x, point.y)
                }
            }
        }
            .displayAware()
    }
}
