package dev.tailwind.nativeui

import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.AnnotatedString

/** Whitespace modes supported by the explicit read-only native paragraph factory. */
enum class TWParagraphWhitespace { Pre, Nowrap }

internal class TWParagraphWhitespaceMapping(val original: String, val mode: TWParagraphWhitespace?) {
    private val boundaries: IntArray = IntArray(original.length + 1).also { values ->
        val plan = if (mode == TWParagraphWhitespace.Nowrap) whitespacePlan(original, false) else null
        for (index in original.indices) values[index + 1] = values[index] + if (plan?.get(index) == 0) 0 else 1
    }
    fun remap(range: TextRange, next: TWParagraphWhitespaceMapping): TextRange? {
        if (original != next.original) return null
        val low = range.min.coerceIn(0, boundaries.last())
        val high = range.max.coerceIn(0, boundaries.last())
        val rawStart = boundaries.indexOfLast { it == low }.coerceAtLeast(0)
        val rawEnd = if (range.collapsed) rawStart else boundaries.indexOfFirst { it == high }.coerceAtLeast(rawStart)
        val start = next.boundaries[rawStart]
        val end = next.boundaries[rawEnd]
        return if (range.reversed) TextRange(end, start) else TextRange(start, end)
    }
}

internal fun paragraphWhitespaceText(text: AnnotatedString, mode: TWParagraphWhitespace?): AnnotatedString =
    if (mode == TWParagraphWhitespace.Nowrap) text.whitespaceCollapse() else text
