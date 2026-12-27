package io.github.hotaritobu.tailwind.jetpackcompose

import android.text.SpannableString
import android.text.Spanned
import android.text.style.ClickableSpan
import android.text.style.URLSpan
import android.view.View
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation

/** Stable original spans let Android resolve service-returned link wrappers against a fresh node. */
internal class TWParagraphLinkAccessibility(private val activate: (LinkAnnotation) -> Unit) {
    private var characters: String? = null
    private var links: List<AnnotatedString.Range<LinkAnnotation>> = emptyList()
    private var accessible: CharSequence = ""

    fun text(source: AnnotatedString): CharSequence {
        val current = paragraphAccessibleLinks(source)
        if (characters == source.text && links == current) return accessible
        characters = source.text
        links = current
        accessible = if (current.isEmpty()) source.text else SpannableString(source.text).apply {
            current.forEach { range ->
                val link = range.item
                val span = if (link is LinkAnnotation.Url) object : URLSpan(link.url) {
                    override fun onClick(widget: View) { activate(link) }
                } else object : ClickableSpan() {
                    override fun onClick(widget: View) { activate(link) }
                }
                setSpan(span, range.start, range.end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
        }
        return accessible
    }
}

internal fun paragraphAccessibleLinks(source: AnnotatedString): List<AnnotatedString.Range<LinkAnnotation>> =
    source.getLinkAnnotations(0, source.length).filter { it.start < it.end }
