package dev.tailwind.nativeui

import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.style.ResolvedTextDirection
import java.text.BreakIterator
import java.util.Locale

/** Reading segments use the original source and continuous native layout, including soft wraps. */
internal fun paragraphColumnTraversal(flow: TWParagraphColumnFlow, granularity: Int, offset: Int,
    forward: Boolean, locale: Locale, pageHeight: Int): TextRange? {
    val text = flow.layout.layoutInput.text.text
    if (text.isEmpty() || (forward && offset >= text.length) || (!forward && offset <= 0)) return null
    val cursor = offset.coerceIn(0, text.length)
    fun range(start: Int, end: Int): TextRange? = if (start >= 0 && end >= 0 && start != end) TextRange(start, end) else null
    when (granularity) {
        AccessibilityNodeInfo.MOVEMENT_GRANULARITY_CHARACTER -> {
            val iterator = BreakIterator.getCharacterInstance(locale).apply { setText(text) }
            val boundary = if (forward) iterator.following(cursor) else iterator.preceding(cursor)
            return if (boundary == BreakIterator.DONE) null else range(minOf(cursor, boundary), maxOf(cursor, boundary))
        }
        AccessibilityNodeInfo.MOVEMENT_GRANULARITY_WORD -> {
            val iterator = BreakIterator.getWordInstance(locale).apply { setText(text) }
            fun letter(index: Int) = index in text.indices && Character.isLetterOrDigit(text.codePointAt(index))
            var edge = cursor
            if (forward) {
                while (!letter(edge)) { edge = iterator.following(edge); if (edge == BreakIterator.DONE) return null }
                val end = iterator.following(edge)
                if (end == BreakIterator.DONE || !letter(end - 1) || letter(end)) return null
                return range(edge, end)
            }
            while (edge > 0 && !letter(edge - 1)) { edge = iterator.preceding(edge); if (edge == BreakIterator.DONE) return null }
            val start = iterator.preceding(edge)
            if (start == BreakIterator.DONE || !letter(start) || (start > 0 && letter(start - 1))) return null
            return range(start, edge)
        }
        AccessibilityNodeInfo.MOVEMENT_GRANULARITY_PARAGRAPH -> {
            if (forward) {
                var start = cursor
                while (start < text.length && text[start] == '\n') start++
                if (start == text.length) return null
                val newline = text.indexOf('\n', start)
                return range(start, if (newline < 0) text.length else newline)
            }
            var end = cursor
            while (end > 0 && text[end - 1] == '\n') end--
            if (end == 0) return null
            return range(text.lastIndexOf('\n', end - 1) + 1, end)
        }
    }
    val layout = flow.layout
    fun edge(line: Int, start: Boolean): Int {
        val rtl = layout.getParagraphDirection(layout.getLineStart(line)) == ResolvedTextDirection.Rtl
        return if (start != rtl) layout.getLineStart(line) else layout.getLineEnd(line) - 1
    }
    val currentLine = layout.getLineForOffset(cursor)
    if (granularity == AccessibilityNodeInfo.MOVEMENT_GRANULARITY_LINE) {
        val line = if (forward) currentLine + if (edge(currentLine, true) == cursor) 0 else 1
            else currentLine - if (edge(currentLine, false) + 1 == cursor) 0 else 1
        return if (line in 0 until layout.lineCount) range(edge(line, true), edge(line, false) + 1) else null
    }
    if (granularity == AccessibilityNodeInfo.MOVEMENT_GRANULARITY_PAGE && pageHeight > 0) {
        val y = layout.getLineTop(currentLine) + if (forward) pageHeight else -pageHeight
        if (forward) {
            val line = if (y < layout.getLineTop(layout.lineCount - 1)) layout.getLineForVerticalPosition(y) - 1 else layout.lineCount - 1
            return if (line >= 0) range(cursor, edge(line, false) + 1) else null
        }
        var line = if (y > 0) layout.getLineForVerticalPosition(y) else 0
        if (cursor == text.length && line < currentLine) line++
        return range(edge(line, true), cursor)
    }
    return null
}
