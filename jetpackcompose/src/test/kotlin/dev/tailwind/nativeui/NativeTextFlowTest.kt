package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.text.Layout
import android.text.Spannable
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextPaint
import android.text.style.LeadingMarginSpan
import android.widget.EditText
import android.view.View
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeTextFlowTest {
    private class Region(private val pixels: Int, private val lines: Int) : LeadingMarginSpan.LeadingMarginSpan2 {
        override fun getLeadingMargin(first: Boolean) = if (first) pixels else 0
        override fun getLeadingMarginLineCount() = lines
        override fun drawLeadingMargin(c: Canvas, p: Paint, x: Int, dir: Int, top: Int, baseline: Int,
            bottom: Int, text: CharSequence, start: Int, end: Int, first: Boolean, layout: Layout) = Unit
    }
    @Test fun originalEditableLeadingFloatUsesNativeGeometryAndKeepsOriginalSourceAndSelection() {
        val editor = EditText(RuntimeEnvironment.getApplication()).apply {
            layoutParams = android.widget.FrameLayout.LayoutParams(240, android.view.ViewGroup.LayoutParams.WRAP_CONTENT)
            setPadding(0, 0, 0, 0); textSize = 20f
            setText("Native 漢字 flowing source. ".repeat(4) + "\n" + "Following paragraph native source. ".repeat(4))
        }
        val source = editor.editableText
        val raw = source.toString()
        val foreign = android.text.style.StyleSpan(android.graphics.Typeface.BOLD)
        source.setSpan(foreign, 2, 5, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        editor.setSelection(7, 9)
        fun settle() {
            editor.measure(View.MeasureSpec.makeMeasureSpec(240, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(2000, View.MeasureSpec.AT_MOST))
            editor.layout(0, 0, editor.measuredWidth, editor.measuredHeight)
        }
        settle()
        val normal = editor.layout
        val normalFirst = normal.getLineStart(3)
        val region = Region(70, 3)
        source.setSpan(region, 0, source.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        editor.breakStrategy = editor.breakStrategy
        settle()
        val unbounded = editor.layout
        val nextParagraph = source.indexOf('\n') + 1
        val nextParagraphLine = unbounded.getLineForOffset(nextParagraph)
        assertEquals("Native full-span margin restarts at the next paragraph", 70f,
            unbounded.getPrimaryHorizontal(unbounded.getLineStart(nextParagraphLine)), 0.01f)
        val nativeEnd = unbounded.getLineStart(3)
        source.setSpan(region, 0, nativeEnd, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        editor.breakStrategy = editor.breakStrategy
        settle()
        val actual = editor.layout
        val positions = (0 until actual.lineCount).map { actual.getPrimaryHorizontal(actual.getLineStart(it)) }
        println("NATIVE_FLOAT lines=${actual.lineCount} positions=$positions")
        assertTrue(actual.lineCount > 4)
        assertEquals(70f, actual.getPrimaryHorizontal(actual.getLineStart(0)), 0.01f)
        assertEquals(70f, actual.getPrimaryHorizontal(actual.getLineStart(2)), 0.01f)
        assertEquals(0f, actual.getPrimaryHorizontal(actual.getLineStart(3)), 0.01f)
        assertTrue("A single float must not restart at a later native paragraph", positions.drop(3).all { kotlin.math.abs(it) < 0.01f })
        assertTrue("Native text must reflow, not merely be shifted", normalFirst != actual.getLineStart(3))
        val ink = Bitmap.createBitmap(240, actual.getLineTop(3), Bitmap.Config.ARGB_8888)
        actual.draw(Canvas(ink))
        var minimumInk = ink.width
        for (y in 0 until ink.height) for (x in 0 until ink.width) {
            if (android.graphics.Color.alpha(ink.getPixel(x, y)) != 0) minimumInk = minOf(minimumInk, x)
        }
        assertTrue("Actual native glyph ink must avoid the leading region", minimumInk in 70 until 240)
        assertSame(source, editor.editableText)
        assertEquals(raw, source.toString())
        assertSame(foreign, source.getSpans(0, source.length, android.text.style.StyleSpan::class.java).single())
        assertEquals(2, source.getSpanStart(foreign)); assertEquals(5, source.getSpanEnd(foreign))
        assertEquals(7, editor.selectionStart); assertEquals(9, editor.selectionEnd)
        source.removeSpan(region)
        editor.breakStrategy = editor.breakStrategy
        settle()
        assertEquals(normalFirst, editor.layout.getLineStart(3))
        assertSame(source, editor.editableText)
        assertEquals(raw, source.toString())
        assertSame(foreign, source.getSpans(0, source.length, android.text.style.StyleSpan::class.java).single())
        assertEquals(2, source.getSpanStart(foreign)); assertEquals(5, source.getSpanEnd(foreign))
    }
}
