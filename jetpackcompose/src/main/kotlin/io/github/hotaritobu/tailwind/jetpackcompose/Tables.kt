package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.ParentDataModifierNode
import androidx.compose.ui.node.SemanticsModifierNode
import androidx.compose.ui.node.invalidateParentData
import androidx.compose.ui.node.invalidateSemantics
import androidx.compose.ui.semantics.CollectionInfo
import androidx.compose.ui.semantics.CollectionItemInfo
import androidx.compose.ui.semantics.SemanticsPropertyReceiver
import androidx.compose.ui.semantics.collectionInfo
import androidx.compose.ui.semantics.collectionItemInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.unit.dp
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.roundToInt

internal data class TWTableCellData(
    val row: Int,
    val column: Int,
    val rowSpan: Int,
    val columnSpan: Int,
    val width: Float?,
    val alignment: Alignment,
    val borders: TW.TableCellBorders,
    val onPlaced: ((Int, Int) -> Unit)? = null,
    val widthFromSizing: Boolean = false,
    val minWidth: Float? = null,
    val maxWidth: Float? = null,
)

private data class TWTableCellElement(val data: TWTableCellData) :
    ModifierNodeElement<TWTableCellNode>() {
    override fun create() = TWTableCellNode(data)

    override fun update(node: TWTableCellNode) {
        node.update(data)
    }

    override fun androidx.compose.ui.platform.InspectorInfo.inspectableProperties() {
        name = "tableCell"
        properties["data"] = data
    }
}

private class TWTableCellNode(initial: TWTableCellData) :
    Modifier.Node(), ParentDataModifierNode, SemanticsModifierNode {
    private var resolvedRow: Int? = null
    private var resolvedColumn: Int? = null
    private val placed: (Int, Int) -> Unit = { row, column ->
        if (resolvedRow != row || resolvedColumn != column) {
            resolvedRow = row
            resolvedColumn = column
            if (isAttached) invalidateSemantics()
        }
    }
    private var data = initial.copy(onPlaced = placed)

    fun update(value: TWTableCellData) {
        data = value.copy(onPlaced = placed)
        invalidateParentData()
        invalidateSemantics()
    }

    override fun Density.modifyParentData(parentData: Any?): Any {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        return (parentData ?: TWLayoutData()).copy(tableCell = data)
    }

    override fun SemanticsPropertyReceiver.applySemantics() {
        val row = resolvedRow ?: data.row.takeIf { it > 0 }?.minus(1)
        val column = resolvedColumn ?: data.column.takeIf { it > 0 }?.minus(1)
        if (row != null && column != null)
            collectionItemInfo = CollectionItemInfo(row, data.rowSpan, column, data.columnSpan)
    }
}

/** One-based cell coordinates; zero places the cell in the next free slot. */
public fun Modifier.tableCell(
    row: Int = 0,
    column: Int = 0,
    rowSpan: Int = 1,
    columnSpan: Int = 1,
    width: Float? = null,
    alignment: Alignment = Alignment.TopStart,
    borders: TW.TableCellBorders = TW.TableCellBorders(),
    active: Boolean = true,
): Modifier {
    require(row >= 0 && column >= 0 && rowSpan > 0 && columnSpan > 0)
    require(width == null || width.isFinite() && width >= 0)
    if (!active) return this
    val inherited = sizing()
    val chain =
        if (
            width != null &&
                (inherited.width != null ||
                    inherited.widthFraction != null ||
                    inherited.widthIntrinsic != null)
        )
            sizing(TWSizing(width = width.dp))
        else this
    return chain.then(
        TWTableCellElement(
            TWTableCellData(row, column, rowSpan, columnSpan, width, alignment, borders),
        ),
    )
}

internal data class TWTablePlacedCell(val data: TWTableCellData, val row: Int, val column: Int)

internal data class TWTableInsets(
    val left: Float = 0f,
    val top: Float = 0f,
    val right: Float = 0f,
    val bottom: Float = 0f,
)

internal data class TWTableStroke(
    val start: Offset,
    val end: Offset,
    val border: TW.TableBorder,
    val extendEnds: Boolean = false,
)

internal data class TWTableDrawing(
    val rows: Int = 0,
    val columns: Int = 0,
    val strokes: List<TWTableStroke> = emptyList(),
)

/** Use with the standard Layout composable, and Modifier.tableBorders for border painting. */
@Composable
public fun TW.table(
    columns: Int,
    mode: TW.TableLayoutMode = TW.TableLayoutMode.Auto,
    width: Float? = null,
    columnWidths: List<TW.TableColumn> = emptyList(),
    borderModel: TW.TableBorderModel = TW.TableBorderModel.Collapse,
    borderSpacing: Number = 0,
    borderSpacingX: Number = borderSpacing,
    borderSpacingY: Number = borderSpacing,
    border: TW.TableBorder = TW.TableBorder.None,
): TWTableLayout {
    require(columns > 0 && columnWidths.size <= columns)
    require(width == null || width.isFinite() && width >= 0)
    val spacingX = spacing(borderSpacingX).value
    val spacingY = spacing(borderSpacingY).value
    require(spacingX >= 0 && spacingY >= 0)
    return remember(
        columns,
        mode,
        width,
        columnWidths.toList(),
        borderModel,
        spacingX,
        spacingY,
        border,
    ) {
        TWTableLayout(
            columns,
            mode,
            width,
            columnWidths.toList(),
            borderModel,
            spacingX,
            spacingY,
            border,
        )
    }
}

