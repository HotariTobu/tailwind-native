package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.text.input.OutputTransformation
import androidx.compose.foundation.text.input.TextFieldBuffer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.text.AnnotatedString

/**
 * Collapse display whitespace in a standard BasicTextField; retain original TextFieldState. Native
 * line limits/wrapping remain the caller's configuration.
 */
@Composable
public fun TW.whitespaceCollapse(
    preserveLineBreaks: Boolean = false,
    active: Boolean = true,
): OutputTransformation {
    val preserveState = rememberUpdatedState(preserveLineBreaks)
    val activeState = rememberUpdatedState(active)
    return remember {
        OutputTransformation {
            if (activeState.value) collapseWhitespace(preserveState.value)
        }
    }
}

internal fun whitespacePlan(
    original: String,
    preserveBreaks: Boolean,
    normalizeSegmentBreaks: Boolean = false,
): IntArray {
    val source = if (normalizeSegmentBreaks) original.replace('\r', '\n') else original
    val plan = IntArray(source.length) { 1 }
    fun bidi(char: Char) =
        char == '\u061c' ||
            char == '\u200e' ||
            char == '\u200f' ||
            char in '\u202a'..'\u202e' ||
            char in '\u2066'..'\u2069'
    fun space(char: Char) =
        char == ' ' || char == '\t' || char == '\r' || (!preserveBreaks && char == '\n')
    var index = 0
    while (index < source.length) {
        if (!space(source[index])) {
            index++
            continue
        }
        val start = index
        var end = index + 1
        while (end < source.length && (space(source[end]) || bidi(source[end]))) end++
        var before = start - 1
        while (before >= 0 && bidi(source[before])) before--
        val boundaryBefore = before < 0 || source[before] == '\n'
        val boundaryAfter = end == source.length || source[end] == '\n'
        val adjacentZeroWidthSpace =
            !preserveBreaks &&
                source.substring(start, end).contains('\n') &&
                ((before >= 0 && source[before] == '\u200b') ||
                    (end < source.length && source[end] == '\u200b'))
        val kept =
            if (!preserveBreaks) (start until end).firstOrNull { source[it] == '\n' } ?: start
            else start
        for (offset in start until end) {
            if (!space(source[offset])) continue
            val output =
                if (offset == kept && !boundaryBefore && !boundaryAfter && !adjacentZeroWidthSpace)
                    " "
                else ""
            plan[offset] = if (output.isEmpty()) 0 else 2
        }
        index = end
    }
    if (normalizeSegmentBreaks && preserveBreaks) {
        for (offset in original.indices) if (original[offset] == '\r') {
            plan[offset] =
                if (offset + 1 < original.length && original[offset + 1] == '\n') 0 else 3
        }
    }
    return plan
}

private fun TextFieldBuffer.collapseWhitespace(preserveBreaks: Boolean) {
    val source = asCharSequence().toString()
    val plan = whitespacePlan(source, preserveBreaks)
    // Separate output edits preserve unchanged native caret boundaries.
    for (index in source.indices.reversed()) when {
        plan[index] == 0 -> replace(index, index + 1, "")
        plan[index] == 2 && source[index] != ' ' -> replace(index, index + 1, " ")
    }
}

/**
 * Collapse whitespace in a read-only native display-data copy, preserving all mapped annotations.
 * Original source stays unchanged; selection/copy uses normalized display text. Native
 * wrapping/overflow remains the BasicText caller's configuration.
 */
public fun AnnotatedString.whitespaceCollapse(
    preserveLineBreaks: Boolean = false,
    active: Boolean = true,
): AnnotatedString = if (active) whitespaceDisplay(preserveLineBreaks) else this

internal fun AnnotatedString.whitespaceDisplay(
    preserveBreaks: Boolean,
    normalizeSegmentBreaks: Boolean = false,
): AnnotatedString {
    val plan = whitespacePlan(text, preserveBreaks, normalizeSegmentBreaks)
    val boundaries = IntArray(length + 1)
    val output = StringBuilder()
    for (index in text.indices) {
        if (plan[index] != 0)
            output.append(
                when (plan[index]) {
                    2 -> ' '
                    3 -> '\n'
                    else -> text[index]
                },
            )
        boundaries[index + 1] = output.length
    }
    if (output.toString() == text) return this
    val annotations = mutableListOf<AnnotatedString.Range<out AnnotatedString.Annotation>>()
    mapAnnotations { range ->
        val start = boundaries[range.start]
        val end = boundaries[range.end]
        if (end > start || range.start == range.end) {
            annotations += AnnotatedString.Range(range.item, start, end, range.tag)
        }
        range
    }
    return AnnotatedString(output.toString(), annotations)
}
