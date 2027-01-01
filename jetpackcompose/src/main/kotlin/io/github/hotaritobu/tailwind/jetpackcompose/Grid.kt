package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.MeasurePolicy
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

internal data class GridCell(
    val row: Int = 0,
    val column: Int = 0,
    val rowSpan: Int = 1,
    val columnSpan: Int = 1,
    val alignment: Alignment = Alignment.TopStart,
    val rowEnd: Int = 0,
    val columnEnd: Int = 0,
    val autoMargins: Set<TW.Edge> = emptySet(),
    val rowSpanSpecified: Boolean = false,
    val columnSpanSpecified: Boolean = false,
    val stretchWidth: Boolean = false,
    val stretchHeight: Boolean = false,
) : ParentDataModifier {
    override fun Density.modifyParentData(parentData: Any?): Any {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        return (parentData ?: TWLayoutData()).copy(grid = this@GridCell)
    }
}

/**
 * One-based lines; negative values count from the explicit grid end, zero is automatic. Omitted
 * spans retain auto edges for absolutely positioned children.
 */
public fun Modifier.gridItem(
    row: Int = 0,
    column: Int = 0,
    rowSpan: Int? = null,
    columnSpan: Int? = null,
    alignment: Alignment = Alignment.TopStart,
    rowEnd: Int = 0,
    columnEnd: Int = 0,
    autoMargins: Set<TW.Edge> = emptySet(),
    stretchWidth: Boolean = false,
    stretchHeight: Boolean = false,
    justifySafe: Boolean = false,
    alignSafe: Boolean = false,
): Modifier {
    require((rowSpan ?: 1) > 0 && (columnSpan ?: 1) > 0) { "Invalid grid cell or span" }
    val resolvedAlignment =
        if (justifySafe || alignSafe) alignment.safe(justifySafe, alignSafe) else alignment
    return then(
        GridCell(
            row,
            column,
            rowSpan ?: 1,
            columnSpan ?: 1,
            resolvedAlignment,
            rowEnd,
            columnEnd,
            autoMargins.toSet(),
            rowSpan != null,
            columnSpan != null,
            stretchWidth,
            stretchHeight,
        ),
    )
}

private data class ResolvedGrid(
    val items: List<GridCell>,
    val columnOffset: Int,
    val rowOffset: Int,
)

private fun resolveGrid(
    cells: List<GridCell>,
    columns: Int,
    rows: Int,
    boundedColumns: Boolean = false,
    boundedRows: Boolean = false,
): ResolvedGrid {
    fun axis(start: Int, end: Int, span: Int, count: Int): Pair<Int?, Int> {
        fun line(value: Int): Int? =
            if (value == 0) null else if (value > 0) value - 1 else count + 1 + value
        val first = line(start)
        val last = line(end)
        if (first != null && last != null && first != last)
            return minOf(first, last) to kotlin.math.abs(last - first)
        if (first != null) return first to if (last == first) 1 else span
        if (last != null) return last - span to span
        return null to span
    }
    val horizontal = cells.map {
        val value = axis(it.column, it.columnEnd, it.columnSpan, columns)
        val start = value.first
        if (!boundedColumns) value
        else if (start == null) null to minOf(columns, value.second)
        else subgridTrackRange(start, value.second, columns)
    }
    val vertical = cells.map {
        val value = axis(it.row, it.rowEnd, it.rowSpan, rows)
        val start = value.first
        if (!boundedRows) value
        else if (start == null) null to minOf(rows, value.second)
        else subgridTrackRange(start, value.second, rows)
    }
    val x = maxOf(0, -(horizontal.mapNotNull { it.first }.minOrNull() ?: 0))
    val y = maxOf(0, -(vertical.mapNotNull { it.first }.minOrNull() ?: 0))
    return ResolvedGrid(
        cells.indices.map { index ->
            cells[index].copy(
                column = horizontal[index].first?.let { it + x + 1 } ?: 0,
                row = vertical[index].first?.let { it + y + 1 } ?: 0,
                columnSpan = horizontal[index].second,
                rowSpan = vertical[index].second,
                rowEnd = 0,
                columnEnd = 0,
            )
        },
        x,
        y,
    )
}

private data class GridPosition(val row: Int, val column: Int)

private data class GridPlacement(val cells: List<GridPosition>, val columns: Int, val rows: Int)

private fun gridPlacement(
    items: List<GridCell>,
    columns: Int,
    rows: Int,
    flow: TW.GridFlow,
): GridPlacement {
    if (items.isEmpty()) return GridPlacement(emptyList(), columns, rows)
    val dense = flow == TW.GridFlow.RowDense || flow == TW.GridFlow.ColumnDense
    if (flow == TW.GridFlow.Column || flow == TW.GridFlow.ColumnDense) {
        val swapped = items.map {
            it.copy(
                row = it.column,
                column = it.row,
                rowSpan = it.columnSpan,
                columnSpan = it.rowSpan,
            )
        }
        val result =
            gridPlacement(
                swapped,
                maxOf(1, rows),
                columns,
                if (dense) TW.GridFlow.RowDense else TW.GridFlow.Row,
            )
        return GridPlacement(
            result.cells.map { GridPosition(it.column, it.row) },
            result.rows,
            result.columns,
        )
    }
    var columnCount =
        maxOf(columns, items.maxOfOrNull { maxOf(1, it.column) + it.columnSpan - 1 } ?: 0)
    val occupied = mutableSetOf<GridPosition>()
    val result = MutableList(items.size) { GridPosition(0, 0) }
    fun free(row: Int, column: Int, item: GridCell): Boolean =
        (row until row + item.rowSpan).all { r ->
            (column until column + item.columnSpan).all { c -> GridPosition(r, c) !in occupied }
        }
    fun reserve(index: Int, row: Int, column: Int) {
        result[index] = GridPosition(row, column)
        val item = items[index]
        columnCount = maxOf(columnCount, column + item.columnSpan)
        for (r in row until row + item.rowSpan) for (c in
            column until column + item.columnSpan) occupied.add(GridPosition(r, c))
    }
    items.forEachIndexed { index, item ->
        if (item.row > 0 && item.column > 0) reserve(index, item.row - 1, item.column - 1)
    }
    val rowCursor = mutableMapOf<Int, Int>()
    items.forEachIndexed { index, item ->
        if (item.row > 0 && item.column == 0) {
            val row = item.row - 1
            var column = if (dense) 0 else rowCursor[row] ?: 0
            while (!free(row, column, item)) column++
            reserve(index, row, column)
            rowCursor[row] = column + item.columnSpan
        }
    }
    var cursor = GridPosition(0, 0)
    items.forEachIndexed { index, item ->
        if (item.row == 0) {
            var row = if (dense) 0 else cursor.row
            var column = if (item.column > 0) item.column - 1 else if (dense) 0 else cursor.column
            if (item.column > 0) {
                if (!dense && column < cursor.column) row++
                while (!free(row, column, item)) row++
            } else
                while (true) {
                    if (column + item.columnSpan > columnCount) {
                        row++
                        column = 0
                    }
                    if (free(row, column, item)) break
                    column++
                }
            reserve(index, row, column)
            cursor = GridPosition(row, column)
        }
    }
    return GridPlacement(
        result,
        columnCount,
        maxOf(rows, items.indices.maxOf { result[it].row + items[it].rowSpan }),
    )
}

/** Measure policy for the standard Layout composable; placement follows native layout direction. */
@Composable
public fun TW.grid(
    columns: Int,
    rows: Int = 0,
    flow: TW.GridFlow = TW.GridFlow.Row,
    gap: Number? = null,
    gapX: Number? = null,
    gapY: Number? = null,
    autoRows: List<TW.GridTrack> = emptyList(),
    autoColumns: List<TW.GridTrack> = listOf(TW.GridTrack.Auto),
    justifyContent: TW.Justify = TW.Justify.Stretch,
    alignContent: TW.Justify = TW.Justify.Stretch,
    justifySafe: Boolean = false,
    alignSafe: Boolean = false,
    gapTheme: TW.ThemeLength? = null,
    gapXTheme: TW.ThemeLength? = null,
    gapYTheme: TW.ThemeLength? = null,
    subgridColumns: TWSubgridState? = null,
    subgridRows: TWSubgridState? = null,
): MeasurePolicy {
    require(columns >= 0) { "Grid column count must be nonnegative" }
    return grid(
        List(columns) { TW.GridTrack.Fr(1f) },
        rows,
        flow,
        gap,
        gapX,
        gapY,
        autoRows,
        autoColumns,
        justifyContent,
        alignContent,
        justifySafe,
        alignSafe,
        gapTheme,
        gapXTheme,
        gapYTheme,
        subgridColumns,
        subgridRows,
    )
}

