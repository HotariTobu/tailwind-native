package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.floor

internal class TWParagraphWhitespaceMapping(
    source: AnnotatedString,
    val mode: TW.ParagraphWhitespace?,
) {
    val original: String = source.text
    private val originalLinks = paragraphLinkBindings(source)
    private val boundaries: IntArray =
        IntArray(original.length + 1).also { values ->
            val plan =
                if (mode?.collapsesSpaces == true)
                    whitespacePlan(
                        original,
                        mode.preservesBreaks,
                        normalizeSegmentBreaks = mode.wraps,
                    )
                else null
            for (index in original.indices) values[index + 1] =
                values[index] + if (plan?.get(index) == 0) 0 else 1
        }

    fun sourceOffset(displayOffset: Int): Int {
        require(displayOffset in 0..boundaries.last())
        var low = 0
        var high = boundaries.size
        while (low < high) {
            val middle = low + (high - low) / 2
            if (boundaries[middle] <= displayOffset) low = middle + 1 else high = middle
        }
        return (low - 1).coerceAtLeast(0)
    }

    fun linkBindings():
        List<
            Pair<
                TWParagraphLinkKey,
                AnnotatedString.Range<androidx.compose.ui.text.LinkAnnotation>,
            >,
        > = originalLinks.mapNotNull { (key, range) ->
        val start = boundaries[range.start]
        val end = boundaries[range.end]
        if (start >= end) null else key to AnnotatedString.Range(range.item, start, end, range.tag)
    }

    fun remap(range: TextRange, next: TWParagraphWhitespaceMapping): TextRange? {
        if (original != next.original) return null
        val low = range.min.coerceIn(0, boundaries.last())
        val high = range.max.coerceIn(0, boundaries.last())
        val rawStart = boundaries.indexOfLast { it == low }.coerceAtLeast(0)
        val rawEnd =
            if (range.collapsed) rawStart
            else boundaries.indexOfFirst { it == high }.coerceAtLeast(rawStart)
        val start = next.boundaries[rawStart]
        val end = next.boundaries[rawEnd]
        return if (range.reversed) TextRange(end, start) else TextRange(start, end)
    }
}

internal fun paragraphWhitespaceText(
    text: AnnotatedString,
    mode: TW.ParagraphWhitespace?,
): AnnotatedString =
    if (mode?.collapsesSpaces == true)
        text.whitespaceDisplay(mode.preservesBreaks, normalizeSegmentBreaks = mode.wraps)
    else text

internal fun paragraphTabPlaceholders(
    measurer: TextMeasurer,
    text: AnnotatedString,
    style: TextStyle,
    direction: LayoutDirection,
    density: Density,
    whitespace: TW.ParagraphWhitespace?,
    tabSize: TW.TabSize?,
): List<AnnotatedString.Range<Placeholder>> {
    if (whitespace != TW.ParagraphWhitespace.Pre || tabSize == null || !text.text.contains('\t')) {
        return emptyList()
    }
    val spaceAdvance =
        measurer
            .measure(AnnotatedString(" "), style, layoutDirection = direction, softWrap = false)
            .getBoundingBox(0)
            .width
            .coerceAtLeast(0f)
    val zeroAdvance =
        measurer
            .measure(AnnotatedString("0"), style, layoutDirection = direction, softWrap = false)
            .getBoundingBox(0)
            .width
            .coerceAtLeast(0f)
    val minimum = zeroAdvance / 2f
    val interval =
        when (tabSize) {
            is TW.TabSize.Spaces -> tabSize.count * spaceAdvance
            is TW.TabSize.Points -> with(density) { tabSize.value.dp.toPx() }
        }
    require(interval.isFinite()) { "Tab interval exceeds the native numeric range" }
    val raw = text.text
    val placeholders = mutableListOf<AnnotatedString.Range<Placeholder>>()
    var lineStart = 0
    while (lineStart <= raw.length) {
        val nextCr = raw.indexOf('\r', lineStart)
        val nextLf = raw.indexOf('\n', lineStart)
        val lineEnd =
            when {
                nextCr >= 0 && nextLf >= 0 -> minOf(nextCr, nextLf)
                nextCr >= 0 -> nextCr
                nextLf >= 0 -> nextLf
                else -> raw.length
            }
        var segmentStart = lineStart
        var x = 0f
        var index = lineStart
        while (index < lineEnd) {
            if (raw[index] == '\t') {
                if (index > segmentStart) {
                    val segment = text.subSequence(segmentStart, index)
                    x +=
                        measurer
                            .measure(segment, style, layoutDirection = direction, softWrap = false)
                            .getHorizontalPosition(segment.length, usePrimaryDirection = true)
                }
                val advance =
                    if (interval <= 0f) {
                        0f
                    } else {
                        var nextStop = (floor(x / interval) + 1f) * interval
                        if (nextStop - x < minimum) nextStop += interval
                        (nextStop - x).coerceAtLeast(0f)
                    }
                val widthSp = if (advance <= 0f) 0.sp else with(density) { advance.toSp() }
                placeholders +=
                    AnnotatedString.Range(
                        Placeholder(
                            width = widthSp,
                            height = 0.sp,
                            placeholderVerticalAlign = PlaceholderVerticalAlign.TextBottom,
                        ),
                        index,
                        index + 1,
                    )
                x += advance
                segmentStart = index + 1
            }
            index++
        }
        if (lineEnd == raw.length) break
        lineStart =
            if (raw[lineEnd] == '\r' && lineEnd + 1 < raw.length && raw[lineEnd + 1] == '\n')
                lineEnd + 2
            else lineEnd + 1
    }
    return placeholders
}
