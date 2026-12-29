package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.text.LineBreaker
import android.text.Layout
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextDirectionHeuristic
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.TextShaper
import android.text.style.CharacterStyle
import android.text.style.ClickableSpan
import android.text.style.MetricAffectingSpan
import android.text.style.ReplacementSpan
import android.text.style.URLSpan
import android.view.View
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.style.ResolvedTextDirection
import java.text.Bidi
import java.util.IdentityHashMap
import kotlin.math.ceil

/**
 * Original native Spanned source for the read-only column owner. No Editable/Layout is installed
 * into an Editor.
 */
internal class TWNativeSpannedParagraph(
    override val source: CharSequence,
    nativePaint: TextPaint,
    width: Int,
    direction: TextDirectionHeuristic = TextDirectionHeuristics.FIRSTSTRONG_LTR,
) : TWNativeColumnText {
    private val paint = TextPaint().apply { set(nativePaint) }
    private val revision = source.toString()
    val nativeLayout: StaticLayout =
        StaticLayout.Builder.obtain(source, 0, source.length, paint, width)
            .setTextDirection(direction)
            .setIncludePad(true)
            .setUseLineSpacingFromFallbacks(true)
            .setBreakStrategy(LineBreaker.BREAK_STRATEGY_SIMPLE)
            .setHyphenationFrequency(Layout.HYPHENATION_FREQUENCY_NONE)
            .build()
    private val nativeWide: StaticLayout =
        StaticLayout.Builder.obtain(
                source,
                0,
                source.length,
                paint,
                ceil(Layout.getDesiredWidth(source, paint).toDouble()).toInt(),
            )
            .setTextDirection(direction)
            .setIncludePad(true)
            .setHyphenationFrequency(Layout.HYPHENATION_FREQUENCY_NONE)
            .build()
    private val spanned = source as? Spanned
    private val replacements =
        spanned?.getSpans(0, source.length, ReplacementSpan::class.java)?.toList().orEmpty()
    private val metrics =
        spanned?.getSpans(0, source.length, MetricAffectingSpan::class.java)?.toList().orEmpty()
    private val nativeLinks = IdentityHashMap<LinkAnnotation, ClickableSpan>()
    override val annotated: AnnotatedString =
        AnnotatedString.Builder(revision)
            .apply {
                val original = spanned
                if (original != null)
                    for (span in original.getSpans(0, source.length, ClickableSpan::class.java)) {
                        val link =
                            if (span is URLSpan) LinkAnnotation.Url(span.url)
                            else
                                LinkAnnotation.Clickable(
                                    "native:${System.identityHashCode(span)}",
                                    linkInteractionListener = null,
                                )
                        nativeLinks[link] = span
                        val start = original.getSpanStart(span)
                        val end = original.getSpanEnd(span)
                        when (link) {
                            is LinkAnnotation.Url -> addLink(link, start, end)
                            is LinkAnnotation.Clickable -> addLink(link, start, end)
                        }
                    }
            }
            .toAnnotatedString()

    private data class Style(
        val start: Int,
        val end: Int,
        val contextStart: Int,
        val contextEnd: Int,
        val rtl: Boolean,
        val nativePaint: TextPaint,
    )

    private sealed interface Piece {
        val start: Int
        val end: Int
        val left: Float
        val right: Float
        val rtl: Boolean

        fun caret(offset: Int): Float

        fun offset(x: Float): Int

        fun draw(canvas: Canvas)
    }

    private class TextPiece(
        override val start: Int,
        override val end: Int,
        override val rtl: Boolean,
        val packet: TWNativeWholeContextText,
        val row: TWNativeWholeContextText.Row,
        val style: TextPaint,
        val top: Float,
        val baseline: Float,
        val bottom: Float,
        val decorations: List<Triple<Int, Int, TextPaint>>,
    ) : Piece {
        override val left
            get() = row.left

        override val right
            get() = row.right

        override fun caret(offset: Int) = packet.caret(row, offset)

        override fun offset(x: Float) = packet.offset(row, x)

        override fun draw(canvas: Canvas) {
            fun bounds(first: Int, last: Int): Pair<Float, Float> {
                val x = caret(first)
                val y = caret(last)
                return minOf(x, y) to maxOf(x, y)
            }
            for ((first, last, drawing) in decorations) if (drawing.bgColor != 0) {
                val (a, b) = bounds(first, last)
                canvas.drawRect(
                    a,
                    top,
                    b,
                    bottom,
                    Paint(drawing).apply {
                        color = drawing.bgColor
                        style = Paint.Style.FILL
                    },
                )
            }
            packet.draw(canvas, row)
            for ((first, last, drawing) in decorations) {
                val (a, b) = bounds(first, last)
                fun stroke(color: Int, position: Float, thickness: Float) {
                    canvas.drawRect(
                        a,
                        baseline + position,
                        b,
                        baseline + position + thickness,
                        Paint(drawing).apply {
                            this.color = color
                            style = Paint.Style.FILL
                        },
                    )
                }
                if (drawing.underlineColor != 0)
                    stroke(
                        drawing.underlineColor,
                        drawing.underlinePosition,
                        drawing.underlineThickness,
                    )
                if (drawing.isUnderlineText)
                    stroke(
                        drawing.color,
                        drawing.underlinePosition,
                        maxOf(drawing.getUnderlineThickness(), 1f),
                    )
                if (drawing.isStrikeThruText)
                    stroke(
                        drawing.color,
                        drawing.strikeThruPosition,
                        maxOf(drawing.strikeThruThickness, 1f),
                    )
            }
        }
    }

    private class AttachmentPiece(
        override val start: Int,
        override val end: Int,
        override val left: Float,
        override val right: Float,
        override val rtl: Boolean,
        val span: ReplacementSpan,
        val source: CharSequence,
        val paint: TextPaint,
        val top: Int,
        val baseline: Int,
        val bottom: Int,
    ) : Piece {
        override fun caret(offset: Int) = if ((offset <= start) != rtl) left else right

        override fun offset(x: Float) = if ((x <= (left + right) / 2) != rtl) start else end

        override fun draw(canvas: Canvas) =
            span.draw(canvas, source, start, end, left, top, baseline, bottom, paint)
    }

    private data class Row(
        val start: Int,
        val end: Int,
        val top: Float,
        val baseline: Float,
        val bottom: Float,
        val paragraphRtl: Boolean,
        val visibleEnd: Int,
        val pieces: List<Piece>,
        val intactParagraph: Boolean,
    )

    var contextFailure: String? = null
        private set

    private val wholeRows = makeRows(direction)
    val usesWholeContext: Boolean
        get() = wholeRows != null

    private val rows: List<Row> =
        wholeRows
            ?: (0 until nativeLayout.lineCount).map { line ->
                Row(
                    nativeLayout.getLineStart(line),
                    nativeLayout.getLineEnd(line),
                    nativeLayout.getLineTop(line).toFloat(),
                    nativeLayout.getLineBaseline(line).toFloat(),
                    nativeLayout.getLineBottom(line).toFloat(),
                    nativeLayout.getParagraphDirection(line) < 0,
                    nativeLayout.getLineVisibleEnd(line),
                    emptyList(),
                    false,
                )
            }

    private fun makeRows(direction: TextDirectionHeuristic): List<Row>? {
        // TextShaper deliberately has no native tab-stop argument. Leave those sources on their
        // original native Layout.
        if (source.any { it == '\t' }) {
            contextFailure = "Native TextShaper has no tab-stop input"
            return null
        }
        val styles = mutableListOf<Style>()
        var paragraphStart = 0
        var exactStyles = true
        while (paragraphStart < source.length) {
            var paragraphEnd = paragraphStart
            while (
                paragraphEnd < source.length &&
                    source[paragraphEnd] != '\n' &&
                    source[paragraphEnd] != '\r' &&
                    source[paragraphEnd] != '\u2029'
            ) paragraphEnd++
            if (paragraphEnd > paragraphStart) {
                val origin = paragraphStart
                val limit = paragraphEnd
                TextShaper.shapeText(source, origin, limit - origin, direction, paint) {
                    start,
                    count,
                    glyphs,
                    actualPaint ->
                    if (count <= 0) return@shapeText
                    val first = origin + start
                    val end = first + count
                    val rtl = nativeWide.isRtlCharAt(first)
                    var contextStart = origin
                    var contextEnd = limit
                    for (span in metrics) {
                        val a = spanned!!.getSpanStart(span)
                        val b = spanned.getSpanEnd(span)
                        for (boundary in listOf(a, b)) {
                            if (boundary <= first) contextStart = maxOf(contextStart, boundary)
                            if (boundary >= end) contextEnd = minOf(contextEnd, boundary)
                        }
                    }
                    var bidiStart = first
                    var bidiEnd = end
                    while (
                        bidiStart > contextStart && nativeWide.isRtlCharAt(bidiStart - 1) == rtl
                    ) bidiStart--
                    while (bidiEnd < contextEnd && nativeWide.isRtlCharAt(bidiEnd) == rtl) bidiEnd++
                    contextStart = bidiStart
                    contextEnd = bidiEnd
                    val saved = TextPaint().apply { set(actualPaint) }
                    val calibration =
                        android.graphics.text.TextRunShaper.shapeTextRun(
                            source,
                            first,
                            count,
                            contextStart,
                            contextEnd - contextStart,
                            glyphs.offsetX,
                            glyphs.offsetY,
                            rtl,
                            saved,
                        )
                    val exact =
                        calibration.glyphCount() == glyphs.glyphCount() &&
                            (0 until glyphs.glyphCount()).all {
                                calibration.getGlyphId(it) == glyphs.getGlyphId(it) &&
                                    calibration.getFont(it) == glyphs.getFont(it) &&
                                    calibration.getGlyphX(it) == glyphs.getGlyphX(it) &&
                                    calibration.getGlyphY(it) == glyphs.getGlyphY(it)
                            }
                    if (!exact && contextFailure == null)
                        contextFailure =
                            "Native source style [$first,$end), context [$contextStart,$contextEnd), glyphs ${glyphs.glyphCount()}/${calibration.glyphCount()}"
                    exactStyles = exactStyles && exact
                    styles.add(Style(first, end, contextStart, contextEnd, rtl, saved))
                }
            }
            paragraphStart = paragraphEnd + 1
            if (
                paragraphEnd < source.length &&
                    source[paragraphEnd] == '\r' &&
                    paragraphStart < source.length &&
                    source[paragraphStart] == '\n'
            )
                paragraphStart++
        }
        if (!exactStyles) return null
        val bidiSource = revision.toCharArray()
        // Match Android's native bidi analysis of actual attachments, without changing shaping
        // input.
        for (span in replacements) for (offset in
            spanned!!.getSpanStart(span) until spanned.getSpanEnd(span)) bidiSource[offset] =
            '\ufffc'
        val bidiParagraphs = mutableMapOf<Int, Bidi>()
        val prepared =
            (0 until nativeLayout.lineCount).map { line ->
                val start = nativeLayout.getLineStart(line)
                val end = nativeLayout.getLineEnd(line)
                var bodyEnd = end
                while (
                    bodyEnd > start && source[bodyEnd - 1] in listOf('\n', '\r', '\u2029')
                ) bodyEnd--
                val visibleEnd = minOf(bodyEnd, nativeLayout.getLineVisibleEnd(line))
                val paraRtl = nativeLayout.getParagraphDirection(line) < 0
                val top = nativeLayout.getLineTop(line).toFloat()
                val baseline = nativeLayout.getLineBaseline(line).toFloat()
                val bottom = nativeLayout.getLineBottom(line).toFloat()
                val chars = bidiSource
                var paraStart = start
                while (
                    paraStart > 0 && chars[paraStart - 1] !in listOf('\n', '\r', '\u2029')
                ) paraStart--
                var paraEnd = bodyEnd
                while (
                    paraEnd < chars.size && chars[paraEnd] !in listOf('\n', '\r', '\u2029')
                ) paraEnd++
                val bidi =
                    if (bodyEnd > start)
                        bidiParagraphs
                            .getOrPut(paraStart) {
                                Bidi(
                                    chars,
                                    paraStart,
                                    null,
                                    0,
                                    paraEnd - paraStart,
                                    if (paraRtl) Bidi.DIRECTION_RIGHT_TO_LEFT
                                    else Bidi.DIRECTION_LEFT_TO_RIGHT,
                                )
                            }
                            .createLineBidi(start - paraStart, bodyEnd - paraStart)
                    else null
                data class Unit(
                    val start: Int,
                    val end: Int,
                    val rtl: Boolean,
                    val style: Style?,
                    val replacement: ReplacementSpan?,
                    val paint: TextPaint,
                    val width: Float,
                )
                val units = mutableListOf<Unit>()
                val visualRuns =
                    if (bidi == null) emptyArray()
                    else
                        (0 until bidi.runCount)
                            .sortedBy { bidi.getRunStart(it) }
                            .map { it as Any }
                            .toTypedArray()
                            .also { order ->
                                Bidi.reorderVisually(
                                    ByteArray(order.size) {
                                        bidi.getRunLevel(order[it] as Int).toByte()
                                    },
                                    0,
                                    order,
                                    0,
                                    order.size,
                                )
                            }
                for (visualRun in visualRuns) {
                    val run = visualRun as Int
                    val runStart = start + bidi!!.getRunStart(run)
                    val runEnd = start + bidi.getRunLimit(run)
                    val rtl = bidi.getRunLevel(run) % 2 != 0
                    val local = mutableListOf<Unit>()
                    for (style in styles) {
                        val a = maxOf(runStart, style.start)
                        val b = minOf(runEnd, style.end)
                        if (a < b) {
                            val boundaries =
                                if (visibleEnd in (a + 1) until b) listOf(a, visibleEnd, b)
                                else listOf(a, b)
                            boundaries.zipWithNext().forEach { (first, last) ->
                                val width =
                                    style.nativePaint.getRunAdvance(
                                        source,
                                        first,
                                        last,
                                        style.contextStart,
                                        style.contextEnd,
                                        rtl,
                                        last,
                                    )
                                local.add(
                                    Unit(
                                        first,
                                        last,
                                        rtl,
                                        style,
                                        null,
                                        drawingPaint(first, last, false),
                                        width,
                                    ),
                                )
                            }
                        }
                    }
                    for (span in replacements) {
                        val a = spanned!!.getSpanStart(span)
                        val b = spanned.getSpanEnd(span)
                        if (a >= runStart && b <= runEnd) {
                            val native = drawingPaint(a, b, true)
                            local.add(
                                Unit(
                                    a,
                                    b,
                                    rtl,
                                    null,
                                    span,
                                    native,
                                    span.getSize(native, source, a, b, null).toFloat(),
                                ),
                            )
                        }
                    }
                    units.addAll(
                        if (rtl) local.sortedByDescending { it.start }
                        else local.sortedBy { it.start },
                    )
                }
                val logical = units.sortedBy { it.start }
                if (
                    (logical.firstOrNull()?.start ?: start) != start ||
                        (logical.lastOrNull()?.end ?: start) != bodyEnd ||
                        !logical.zipWithNext().all { (a, b) -> a.end == b.start }
                ) {
                    contextFailure =
                        "Native style/attachment coverage for [$start,$bodyEnd) was ${logical.map { it.start to it.end }}"
                    return null
                }
                val width =
                    units
                        .filter { it.start < visibleEnd }
                        .fold(0f) { sum, unit -> sum + unit.width }
                val leadingTrim =
                    units
                        .takeWhile { it.start >= visibleEnd }
                        .fold(0f) { sum, unit -> sum + unit.width }
                val leftMargin = nativeLayout.getParagraphLeft(line).toFloat()
                val rightMargin = nativeLayout.getParagraphRight(line).toFloat()
                var x =
                    when (nativeLayout.getParagraphAlignment(line)) {
                        Layout.Alignment.ALIGN_CENTER -> (leftMargin + rightMargin - width) / 2
                        Layout.Alignment.ALIGN_OPPOSITE ->
                            if (paraRtl) leftMargin else rightMargin - width
                        else -> if (paraRtl) rightMargin - width else leftMargin
                    } - leadingTrim
                val pieces = units.map { unit ->
                    val left = x
                    val right = x + unit.width
                    x = right
                    if (unit.replacement != null)
                        AttachmentPiece(
                            unit.start,
                            unit.end,
                            left,
                            right,
                            unit.rtl,
                            unit.replacement,
                            source,
                            unit.paint,
                            top.toInt(),
                            baseline.toInt(),
                            bottom.toInt(),
                        )
                    else {
                        val style = unit.style!!
                        val packet =
                            TWNativeWholeContextText(
                                source,
                                style.nativePaint,
                                style.contextStart,
                                style.contextEnd,
                                unit.rtl,
                            )
                        val native =
                            packet.row(
                                unit.start,
                                unit.end,
                                if (unit.rtl) right else left,
                                top,
                                baseline + unit.paint.baselineShift,
                                bottom,
                            )
                        TextPiece(
                            unit.start,
                            unit.end,
                            unit.rtl,
                            packet,
                            native,
                            unit.paint,
                            top,
                            baseline,
                            bottom,
                            decorations(unit.start, unit.end),
                        )
                    }
                }
                Row(
                    start,
                    end,
                    top,
                    baseline,
                    bottom,
                    paraRtl,
                    visibleEnd,
                    pieces,
                    start == paraStart && bodyEnd == paraEnd,
                )
            }
        check(source.toString() == revision)
        return prepared
    }

    private fun decorations(start: Int, end: Int): List<Triple<Int, Int, TextPaint>> {
        val original = spanned
        val boundaries = mutableSetOf(start, end)
        if (original != null)
            for (span in original.getSpans(start, end, CharacterStyle::class.java)) {
                boundaries.add(original.getSpanStart(span).coerceIn(start, end))
                boundaries.add(original.getSpanEnd(span).coerceIn(start, end))
            }
        // TextShaper supplies native glyphs but removes underline/strike flags before its consumer.
        // Use the original drawing spans for these decorations at the same native caret edges.
        return boundaries.sorted().zipWithNext().map { (a, b) ->
            Triple(a, b, drawingPaint(a, b, false))
        }
    }

    private fun drawingPaint(start: Int, end: Int, attachment: Boolean): TextPaint =
        TextPaint().also { result ->
            result.set(paint)
            if (attachment)
                spanned
                    ?.getSpans(start, end, MetricAffectingSpan::class.java)
                    ?.filterNot { it is ReplacementSpan }
                    ?.forEach { it.updateDrawState(result) }
            else
                spanned
                    ?.getSpans(start, end, CharacterStyle::class.java)
                    ?.filterNot { it is ReplacementSpan }
                    ?.forEach { it.updateDrawState(result) }
        }

    val lineCount
        get() = rows.size

    fun start(line: Int) = rows[line].start

    fun end(line: Int) = rows[line].end

    fun top(line: Int) = rows[line].top

    fun bottom(line: Int) = rows[line].bottom

    override fun lineForOffset(offset: Int) =
        rows.indexOfLast { offset >= it.start }.coerceAtLeast(0)

    override fun lineForVerticalPosition(y: Float) = nativeLayout.getLineForVertical(y.toInt())

    override fun paragraphDirection(offset: Int) =
        if (rows[lineForOffset(offset)].paragraphRtl) ResolvedTextDirection.Rtl
        else ResolvedTextDirection.Ltr

    override fun direction(offset: Int): ResolvedTextDirection {
        if (!usesWholeContext && offset < source.length)
            return if (nativeLayout.isRtlCharAt(offset)) ResolvedTextDirection.Rtl
            else ResolvedTextDirection.Ltr
        val row = rows[lineForOffset(offset)]
        return if (
            row.pieces.firstOrNull { offset >= it.start && offset < it.end }?.rtl
                ?: row.paragraphRtl
        )
            ResolvedTextDirection.Rtl
        else ResolvedTextDirection.Ltr
    }

    override fun horizontal(offset: Int, primary: Boolean): Float {
        val row = rows[lineForOffset(offset)]
        if (!usesWholeContext || row.intactParagraph) {
            return if (primary) nativeLayout.getPrimaryHorizontal(offset)
            else nativeLayout.getSecondaryHorizontal(offset)
        }
        val candidates = row.pieces.filter { offset in it.start..it.end }
        val chosen =
            candidates.firstOrNull { (it.rtl == row.paragraphRtl) == primary }
                ?: candidates.firstOrNull()
        return chosen?.caret(offset) ?: if (row.paragraphRtl) nativeLayout.width.toFloat() else 0f
    }

    override fun wordBoundary(offset: Int): TextRange {
        if (revision.isEmpty()) return TextRange.Zero
        val cursor = offset.coerceIn(0, revision.lastIndex)
        val iterator =
            android.icu.text.BreakIterator.getWordInstance(paint.textLocale).apply {
                setText(revision)
            }
        val first = iterator.preceding(cursor + 1).coerceAtLeast(0)
        val last = iterator.following(cursor).let { if (it < 0) revision.length else it }
        return TextRange(first, last)
    }

    override fun caret(offset: Int): Rect {
        val row = rows[lineForOffset(offset)]
        val x = horizontal(offset)
        return Rect(x, row.top, x, row.bottom)
    }

    override fun offset(line: Int, x: Float): Int {
        if (!usesWholeContext) return nativeLayout.getOffsetForHorizontal(line, x)
        val row = rows[line]
        val piece =
            row.pieces.minByOrNull {
                when {
                    x < it.left -> it.left - x
                    x > it.right -> x - it.right
                    else -> 0f
                }
            }
        return piece?.offset(x)?.coerceIn(row.start, row.end) ?: row.start
    }

    override fun selection(line: Int, start: Int, end: Int): Path {
        if (!usesWholeContext)
            return android.graphics
                .Path()
                .apply { nativeLayout.getSelectionPath(minOf(start, end), maxOf(start, end), this) }
                .asComposePath()
        return Path().apply {
            val row = rows[line]
            row.pieces.forEach { piece ->
                val a = maxOf(minOf(start, end), piece.start)
                val b = minOf(maxOf(start, end), piece.end)
                if (a < b) {
                    val x = if (piece is AttachmentPiece) piece.left else piece.caret(a)
                    val y = if (piece is AttachmentPiece) piece.right else piece.caret(b)
                    addRect(Rect(minOf(x, y), row.top, maxOf(x, y), row.bottom))
                }
            }
        }
    }

    override fun characterBounds(offset: Int): Rect {
        val iterator =
            android.icu.text.BreakIterator.getCharacterInstance(paint.textLocale).apply {
                setText(revision)
            }
        val start = if (iterator.isBoundary(offset)) offset else iterator.preceding(offset)
        val end = iterator.following(start)
        return selection(lineForOffset(offset), start, if (end < 0) source.length else end)
            .getBounds()
    }

    fun physicalBounds(line: Int): Rect {
        val row = rows[line]
        var bounds = Rect(0f, row.top, nativeLayout.width.toFloat(), row.bottom)
        if (!usesWholeContext)
            return unionSpannedBounds(
                bounds,
                Rect(
                    nativeLayout.getLineLeft(line),
                    row.top,
                    nativeLayout.getLineRight(line),
                    row.bottom,
                ),
            )
        row.pieces.forEach { piece ->
            bounds = unionSpannedBounds(bounds, Rect(piece.left, row.top, piece.right, row.bottom))
            if (piece is TextPiece) {
                val glyphs = piece.row.glyphs
                val ink = RectF()
                for (index in 0 until glyphs.glyphCount()) {
                    glyphs.getFont(index).getGlyphBounds(glyphs.getGlyphId(index), piece.style, ink)
                    if (!ink.isEmpty)
                        bounds =
                            unionSpannedBounds(
                                bounds,
                                Rect(
                                    ink.left + glyphs.getGlyphX(index),
                                    ink.top + glyphs.getGlyphY(index),
                                    ink.right + glyphs.getGlyphX(index),
                                    ink.bottom + glyphs.getGlyphY(index),
                                ),
                            )
                }
            }
        }
        return bounds
    }

    fun draw(canvas: Canvas, line: Int) {
        check(source.toString() == revision)
        val row = rows[line]
        if (usesWholeContext)
            row.pieces
                .filter { it.start < row.visibleEnd || it is AttachmentPiece }
                .forEach { it.draw(canvas) }
        else {
            canvas.save()
            val clip = canvas.clipBounds
            canvas.clipRect(clip.left.toFloat(), row.top, clip.right.toFloat(), row.bottom)
            nativeLayout.draw(canvas)
            canvas.restore()
        }
    }

    override fun drawColumns(canvas: Canvas, lines: List<TWParagraphColumnLine>) {
        for (line in lines) {
            val save = canvas.save()
            try {
                canvas.translate(line.translation.x, line.translation.y)
                draw(canvas, line.index)
            } finally {
                canvas.restoreToCount(save)
            }
        }
    }

    override fun activate(link: LinkAnnotation, owner: View): Boolean =
        nativeLinks[link]?.let {
            it.onClick(owner)
            true
        } ?: false

    override fun clipboard(selection: TextRange): CharSequence =
        source.subSequence(selection.min, selection.max)
}

internal fun unionSpannedBounds(a: Rect, b: Rect): Rect =
    Rect(
        minOf(a.left, b.left),
        minOf(a.top, b.top),
        maxOf(a.right, b.right),
        maxOf(a.bottom, b.bottom),
    )