@Composable
public fun TW.grid(
    columns: List<TW.GridTrack>,
    rows: Int = 0,
    flow: TW.GridFlow = TW.GridFlow.Row,
    gap: Number? = null,
    gapX: Number? = null,
    gapY: Number? = null,
    autoRows: List<TW.GridTrack> = emptyList(),
    autoColumns: List<TW.GridTrack> = listOf(TW.GridTrack.Auto),
    justifyContent: TW.Justify = TW.Justify.Stretch,
    alignContent: TW.Justify = TW.Justify.Stretch,
    justifySafe: Boolean = false,
    alignSafe: Boolean = false,
    gapTheme: TW.ThemeLength? = null,
    gapXTheme: TW.ThemeLength? = null,
    gapYTheme: TW.ThemeLength? = null,
    subgridColumns: TWSubgridState? = null,
    subgridRows: TWSubgridState? = null,
): MeasurePolicy {
    require(rows >= 0) { "Grid row count must be nonnegative" }
    return grid(
        columns,
        List(rows) { TW.GridTrack.Fr(1f) },
        flow,
        gap,
        gapX,
        gapY,
        autoRows,
        autoColumns,
        justifyContent,
        alignContent,
        justifySafe,
        alignSafe,
        gapTheme,
        gapXTheme,
        gapYTheme,
        subgridColumns,
        subgridRows,
    )
}

@Composable
public fun TW.grid(
    columns: Int,
    rows: List<TW.GridTrack>,
    flow: TW.GridFlow = TW.GridFlow.Row,
    gap: Number? = null,
    gapX: Number? = null,
    gapY: Number? = null,
    autoRows: List<TW.GridTrack> = emptyList(),
    autoColumns: List<TW.GridTrack> = listOf(TW.GridTrack.Auto),
    justifyContent: TW.Justify = TW.Justify.Stretch,
    alignContent: TW.Justify = TW.Justify.Stretch,
    justifySafe: Boolean = false,
    alignSafe: Boolean = false,
    gapTheme: TW.ThemeLength? = null,
    gapXTheme: TW.ThemeLength? = null,
    gapYTheme: TW.ThemeLength? = null,
    subgridColumns: TWSubgridState? = null,
    subgridRows: TWSubgridState? = null,
): MeasurePolicy {
    require(columns >= 0) { "Grid column count must be nonnegative" }
    return grid(
        List(columns) { TW.GridTrack.Fr(1f) },
        rows,
        flow,
        gap,
        gapX,
        gapY,
        autoRows,
        autoColumns,
        justifyContent,
        alignContent,
        justifySafe,
        alignSafe,
        gapTheme,
        gapXTheme,
        gapYTheme,
        subgridColumns,
        subgridRows,
    )
}

@Composable
public fun TW.grid(
    columns: List<TW.GridTrack>,
    rows: List<TW.GridTrack>,
    flow: TW.GridFlow = TW.GridFlow.Row,
    gap: Number? = null,
    gapX: Number? = null,
    gapY: Number? = null,
    autoRows: List<TW.GridTrack> = emptyList(),
    autoColumns: List<TW.GridTrack> = listOf(TW.GridTrack.Auto),
    justifyContent: TW.Justify = TW.Justify.Stretch,
    alignContent: TW.Justify = TW.Justify.Stretch,
    justifySafe: Boolean = false,
    alignSafe: Boolean = false,
    gapTheme: TW.ThemeLength? = null,
    gapXTheme: TW.ThemeLength? = null,
    gapYTheme: TW.ThemeLength? = null,
    subgridColumns: TWSubgridState? = null,
    subgridRows: TWSubgridState? = null,
): MeasurePolicy {
    require(autoColumns.isNotEmpty()) { "Implicit column definitions must be nonempty" }
    val horizontalGap =
        gapXTheme?.let { TW.length(it).dp }
            ?: gapX?.let { spacing(it) }
            ?: gapTheme?.let { TW.length(it).dp }
            ?: spacing(gap ?: 0)
    val verticalGap =
        gapYTheme?.let { TW.length(it).dp }
            ?: gapY?.let { spacing(it) }
            ?: gapTheme?.let { TW.length(it).dp }
            ?: spacing(gap ?: 0)
    val explicitGapX = gapXTheme != null || gapX != null || gapTheme != null || gap != null
    val explicitGapY = gapYTheme != null || gapY != null || gapTheme != null || gap != null
    val resolvedColumns = columns.toList()
    val resolvedRows = rows.toList()
    val resolvedAutoRows = autoRows.toList()
    val resolvedAutoColumns = autoColumns.toList()
    return remember(
        resolvedColumns,
        resolvedRows,
        flow,
        resolvedAutoRows,
        resolvedAutoColumns,
        justifyContent,
        alignContent,
        justifySafe,
        alignSafe,
        horizontalGap,
        verticalGap,
        explicitGapX,
        explicitGapY,
        subgridColumns,
        subgridRows,
    ) {
        gridMeasurePolicy(
            resolvedColumns,
            resolvedRows,
            flow,
            resolvedAutoRows,
            resolvedAutoColumns,
            justifyContent,
            alignContent,
            justifySafe,
            alignSafe,
            horizontalGap,
            verticalGap,
            explicitGapX,
            explicitGapY,
            subgridColumns,
            subgridRows,
        )
    }
}

// Use order-modified indices for placement while retaining the original native children.
private fun <T : IntrinsicMeasurable> gridOrderedFlowChildren(children: List<T>): List<T> =
    children
        .withIndex()
        .filter { (it.value.parentData as? TWLayoutData)?.absolute == null }
        .sortedWith(
            compareBy<IndexedValue<T>> { (it.value.parentData as? TWLayoutData)?.flex?.order ?: 0 }
                .thenBy { it.index },
        )
        .map { it.value }

