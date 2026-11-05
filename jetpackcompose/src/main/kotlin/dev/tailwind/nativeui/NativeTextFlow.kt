package dev.tailwind.nativeui

import android.graphics.Canvas
import android.graphics.Paint
import android.text.Editable
import android.text.Layout
import android.text.NoCopySpan
import android.text.Spannable
import android.text.Spanned
import android.text.TextWatcher
import android.text.style.LeadingMarginSpan
import android.view.View
import android.view.ViewTreeObserver
import android.widget.TextView

/**
 * Let this original native text flow beside a region at its paragraph-leading edge for [lines].
 * [width] is in native pixels. Requires the caller's existing mutable Spannable buffer.
 * This configures native paragraph-leading lines, not arbitrary physical-side/pixel-height
 * exclusions or ordinary Compose Text. Length-changing transformations retain native flow.
 * Android's first-line count also applies to other leading-margin spans in affected paragraphs.
 */
fun <T : TextView> T.flowAroundLeading(width: Int = 0, lines: Int = 0, active: Boolean = true): T = apply {
    require(width >= 0 && lines >= 0)
    val previous = getTag(R.id.tw_native_text_flow) as? NativeLeadingFlow
    if (!active || width == 0 || lines == 0) {
        previous?.stop()
        setTag(R.id.tw_native_text_flow, null)
    } else {
        require(text is Spannable) { "flowAroundLeading requires an existing Spannable text buffer" }
        if (previous == null) {
            NativeLeadingFlow(this, width, lines).also {
                setTag(R.id.tw_native_text_flow, it)
                it.start()
            }
        } else previous.configure(width, lines)
    }
}

private class NativeLeadingRegion(var width: Int, var lines: Int) : LeadingMarginSpan.LeadingMarginSpan2, NoCopySpan {
    override fun getLeadingMargin(first: Boolean) = if (first) width else 0
    override fun getLeadingMarginLineCount() = lines
    override fun drawLeadingMargin(c: Canvas, p: Paint, x: Int, dir: Int, top: Int, baseline: Int,
        bottom: Int, text: CharSequence, start: Int, end: Int, first: Boolean, layout: Layout) = Unit
}

private class NativeLeadingFlow(private val view: TextView, width: Int, lines: Int) : TextWatcher,
    View.OnAttachStateChangeListener, ViewTreeObserver.OnPreDrawListener {
    private val region = NativeLeadingRegion(width, lines)
    private var source: Spannable? = null
    private var observer: ViewTreeObserver? = null
    private var updating = false

    fun start() {
        view.addTextChangedListener(this)
        view.addOnAttachStateChangeListener(this)
        if (view.isAttachedToWindow) observe()
        refreshSource()
    }
    fun configure(width: Int, lines: Int) {
        region.width = width; region.lines = lines
        refreshSource()
    }
    fun stop() {
        unobserve()
        view.removeTextChangedListener(this)
        view.removeOnAttachStateChangeListener(this)
        source?.removeSpan(region)
        source = null
        reflow()
    }
    private fun reflow() {
        // The public setter invalidates native layout without setText/restartInput.
        view.breakStrategy = view.breakStrategy
    }
    private fun observe() {
        unobserve()
        observer = view.viewTreeObserver.also { it.addOnPreDrawListener(this) }
    }
    private fun unobserve() {
        observer?.takeIf { it.isAlive }?.removeOnPreDrawListener(this)
        observer = null
    }
    private fun refreshSource() {
        if (updating) return
        updating = true
        try {
            val current = view.text as? Spannable
            if (source !== current) source?.removeSpan(region)
            source = current
            if (current != null && current.isNotEmpty()) {
                current.setSpan(region, 0, current.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
            reflow()
        } finally { updating = false }
    }
    override fun onPreDraw(): Boolean {
        if (updating) return true
        val current = source ?: return true
        if (view.text !== current) { refreshSource(); return false }
        if (current.isEmpty()) return true
        val native = view.layout ?: return true
        if (native.text.length != current.length) {
            // No public offset map exists for arbitrary length-changing transformations.
            if (current.getSpanStart(region) >= 0) {
                current.removeSpan(region); reflow(); return false
            }
            return true
        }
        if (native.lineCount == 0) return true
        val last = minOf(region.lines, native.lineCount) - 1
        val newline = current.indexOf('\n', native.getLineStart(last))
        val end = if (newline >= 0) newline + 1 else current.length
        if (current.getSpanStart(region) != 0 || current.getSpanEnd(region) != end) {
            current.setSpan(region, 0, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            reflow()
            // Resolve the new native layout before exposing its glyphs/selection geometry.
            return false
        }
        return true
    }
    override fun onViewAttachedToWindow(v: View) = observe()
    override fun onViewDetachedFromWindow(v: View) = unobserve()
    override fun beforeTextChanged(text: CharSequence?, start: Int, count: Int, after: Int) = Unit
    override fun onTextChanged(text: CharSequence?, start: Int, before: Int, count: Int) = Unit
    override fun afterTextChanged(text: Editable?) = refreshSource()
}
