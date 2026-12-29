package io.github.hotaritobu.tailwind.jetpackcompose

import android.icu.text.BreakIterator
import androidx.compose.ui.text.TextLayoutInput
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import java.util.Locale
import kotlin.math.abs
import kotlin.math.ceil

internal data class TWTextGraphemeAdvance(val start: Int, val end: Int, val advance: Float)

internal data class TWTextAnywhereIntrinsicRecord(val graphemes: List<TWTextGraphemeAdvance>) {
    val minimum: Float
        get() = graphemes.maxOfOrNull { it.advance } ?: 0f
}

/** Read native whole-source carets; no grapheme, word, or bidi run is independently reshaped. */
internal fun sourceAnywhereIntrinsicRecord(input: TextLayoutInput): TWTextAnywhereIntrinsicRecord? {
    val source = input.text
    if (source.isEmpty()) return TWTextAnywhereIntrinsicRecord(emptyList())
    val full =
        TextMeasurer(input.fontFamilyResolver, input.density, input.layoutDirection, cacheSize = 0)
            .measure(
                source,
                input.style.copy(hyphens = Hyphens.None),
                softWrap = false,
                overflow = TextOverflow.Visible,
                maxLines = Int.MAX_VALUE,
                placeholders = input.placeholders,
                constraints = Constraints(),
                layoutDirection = input.layoutDirection,
            )
    val locale =
        input.style.localeList?.let {
            if (it.isEmpty()) null else Locale.forLanguageTag(it[0].toLanguageTag())
        } ?: Locale.getDefault()
    val iterator = BreakIterator.getCharacterInstance(locale).apply { setText(source.text) }
    val boundaries = mutableSetOf(0, source.length)
    var boundary = iterator.first()
    while (boundary != BreakIterator.DONE) {
        if (input.placeholders.none { boundary > it.start && boundary < it.end })
            boundaries.add(boundary)
        boundary = iterator.next()
    }
    for (placeholder in input.placeholders) {
        boundaries.add(placeholder.start)
        boundaries.add(placeholder.end)
    }
    val ordered = boundaries.sorted()
    val records = mutableListOf<TWTextGraphemeAdvance>()
    for ((start, end) in ordered.zipWithNext()) {
        if (
            (start until end).all {
                source[it] == ' ' ||
                    source[it] == '\t' ||
                    source[it] == '\n' ||
                    source[it] == '\r' ||
                    source[it] == '\u000c'
            }
        )
            continue
        val advance =
            if (full.getLineForOffset(start) == full.getLineForOffset(end)) {
                // Select the caret edges of the original cluster's bidi run.
                val primary = full.getBidiRunDirection(start) == full.getParagraphDirection(start)
                val leading = full.getHorizontalPosition(start, primary)
                val trailing = full.getHorizontalPosition(end, primary)
                abs(trailing - leading)
            } else {
                // An exclusive end at a paragraph boundary belongs to the next
                // line's insertion caret. Native character boxes use the upstream
                // trailing edge instead. Keep boxes on distinct lines separate.
                (start until end)
                    .groupBy { full.getLineForOffset(it) }
                    .values
                    .maxOf { offsets ->
                        var left = Float.POSITIVE_INFINITY
                        var right = Float.NEGATIVE_INFINITY
                        for (offset in offsets) {
                            val bounds = full.getBoundingBox(offset)
                            left = minOf(left, bounds.left)
                            right = maxOf(right, bounds.right)
                        }
                        right - left
                    }
            }
        if (!advance.isFinite()) return null
        records.add(TWTextGraphemeAdvance(start, end, advance))
    }
    return TWTextAnywhereIntrinsicRecord(records)
}

internal fun sourceAnywhereMinimumWidth(input: TextLayoutInput): Int? =
    sourceAnywhereIntrinsicRecord(input)?.minimum?.let { ceil(it.toDouble()).toInt() }
