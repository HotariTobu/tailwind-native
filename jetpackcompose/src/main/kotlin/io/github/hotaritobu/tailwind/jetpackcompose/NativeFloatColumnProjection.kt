package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Canvas
import android.graphics.Path
import android.graphics.Picture
import android.graphics.RectF
import android.graphics.RenderNode
import android.text.SpannedString
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import androidx.compose.ui.unit.LayoutDirection

/** Physical exclusions in a single fragmentainer, from the original children. */
internal data class TWNativeFloatColumnBand(
    val column: Int,
    val top: Int,
    val bottom: Int,
    val left: Int = 0,
    val right: Int = 0,
) {
    init {
        require(column >= 0 && top >= 0 && bottom >= top && left >= 0 && right >= 0)
    }
}

internal data class TWNativeFloatProjectedRow(
    val native: TWNativeFloatRow,
    val column: Int,
    val top: Long,
    val x: Long,
) {
    val dy: Long
        get() = top - native.top

    val bottom: Long
        get() = top + native.bottom - native.top
}

internal sealed interface TWNativeFloatProjectionResult {
    data class Ready(val projection: TWNativeFloatColumnProjection) : TWNativeFloatProjectionResult

    data object ZeroWidth : TWNativeFloatProjectionResult

    /** A strict balancing probe would need to break a kept paragraph or relax line minima. */
    data object IllegalBreak : TWNativeFloatProjectionResult

    /** Native row widths and float collisions failed to reach a consistent schedule. */
    data object Unstable : TWNativeFloatProjectionResult
}

/** Paint and all interaction geometry refer to the same whole native layout. */
internal class TWNativeFloatColumnProjection(
    val packet: TWNativeFloatLayoutPacket,
    val rows: List<TWNativeFloatProjectedRow>,
) {
    val height: Long
        get() = rows.maxOfOrNull { it.bottom } ?: 0

    val columns: Int
        get() = rows.lastOrNull()?.column?.plus(1) ?: 0

    fun caret(offset: Int): RectF {
        val native = packet.caret(offset)
        val row = rows[native.line]
        val x = native.primaryX + row.x
        return RectF(x, row.top.toFloat(), x, row.bottom.toFloat())
    }

    fun offsetAt(row: TWNativeFloatProjectedRow, x: Float): Int =
        packet.offsetAtLine(row.native.index, x - row.x).coerceIn(row.native.start, row.native.end)

    fun selection(start: Int, end: Int): List<Pair<TWNativeFloatProjectedRow, Path>> {
        require(start in 0..packet.source.length && end in 0..packet.source.length)
        return rows.mapNotNull { row ->
            val a = maxOf(minOf(start, end), row.native.start)
            val b = minOf(maxOf(start, end), row.native.end)
            if (a >= b) return@mapNotNull null
            val path = packet.lineSelection(row.native.index, a, b)
            path.offset(row.x.toFloat(), row.dy.toFloat())
            row to path
        }
    }

    fun draw(canvas: Canvas) {
        if (rows.isEmpty() || packet.height == 0) return
        // Layout's native clip range includes the row at its bottom edge.
        // Record one whole native draw so replaying fragments never calls a
        // neighboring attachment's original draw owner a second time.
        val replay: (Canvas) -> Unit
        if (canvas.isHardwareAccelerated) {
            val layer = RenderNode("Tailwind native float paragraph")
            layer.setPosition(0, 0, packet.width, packet.height)
            layer.setClipToBounds(false)
            val recording = layer.beginRecording()
            try {
                packet.draw(recording)
            } finally {
                layer.endRecording()
            }
            replay = { it.drawRenderNode(layer) }
        } else {
            val picture = Picture()
            val recording = picture.beginRecording(packet.width, packet.height)
            try {
                packet.draw(recording)
            } finally {
                picture.endRecording()
            }
            replay = { it.drawPicture(picture) }
        }
        var start = 0
        while (start < rows.size) {
            val first = rows[start]
            var end = start + 1
            while (
                end < rows.size && rows[end].column == first.column && rows[end].dy == first.dy
            ) end++
            val save = canvas.save()
            try {
                canvas.translate(first.x.toFloat(), first.dy.toFloat())
                val clip = canvas.clipBounds
                if (
                    canvas.clipRect(
                        clip.left.toFloat(),
                        first.native.top.toFloat(),
                        clip.right.toFloat(),
                        rows[end - 1].native.bottom.toFloat(),
                    )
                )
                    replay(canvas)
            } finally {
                canvas.restoreToCount(save)
            }
            start = end
        }
    }
}

private data class TWNativeRowIndent(val left: Int, val right: Int)