/**
 * Borders are painted over all native cells, so adjacent cell backgrounds cannot cover shared
 * edges.
 */
public fun Modifier.tableBorders(table: TWTableLayout): Modifier =
    this.semantics {
            val geometry = table.drawing
            collectionInfo = CollectionInfo(geometry.rows, geometry.columns)
        }
        .drawWithCache {
            val layerPaint = Paint()
            val strokes = table.drawing.strokes
            val pathEffects =
                if (strokes.isEmpty()) emptyMap()
                else
                    buildMap<Pair<TW.TableBorderStyle, Float>, PathEffect> {
                        for (stroke in strokes) {
                            val style = stroke.border.style
                            if (
                                style == TW.TableBorderStyle.Dotted ||
                                    style == TW.TableBorderStyle.Dashed
                            ) {
                                val width = stroke.border.effectiveWidth * density
                                if (width > 0f) {
                                    getOrPut(style to width) {
                                        if (style == TW.TableBorderStyle.Dotted)
                                            PathEffect.dashPathEffect(floatArrayOf(0f, width * 2))
                                        else
                                            PathEffect.dashPathEffect(
                                                floatArrayOf(width * 3, width * 3),
                                            )
                                    }
                                }
                            }
                        }
                    }
            onDrawWithContent {
                drawContent()
                if (strokes.isNotEmpty()) {
                    // Resolve border coverage before compositing with the native cells. A
                    // translucent crossing is one border, not two independent source-over paint
                    // operations.
                    val canvas = drawContext.canvas
                    canvas.saveLayer(Rect(Offset.Zero, size), layerPaint)
                    try {
                        strokes.forEach { paintTableStroke(it, pathEffects) }
                    } finally {
                        canvas.restore()
                    }
                }
            }
        }

private fun DrawScope.paintTableStroke(
    stroke: TWTableStroke,
    pathEffects: Map<Pair<TW.TableBorderStyle, Float>, PathEffect>,
) {
    val border = stroke.border
    val width = border.effectiveWidth * density
    if (width <= 0) return
    val start = stroke.start
    val end = stroke.end
    if (border.style == TW.TableBorderStyle.Double) {
        val shift = if (start.y == end.y) Offset(0f, width / 3) else Offset(width / 3, 0f)
        drawLine(border.color, start - shift, end - shift, width / 3, blendMode = BlendMode.Src)
        drawLine(border.color, start + shift, end + shift, width / 3, blendMode = BlendMode.Src)
    } else {
        val dotted = border.style == TW.TableBorderStyle.Dotted
        val effect = pathEffects[border.style to width]
        drawLine(
            border.color,
            start,
            end,
            width,
            if (dotted) StrokeCap.Round
            else if (border.style == TW.TableBorderStyle.Solid && stroke.extendEnds)
                StrokeCap.Square
            else StrokeCap.Butt,
            pathEffect = effect,
            blendMode = BlendMode.Src,
        )
    }
}

/**
 * CSS table measurement without replacing native cell content or its semantics/input
 * implementation.
 */