private fun gridMeasurePolicy(
    columns: List<TW.GridTrack>,
    rows: List<TW.GridTrack>,
    flow: TW.GridFlow,
    autoRows: List<TW.GridTrack>,
    autoColumns: List<TW.GridTrack>,
    justifyContent: TW.Justify,
    alignContent: TW.Justify,
    justifySafe: Boolean,
    alignSafe: Boolean,
    horizontalGap: Dp,
    verticalGap: Dp,
    explicitGapX: Boolean,
    explicitGapY: Boolean,
    subgridColumns: TWSubgridState?,
    subgridRows: TWSubgridState?,
    resolveReferences: Boolean = true,
): MeasurePolicy {
    val definedRows = rows
    val definedColumns = columns
    val intrinsicPolicy =
        if (
            resolveReferences &&
                (columns + rows + autoRows + autoColumns).any { it.needsIntrinsicReference }
        )
            gridMeasurePolicy(
                columns,
                rows,
                flow,
                autoRows,
                autoColumns,
                justifyContent,
                alignContent,
                justifySafe,
                alignSafe,
                horizontalGap,
                verticalGap,
                explicitGapX,
                explicitGapY,
                subgridColumns,
                subgridRows,
                false,
            )
        else null
    val definedAutoRows = autoRows
    val definedAutoColumns = autoColumns
    val policy = MeasurePolicy { allMeasurables, originalConstraints ->
        var constraints = originalConstraints
        if (
            intrinsicPolicy != null &&
                !constraints.hasBoundedWidth &&
                subgridColumns == null &&
                (definedColumns + definedAutoColumns).any { it.needsIntrinsicReference }
        ) {
            val reference =
                withGridFractionQueries(allMeasurables) {
                        with(intrinsicPolicy) {
                            maxIntrinsicWidth(allMeasurables, constraints.maxHeight)
                        }
                    }
                    .coerceAtLeast(constraints.minWidth)
            constraints = constraints.copy(minWidth = reference, maxWidth = reference)
        }
        if (
            intrinsicPolicy != null &&
                !constraints.hasBoundedHeight &&
                subgridRows == null &&
                (definedRows + definedAutoRows).any { it.needsIntrinsicReference }
        ) {
            val reference =
                withGridFractionQueries(allMeasurables) {
                        with(intrinsicPolicy) {
                            maxIntrinsicHeight(allMeasurables, constraints.maxWidth)
                        }
                    }
                    .coerceAtLeast(constraints.minHeight)
            constraints = constraints.copy(minHeight = reference, maxHeight = reference)
        }
        fun resolve(track: TW.GridTrack, horizontal: Boolean): TW.GridTrack {
            if (!track.isPercentage) return track
            val reference = if (horizontal) constraints.maxWidth else constraints.maxHeight
            fun amount(value: Float): Float? =
                if (reference == Constraints.Infinity) null
                else nativeFloat(reference.toDouble() / density * (value / 100.0))
            return when (track) {
                is TW.GridTrack.Percent ->
                    amount(track.value)?.let { TW.GridTrack.Points(it) } ?: TW.GridTrack.Auto
                is TW.GridTrack.FitContentPercent ->
                    TW.GridTrack.FitContent(amount(track.value) ?: Float.MAX_VALUE)
                is TW.GridTrack.MinMax ->
                    TW.GridTrack.MinMax(
                        (track.minimum as? TW.GridMinimum.Percent)?.let { percentage ->
                            amount(percentage.value)?.let { TW.GridMinimum.Points(it) }
                                ?: TW.GridMinimum.Auto
                        } ?: track.minimum,
                        (track.maximum as? TW.GridMaximum.Percent)?.let { percentage ->
                            amount(percentage.value)?.let { TW.GridMaximum.Points(it) }
                                ?: TW.GridMaximum.Auto
                        } ?: track.maximum,
                    )
                else -> track
            }
        }
        val autoRows = definedAutoRows.map { resolve(it, false) }
        val autoColumns = definedAutoColumns.map { resolve(it, true) }
        // The cyclic intrinsic pass must not publish provisional tracks into subgrid snapshot
        // state.
        val transientMeasurement =
            !resolveReferences ||
                subgridColumns?.columnQuery != null ||
                subgridRows?.rowQuery != null
        val inheritedRows = subgridRows?.rowQuery ?: subgridRows?.rowsConfiguration
        val usedGapY =
            if (explicitGapY) verticalGap.toPx() else inheritedRows?.gap ?: verticalGap.toPx()
        val rows =
            inheritedRows?.let { config ->
                subgridTrackSizes(
                        config.sizes,
                        config.gap,
                        usedGapY,
                        subgridRows?.rowStartInset ?: 0f,
                        subgridRows?.rowEndInset ?: 0f,
                    )
                    .map {
                        if (config.intrinsic) TW.GridTrack.Auto
                        else TW.GridTrack.Points(it / density)
                    }
            } ?: definedRows.map { resolve(it, false) }
        val inherited = subgridColumns?.columnQuery ?: subgridColumns?.columnsConfiguration
        val inheritedWidths =
            inherited?.sizes?.let {
                if (inherited.rtl == (layoutDirection == LayoutDirection.Rtl)) it else it.reversed()
            }
        val usedGapX =
            if (explicitGapX) horizontalGap.toPx() else inherited?.gap ?: horizontalGap.toPx()
        val columns =
            inheritedWidths?.let { sizes ->
                subgridTrackSizes(
                        sizes,
                        inherited.gap,
                        usedGapX,
                        subgridColumns?.columnStartInset ?: 0f,
                        subgridColumns?.columnEndInset ?: 0f,
                    )
                    .map {
                        if (inherited.intrinsic) TW.GridTrack.Auto
                        else TW.GridTrack.Points(it / density)
                    }
            } ?: definedColumns.map { resolve(it, true) }
        val measurables = gridOrderedFlowChildren(allMeasurables)
        val positioned = allMeasurables.filter {
            (it.parentData as? TWLayoutData)?.absolute != null
        }
        val data = measurables.map { it.parentData as? TWLayoutData }
        val sizing = data.map { it?.flex }
        fun resolveFractions(index: Int, width: Int?, height: Int?) {
            sizing[index]?.widthAllocation?.resolve(false, width)
            sizing[index]?.heightAllocation?.resolve(false, height)
            sizing[index]?.widthIntrinsic?.context?.resolve(false, width)
            sizing[index]?.heightIntrinsic?.context?.resolve(false, height)
            sizing[index]?.widthFraction?.context?.resolve(false, width)
            sizing[index]?.heightFraction?.context?.resolve(false, height)
        }
        fun intrinsicWidth(index: Int): Int {
            return measurables[index].maxIntrinsicWidth(Constraints.Infinity)
        }
        var resolved =
            resolveGrid(
                data.map {
                    val cell = it?.grid ?: GridCell()
                    cell.copy(autoMargins = it?.autoMargins ?: cell.autoMargins)
                },
                columns.size,
                rows.size,
                boundedColumns = inherited != null,
                boundedRows = inheritedRows != null,
            )
        var cells = resolved.items
        val explicitRowEnd = rows.size + resolved.rowOffset
        var placement =
            gridPlacement(cells, columns.size + resolved.columnOffset, explicitRowEnd, flow)
        if (inherited != null) {
            val ranges =
                cells.indices.map { index ->
                    subgridTrackRange(
                        placement.cells[index].column - resolved.columnOffset,
                        cells[index].columnSpan,
                        columns.size,
                    )
                }
            cells = cells.mapIndexed { index, cell ->
                cell.copy(column = ranges[index].first + 1, columnSpan = ranges[index].second)
            }
            placement =
                placement.copy(
                    columns = columns.size,
                    cells =
                        placement.cells.mapIndexed { index, position ->
                            position.copy(column = ranges[index].first)
                        },
                )
            resolved = resolved.copy(items = cells, columnOffset = 0)
        }
        if (inheritedRows != null) {
            val ranges =
                cells.indices.map { index ->
                    subgridTrackRange(
                        placement.cells[index].row - resolved.rowOffset,
                        cells[index].rowSpan,
                        rows.size,
                    )
                }
            cells = cells.mapIndexed { index, cell ->
                cell.copy(row = ranges[index].first + 1, rowSpan = ranges[index].second)
            }
            placement =
                placement.copy(
                    rows = rows.size,
                    cells =
                        placement.cells.mapIndexed { index, position ->
                            position.copy(row = ranges[index].first)
                        },
                )
            resolved = resolved.copy(items = cells, rowOffset = 0)
        }
        val rowDefinitions =
            List(placement.rows) { index ->
                if (index >= resolved.rowOffset && index < explicitRowEnd)
                    rows[index - resolved.rowOffset]
                else if (autoRows.isEmpty()) null
                else
                    autoRows[
                        Math.floorMod(
                            if (index < resolved.rowOffset) index - resolved.rowOffset
                            else index - explicitRowEnd,
                            autoRows.size,
                        )]
            }
        val gx = usedGapX
        val gy = usedGapY
        val gapsWidth = ((placement.columns - 1).coerceAtLeast(0) * gx).roundToInt()
        val definitions =
            List(placement.columns) { index ->
                val explicitEnd = resolved.columnOffset + columns.size
                if (index >= resolved.columnOffset && index < explicitEnd)
                    columns[index - resolved.columnOffset]
                else
                    autoColumns[
                        Math.floorMod(
                            if (index < resolved.columnOffset) index - resolved.columnOffset
                            else index - explicitEnd,
                            autoColumns.size,
                        )]
            }
        val fixed =
            definitions
                .map { ((it.minimumSizing as? TW.GridMinimum.Points)?.value ?: 0f) * density }
                .toMutableList()
        val factors = definitions.map { it.fraction }
        val columnValues =
            measurables.indices.flatMap { index ->
                val start = placement.cells[index].column
                val span = cells[index].columnSpan
                val state = data[index]?.subgridColumns?.takeIf { it.enabled }
                if (state != null) {
                    state.configureColumns(
                        List(span) { 0 },
                        gx,
                        layoutDirection == LayoutDirection.Rtl,
                        intrinsic = true,
                    )
                    measurables[index].maxIntrinsicWidth(Constraints.Infinity)
                    state.columnContributions.map { value ->
                        value.copy(range = (start + value.range.first)..(start + value.range.last))
                    }
                } else {
                    val range = start until start + span
                    if (range.none { definitions[it].isIntrinsic }) emptyList()
                    else {
                        val minimum =
                            measurables[index].minIntrinsicWidth(Constraints.Infinity).toFloat()
                        val size = sizing[index]
                        val independentWidth =
                            size?.width != null ||
                                size?.widthIntrinsic != null ||
                                size?.widthFraction?.viewportReference != null
                        val minimumContribution =
                            if (independentWidth) minimum else size?.minWidth?.toPx()
                        listOf(
                            SubgridContribution(
                                range,
                                minimum,
                                intrinsicWidth(index).toFloat(),
                                minimumContribution,
                            ),
                        )
                    }
                }
            }
        val limits = gridResolveIntrinsic(fixed, definitions, columnValues, gx, density)
        gridMaximize(
            fixed,
            limits,
            if (constraints.hasBoundedWidth) (constraints.maxWidth - gapsWidth).toFloat() else null,
        )
        val unit =
            if (constraints.hasBoundedWidth) {
                gridFraction(fixed, factors, (constraints.maxWidth - gapsWidth).toFloat())
            } else
                measurables.indices.maxOfOrNull { index ->
                    val cell = cells[index]
                    val position = placement.cells[index]
                    val range = position.column until position.column + cell.columnSpan
                    val factor = range.sumOf { factors[it].toDouble() }.toFloat()
                    if (factor <= 0f) 0f
                    else {
                        gridFraction(
                            range.map { fixed[it] },
                            range.map { factors[it] },
                            intrinsicWidth(index) - gx * (cell.columnSpan - 1),
                        )
                    }
                } ?: 0f
        val intrinsicUnit =
            if (constraints.hasBoundedWidth) 0f
            else
                fixed.indices.maxOfOrNull {
                    if (factors[it] > 0) fixed[it] / factors[it].coerceAtLeast(1f) else 0f
                } ?: 0f
        var edge = 0.0
        val widths =
            IntArray(definitions.size) { index ->
                val previous = edge.roundToInt()
                edge += maxOf(fixed[index], factors[index] * maxOf(unit, intrinsicUnit))
                edge.roundToInt() - previous
            }
        val width =
            constraints.constrainWidth(
                if (constraints.hasBoundedWidth) constraints.maxWidth else widths.sum() + gapsWidth,
            )
        if (justifyContent == TW.Justify.Stretch) {
            gridStretch(widths, definitions.map { it.stretches }, width - gapsWidth)
        }
        val horizontal =
            gridDistribution(
                justifyContent,
                (width - widths.sum() - gapsWidth).toDouble(),
                widths.size,
                justifySafe,
            )
        val xs = gridTrackStarts(widths, gx + horizontal.second, horizontal.first)
        measurables.indices.forEach { index ->
            val cell = cells[index]
            val start = placement.cells[index].column
            data[index]
                ?.subgridColumns
                ?.configureColumns(
                    widths.slice(start until start + cell.columnSpan),
                    gx + horizontal.second.toFloat(),
                    layoutDirection == LayoutDirection.Rtl,
                    transient = transientMeasurement,
                )
        }

        fun cellWidth(index: Int): Int {
            val start = placement.cells[index].column
            val end = start + cells[index].columnSpan - 1
            return xs[end] + widths[end] - xs[start]
        }
        fun intrinsicHeight(index: Int): Int {
            sizing[index]?.widthFraction?.context?.resolve(false, cellWidth(index))
            val size = sizing[index]
            val cell = cells[index]
            val stretchX =
                cell.stretchWidth &&
                    size?.width == null &&
                    size?.widthFraction == null &&
                    size?.widthIntrinsic == null &&
                    cell.autoMargins.none {
                        it == TW.Edge.Left ||
                            it == TW.Edge.Right ||
                            it == TW.Edge.Start ||
                            it == TW.Edge.End
                    }
            val low = size?.minWidth?.roundToPx() ?: 0
            val high = size?.maxWidth?.roundToPx()?.coerceAtLeast(low) ?: Constraints.Infinity
            data[index]?.subgridRows?.configureRows(List(cell.rowSpan) { 0 }, gy, intrinsic = true)
            return measurables[index].maxIntrinsicHeight(
                if (stretchX) cellWidth(index).coerceIn(low, high) else cellWidth(index),
            )
        }
        fun measureCell(index: Int, height: Int?): Placeable {
            resolveFractions(index, cellWidth(index), height)
            val cell = cells[index]
            val size = sizing[index]
            val stretchX =
                cell.stretchWidth &&
                    size?.width == null &&
                    size?.widthFraction == null &&
                    size?.widthIntrinsic == null &&
                    cell.autoMargins.none {
                        it == TW.Edge.Left ||
                            it == TW.Edge.Right ||
                            it == TW.Edge.Start ||
                            it == TW.Edge.End
                    }
            val stretchY =
                cell.stretchHeight &&
                    size?.height == null &&
                    size?.heightFraction == null &&
                    size?.heightIntrinsic == null &&
                    cell.autoMargins.none { it == TW.Edge.Top || it == TW.Edge.Bottom }
            fun target(
                value: Int,
                minimum: androidx.compose.ui.unit.Dp?,
                maximum: androidx.compose.ui.unit.Dp?,
            ): Int {
                val low = minimum?.roundToPx() ?: 0
                val high = maximum?.roundToPx()?.coerceAtLeast(low) ?: Constraints.Infinity
                return value.coerceIn(low, high)
            }
            val w =
                size?.width?.roundToPx()?.let { target(it, size.minWidth, size.maxWidth) }
                    ?: if (stretchX) target(cellWidth(index), size?.minWidth, size?.maxWidth)
                    else null
            val h =
                size?.height?.roundToPx()?.let { target(it, size.minHeight, size.maxHeight) }
                    ?: if (stretchY && height != null)
                        target(height, size?.minHeight, size?.maxHeight)
                    else null
            val minWidth = w ?: size?.minWidth?.roundToPx() ?: 0
            val minHeight = h ?: size?.minHeight?.roundToPx() ?: 0
            val maxWidth =
                w
                    ?: cellWidth(index)
                        .coerceAtLeast(minWidth)
                        .coerceAtMost(
                            size?.maxWidth?.roundToPx()?.coerceAtLeast(minWidth)
                                ?: Constraints.Infinity,
                        )
            val maxHeight =
                h
                    ?: (height ?: Constraints.Infinity)
                        .coerceAtLeast(minHeight)
                        .coerceAtMost(
                            size?.maxHeight?.roundToPx()?.coerceAtLeast(minHeight)
                                ?: Constraints.Infinity,
                        )
            return measurables[index].measure(Constraints(minWidth, maxWidth, minHeight, maxHeight))
        }
        val heights = IntArray(placement.rows)
        val verticalGaps = ((placement.rows - 1).coerceAtLeast(0) * gy).roundToInt()
        val explicitRows =
            rows.isNotEmpty() ||
                autoRows.isNotEmpty() ||
                data.any { it?.subgridRows?.enabled == true }
        val factorsY = rowDefinitions.map { it?.fraction ?: 0f }
        val definiteHeight = constraints.hasFixedHeight
        val needsIntrinsic =
            explicitRows &&
                (rowDefinitions.any { it?.isIntrinsic != false } ||
                    (!definiteHeight && factorsY.any { it > 0 }))
        val ideals =
            if (needsIntrinsic)
                measurables.indices.map { index ->
                    val cell = cells[index]
                    val start = placement.cells[index].row
                    val implicit =
                        (start until start + cell.rowSpan).any {
                            rowDefinitions[it]?.isIntrinsic != false
                        }
                    val intrinsicFlex =
                        !definiteHeight &&
                            (start until start + cell.rowSpan).any { factorsY[it] > 0 }
                    if (implicit || intrinsicFlex) intrinsicHeight(index) else 0
                }
            else emptyList()
        // Height compression is not a block-axis min-content measurement (native Text may
        // truncate).
        val minimumIdeals =
            ideals.indices.map { index ->
                val size = sizing[index]
                if (
                    size?.height != null ||
                        size?.heightIntrinsic != null ||
                        size?.heightFraction?.viewportReference != null
                )
                    ideals[index].toFloat()
                else size?.minHeight?.toPx()
            }
        val rowValues =
            if (needsIntrinsic)
                measurables.indices.flatMap { index ->
                    val start = placement.cells[index].row
                    val state = data[index]?.subgridRows?.takeIf { it.enabled }
                    if (state != null)
                        state.rowContributions.map {
                            it.copy(range = (start + it.range.first)..(start + it.range.last))
                        }
                    else
                        listOf(
                            SubgridContribution(
                                start until start + cells[index].rowSpan,
                                ideals[index].toFloat(),
                                ideals[index].toFloat(),
                                minimumIdeals[index],
                            ),
                        )
                }
            else emptyList()
        if (inheritedRows?.intrinsic == true) subgridRows?.reportRows(rowValues, gy)
        val rowGroups =
            rowValues.indices.groupBy { rowValues[it].range.count() }.toSortedMap().values
        if (explicitRows) {
            val tracks = rowDefinitions.map { it ?: TW.GridTrack.Auto }
            val fixedY =
                tracks
                    .map { ((it.minimumSizing as? TW.GridMinimum.Points)?.value ?: 0f) * density }
                    .toMutableList()
            val limitsY = gridResolveIntrinsic(fixedY, tracks, rowValues, gy, density)
            gridMaximize(
                fixedY,
                limitsY,
                if (definiteHeight) (constraints.maxHeight - verticalGaps).toFloat() else null,
            )
            val unitY =
                if (definiteHeight) {
                    gridFraction(fixedY, factorsY, (constraints.maxHeight - verticalGaps).toFloat())
                } else
                    cells.indices.maxOfOrNull { index ->
                        val cell = cells[index]
                        val start = placement.cells[index].row
                        val range = start until start + cell.rowSpan
                        val factor = range.sumOf { factorsY[it].toDouble() }.toFloat()
                        if (factor <= 0f) 0f
                        else {
                            gridFraction(
                                range.map { fixedY[it] },
                                range.map { factorsY[it] },
                                ideals[index] - gy * (cell.rowSpan - 1),
                            )
                        }
                    } ?: 0f
            val intrinsicUnitY =
                if (definiteHeight) 0f
                else
                    fixedY.indices.maxOfOrNull {
                        if (factorsY[it] > 0) fixedY[it] / factorsY[it].coerceAtLeast(1f) else 0f
                    } ?: 0f
            var edgeY = 0.0
            heights.indices.forEach { index ->
                val previous = edgeY.roundToInt()
                edgeY += maxOf(fixedY[index], factorsY[index] * maxOf(unitY, intrinsicUnitY))
                heights[index] = edgeY.roundToInt() - previous
            }
        }
        // A loose native height constraint is a limit, not a definite grid height.
        // Auto rows and explicit fr rows keep their natural height unless the native
        // parent imposes a fixed height or minimum.
        val fillsHeight =
            definiteHeight &&
                ((explicitRows && factorsY.any { it > 0 }) ||
                    (alignContent != TW.Justify.Start && alignContent != TW.Justify.Stretch))
        val beforeHeight =
            constraints.constrainHeight(
                if (fillsHeight) constraints.maxHeight else heights.sum() + verticalGaps,
            )
        if (explicitRows && alignContent == TW.Justify.Stretch) {
            gridStretch(
                heights,
                rowDefinitions.map { it?.stretches != false },
                beforeHeight - verticalGaps,
            )
        }
        val beforeVertical =
            gridDistribution(
                alignContent,
                (beforeHeight - heights.sum() - verticalGaps).toDouble(),
                heights.size,
                alignSafe,
            )
        val beforeYs = gridTrackStarts(heights, gy + beforeVertical.second, beforeVertical.first)
        val placeables = arrayOfNulls<Placeable>(measurables.size)
        if (explicitRows) {
            measurables.indices.forEach { index ->
                val cell = cells[index]
                val start = placement.cells[index].row
                data[index]
                    ?.subgridRows
                    ?.configureRows(
                        heights.slice(start until start + cell.rowSpan),
                        gy + beforeVertical.second.toFloat(),
                        transient = transientMeasurement,
                    )
            }
            measurables.indices.forEach { index ->
                val cell = cells[index]
                val start = placement.cells[index].row
                val end = start + cell.rowSpan - 1
                placeables[index] =
                    measureCell(index, beforeYs[end] + heights[end] - beforeYs[start])
            }
        } else {
            measurables.indices
                .filter {
                    alignContent != TW.Justify.Stretch &&
                        sizing[it]?.heightFraction == null &&
                        !cells[it].stretchHeight
                }
                .forEach { index ->
                    placeables[index] = measureCell(index, null)
                }
            val natural = MutableList(heights.size) { 0f }
            for (indices in cells.indices.groupBy { cells[it].rowSpan }.toSortedMap().values) {
                val contributions = indices.map { index ->
                    val start = placement.cells[index].row
                    (start until start + cells[index].rowSpan) to
                        (placeables[index]?.height ?: intrinsicHeight(index)).toFloat()
                }
                gridGrowIntrinsic(natural, List(heights.size) { true }, contributions, gy)
            }
            var edge = 0.0
            heights.indices.forEach { index ->
                val previous = edge.roundToInt()
                edge += natural[index]
                heights[index] = edge.roundToInt() - previous
            }
        }
        val height =
            constraints.constrainHeight(
                if (fillsHeight) constraints.maxHeight else heights.sum() + verticalGaps,
            )
        if (!explicitRows && alignContent == TW.Justify.Stretch) {
            gridStretch(
                heights,
                rowDefinitions.map { it?.stretches != false },
                height - verticalGaps,
            )
        }
        val vertical =
            gridDistribution(
                alignContent,
                (height - heights.sum() - verticalGaps).toDouble(),
                heights.size,
                alignSafe,
            )
        val ys = gridTrackStarts(heights, gy + vertical.second, vertical.first)
        measurables.indices.forEach { index ->
            val cell = cells[index]
            val start = placement.cells[index].row
            data[index]
                ?.subgridRows
                ?.configureRows(
                    heights.slice(start until start + cell.rowSpan),
                    gy + vertical.second.toFloat(),
                    transient = transientMeasurement,
                )
        }
        measurables.indices
            .filter { placeables[it] == null }
            .forEach { index ->
                val cell = cells[index]
                val start = placement.cells[index].row
                val end = start + cell.rowSpan - 1
                placeables[index] = measureCell(index, ys[end] + heights[end] - ys[start])
            }
        val absolute = positioned.map { measurable ->
            val parentData = measurable.parentData as TWLayoutData
            val cell = parentData.grid ?: GridCell()
            val x =
                gridAbsoluteAxis(
                    cell.column,
                    cell.columnEnd,
                    cell.columnSpan,
                    cell.columnSpanSpecified,
                    columns.size,
                    resolved.columnOffset,
                    xs,
                    widths,
                    width,
                )
            val y =
                gridAbsoluteAxis(
                    cell.row,
                    cell.rowEnd,
                    cell.rowSpan,
                    cell.rowSpanSpecified,
                    rows.size,
                    resolved.rowOffset,
                    ys,
                    heights,
                    height,
                )
            val origin =
                if (layoutDirection == LayoutDirection.Rtl) width - x.first - x.second else x.first
            val measured =
                measureAbsolute(
                    measurable,
                    x.second,
                    y.second,
                    cell.autoMargins,
                    staticPosition = { used ->
                        val aligned =
                            cell.alignment.align(used, IntSize(width, height), layoutDirection)
                        IntOffset(aligned.x - origin, aligned.y - y.first)
                    },
                )
            measured.copy(x = measured.x + origin, y = measured.y + y.first)
        }
        layout(width, height) {
            placeables.forEachIndexed { index, measured ->
                val placeable = requireNotNull(measured)
                val cell = cells[index]
                val position = placement.cells[index]
                val end = position.row + cell.rowSpan - 1
                val cellHeight = ys[end] + heights[end] - ys[position.row]
                val slotWidth = cellWidth(index)
                val origin =
                    if (layoutDirection == LayoutDirection.Rtl)
                        width - xs[position.column] - slotWidth
                    else xs[position.column]
                val alignment =
                    cell.alignment.align(
                        IntSize(placeable.measuredWidth, placeable.measuredHeight),
                        IntSize(slotWidth, cellHeight),
                        layoutDirection,
                    )
                val rtl = layoutDirection == LayoutDirection.Rtl
                val margins = cell.autoMargins
                val left =
                    TW.Edge.Left in margins || (if (rtl) TW.Edge.End else TW.Edge.Start) in margins
                val right =
                    TW.Edge.Right in margins || (if (rtl) TW.Edge.Start else TW.Edge.End) in margins
                val top = TW.Edge.Top in margins
                val bottom = TW.Edge.Bottom in margins
                val freeX = slotWidth - placeable.measuredWidth
                val freeY = cellHeight - placeable.measuredHeight
                val x =
                    if ((left || right) && freeX >= 0)
                        (if (left) (if (right) freeX / 2 else freeX) else 0)
                    else alignment.x
                val y =
                    if ((top || bottom) && freeY >= 0)
                        (if (top) (if (bottom) freeY / 2 else freeY) else 0)
                    else alignment.y
                // Native-only nodes still need the original coercion correction.
                // Common own boxes already anchor their overflow to logical start.
                val common = sizeHasCommonOwner(data[index]?.sizing)
                val dx = placeable.measuredWidth - placeable.width
                val dy = placeable.measuredHeight - placeable.height
                val correctionX =
                    if (common) {
                        if (rtl) dx else 0
                    } else dx / 2
                val correctionY = if (common) 0 else dy / 2
                placeable.place(origin + x + correctionX, ys[position.row] + y + correctionY)
            }
            absolute.forEach { it.child.place(it.x, it.y) }
        }
    }
    fun IntrinsicMeasureScope.inheritedColumnWidth(
        measurables: List<IntrinsicMeasurable>,
        height: Int,
        maximum: Boolean,
    ): Int? {
        val config = subgridColumns?.columnQuery?.takeIf { it.intrinsic } ?: return null
        val usedGap = if (explicitGapX) horizontalGap.toPx() else config.gap
        val children = gridOrderedFlowChildren(measurables)
        val data = children.map { it.parentData as? TWLayoutData }
        val resolved =
            resolveGrid(
                data.map { it?.grid ?: GridCell() },
                config.sizes.size,
                definedRows.size,
                boundedColumns = true,
            )
        val placement =
            gridPlacement(
                resolved.items,
                config.sizes.size,
                definedRows.size + resolved.rowOffset,
                flow,
            )
        val values =
            children.indices.flatMap { index ->
                val cell = resolved.items[index]
                val range =
                    subgridTrackRange(
                        placement.cells[index].column,
                        cell.columnSpan,
                        config.sizes.size,
                    )
                val start = range.first
                val state = data[index]?.subgridColumns?.takeIf { it.enabled }
                if (state != null) {
                    state.configureColumns(
                        List(range.second) { 0 },
                        usedGap,
                        layoutDirection == LayoutDirection.Rtl,
                        intrinsic = true,
                    )
                    children[index].maxIntrinsicWidth(height)
                    state.columnContributions.map {
                        it.copy(range = (start + it.range.first)..(start + it.range.last))
                    }
                } else {
                    val minimum = children[index].minIntrinsicWidth(height).toFloat()
                    val size = data[index]?.flex
                    val independentWidth =
                        size?.width != null ||
                            size?.widthIntrinsic != null ||
                            size?.widthFraction?.viewportReference != null
                    val minimumContribution =
                        if (independentWidth) minimum else size?.minWidth?.toPx()
                    listOf(
                        SubgridContribution(
                            start until start + range.second,
                            minimum,
                            children[index].maxIntrinsicWidth(height).toFloat(),
                            minimumContribution,
                        ),
                    )
                }
            }
        subgridColumns.reportColumns(values, usedGap, layoutDirection == LayoutDirection.Rtl)
        val tracks = MutableList(config.sizes.size) { 0f }
        for (group in values.groupBy { it.range.count() }.toSortedMap().values) {
            gridGrowIntrinsic(
                tracks,
                tracks.map { true },
                group.map { it.range to if (maximum) it.maximum else it.minimum },
                usedGap,
            )
        }
        return (tracks.sum() + usedGap * (tracks.size - 1)).roundToInt()
    }
    return object : MeasurePolicy by policy {
            override fun IntrinsicMeasureScope.minIntrinsicHeight(
                measurables: List<IntrinsicMeasurable>,
                width: Int,
            ): Int =
                withGridFractionQueries(measurables) {
                    with(intrinsicPolicy ?: policy) { minIntrinsicHeight(measurables, width) }
                }

            override fun IntrinsicMeasureScope.maxIntrinsicHeight(
                measurables: List<IntrinsicMeasurable>,
                width: Int,
            ): Int =
                withGridFractionQueries(measurables) {
                    with(intrinsicPolicy ?: policy) { maxIntrinsicHeight(measurables, width) }
                }

            override fun IntrinsicMeasureScope.minIntrinsicWidth(
                measurables: List<IntrinsicMeasurable>,
                height: Int,
            ): Int =
                withGridFractionQueries(measurables) {
                    inheritedColumnWidth(measurables, height, false)
                        ?: with(intrinsicPolicy ?: policy) {
                            minIntrinsicWidth(measurables, height)
                        }
                }

            override fun IntrinsicMeasureScope.maxIntrinsicWidth(
                measurables: List<IntrinsicMeasurable>,
                height: Int,
            ): Int =
                withGridFractionQueries(measurables) {
                    inheritedColumnWidth(measurables, height, true)
                        ?: with(intrinsicPolicy ?: policy) {
                            maxIntrinsicWidth(measurables, height)
                        }
                }
        }
        .displayAware()
}