/**
 * Solve available widths from actual native row heights and original float bands. A blocked row
 * advances to the next exclusion edge before shaping; no zero-width or synthetic character row is
 * added to the native layout.
 */
internal fun nativeFloatColumnProjection(
    source: SpannedString,
    paint: TextPaint,
    width: Int,
    outerWidth: Int,
    gap: Int,
    height: Int?,
    bands: List<TWNativeFloatColumnBand>,
    direction: LayoutDirection = LayoutDirection.Ltr,
    fragmentation: TW.ParagraphFragmentation? = null,
    fragmentationRanges: List<TW.ParagraphFragmentationRange> = emptyList(),
    strict: Boolean = false,
    startColumn: Int = 0,
): TWNativeFloatProjectionResult {
    fun solve(forced: Map<Int, Int>, seed: TWNativeFloatLayoutPacket?) =
        solveNativeFloatColumns(
            source,
            paint,
            width,
            outerWidth,
            gap,
            height,
            bands,
            direction,
            forced,
            seed,
            startColumn,
        )
    val text = source.toString()
    val policies = fragmentation?.let {
        paragraphFragmentationPolicies(text, it, fragmentationRanges)
    }
    val initial = solve(emptyMap(), null)
    if (policies == null || height == null || initial !is TWNativeFloatProjectionResult.Ready)
        return initial
    val starts = sourceParagraphRanges(text).map { it.first }.toIntArray()
    fun paragraph(offset: Int): Int {
        val index = starts.binarySearch(offset)
        return starts[if (index >= 0) index else -index - 2]
    }
    var forced = emptyMap<Int, Int>()
    var current = initial.projection
    // Each accepted correction adds an existing native source boundary. It
    // cannot move the same start endlessly through empty fragmentainers.
    placement@ while (true) {
        val rows = current.rows
        for (boundary in 1 until rows.size) {
            val before = rows[boundary - 1]
            val after = rows[boundary]
            if (before.column == after.column) continue
            val start = paragraph(before.native.start)
            if (paragraph(after.native.start) != start) continue
            val policy = policies.getValue(start)
            val column = before.column
            val currentFragment =
                rows.take(boundary).takeLastWhile {
                    it.column == column && paragraph(it.native.start) == start
                }
            val continuation = rows.drop(boundary).takeWhile { paragraph(it.native.start) == start }
            val hasPriorText = rows.getOrNull(boundary - currentFragment.size - 1)?.column == column
            val beginsHere = currentFragment.first().native.start == start
            val canMoveWhole =
                beginsHere &&
                    (hasPriorText ||
                        bands.any {
                            it.column == column &&
                                it.bottom > it.top &&
                                (it.left > 0 || it.right > 0)
                        })
            var uncertain = false
            fun trial(offset: Int): TWNativeFloatColumnProjection? {
                if (offset in forced) return null
                return when (val probe = solve(forced + (offset to column + 1), current.packet)) {
                    is TWNativeFloatProjectionResult.Ready -> probe.projection
                    TWNativeFloatProjectionResult.Unstable -> {
                        uncertain = true
                        null
                    }
                    else -> null
                }
            }
            fun accept(offset: Int, replacement: TWNativeFloatColumnProjection) {
                forced = forced + (offset to column + 1)
                current = replacement
            }
            fun paragraphRows(probe: TWNativeFloatColumnProjection) =
                probe.rows.filter { paragraph(it.native.start) == start }
            val whole = if (canMoveWhole && policy.avoidInside) trial(start) else null
            if (policy.avoidInside) {
                if (whole != null) {
                    val moved = paragraphRows(whole)
                    if (
                        moved.isNotEmpty() &&
                            moved.first().column > column &&
                            moved.all {
                                it.column == moved.first().column && it.bottom <= height.toLong()
                            }
                    ) {
                        accept(start, whole)
                        continue@placement
                    }
                }
                if (strict)
                    return if (uncertain) TWNativeFloatProjectionResult.Unstable
                    else TWNativeFloatProjectionResult.IllegalBreak
            }
            if (currentFragment.size >= policy.orphans && continuation.size >= policy.widows) {
                if (uncertain) return TWNativeFloatProjectionResult.Unstable
                continue
            }
            for (row in currentFragment.drop(1).asReversed()) {
                val offset = row.native.start
                val corrected = trial(offset) ?: continue
                val revised = paragraphRows(corrected)
                if (
                    revised.count { it.column == column } >= policy.orphans &&
                        revised.count { it.column > column } >= policy.widows
                ) {
                    accept(offset, corrected)
                    continue@placement
                }
            }
            if (canMoveWhole) {
                val moved = whole ?: trial(start)
                if (moved != null) {
                    val revised = paragraphRows(moved)
                    if (
                        revised.firstOrNull()?.column?.let { it > column } == true &&
                            (hasPriorText ||
                                revised.all {
                                    it.column == revised.first().column &&
                                        it.bottom <= height.toLong()
                                })
                    ) {
                        accept(start, moved)
                        continue@placement
                    }
                }
            }
            if (uncertain) return TWNativeFloatProjectionResult.Unstable
            if (strict) return TWNativeFloatProjectionResult.IllegalBreak
        }
        return TWNativeFloatProjectionResult.Ready(current)
    }
}