@Stable
public class TWTableLayout
internal constructor(
    private val columns: Int,
    private val mode: TW.TableLayoutMode,
    private val width: Float?,
    private val columnWidths: List<TW.TableColumn>,
    private val borderModel: TW.TableBorderModel,
    private val spacingX: Float,
    private val spacingY: Float,
    private val border: TW.TableBorder,
) : MeasurePolicy {
    internal var drawing by mutableStateOf(TWTableDrawing())
        private set

    @Composable
    public fun tableAuto(active: Boolean = true): TWTableLayout =
        remember(this, active) {
            if (active) configured(mode = TW.TableLayoutMode.Auto) else this
        }

    @Composable
    public fun tableFixed(active: Boolean = true): TWTableLayout =
        remember(this, active) {
            if (active) configured(mode = TW.TableLayoutMode.Fixed) else this
        }

    @Composable
    public fun borderCollapse(active: Boolean = true): TWTableLayout =
        remember(this, active) {
            if (active) configured(borderModel = TW.TableBorderModel.Collapse) else this
        }

    @Composable
    public fun borderSeparate(active: Boolean = true): TWTableLayout =
        remember(this, active) {
            if (active) configured(borderModel = TW.TableBorderModel.Separate) else this
        }

    @Composable
    public fun borderSpacing(
        value: Number = 0,
        x: Number = value,
        y: Number = value,
    ): TWTableLayout {
        val horizontal = TW.spacing(x).value
        val vertical = TW.spacing(y).value
        return remember(this, horizontal, vertical) {
            configured(spacingX = horizontal, spacingY = vertical)
        }
    }

    private fun configured(
        mode: TW.TableLayoutMode = this.mode,
        borderModel: TW.TableBorderModel = this.borderModel,
        spacingX: Float = this.spacingX,
        spacingY: Float = this.spacingY,
    ) = TWTableLayout(columns, mode, width, columnWidths, borderModel, spacingX, spacingY, border)

    override fun MeasureScope.measure(
        measurables: List<Measurable>,
        constraints: Constraints,
    ): MeasureResult {
        val cells = placeTableCells(measurables.map { tableCellData(it.parentData) }, columns)
        cells.forEach { it.data.onPlaced?.invoke(it.row, it.column) }
        val rows = cells.maxOfOrNull { it.row + it.data.rowSpan } ?: 0
        val separate = borderModel == TW.TableBorderModel.Separate
        val gapX = if (separate) spacingX * density else 0f
        val gapY = if (separate) spacingY * density else 0f
        val edges = tableEdges(cells, columns, rows, borderModel, border, layoutDirection)
        val insets = cells.map { tableInsets(it, edges, separate, density, layoutDirection) }
        val outerWidth = border.effectiveWidth * density
        val outerInsets =
            if (separate) TWTableInsets(outerWidth, outerWidth, outerWidth, outerWidth)
            else edges.outerWidths(density)
        val perimeterX = outerInsets.left + outerInsets.right + gapX * (columns + 1)
        val widthPixels = width?.times(density)
        val minimums = FloatArray(columns)
        val maximums = FloatArray(columns)
        val explicit =
            Array<Float?>(columns) { index ->
                when (val value = columnWidths.getOrNull(index)) {
                    is TW.TableColumn.Points -> value.value * density
                    is TW.TableColumn.Percent ->
                        widthPixels?.let { (it - perimeterX).coerceAtLeast(0f) * value.value / 100 }
                    else -> null
                }
            }
        val fixedMode = mode == TW.TableLayoutMode.Fixed && widthPixels != null
        if (!fixedMode) {
            cells.indices
                .sortedWith(
                    compareBy(
                        { cells[it].data.columnSpan },
                        { cells[it].column },
                        { cells[it].row },
                    ),
                )
                .forEach { index ->
                    val cell = cells[index]
                    val inset = insets[index]
                    val insetWidth = inset.left + inset.right
                    val low = (cell.data.minWidth ?: 0f) * density
                    val high = max(low, (cell.data.maxWidth ?: Float.POSITIVE_INFINITY) * density)
                    val nativeMinimum =
                        measurables[index].minIntrinsicWidth(Constraints.Infinity).toFloat() +
                            if (cell.data.widthFromSizing) 0f else insetWidth
                    val nativeMaximum =
                        measurables[index].maxIntrinsicWidth(Constraints.Infinity).toFloat() +
                            if (cell.data.widthFromSizing) 0f else insetWidth
                    val minimum = max(nativeMinimum.coerceIn(low, high), insetWidth)
                    val maximum = max(minimum, nativeMaximum.coerceIn(low, high))
                    val specified = cell.data.width?.times(density) ?: 0f
                    ensureTableSpan(
                        minimums,
                        cell.column,
                        cell.data.columnSpan,
                        max(minimum, specified) - gapX * (cell.data.columnSpan - 1),
                    )
                    ensureTableSpan(
                        maximums,
                        cell.column,
                        cell.data.columnSpan,
                        max(maximum, specified) - gapX * (cell.data.columnSpan - 1),
                    )
                }
            for (index in 0 until columns) {
                if (columnWidths.getOrNull(index) !is TW.TableColumn.Percent)
                    minimums[index] = max(minimums[index], explicit[index] ?: 0f)
                maximums[index] = max(maximums[index], minimums[index])
            }
        }
        val available =
            if (constraints.hasBoundedWidth) constraints.maxWidth.toFloat()
            else Float.POSITIVE_INFINITY
        val tracks =
            if (mode == TW.TableLayoutMode.Fixed && widthPixels != null) {
                fixedTracks(
                    cells,
                    insets,
                    explicit,
                    (widthPixels - perimeterX).coerceAtLeast(0f),
                    density,
                    gapX,
                )
            } else {
                val minimum = minimums.sum()
                val maximum = maximums.sum()
                val availableTracks = (available - perimeterX).coerceAtLeast(0f)
                val target =
                    if (widthPixels != null) max(minimum, widthPixels - perimeterX)
                    else
                        max(minimum, minOf(maximum, availableTracks))
                            .coerceAtLeast((constraints.minWidth - perimeterX).coerceAtLeast(0f))
                val percentages =
                    Array<Float?>(columns) { index ->
                        if (columnWidths.getOrNull(index) is TW.TableColumn.Percent) explicit[index]
                        else null
                    }
                val constrained =
                    BooleanArray(columns) { index ->
                        columnWidths.getOrNull(index) is TW.TableColumn.Points ||
                            cells.any {
                                it.data.width != null &&
                                    index in it.column until it.column + it.data.columnSpan
                            }
                    }
                autoTableTracks(minimums, maximums, target, percentages, constrained)
            }
        val x = FloatArray(columns + 1)
        x[0] = outerInsets.left + gapX
        for (column in 0 until columns) x[column + 1] = x[column] + tracks[column] + gapX
        val allocatedWidths =
            IntArray(measurables.size) { index ->
                val cell = cells[index]
                val inset = insets[index]
                val allocated =
                    (x[cell.column + cell.data.columnSpan] -
                            x[cell.column] -
                            gapX -
                            inset.left -
                            inset.right)
                        .coerceAtLeast(0f)
                val low =
                    ((cell.data.minWidth ?: 0f) * density - inset.left - inset.right).coerceAtLeast(
                        0f,
                    )
                val high =
                    max(
                        low,
                        (cell.data.maxWidth ?: Float.POSITIVE_INFINITY) * density -
                            inset.left -
                            inset.right,
                    )
                allocated.coerceIn(low, high).roundToInt()
            }
        val heights = FloatArray(rows)
        cells.indices
            .sortedWith(
                compareBy({ cells[it].data.rowSpan }, { cells[it].row }, { cells[it].column }),
            )
            .forEach { index ->
                val cell = cells[index]
                val inset = insets[index]
                val intrinsicH =
                    measurables[index].maxIntrinsicHeight(allocatedWidths[index]).toFloat()
                ensureTableSpan(
                    heights,
                    cell.row,
                    cell.data.rowSpan,
                    intrinsicH + inset.top + inset.bottom - gapY * (cell.data.rowSpan - 1),
                )
            }
        val y = FloatArray(rows + 1)
        y[0] = outerInsets.top + if (rows > 0) gapY else 0f
        for (row in 0 until rows) y[row + 1] = y[row] + heights[row] + gapY
        val placeables = measurables.mapIndexed { index, measurable ->
            val cell = cells[index]
            val inset = insets[index]
            val cellHeight = y[cell.row + cell.data.rowSpan] - y[cell.row] - gapY
            val targetH = (cellHeight - inset.top - inset.bottom).coerceAtLeast(0f).roundToInt()
            measurable.measure(
                Constraints(
                    minWidth = allocatedWidths[index],
                    maxWidth = allocatedWidths[index],
                    minHeight = targetH,
                    maxHeight = Constraints.Infinity,
                ),
            )
        }
        var heightsChanged = false
        cells.indices
            .sortedWith(
                compareBy({ cells[it].data.rowSpan }, { cells[it].row }, { cells[it].column }),
            )
            .forEach { index ->
                val cell = cells[index]
                val inset = insets[index]
                val required =
                    placeables[index].height + inset.top + inset.bottom -
                        gapY * (cell.data.rowSpan - 1)
                val current =
                    (cell.row until cell.row + cell.data.rowSpan)
                        .sumOf { heights[it].toDouble() }
                        .toFloat()
                if (required > current) {
                    ensureTableSpan(heights, cell.row, cell.data.rowSpan, required)
                    heightsChanged = true
                }
            }
        if (heightsChanged) {
            y[0] = outerInsets.top + if (rows > 0) gapY else 0f
            for (row in 0 until rows) y[row + 1] = y[row] + heights[row] + gapY
        }
        val actualWidth = x.last() + outerInsets.right
        val actualHeight = y.last() + outerInsets.bottom
        val layoutWidth = constraints.constrainWidth(ceil(actualWidth.toDouble()).toInt())
        val layoutHeight = constraints.constrainHeight(ceil(actualHeight.toDouble()).toInt())
        drawing =
            TWTableDrawing(
                rows,
                columns,
                tableStrokes(
                    cells,
                    edges,
                    x,
                    y,
                    gapX,
                    gapY,
                    separate,
                    density,
                    layoutDirection,
                    layoutWidth.toFloat(),
                    actualHeight,
                    border,
                    outerInsets,
                ),
            )
        return layout(layoutWidth, layoutHeight) {
            placeables.forEachIndexed { index, placeable ->
                val cell = cells[index]
                val inset = insets[index]
                val cellWidth = x[cell.column + cell.data.columnSpan] - x[cell.column] - gapX
                val cellHeight = y[cell.row + cell.data.rowSpan] - y[cell.row] - gapY
                val inner =
                    IntSize(
                        (cellWidth - inset.left - inset.right).coerceAtLeast(0f).roundToInt(),
                        (cellHeight - inset.top - inset.bottom).coerceAtLeast(0f).roundToInt(),
                    )
                val aligned =
                    cell.data.alignment.align(
                        IntSize(placeable.width, placeable.height),
                        inner,
                        layoutDirection,
                    )
                val logicalStart =
                    x[cell.column] +
                        if (layoutDirection == LayoutDirection.Ltr) inset.left else inset.right
                placeable.placeRelative(
                    logicalStart.roundToInt() +
                        aligned.x.let {
                            if (layoutDirection == LayoutDirection.Ltr) it
                            else inner.width - placeable.width - it
                        },
                    (y[cell.row] + inset.top).roundToInt() + aligned.y,
                )
            }
        }
    }

    override fun IntrinsicMeasureScope.minIntrinsicWidth(
        measurables: List<IntrinsicMeasurable>,
        height: Int,
    ): Int = intrinsicWidth(measurables, false)

    override fun IntrinsicMeasureScope.maxIntrinsicWidth(
        measurables: List<IntrinsicMeasurable>,
        height: Int,
    ): Int = intrinsicWidth(measurables, true)

    private fun IntrinsicMeasureScope.intrinsicWidth(
        measurables: List<IntrinsicMeasurable>,
        maximum: Boolean,
    ): Int {
        val cells = placeTableCells(measurables.map { tableCellData(it.parentData) }, columns)
        val rows = cells.maxOfOrNull { it.row + it.data.rowSpan } ?: 0
        val separate = borderModel == TW.TableBorderModel.Separate
        val edges = tableEdges(cells, columns, rows, borderModel, border, layoutDirection)
        val gap = if (separate) spacingX * density else 0f
        val outer =
            if (separate) border.effectiveWidth * density * 2
            else edges.outerWidths(density).let { it.left + it.right }
        val extras = gap * (columns + 1) + outer
        if (mode == TW.TableLayoutMode.Fixed && width != null) {
            val reference = (width * density - extras).coerceAtLeast(0f)
            val explicit =
                Array<Float?>(columns) { index ->
                    when (val value = columnWidths.getOrNull(index)) {
                        is TW.TableColumn.Points -> value.value * density
                        is TW.TableColumn.Percent -> reference * value.value / 100
                        else -> null
                    }
                }
            val insets = cells.map { tableInsets(it, edges, separate, density, layoutDirection) }
            return ceil(
                    (fixedTracks(cells, insets, explicit, reference, density, gap).sum() + extras)
                        .toDouble(),
                )
                .toInt()
        }
        val tracks = FloatArray(columns)
        cells.indices
            .sortedWith(
                compareBy({ cells[it].data.columnSpan }, { cells[it].column }, { cells[it].row }),
            )
            .forEach { index ->
                val cell = cells[index]
                val inset = tableInsets(cell, edges, separate, density, layoutDirection)
                val measured =
                    if (maximum) measurables[index].maxIntrinsicWidth(Constraints.Infinity)
                    else measurables[index].minIntrinsicWidth(Constraints.Infinity)
                val low = (cell.data.minWidth ?: 0f) * density
                val high = max(low, (cell.data.maxWidth ?: Float.POSITIVE_INFINITY) * density)
                val insetWidth = inset.left + inset.right
                val natural = measured.toFloat() + if (cell.data.widthFromSizing) 0f else insetWidth
                val required =
                    maxOf(
                        natural.coerceIn(low, high),
                        insetWidth,
                        cell.data.width?.times(density) ?: 0f,
                    )
                ensureTableSpan(
                    tracks,
                    cell.column,
                    cell.data.columnSpan,
                    required - gap * (cell.data.columnSpan - 1),
                )
            }
        for (index in tracks.indices) if (columnWidths.getOrNull(index) is TW.TableColumn.Points)
            tracks[index] =
                max(tracks[index], (columnWidths[index] as TW.TableColumn.Points).value * density)
        return ceil((tracks.sum() + extras).toDouble()).toInt()
    }

    private fun fixedTracks(
        cells: List<TWTablePlacedCell>,
        insets: List<TWTableInsets>,
        explicit: Array<Float?>,
        available: Float,
        density: Float,
        gap: Float,
    ): FloatArray {
        val fixed = explicit.copyOf()
        cells.forEachIndexed { index, cell ->
            if (cell.row == 0 && cell.data.width != null) {
                val unspecified =
                    (cell.column until cell.column + cell.data.columnSpan).filter {
                        fixed[it] == null
                    }
                if (unspecified.isNotEmpty()) {
                    val known =
                        (cell.column until cell.column + cell.data.columnSpan)
                            .sumOf { (fixed[it] ?: 0f).toDouble() }
                            .toFloat()
                    val contribution =
                        ((max(cell.data.width * density, insets[index].left + insets[index].right) -
                                known -
                                gap * (cell.data.columnSpan - 1)) / unspecified.size)
                            .coerceAtLeast(0f)
                    unspecified.forEach { fixed[it] = contribution }
                }
            }
        }
        val percentColumns =
            fixed.indices.filter { columnWidths.getOrNull(it) is TW.TableColumn.Percent }
        val pixels =
            fixed.indices
                .filter { it !in percentColumns }
                .sumOf { (fixed[it] ?: 0f).toDouble() }
                .toFloat()
        val percentage = percentColumns.sumOf { (fixed[it] ?: 0f).toDouble() }.toFloat()
        val remaining = (available - pixels).coerceAtLeast(0f)
        if (percentage > remaining && percentage > 0)
            percentColumns.forEach { fixed[it] = (fixed[it] ?: 0f) * remaining / percentage }
        if (fixed.all { it != null } && percentage > 0 && fixed.filterNotNull().sum() < available) {
            val excess = available - fixed.filterNotNull().sum()
            percentColumns.forEach {
                fixed[it] = (fixed[it] ?: 0f) + excess * (explicit[it] ?: 0f) / percentage
            }
        }
        return fixedTableTracks(fixed, available)
    }
}

