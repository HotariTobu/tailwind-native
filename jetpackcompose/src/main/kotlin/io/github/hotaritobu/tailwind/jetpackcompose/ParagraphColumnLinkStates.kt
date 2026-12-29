package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.unit.IntRect
import kotlin.math.ceil
import kotlin.math.floor

internal data class TWParagraphLinkKey(val start: Int, val end: Int, val occurrence: Int)

internal data class TWParagraphLinkStates(
    val focused: TWParagraphLinkKey? = null,
    val hovered: TWParagraphLinkKey? = null,
    val pressed: TWParagraphLinkKey? = null,
)

internal fun paragraphAccessibleLinks(
    source: AnnotatedString,
): List<AnnotatedString.Range<LinkAnnotation>> =
    source.getLinkAnnotations(0, source.length).filter { it.start < it.end }

internal fun paragraphLinkBindings(
    source: AnnotatedString,
    mapping: TWParagraphWhitespaceMapping? = null,
): List<Pair<TWParagraphLinkKey, AnnotatedString.Range<LinkAnnotation>>> {
    if (mapping != null) return mapping.linkBindings()
    val occurrences = mutableMapOf<Pair<Int, Int>, Int>()
    return paragraphAccessibleLinks(source).map { range ->
        val interval = range.start to range.end
        val occurrence = occurrences[interval] ?: 0
        occurrences[interval] = occurrence + 1
        TWParagraphLinkKey(range.start, range.end, occurrence) to range
    }
}

internal fun paragraphLinkBounds(
    flow: TWParagraphColumnFlow,
    range: AnnotatedString.Range<LinkAnnotation>,
): IntRect {
    val boxes = flow.selection(range.start, range.end).map { it.second.getBounds() }
    if (boxes.isEmpty()) return IntRect.Zero
    return IntRect(
        left = floor(boxes.minOf { it.left }).toInt(),
        top = floor(boxes.minOf { it.top }).toInt(),
        right = ceil(boxes.maxOf { it.right }).toInt(),
        bottom = ceil(boxes.maxOf { it.bottom }).toInt(),
    )
}