// CSS Grid: find the size of an fr, freezing tracks that reach their minimum.
internal fun gridFraction(bases: List<Float>, factors: List<Float>, space: Float): Float {
    val active = factors.map { it > 0 }.toMutableList()
    while (true) {
        val fixed = bases.indices.sumOf { if (active[it]) 0.0 else bases[it].toDouble() }.toFloat()
        val sum =
            factors.indices.sumOf { if (active[it]) factors[it].toDouble() else 0.0 }.toFloat()
        val unit = (space - fixed).coerceAtLeast(0f) / sum.coerceAtLeast(1f)
        val frozen = bases.indices.filter { active[it] && unit * factors[it] < bases[it] }
        if (frozen.isEmpty()) return unit
        frozen.forEach { active[it] = false }
    }
}

internal fun gridGrowIntrinsic(
    bases: MutableList<Float>,
    eligible: List<Boolean>,
    contributions: List<Pair<IntRange, Float>>,
    gap: Float,
    caps: List<Float>? = null,
) {
    val increases = FloatArray(bases.size)
    for ((range, content) in contributions) {
        val targets = range.filter { eligible[it] }
        if (targets.isEmpty()) continue
        val existing = range.sumOf { bases[it].toDouble() }.toFloat() + gap * (range.count() - 1)
        var remaining = (content - existing).coerceAtLeast(0f)
        if (caps == null) {
            val addition = remaining / targets.size
            for (index in targets) increases[index] = maxOf(increases[index], addition)
            continue
        }
        val item = FloatArray(bases.size)
        var active = targets.filter { maxOf(bases[it], caps[it]) > bases[it] }
        while (remaining > 0f && active.isNotEmpty()) {
            val share = remaining / active.size
            var distributed = 0f
            for (index in active) {
                val addition =
                    minOf(
                        share,
                        (maxOf(bases[index], caps[index]) - bases[index] - item[index])
                            .coerceAtLeast(0f),
                    )
                item[index] += addition
                distributed += addition
            }
            if (distributed <= 0f) break
            remaining = (remaining - distributed).coerceAtLeast(0f)
            active = active.filter { bases[it] + item[it] < maxOf(bases[it], caps[it]) }
        }
        for (index in targets) increases[index] = maxOf(increases[index], item[index])
    }
    for (index in bases.indices) bases[index] += increases[index]
}