private fun tableCellData(parentData: Any?): TWTableCellData {
    val data = parentData as? TWLayoutData
    val cell = data?.tableCell ?: defaultTableCell()
    val sizing = data?.sizing ?: return cell
    val low = sizing.minWidth?.value ?: 0f
    val high = max(low, sizing.maxWidth?.value ?: Float.POSITIVE_INFINITY)
    return cell.copy(
        width = (sizing.width?.value ?: cell.width)?.coerceIn(low, high),
        widthFromSizing = sizing.width != null,
        minWidth = sizing.minWidth?.value,
        maxWidth = sizing.maxWidth?.value,
    )
}

private fun defaultTableCell() =
    TWTableCellData(0, 0, 1, 1, null, Alignment.TopStart, TW.TableCellBorders())

internal fun placeTableCells(data: List<TWTableCellData>, columns: Int): List<TWTablePlacedCell> {
    val occupied = mutableSetOf<Pair<Int, Int>>()
    val result = arrayOfNulls<TWTablePlacedCell>(data.size)
    fun free(row: Int, column: Int, cell: TWTableCellData) =
        column + cell.columnSpan <= columns &&
            (row until row + cell.rowSpan).all { r ->
                (column until column + cell.columnSpan).all { c -> (r to c) !in occupied }
            }
    fun reserve(index: Int, row: Int, column: Int) {
        val cell = data[index]
        for (r in row until row + cell.rowSpan) for (c in
            column until column + cell.columnSpan) occupied.add(r to c)
        result[index] = TWTablePlacedCell(cell, row, column)
    }
    data.forEachIndexed { index, cell ->
        require(
            cell.columnSpan <= columns &&
                (cell.column == 0 || cell.column - 1 + cell.columnSpan <= columns),
        )
        if (cell.row > 0 && cell.column > 0) {
            require(free(cell.row - 1, cell.column - 1, cell)) { "Table cells overlap" }
            reserve(index, cell.row - 1, cell.column - 1)
        }
    }
    // Row-constrained cells take their slots before cells whose row is automatic,
    // matching the native Swift layout's explicit/row-constrained/automatic phases.
    val rowCursors = mutableMapOf<Int, Int>()
    data.forEachIndexed { index, cell ->
        if (cell.row > 0 && cell.column == 0) {
            val row = cell.row - 1
            var column = rowCursors[row] ?: 0
            while (!free(row, column, cell) && column + cell.columnSpan <= columns) column++
            require(column + cell.columnSpan <= columns) {
                "The requested table row has no free slot"
            }
            reserve(index, row, column)
            rowCursors[row] = column + cell.columnSpan
        }
    }
    var cursor = 0
    data.forEachIndexed { index, cell ->
        if (cell.row == 0) {
            var row = cursor / columns
            var column = if (cell.column > 0) cell.column - 1 else cursor % columns
            if (cell.column > 0 && column < cursor % columns) row++
            while (!free(row, column, cell)) {
                if (cell.column > 0) row++
                else {
                    column++
                    if (column + cell.columnSpan > columns) {
                        column = 0
                        row++
                    }
                }
            }
            reserve(index, row, column)
            cursor = row * columns + column
        }
    }
    return result.map { requireNotNull(it) }
}

