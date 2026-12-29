package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Canvas
import android.graphics.RectF
import android.graphics.text.PositionedGlyphs
import android.graphics.text.TextRunShaper
import android.text.TextPaint

/**
 * A read-only rendering/geometry packet for one resolved native style/bidi context. This is not
 * installed into EditText's private Layout or claimed to replace its Editor geometry. Source ranges
 * are offsets into the original object; no substring or replacement source is shaped.
 */
internal class TWNativeWholeContextText(
    val source: CharSequence,
    nativePaint: TextPaint,
    val contextStart: Int,
    val contextEnd: Int,
    val rightToLeft: Boolean,
) {
    private val paint = TextPaint().apply { set(nativePaint) }
    private val sourceRevision = source.toString()

    private fun checkSourceRevision() {
        check(source.toString() == sourceRevision) {
            "Original text changed; rebuild its native shape packet"
        }
    }

    init {
        require(contextStart >= 0 && contextStart <= contextEnd && contextEnd <= source.length)
    }

    internal data class Row(
        val start: Int,
        val end: Int,
        val left: Float,
        val right: Float,
        val top: Float,
        val baseline: Float,
        val bottom: Float,
        val glyphs: PositionedGlyphs,
    )

    fun row(
        start: Int,
        end: Int,
        inlineStart: Float,
        top: Float,
        baseline: Float,
        bottom: Float,
    ): Row {
        checkSourceRevision()
        require(start >= contextStart && end >= start && end <= contextEnd)
        val advance =
            paint.getRunAdvance(source, start, end, contextStart, contextEnd, rightToLeft, end)
        val left = if (rightToLeft) inlineStart - advance else inlineStart
        val right = if (rightToLeft) inlineStart else inlineStart + advance
        // Native shapes the original whole context at its actual row origin. No glyph positions are
        // adjusted.
        val glyphs =
            TextRunShaper.shapeTextRun(
                source,
                start,
                end - start,
                contextStart,
                contextEnd - contextStart,
                left,
                baseline,
                rightToLeft,
                paint,
            )
        return Row(start, end, left, right, top, baseline, bottom, glyphs)
    }

    fun draw(canvas: Canvas, row: Row) {
        checkSourceRevision()
        // Preserve the native text paint effects while drawing the original shaping context.
        canvas.drawTextRun(
            source,
            row.start,
            row.end,
            contextStart,
            contextEnd,
            row.left,
            row.baseline,
            rightToLeft,
            paint,
        )
    }

    fun caret(row: Row, sourceOffset: Int): Float {
        checkSourceRevision()
        require(sourceOffset in row.start..row.end)
        val advance =
            paint.getRunAdvance(
                source,
                row.start,
                row.end,
                contextStart,
                contextEnd,
                rightToLeft,
                sourceOffset,
            )
        return if (rightToLeft) row.right - advance else row.left + advance
    }

    fun offset(row: Row, x: Float): Int {
        checkSourceRevision()
        val advance = if (rightToLeft) row.right - x else x - row.left
        return paint.getOffsetForAdvance(
            source,
            row.start,
            row.end,
            contextStart,
            contextEnd,
            rightToLeft,
            advance,
        )
    }

    fun selection(row: Row, start: Int, end: Int): RectF? {
        val from = maxOf(row.start, minOf(start, end))
        val to = minOf(row.end, maxOf(start, end))
        if (from >= to) return null
        val first = caret(row, from)
        val last = caret(row, to)
        return RectF(minOf(first, last), row.top, maxOf(first, last), row.bottom)
    }
}