private fun gridMaximize(bases: MutableList<Float>, limits: List<Float>, space: Float?) {
    if (space == null) {
        bases.indices.forEach { bases[it] = limits[it] }
        return
    }
    var remaining = (space - bases.sum()).coerceAtLeast(0f)
    var active = bases.indices.filter { limits[it] > bases[it] }
    while (remaining > 0f && active.isNotEmpty()) {
        val share = remaining / active.size
        active.forEach { index ->
            val increase = minOf(share, limits[index] - bases[index])
            bases[index] += increase
            remaining -= increase
        }
        active = active.filter { limits[it] > bases[it] }
        if (share <= Math.ulp(1f)) break
    }
}

private fun gridDistribution(
    mode: TW.Justify,
    available: Double,
    count: Int,
    safe: Boolean,
): Pair<Double, Double> {
    val free = if (safe) available.coerceAtLeast(0.0) else available
    return when (mode) {
        TW.Justify.Start,
        TW.Justify.Stretch -> 0.0 to 0.0
        TW.Justify.End -> free to 0.0
        TW.Justify.Center -> free / 2 to 0.0
        TW.Justify.Between -> 0.0 to if (count > 1) free.coerceAtLeast(0.0) / (count - 1) else 0.0
        TW.Justify.Around ->
            if (free < 0) 0.0 to 0.0 else (free / maxOf(1, count) / 2) to (free / maxOf(1, count))
        TW.Justify.Evenly ->
            if (free < 0) 0.0 to 0.0 else (free / (count + 1)) to (free / (count + 1))
    }
}

