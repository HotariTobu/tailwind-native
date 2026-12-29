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

internal data class SubgridContribution(
    val range: IntRange,
    val minimum: Float,
    val maximum: Float,
    val minimumContribution: Float? = null,
)

/** Resolved parent tracks shared with a native Layout using TW.grid. */
@Stable
class TWSubgridState internal constructor(internal val enabled: Boolean) {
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

    internal fun reportColumns(values: List<SubgridContribution>, gap: Float, rtl: Boolean) {
        val config = columnQuery ?: columnsConfiguration ?: return
        columnContributions =
            subgridContributions(values, config.sizes.size, config.gap, gap).map {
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

    internal fun reportRows(values: List<SubgridContribution>, gap: Float) {
        val config = rowQuery ?: rowsConfiguration ?: return
        rowContributions = subgridContributions(values, config.sizes.size, config.gap, gap)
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
fun TW.rememberSubgridState(enabled: Boolean = true): TWSubgridState =
    remember(enabled) { TWSubgridState(enabled) }

/** Attach the same state passed to the child grid's native measure policy. */
fun Modifier.subgridColumns(state: TWSubgridState): Modifier = then(SubgridColumnsData(state))

fun Modifier.subgridRows(state: TWSubgridState): Modifier = then(SubgridRowsData(state))

private data class SubgridRowsData(val state: TWSubgridState) : ParentDataModifier {
    override fun Density.modifyParentData(parentData: Any?): Any {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        return (parentData ?: TWLayoutData()).copy(subgridRows = state)
    }
}

private data class SubgridColumnsData(val state: TWSubgridState) : ParentDataModifier {
    override fun Density.modifyParentData(parentData: Any?): Any {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        return (parentData ?: TWLayoutData()).copy(subgridColumns = state)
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

internal fun subgridTrackSizes(sizes: List<Int>, parentGap: Float, gap: Float): List<Float> =
    sizes.indices
        .map { index ->
            sizes[index] +
                (parentGap - gap) / 2 *
                    ((if (index > 0) 1 else 0) + (if (index + 1 < sizes.size) 1 else 0))
        }
        .map { it.coerceAtLeast(0f) }

private fun subgridContributions(
    values: List<SubgridContribution>,
    count: Int,
    parentGap: Float,
    gap: Float,
): List<SubgridContribution> = values.map {
    val adjustment =
        (gap - parentGap) / 2 *
            ((if (it.range.first > 0) 1 else 0) + (if (it.range.last + 1 < count) 1 else 0))
    it.copy(
        minimum = it.minimum + adjustment,
        maximum = it.maximum + adjustment,
        minimumContribution = it.minimumContribution?.plus(adjustment),
    )
}
