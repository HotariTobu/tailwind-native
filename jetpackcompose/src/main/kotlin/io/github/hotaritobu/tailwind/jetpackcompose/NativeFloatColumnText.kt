package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Canvas
import android.graphics.RectF
import android.icu.text.BreakIterator
import android.text.style.ClickableSpan
import android.text.style.URLSpan
import android.view.View
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.style.ResolvedTextDirection
import java.util.IdentityHashMap

/** The public float uses the same read-only owner as ordinary native columns. */
internal class TWNativeFloatColumnText(
    val projection: TWNativeFloatColumnProjection,
    private val origin: Offset,
) : TWNativeColumnText {
    private val packet = projection.packet
    override val source
        get() = packet.source

    private val links = IdentityHashMap<LinkAnnotation, ClickableSpan>()
    override val annotated =
        AnnotatedString.Builder(source.toString())
            .apply {
                for (span in source.getSpans(0, source.length, ClickableSpan::class.java)) {
                    val link =
                        if (span is URLSpan) LinkAnnotation.Url(span.url)
                        else
                            LinkAnnotation.Clickable(
                                "native:${System.identityHashCode(span)}",
                                linkInteractionListener = null,
                            )
                    links[link] = span
                    val start = source.getSpanStart(span)
                    val end = source.getSpanEnd(span)
                    when (link) {
                        is LinkAnnotation.Url -> addLink(link, start, end)
                        is LinkAnnotation.Clickable -> addLink(link, start, end)
                    }
                }
            }
            .toAnnotatedString()

    override fun lineForOffset(offset: Int) = packet.caret(offset).line

    override fun lineForVerticalPosition(y: Float) = packet.lineForVerticalPosition(y)

    override fun paragraphDirection(offset: Int) =
        if (packet.rows[lineForOffset(offset)].paragraphDirection < 0) ResolvedTextDirection.Rtl
        else ResolvedTextDirection.Ltr

    override fun direction(offset: Int) =
        if (packet.isRtl(offset)) ResolvedTextDirection.Rtl else ResolvedTextDirection.Ltr

    override fun horizontal(offset: Int, primary: Boolean): Float =
        packet.caret(offset).let { if (primary) it.primaryX else it.secondaryX }

    override fun wordBoundary(offset: Int): TextRange {
        if (source.isEmpty()) return TextRange.Zero
        val index = offset.coerceIn(0, source.length - 1)
        val iterator =
            BreakIterator.getWordInstance(packet.textLocale).apply { setText(source.toString()) }
        return TextRange(
            iterator.preceding(index + 1).coerceAtLeast(0),
            iterator.following(index).let { if (it < 0) source.length else it },
        )
    }

    override fun characterBounds(offset: Int): Rect {
        if (offset >= source.length) return caret(source.length)
        val iterator =
            BreakIterator.getCharacterInstance(packet.textLocale).apply {
                setText(source.toString())
            }
        val start = if (iterator.isBoundary(offset)) offset else iterator.preceding(offset)
        val end = iterator.following(start).let { if (it < 0) source.length else it }
        val bounds =
            RectF().also {
                packet.lineSelection(lineForOffset(start), start, end).computeBounds(it, true)
            }
        return Rect(bounds.left, bounds.top, bounds.right, bounds.bottom)
    }

    override fun caret(offset: Int): Rect =
        packet.caret(offset).let {
            Rect(it.primaryX, it.top.toFloat(), it.primaryX, it.bottom.toFloat())
        }

    override fun offset(line: Int, x: Float): Int =
        packet.rows[line].let { packet.offsetAtLine(line, x).coerceIn(it.start, it.end) }

    override fun selection(line: Int, start: Int, end: Int): Path =
        packet.lineSelection(line, start, end).asComposePath()

    override fun drawColumns(canvas: Canvas, lines: List<TWParagraphColumnLine>) {
        val save = canvas.save()
        try {
            canvas.translate(origin.x, origin.y)
            projection.draw(canvas)
        } finally {
            canvas.restoreToCount(save)
        }
    }

    override fun activate(link: LinkAnnotation, owner: View): Boolean =
        links[link]?.let {
            it.onClick(owner)
            true
        } ?: false

    override fun clipboard(selection: TextRange): CharSequence =
        source.subSequence(selection.min, selection.max)
}