private fun gridTrackStarts(sizes: IntArray, gap: Double, start: Double): IntArray {
    var position = start
    return IntArray(sizes.size) { index ->
        val origin = position.roundToInt()
        position += sizes[index] + gap
        origin
    }
}

internal fun gridAbsoluteAxis(
    start: Int,
    end: Int,
    span: Int,
    spanSpecified: Boolean,
    explicit: Int,
    offset: Int,
    starts: IntArray,
    sizes: IntArray,
    container: Int,
): Pair<Int, Int> {
    fun line(value: Int): Int? {
        if (value == 0) return null
        val raw = if (value > 0) value.toLong() - 1 else explicit.toLong() + 1 + value
        val index = raw + offset
        return index.takeIf { it in 0L..sizes.size.toLong() }?.toInt()
    }
    var first = line(start)
    var last = line(end)
    if (first != null && last != null) {
        if (first > last) {
            val swap = first
            first = last
            last = swap
        } else if (first == last) last = null
    }
    if (spanSpecified) {
        if (first != null && last == null && span <= sizes.size - first) last = first + span
        else if (last != null && first == null && span <= last) first = last - span
    }
    val leading =
        first?.let {
            if (it < sizes.size) starts[it]
            else if (sizes.isNotEmpty()) starts.last() + sizes.last() else 0
        } ?: 0
    val trailing =
        last?.let { if (it > 0) starts[it - 1] + sizes[it - 1] else starts.firstOrNull() ?: 0 }
            ?: container
    return leading to (trailing - leading).coerceAtLeast(0)
}

