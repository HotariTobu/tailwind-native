package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.ParentDataModifier
import androidx.compose.ui.unit.Density

internal data class SubgridTracksConfiguration(
    val sizes: List<Int>,
    val gap: Float,
    val rtl: Boolean,
    val intrinsic: Boolean = false,
)

internal data class TWSubgridEdgeInsets(
    val top: Float = 0f,
    val bottom: Float = 0f,
    val start: Float = 0f,
    val end: Float = 0f,
)

internal data class SubgridContribution(
    val range: IntRange,
    val minimum: Float,
    val maximum: Float,
    val minimumContribution: Float? = null,
)

/** Resolved parent tracks shared with a native Layout using TW.grid. */
@Stable
public class TWSubgridState internal constructor(internal val enabled: Boolean) {
    private val columns = mutableStateOf<SubgridTracksConfiguration?>(null)
    private val rows = mutableStateOf<SubgridTracksConfiguration?>(null)
    internal val columnsConfiguration: SubgridTracksConfiguration?
        get() = if (enabled) columns.value else null

    internal val rowsConfiguration: SubgridTracksConfiguration?
        get() = if (enabled) rows.value else null

    internal var columnQuery: SubgridTracksConfiguration? = null
        private set

    internal var columnContributions: List<SubgridContribution> = emptyList()
        private set

    internal var columnStartInset: Float = 0f
        private set

    internal var columnEndInset: Float = 0f
        private set

    internal fun setColumnInsets(start: Float, end: Float) {
        columnStartInset = start.coerceAtLeast(0f)
        columnEndInset = end.coerceAtLeast(0f)
    }

    internal fun reportColumns(values: List<SubgridContribution>, gap: Float, rtl: Boolean) {
        val config = columnQuery ?: columnsConfiguration ?: return
        columnContributions =
            subgridContributions(
                    values,
                    config.sizes.size,
                    config.gap,
                    gap,
                    columnStartInset,
                    columnEndInset,
                )
                .map {
                    if (config.rtl == rtl) it
                    else
                        it.copy(
                            range =
                                (config.sizes.size - 1 - it.range.last)..(config.sizes.size -
                                        1 -
                                        it.range.first),
                        )
                }
    }

    internal fun configureColumns(
        sizes: List<Int>,
        gap: Float,
        rtl: Boolean,
        intrinsic: Boolean = false,
        transient: Boolean = false,
    ) {
        if (!enabled) return
        val next = SubgridTracksConfiguration(sizes.toList(), gap, rtl, intrinsic)
        if (intrinsic || transient) {
            columnQuery = next
            return
        }
        columnQuery = null
        if (columns.value != next) columns.value = next
    }

    internal var rowQuery: SubgridTracksConfiguration? = null
        private set

    internal var rowContributions: List<SubgridContribution> = emptyList()
        private set

    internal var rowStartInset: Float = 0f
        private set

    internal var rowEndInset: Float = 0f
        private set

    internal fun setRowInsets(start: Float, end: Float) {
        rowStartInset = start.coerceAtLeast(0f)
        rowEndInset = end.coerceAtLeast(0f)
    }

    internal fun reportRows(values: List<SubgridContribution>, gap: Float) {
        val config = rowQuery ?: rowsConfiguration ?: return
        rowContributions =
            subgridContributions(
                values,
                config.sizes.size,
                config.gap,
                gap,
                rowStartInset,
                rowEndInset,
            )
    }

    internal fun configureRows(
        sizes: List<Int>,
        gap: Float,
        intrinsic: Boolean = false,
        transient: Boolean = false,
    ) {
        if (!enabled) return
        val next = SubgridTracksConfiguration(sizes.toList(), gap, false, intrinsic)
        if (intrinsic || transient) {
            rowQuery = next
            return
        }
        rowQuery = null
        if (rows.value != next) rows.value = next
    }
}

@Composable
public fun TW.rememberSubgridState(enabled: Boolean = true): TWSubgridState =
    remember(enabled) { TWSubgridState(enabled) }

/** Attach the same state passed to the child grid's native measure policy. */
public fun Modifier.subgridColumns(state: TWSubgridState): Modifier =
    then(SubgridColumnsData(state))

public fun Modifier.subgridRows(state: TWSubgridState): Modifier = then(SubgridRowsData(state))

private data class SubgridRowsData(val state: TWSubgridState) : ParentDataModifier {
    override fun Density.modifyParentData(parentData: Any?): Any {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        val data = parentData ?: TWLayoutData()
        data.subgridEdgeInsets?.let { state.setRowInsets(it.top, it.bottom) }
        return data.copy(subgridRows = state)
    }
}

private data class SubgridColumnsData(val state: TWSubgridState) : ParentDataModifier {
    override fun Density.modifyParentData(parentData: Any?): Any {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        val data = parentData ?: TWLayoutData()
        data.subgridEdgeInsets?.let { state.setColumnInsets(it.start, it.end) }
        return data.copy(subgridColumns = state)
    }
}

internal fun subgridTrackRange(start: Int, span: Int, count: Int): Pair<Int, Int> {
    require(count > 0 && span > 0)
    if (start >= count) return count - 1 to 1
    val end = start.toLong() + span
    if (end <= 0) return 0 to 1
    val first = maxOf(0, start)
    return first to (minOf(count.toLong(), end).toInt() - first)
}

internal fun subgridTrackSizes(
    sizes: List<Int>,
    parentGap: Float,
    gap: Float,
    startInset: Float = 0f,
    endInset: Float = 0f,
): List<Float> =
    sizes.indices
        .map { index ->
            val gapAdjust =
                if (sizes.size > 1) {
                    (parentGap - gap) / 2 *
                        ((if (index > 0) 1 else 0) + (if (index + 1 < sizes.size) 1 else 0))
                } else 0f
            val edgeAdjust =
                (if (index == 0) startInset else 0f) +
                    (if (index + 1 == sizes.size) endInset else 0f)
            sizes[index] + gapAdjust - edgeAdjust
        }
        .map { it.coerceAtLeast(0f) }

private fun subgridContributions(
    values: List<SubgridContribution>,
    count: Int,
    parentGap: Float,
    gap: Float,
    startInset: Float = 0f,
    endInset: Float = 0f,
): List<SubgridContribution> = values.map {
    val gapAdjustment =
        (gap - parentGap) / 2 *
            ((if (it.range.first > 0) 1 else 0) + (if (it.range.last + 1 < count) 1 else 0))
    val edgeAdjustment =
        (if (it.range.first == 0) startInset else 0f) +
            (if (it.range.last + 1 == count) endInset else 0f)
    val adjustment = gapAdjustment + edgeAdjustment
    it.copy(
        minimum = it.minimum + adjustment,
        maximum = it.maximum + adjustment,
        minimumContribution = it.minimumContribution?.plus(adjustment),
    )
}