internal fun ensureTableSpan(tracks: FloatArray, start: Int, span: Int, required: Float) {
    val current = (start until start + span).sumOf { tracks[it].toDouble() }.toFloat()
    val extra = ((required - current) / span).coerceAtLeast(0f)
    for (index in start until start + span) tracks[index] += extra
}

internal fun fixedTableTracks(explicit: Array<Float?>, available: Float): FloatArray {
    val known = explicit.filterNotNull().sum()
    val missing = explicit.count { it == null }
    val free = ((available - known) / max(1, missing)).coerceAtLeast(0f)
    val result = FloatArray(explicit.size) { explicit[it] ?: free }
    val extra = ((available - result.sum()) / result.size).coerceAtLeast(0f)
    result.indices.forEach { result[it] += extra }
    return result
}

internal fun autoTableTracks(
    minimums: FloatArray,
    maximums: FloatArray,
    target: Float,
    percentages: Array<Float?> = arrayOfNulls(minimums.size),
    constrained: BooleanArray = BooleanArray(minimums.size),
): FloatArray {
    val minimum = minimums.copyOf()
    val percent = FloatArray(minimum.size) { max(minimum[it], percentages[it] ?: minimum[it]) }
    val specified =
        FloatArray(minimum.size) {
            if (percentages[it] != null) percent[it]
            else if (constrained[it]) maximums[it] else minimum[it]
        }
    val maximum =
        FloatArray(minimum.size) { if (percentages[it] != null) percent[it] else maximums[it] }
    if (target <= minimum.sum()) return minimum
    val guesses = listOf(minimum, percent, specified, maximum)
    for (index in 1 until guesses.size) {
        val lower = guesses[index - 1]
        val upper = guesses[index]
        val low = lower.sum()
        val high = upper.sum()
        if (target <= high && high > low) {
            val factor = (target - low) / (high - low)
            return FloatArray(minimum.size) { lower[it] + factor * (upper[it] - lower[it]) }
        }
    }
    val result = maximum.copyOf()
    val extra = (target - result.sum()).coerceAtLeast(0f)
    val automatic =
        result.indices.filter { percentages[it] == null && !constrained[it] && maximums[it] > 0 }
    val pixels = result.indices.filter { percentages[it] == null && maximums[it] > 0 }
    val percentColumns = result.indices.filter { percentages[it] != null && percentages[it]!! > 0 }
    val recipients = automatic.ifEmpty {
        pixels.ifEmpty { percentColumns.ifEmpty { result.indices.toList() } }
    }
    val weights = recipients.map {
        if (percentages[it] != null) percentages[it]!! else maximums[it]
    }
    val total = weights.sum()
    recipients.forEachIndexed { index, column ->
        result[column] += if (total > 0) extra * weights[index] / total else extra / recipients.size
    }
    return result
}