private fun solveNativeFloatColumns(
    source: SpannedString,
    paint: TextPaint,
    width: Int,
    outerWidth: Int,
    gap: Int,
    height: Int?,
    bands: List<TWNativeFloatColumnBand>,
    direction: LayoutDirection,
    forced: Map<Int, Int>,
    seed: TWNativeFloatLayoutPacket?,
    startColumn: Int,
): TWNativeFloatProjectionResult {
    require(
        width >= 0 &&
            outerWidth >= 0 &&
            gap >= 0 &&
            startColumn >= 0 &&
            (height == null || height >= 0),
    )
    if (width == 0) return TWNativeFloatProjectionResult.ZeroWidth
    val bandsByColumn = bands.filter { it.bottom > it.top }.groupBy { it.column }
    val directionHeuristic =
        if (direction == LayoutDirection.Rtl) TextDirectionHeuristics.FIRSTSTRONG_RTL
        else TextDirectionHeuristics.FIRSTSTRONG_LTR
    val cap = height?.toLong() ?: Long.MAX_VALUE
    val visited = mutableSetOf<List<TWNativeRowIndent>>()
    var applied =
        seed
            ?.let { packet ->
                packet.rows.map { row ->
                    TWNativeRowIndent(
                        packet.leftIndents.getOrElse(row.index) {
                            packet.leftIndents.lastOrNull() ?: 0
                        },
                        packet.rightIndents.getOrElse(row.index) {
                            packet.rightIndents.lastOrNull() ?: 0
                        },
                    )
                }
            }
            ?.dropLastWhile { it.left == 0 && it.right == 0 }
            .orEmpty()
    while (visited.add(applied)) {
        // StaticLayout repeats the last indent for any additional native rows.
        // An explicit zero tail lets newly wrapped rows be measured before the
        // next pass assigns their actual floats.
        val left =
            if (applied.isEmpty()) intArrayOf() else (applied.map { it.left } + 0).toIntArray()
        val right =
            if (applied.isEmpty()) intArrayOf() else (applied.map { it.right } + 0).toIntArray()
        val result =
            TWNativeFloatLayoutPacket.measure(source, paint, width, left, right, directionHeuristic)
        val packet = (result as TWNativeFloatLayoutProbe.Ready).packet
        val placed = mutableListOf<TWNativeFloatProjectedRow>()
        val next = mutableListOf<TWNativeRowIndent>()
        var column = startColumn
        var y = 0L
        val encountered = mutableSetOf<Int>()
        for (row in packet.rows) {
            forced[row.start]?.let { target ->
                encountered += row.start
                if (target > column) {
                    column = target
                    y = 0
                }
            }
            val rowHeight = (row.bottom - row.top).toLong()
            while (true) {
                if (y > 0 && y + rowHeight > cap) {
                    column++
                    y = 0
                    continue
                }
                val intersecting =
                    bandsByColumn[column].orEmpty().filter {
                        it.bottom > y &&
                            if (rowHeight == 0L) it.top <= y else it.top < y + rowHeight
                    }
                val l = intersecting.maxOfOrNull { it.left } ?: 0
                val r = intersecting.maxOfOrNull { it.right } ?: 0
                if (l.toLong() + r >= width) {
                    y = intersecting.minOf { it.bottom }.toLong()
                    continue
                }
                val leading = column * (width.toLong() + gap)
                val x =
                    if (direction == LayoutDirection.Rtl) outerWidth.toLong() - width - leading
                    else leading
                placed += TWNativeFloatProjectedRow(row, column, y, x)
                next += TWNativeRowIndent(l, r)
                y += rowHeight
                break
            }
        }
        val normalized = next.dropLastWhile { it.left == 0 && it.right == 0 }
        if (normalized == applied) {
            if (!encountered.containsAll(forced.keys)) return TWNativeFloatProjectionResult.Unstable
            return TWNativeFloatProjectionResult.Ready(
                TWNativeFloatColumnProjection(packet, placed),
            )
        }
        applied = normalized
    }
    return TWNativeFloatProjectionResult.Unstable
}