internal fun gridStretch(bases: IntArray, eligible: List<Boolean>, space: Int) {
    val targets = bases.indices.filter { eligible[it] }
    if (targets.isEmpty()) return
    val free = (space - bases.sum()).coerceAtLeast(0)
    var assigned = 0
    targets.forEachIndexed { ordinal, index ->
        val edge = ((ordinal + 1).toDouble() * free / targets.size).roundToInt()
        bases[index] += edge - assigned
        assigned = edge
    }
}

private val TW.GridTrack.minimumSizing: TW.GridMinimum
    get() =
        when (this) {
            is TW.GridTrack.Points -> TW.GridMinimum.Points(value)
            is TW.GridTrack.MinMax -> minimum
            TW.GridTrack.MinContent -> TW.GridMinimum.MinContent
            TW.GridTrack.MaxContent -> TW.GridMinimum.MaxContent
            TW.GridTrack.Auto,
            is TW.GridTrack.FitContent,
            is TW.GridTrack.FitContentPercent -> TW.GridMinimum.Auto
            is TW.GridTrack.Fr,
            is TW.GridTrack.Percent -> TW.GridMinimum.Points(0f)
        }
private val TW.GridTrack.maximumSizing: TW.GridMaximum
    get() =
        when (this) {
            is TW.GridTrack.Points -> TW.GridMaximum.Points(value)
            is TW.GridTrack.Fr -> TW.GridMaximum.Fr(value)
            is TW.GridTrack.MinMax -> maximum
            TW.GridTrack.MinContent -> TW.GridMaximum.MinContent
            TW.GridTrack.MaxContent,
            is TW.GridTrack.FitContent,
            is TW.GridTrack.FitContentPercent -> TW.GridMaximum.MaxContent
            TW.GridTrack.Auto -> TW.GridMaximum.Auto
            is TW.GridTrack.Percent -> TW.GridMaximum.Points(0f)
        }
private val TW.GridTrack.isFlexible: Boolean
    get() = maximumSizing is TW.GridMaximum.Fr
private val TW.GridTrack.fraction: Float
    get() = (maximumSizing as? TW.GridMaximum.Fr)?.value ?: 0f
private val TW.GridTrack.hasIntrinsicMinimum: Boolean
    get() = minimumSizing !is TW.GridMinimum.Points
private val TW.GridTrack.hasIntrinsicMaximum: Boolean
    get() =
        maximumSizing == TW.GridMaximum.Auto ||
            maximumSizing == TW.GridMaximum.MinContent ||
            maximumSizing == TW.GridMaximum.MaxContent
private val TW.GridTrack.isIntrinsic: Boolean
    get() = hasIntrinsicMinimum || hasIntrinsicMaximum
private val TW.GridTrack.hasContentMinimum: Boolean
    get() = minimumSizing == TW.GridMinimum.MinContent || minimumSizing == TW.GridMinimum.MaxContent
private val TW.GridTrack.hasMaxContentLimit: Boolean
    get() = maximumSizing == TW.GridMaximum.Auto || maximumSizing == TW.GridMaximum.MaxContent
private val TW.GridTrack.stretches: Boolean
    get() = maximumSizing == TW.GridMaximum.Auto

private val TW.GridTrack.needsIntrinsicReference: Boolean
    get() = isPercentage || (isFlexible && fraction < 1f)

private val TW.GridTrack.isPercentage: Boolean
    get() =
        this is TW.GridTrack.Percent ||
            this is TW.GridTrack.FitContentPercent ||
            (this is TW.GridTrack.MinMax &&
                (minimum is TW.GridMinimum.Percent || maximum is TW.GridMaximum.Percent))

private inline fun <T> withGridFractionQueries(
    measurables: List<IntrinsicMeasurable>,
    block: () -> T,
): T {
    val scopes =
        measurables
            .flatMap { child ->
                val sizing = (child.parentData as? TWLayoutData)?.flex
                listOfNotNull(
                    sizing?.widthAllocation,
                    sizing?.heightAllocation,
                    sizing?.widthIntrinsic?.context,
                    sizing?.heightIntrinsic?.context,
                    sizing?.widthFraction?.context,
                    sizing?.heightFraction?.context,
                )
            }
            .distinct()
            .map { it.beginQuery() }
    return try {
        block()
    } finally {
        scopes.asReversed().forEach { it.close() }
    }
}

private fun gridAutomaticMinimum(
    value: SubgridContribution,
    tracks: List<TW.GridTrack>,
    gap: Float,
    density: Float,
): Float {
    value.minimumContribution?.let {
        return it
    }
    if (value.range.count() > 1 && value.range.any { tracks[it].isFlexible }) return 0f
    if (value.range.all { tracks[it].maximumSizing is TW.GridMaximum.Points }) {
        val limit =
            value.range
                .sumOf {
                    ((tracks[it].maximumSizing as TW.GridMaximum.Points).value * density).toDouble()
                }
                .toFloat() + gap * (value.range.count() - 1)
        return minOf(value.minimum, limit)
    }
    return value.minimum
}