private data class TWTableEdgeCandidate(
    val border: TW.TableBorder,
    val row: Int,
    val column: Int,
    val cell: Boolean,
)

private class TWTableEdges(
    val vertical: Array<Array<TWTableEdgeCandidate?>>,
    val horizontal: Array<Array<TWTableEdgeCandidate?>>,
) {
    fun outerWidths(density: Float) =
        TWTableInsets(
            (vertical.maxOfOrNull { it.first()?.border?.effectiveWidth ?: 0f } ?: 0f) * density / 2,
            (horizontal.firstOrNull()?.maxOfOrNull { it?.border?.effectiveWidth ?: 0f } ?: 0f) *
                density / 2,
            (vertical.maxOfOrNull { it.last()?.border?.effectiveWidth ?: 0f } ?: 0f) * density / 2,
            (horizontal.lastOrNull()?.maxOfOrNull { it?.border?.effectiveWidth ?: 0f } ?: 0f) *
                density / 2,
        )
}

private fun winner(a: TWTableEdgeCandidate?, b: TWTableEdgeCandidate): TWTableEdgeCandidate {
    if (a == null) return b
    fun priority(candidate: TWTableEdgeCandidate): List<Float> =
        with(candidate) {
            listOf(
                if (border.style == TW.TableBorderStyle.Hidden) 1f else 0f,
                if (border.style == TW.TableBorderStyle.None) 0f else 1f,
                border.effectiveWidth,
                border.style.ordinal.toFloat(),
                if (cell) 1f else 0f,
                -row.toFloat(),
                -column.toFloat(),
            )
        }
    val x = priority(a)
    val y = priority(b)
    for (index in x.indices) if (x[index] != y[index]) return if (x[index] > y[index]) a else b
    return a
}

