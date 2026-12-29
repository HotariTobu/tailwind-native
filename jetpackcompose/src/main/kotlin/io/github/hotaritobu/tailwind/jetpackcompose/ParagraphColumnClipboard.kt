package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Typeface
import android.text.SpannableString
import android.text.Spanned
import android.text.style.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import kotlin.math.roundToInt

/** Standard Android rich clipboard spans; no application-private serialized clipboard protocol. */
internal fun paragraphColumnClipboard(
    flow: TWParagraphColumnFlow,
    selection: TextRange,
): CharSequence {
    flow.nativeText?.let {
        return it.clipboard(selection)
    }
    val source = flow.displayedText
    val start = selection.min
    val end = selection.max
    val copied = SpannableString(source.text.substring(start, end))
    fun add(span: Any, from: Int, to: Int) {
        val a = maxOf(start, from)
        val b = minOf(end, to)
        if (a < b) copied.setSpan(span, a - start, b - start, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    }
    val boundaries =
        (listOf(start, end) +
                source.spanStyles.flatMap {
                    listOf(it.start.coerceIn(start, end), it.end.coerceIn(start, end))
                })
            .distinct()
            .sorted()
    boundaries.zipWithNext().forEach { (from, to) ->
        val style =
            source.spanStyles
                .filter { it.start < to && it.end > from }
                .fold(SpanStyle()) { merged, range -> merged.merge(range.item) }
        val range = AnnotatedClipboardRange(from, to)
        if (style.color != Color.Unspecified)
            add(ForegroundColorSpan(style.color.toArgb()), range.start, range.end)
        if (style.background != Color.Unspecified)
            add(BackgroundColorSpan(style.background.toArgb()), range.start, range.end)
        if (style.fontWeight != null || style.fontStyle != null) {
            val face =
                (if ((style.fontWeight ?: FontWeight.Normal) >= FontWeight.Bold) Typeface.BOLD
                else Typeface.NORMAL) or
                    (if (style.fontStyle == FontStyle.Italic) Typeface.ITALIC else Typeface.NORMAL)
            add(StyleSpan(face), range.start, range.end)
        }
        style.textDecoration?.let {
            if (it.contains(TextDecoration.Underline)) add(UnderlineSpan(), range.start, range.end)
            if (it.contains(TextDecoration.LineThrough))
                add(StrikethroughSpan(), range.start, range.end)
        }
        if (style.fontSize.isSp) {
            val pixels = with(flow.layout.layoutInput.density) { style.fontSize.toPx() }
            add(AbsoluteSizeSpan(pixels.roundToInt()), range.start, range.end)
        } else if (style.fontSize.isEm)
            add(RelativeSizeSpan(style.fontSize.value), range.start, range.end)
        style.textGeometricTransform?.let { add(ScaleXSpan(it.scaleX), range.start, range.end) }
    }
    source.getLinkAnnotations(start, end).forEach { range ->
        val link = range.item
        if (link is LinkAnnotation.Url) add(URLSpan(link.url), range.start, range.end)
    }
    return copied
}

private data class AnnotatedClipboardRange(val start: Int, val end: Int)