private fun gridResolveIntrinsic(
    bases: MutableList<Float>,
    tracks: List<TW.GridTrack>,
    values: List<SubgridContribution>,
    gap: Float,
    density: Float,
): List<Float> {
    val limits =
        tracks.indices
            .map { index ->
                val maximum = tracks[index].maximumSizing
                if (maximum is TW.GridMaximum.Points) maxOf(bases[index], maximum.value * density)
                else Float.POSITIVE_INFINITY
            }
            .toMutableList()
    fun fitCap(index: Int) =
        maxOf(
            bases[index],
            (tracks[index] as? TW.GridTrack.FitContent)?.value?.times(density)
                ?: Float.POSITIVE_INFINITY,
        )
    val nonflex = values.filter { value -> value.range.none { tracks[it].isFlexible } }
    for ((span, group) in nonflex.groupBy { it.range.count() }.toSortedMap()) {
        if (span == 1) {
            for (value in group) {
                val index = value.range.first
                val track = tracks[index]
                val minimum =
                    when (track.minimumSizing) {
                        is TW.GridMinimum.Points -> bases[index]
                        is TW.GridMinimum.Percent ->
                            error("Grid percentages must resolve before track sizing")
                        TW.GridMinimum.Auto -> gridAutomaticMinimum(value, tracks, gap, density)
                        TW.GridMinimum.MinContent -> value.minimum
                        TW.GridMinimum.MaxContent -> value.maximum
                    }
                bases[index] = maxOf(bases[index], minimum)
                if (track.hasIntrinsicMaximum) {
                    val maximum = if (track.hasMaxContentLimit) value.maximum else value.minimum
                    val target = maxOf(bases[index], minOf(maximum, fitCap(index)))
                    limits[index] =
                        if (limits[index].isFinite()) maxOf(limits[index], target) else target
                }
            }
        } else {
            for (phase in 0..2) {
                val eligible = tracks.map {
                    when (phase) {
                        0 -> it.hasIntrinsicMinimum
                        1 -> it.hasContentMinimum
                        else -> it.minimumSizing == TW.GridMinimum.MaxContent
                    }
                }
                val contributions = group.map { value ->
                    value.range to
                        when (phase) {
                            0 -> gridAutomaticMinimum(value, tracks, gap, density)
                            1 -> value.minimum
                            else -> value.maximum
                        }
                }
                val preferred = tracks.map {
                    if (phase == 2) it.hasMaxContentLimit else it.hasIntrinsicMaximum
                }
                gridDistributeIntrinsic(
                    bases,
                    eligible,
                    contributions,
                    gap,
                    limits,
                    preferred,
                    tracks.map { Float.POSITIVE_INFINITY },
                    true,
                )
            }
            for (index in limits.indices) limits[index] = maxOf(limits[index], bases[index])
            val infinitelyGrowable = BooleanArray(tracks.size)
            for (maximum in listOf(false, true)) {
                val eligible = tracks.map {
                    if (maximum) it.hasMaxContentLimit else it.hasIntrinsicMaximum
                }
                val infinite = limits.map { !it.isFinite() }
                val sizes =
                    limits.indices
                        .map { if (infinite[it]) bases[it] else limits[it] }
                        .toMutableList()
                val fitCaps = tracks.indices.map { fitCap(it) }
                val caps =
                    limits.indices.map {
                        if (infinite[it] || infinitelyGrowable[it]) fitCaps[it] else limits[it]
                    }
                val covered =
                    gridDistributeIntrinsic(
                        sizes,
                        eligible,
                        group.map { it.range to if (maximum) it.maximum else it.minimum },
                        gap,
                        caps,
                        eligible,
                        fitCaps,
                        false,
                    )
                for (index in limits.indices) if (covered[index]) {
                    limits[index] = sizes[index]
                    if (!maximum) infinitelyGrowable[index] = infinite[index]
                }
            }
        }
        for (index in limits.indices) limits[index] = maxOf(limits[index], bases[index])
    }
    val flexible = values.filter { value -> value.range.any { tracks[it].isFlexible } }
    for (phase in 0..2) {
        val eligible = tracks.map {
            it.isFlexible &&
                when (phase) {
                    0 -> it.hasIntrinsicMinimum
                    1 -> it.hasContentMinimum
                    else -> it.minimumSizing == TW.GridMinimum.MaxContent
                }
        }
        gridGrowFlexibleMinimums(
            bases,
            eligible,
            tracks.map { it.fraction },
            flexible.map { value ->
                value.range to
                    when (phase) {
                        0 -> gridAutomaticMinimum(value, tracks, gap, density)
                        1 -> value.minimum
                        else -> value.maximum
                    }
            },
            gap,
        )
    }
    return limits.indices.map {
        if (limits[it].isFinite()) maxOf(bases[it], limits[it]) else bases[it]
    }
}

/** CSS intrinsic sizing uses planned per-item increases and freezes finite growth limits. */
private fun gridDistributeIntrinsic(
    sizes: MutableList<Float>,
    eligible: List<Boolean>,
    contributions: List<Pair<IntRange, Float>>,
    gap: Float,
    caps: List<Float>,
    beyond: List<Boolean>,
    beyondCaps: List<Float>,
    fallback: Boolean,
): BooleanArray {
    val planned = DoubleArray(sizes.size)
    val covered = BooleanArray(sizes.size)
    for ((range, contribution) in contributions) {
        val affected = range.filter { eligible[it] }
        if (affected.isEmpty()) continue
        affected.forEach { covered[it] = true }
        var remaining =
            (contribution.toDouble() -
                    gap * (range.count() - 1) -
                    range.sumOf { sizes[it].toDouble() })
                .coerceAtLeast(0.0)
        val item = DoubleArray(sizes.size)
        fun distribute(targets: List<Int>, limits: List<Float>) {
            var active = targets.filter { limits[it].toDouble() > sizes[it] + item[it] }
            while (remaining > 0.0 && active.isNotEmpty()) {
                val share = remaining / active.size
                var distributed = 0.0
                for (index in active) {
                    val addition =
                        minOf(
                            share,
                            (limits[index].toDouble() - sizes[index] - item[index]).coerceAtLeast(
                                0.0,
                            ),
                        )
                    item[index] += addition
                    distributed += addition
                }
                val next = (remaining - distributed).coerceAtLeast(0.0)
                if (next >= remaining) break
                remaining = next
                active = active.filter { sizes[it] + item[it] < limits[it] }
            }
        }
        distribute(affected, caps)
        distribute(range.filter { !eligible[it] }, caps)
        val preferred = affected.filter { beyond[it] }
        distribute(if (preferred.isEmpty() && fallback) affected else preferred, beyondCaps)
        for (index in range) planned[index] = maxOf(planned[index], item[index])
    }
    for (index in sizes.indices) sizes[index] = (sizes[index] + planned[index]).toFloat()
    return covered
}

internal fun gridGrowFlexibleMinimums(
    bases: MutableList<Float>,
    eligible: List<Boolean>,
    factors: List<Float>,
    contributions: List<Pair<IntRange, Float>>,
    gap: Float,
) {
    val increases = FloatArray(bases.size)
    for ((range, contribution) in contributions) {
        val targets = range.filter { eligible[it] }
        if (targets.isEmpty()) continue
        val remaining =
            (contribution -
                    gap * (range.count() - 1) -
                    range.sumOf { bases[it].toDouble() }.toFloat())
                .coerceAtLeast(0f)
        val sum = targets.sumOf { factors[it].toDouble() }.toFloat()
        for (index in targets) {
            val weight =
                if (sum >= 1f) factors[index] / sum else factors[index] + (1f - sum) / targets.size
            increases[index] = maxOf(increases[index], remaining * weight)
        }
    }
    for (index in bases.indices) bases[index] += increases[index]
}

private fun sizeHasCommonOwner(sizing: TWSizing?): Boolean =
    sizing?.widthAllocation != null || sizing?.heightAllocation != null
