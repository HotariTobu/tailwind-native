package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Canvas
import android.graphics.Path
import android.graphics.RectF
import android.text.Layout
import android.text.SpannedString
import android.text.StaticLayout
import android.text.TextDirectionHeuristic
import android.text.TextDirectionHeuristics
import android.text.TextPaint

/**
 * Native backend prototype, not a float renderer. It keeps one immutable full source and one native
 * layout for paint, caret, hit testing and selection. A future float/column solver must supply and
 * validate the per-line schedule; it must not combine these native shapes with fixed-width
 * TextLayoutResult geometry.
 */
internal sealed interface TWNativeFloatLayoutProbe {
    data class Ready(val packet: TWNativeFloatLayoutPacket) : TWNativeFloatLayoutProbe

    /** No fake one-pixel row: native vertical clearance is still required. */
    data class NeedsClearance(val line: Int, val availableWidth: Long) : TWNativeFloatLayoutProbe
}

internal data class TWNativeFloatRow(
    val index: Int,
    val start: Int,
    val end: Int,
    val top: Int,
    val bottom: Int,
    val baseline: Int,
    // Layout.getLineLeft/Right are scroll extents, not indent-adjusted glyph origins.
    val scrollLeft: Float,
    val scrollRight: Float,
    val paragraphDirection: Int,
)

internal data class TWNativeFloatCaret(
    val line: Int,
    val primaryX: Float,
    val secondaryX: Float,
    val top: Int,
    val bottom: Int,
)

internal class TWNativeFloatLayoutPacket
private constructor(
    val source: SpannedString,
    private val native: StaticLayout,
    val leftIndents: List<Int>,
    val rightIndents: List<Int>,
) {
    val width: Int
        get() = native.width

    val height: Int
        get() = native.height

    val rows: List<TWNativeFloatRow> =
        (0 until native.lineCount).map { line ->
            TWNativeFloatRow(
                line,
                native.getLineStart(line),
                native.getLineEnd(line),
                native.getLineTop(line),
                native.getLineBottom(line),
                native.getLineBaseline(line),
                native.getLineLeft(line),
                native.getLineRight(line),
                native.getParagraphDirection(line),
            )
        }

    fun caret(offset: Int): TWNativeFloatCaret {
        require(offset in 0..source.length)
        val line = native.getLineForOffset(offset)
        return TWNativeFloatCaret(
            line,
            native.getPrimaryHorizontal(offset),
            native.getSecondaryHorizontal(offset),
            native.getLineTop(line),
            native.getLineBottom(line),
        )
    }

    fun offsetAt(x: Float, y: Float): Int =
        native.getOffsetForHorizontal(native.getLineForVertical(y.toInt()), x)

    fun offsetAtLine(line: Int, x: Float): Int = native.getOffsetForHorizontal(line, x)

    fun lineForVerticalPosition(y: Float): Int = native.getLineForVertical(y.toInt())

    fun isRtl(offset: Int): Boolean =
        if (offset < source.length) native.isRtlCharAt(offset)
        else rows[native.getLineForOffset(offset)].paragraphDirection < 0

    val textLocale
        get() = native.paint.textLocale

    fun selection(start: Int, end: Int): Path {
        require(start in 0..source.length && end in 0..source.length)
        return Path().also { native.getSelectionPath(minOf(start, end), maxOf(start, end), it) }
    }

    fun lineSelection(line: Int, start: Int, end: Int): Path {
        val path = selection(start, end)
        val bounds = RectF().also { path.computeBounds(it, true) }
        val row = rows[line]
        val band =
            Path().apply {
                addRect(
                    bounds.left,
                    row.top.toFloat(),
                    bounds.right,
                    row.bottom.toFloat(),
                    Path.Direction.CW,
                )
            }
        path.op(band, Path.Op.INTERSECT)
        return path
    }

    fun draw(canvas: Canvas) = native.draw(canvas)

    companion object {
        fun measure(
            source: SpannedString,
            paint: TextPaint,
            width: Int,
            leftIndents: IntArray = intArrayOf(),
            rightIndents: IntArray = intArrayOf(),
            direction: TextDirectionHeuristic = TextDirectionHeuristics.FIRSTSTRONG_LTR,
        ): TWNativeFloatLayoutProbe {
            require(width >= 0)
            require(leftIndents.all { it >= 0 } && rightIndents.all { it >= 0 })
            val left = leftIndents.copyOf()
            val right = rightIndents.copyOf()
            for (line in 0 until maxOf(1, left.size, right.size)) {
                val available =
                    width.toLong() -
                        (left.getOrNull(line) ?: left.lastOrNull() ?: 0) -
                        (right.getOrNull(line) ?: right.lastOrNull() ?: 0)
                if (available <= 0) return TWNativeFloatLayoutProbe.NeedsClearance(line, available)
            }
            val ownedPaint = TextPaint().apply { set(paint) }
            val layout =
                StaticLayout.Builder.obtain(source, 0, source.length, ownedPaint, width)
                    .setAlignment(Layout.Alignment.ALIGN_NORMAL)
                    .setTextDirection(direction)
                    .setIncludePad(false)
                    .setUseLineSpacingFromFallbacks(true)
                    .setIndents(left.takeIf { it.isNotEmpty() }, right.takeIf { it.isNotEmpty() })
                    .build()
            return TWNativeFloatLayoutProbe.Ready(
                TWNativeFloatLayoutPacket(source, layout, left.toList(), right.toList()),
            )
        }
    }
}