private fun tableEdges(
    cells: List<TWTablePlacedCell>,
    columns: Int,
    rows: Int,
    model: TW.TableBorderModel,
    border: TW.TableBorder,
    direction: LayoutDirection,
): TWTableEdges {
    val result =
        TWTableEdges(
            Array(rows) { arrayOfNulls(columns + 1) },
            Array(rows + 1) { arrayOfNulls(columns) },
        )
    if (model != TW.TableBorderModel.Collapse) return result
    for (row in 0 until rows) {
        result.vertical[row][0] = TWTableEdgeCandidate(border, 0, 0, false)
        result.vertical[row][columns] = TWTableEdgeCandidate(border, 0, 0, false)
    }
    for (column in 0 until columns) {
        result.horizontal[0][column] = TWTableEdgeCandidate(border, 0, 0, false)
        result.horizontal[rows][column] = TWTableEdgeCandidate(border, 0, 0, false)
    }
    cells.forEach { cell ->
        // Columns follow inline direction: earlier logical columns win both LTR and RTL color ties.
        fun candidate(border: TW.TableBorder) =
            TWTableEdgeCandidate(border, cell.row, cell.column, true)
        for (row in cell.row until cell.row + cell.data.rowSpan) {
            result.vertical[row][cell.column] =
                winner(result.vertical[row][cell.column], candidate(cell.data.borders.start))
            result.vertical[row][cell.column + cell.data.columnSpan] =
                winner(
                    result.vertical[row][cell.column + cell.data.columnSpan],
                    candidate(cell.data.borders.end),
                )
        }
        for (column in cell.column until cell.column + cell.data.columnSpan) {
            result.horizontal[cell.row][column] =
                winner(result.horizontal[cell.row][column], candidate(cell.data.borders.top))
            result.horizontal[cell.row + cell.data.rowSpan][column] =
                winner(
                    result.horizontal[cell.row + cell.data.rowSpan][column],
                    candidate(cell.data.borders.bottom),
                )
        }
    }
    return result
}

private fun tableInsets(
    cell: TWTablePlacedCell,
    edges: TWTableEdges,
    separate: Boolean,
    density: Float,
    direction: LayoutDirection,
): TWTableInsets {
    val first = cell.column
    val last = first + cell.data.columnSpan
    val top = cell.row
    val bottom = top + cell.data.rowSpan
    val startWidth: Float
    val endWidth: Float
    val topWidth: Float
    val bottomWidth: Float
    if (separate) {
        startWidth = cell.data.borders.start.effectiveWidth * density
        endWidth = cell.data.borders.end.effectiveWidth * density
        topWidth = cell.data.borders.top.effectiveWidth * density
        bottomWidth = cell.data.borders.bottom.effectiveWidth * density
    } else {
        startWidth =
            (top until bottom)
                .maxOfOrNull { edges.vertical[it][first]?.border?.effectiveWidth ?: 0f }
                ?.times(density / 2) ?: 0f
        endWidth =
            (top until bottom)
                .maxOfOrNull { edges.vertical[it][last]?.border?.effectiveWidth ?: 0f }
                ?.times(density / 2) ?: 0f
        topWidth =
            (first until last)
                .maxOfOrNull { edges.horizontal[top][it]?.border?.effectiveWidth ?: 0f }
                ?.times(density / 2) ?: 0f
        bottomWidth =
            (first until last)
                .maxOfOrNull { edges.horizontal[bottom][it]?.border?.effectiveWidth ?: 0f }
                ?.times(density / 2) ?: 0f
    }
    return if (direction == LayoutDirection.Ltr)
        TWTableInsets(startWidth, topWidth, endWidth, bottomWidth)
    else TWTableInsets(endWidth, topWidth, startWidth, bottomWidth)
}

private fun tableStrokes(
    cells: List<TWTablePlacedCell>,
    edges: TWTableEdges,
    x: FloatArray,
    y: FloatArray,
    gapX: Float,
    gapY: Float,
    separate: Boolean,
    density: Float,
    direction: LayoutDirection,
    width: Float,
    height: Float,
    border: TW.TableBorder,
    outer: TWTableInsets,
): List<TWTableStroke> {
    val strokes = mutableListOf<TWTableStroke>()
    fun point(x: Float, y: Float) =
        Offset(if (direction == LayoutDirection.Ltr) x else width - x, y)
    fun line(
        x1: Float,
        y1: Float,
        x2: Float,
        y2: Float,
        border: TW.TableBorder,
        extendEnds: Boolean = !separate,
    ) {
        if (border.effectiveWidth > 0)
            strokes.add(TWTableStroke(point(x1, y1), point(x2, y2), border, extendEnds))
    }
    if (separate) {
        cells.forEach { cell ->
            val left = x[cell.column]
            val right = x[cell.column + cell.data.columnSpan] - gapX
            val top = y[cell.row]
            val bottom = y[cell.row + cell.data.rowSpan] - gapY
            val b = cell.data.borders
            line(
                left,
                top + b.top.effectiveWidth * density / 2,
                right,
                top + b.top.effectiveWidth * density / 2,
                b.top,
            )
            line(
                left,
                bottom - b.bottom.effectiveWidth * density / 2,
                right,
                bottom - b.bottom.effectiveWidth * density / 2,
                b.bottom,
            )
            line(
                left + b.start.effectiveWidth * density / 2,
                top,
                left + b.start.effectiveWidth * density / 2,
                bottom,
                b.start,
            )
            line(
                right - b.end.effectiveWidth * density / 2,
                top,
                right - b.end.effectiveWidth * density / 2,
                bottom,
                b.end,
            )
        }
        val half = border.effectiveWidth * density / 2
        line(half, half, width - half, half, border, true)
        line(half, height - half, width - half, height - half, border, true)
        line(half, half, half, height - half, border, true)
        line(width - half, half, width - half, height - half, border, true)
    } else {
        for (row in edges.vertical.indices) for (column in edges.vertical[row].indices) {
            edges.vertical[row][column]?.let {
                line(x[column], y[row], x[column], y[row + 1], it.border)
            }
        }
        for (row in edges.horizontal.indices) for (column in edges.horizontal[row].indices) {
            edges.horizontal[row][column]?.let {
                line(x[column], y[row], x[column + 1], y[row], it.border)
            }
        }
    }
    // Crossings follow CSS width/style precedence, irrespective of source cell draw order.
    return strokes.sortedWith(compareBy({ it.border.effectiveWidth }, { it.border.style.ordinal }))
}
