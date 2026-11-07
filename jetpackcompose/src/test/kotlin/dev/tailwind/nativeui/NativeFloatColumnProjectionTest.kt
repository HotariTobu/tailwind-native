package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Typeface
import android.text.Layout
import android.text.SpannableString
import android.text.Spanned
import android.text.SpannedString
import android.text.StaticLayout
import android.text.TextPaint
import android.text.style.ReplacementSpan
import android.text.style.URLSpan
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeFloatColumnProjectionTest {
    private class OriginalAttachment : ReplacementSpan() {
        var draws = 0
        override fun getSize(paint: Paint, text: CharSequence, start: Int, end: Int, fm: Paint.FontMetricsInt?) = 12
        override fun draw(canvas: Canvas, text: CharSequence, start: Int, end: Int, x: Float,
            top: Int, y: Int, bottom: Int, paint: Paint) {
            draws++
            canvas.drawRect(x, y - 8f, x + 12f, y.toFloat(), Paint(paint).apply { color = Color.RED })
        }
    }

    @Test fun blockedBandProjectsOriginalNativeRowsAndDrawsEachAttachmentOnce() {
        val raw = "aa bb cc dd ee ff gg hh ii jj @"
        val styled = SpannableString(raw)
        val attachment = OriginalAttachment()
        val link = URLSpan("https://example.com/original-float-link")
        styled.setSpan(attachment, raw.lastIndex, raw.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        styled.setSpan(link, 0, 2, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        val source = SpannedString(styled)
        val paint = TextPaint().apply { textSize = 16f; typeface = Typeface.MONOSPACE; color = Color.BLACK; linkColor = Color.BLUE }
        val width = 120
        val gap = 10
        val clear = 28
        val reference = StaticLayout.Builder.obtain(source, 0, source.length, TextPaint().apply { set(paint) }, width)
            .setAlignment(Layout.Alignment.ALIGN_NORMAL).setIncludePad(false).setUseLineSpacingFromFallbacks(true)
            .setIndents(intArrayOf(width / 2, 0), null).build()
        assertTrue(reference.lineCount > 1)
        val nextTop = reference.getLineTop(1)
        val continuationHeight = reference.height - nextTop
        // The original cap54 cannot hold the actual native continuation with
        // its final attachment. Choose a cap from the independent native
        // rows, then prove exactly one narrow row fits after clearance.
        assertTrue("Native continuation is $continuationHeight px", continuationHeight > 54)
        val cap = maxOf(clear + reference.getLineBottom(0), continuationHeight)
        assertTrue(clear + reference.getLineBottom(1) > cap)
        val result = nativeFloatColumnProjection(source, paint, width, width * 2 + gap, gap, cap, listOf(
            TWNativeFloatColumnBand(0, 0, clear, left = width),
            TWNativeFloatColumnBand(0, clear, cap, left = width / 2),
        )) as TWNativeFloatProjectionResult.Ready
        val projected = result.projection
        assertSame(source, projected.packet.source)
        assertSame(attachment, projected.packet.source.getSpans(raw.lastIndex, raw.length, ReplacementSpan::class.java).single())
        assertSame(link, projected.packet.source.getSpans(0, 2, URLSpan::class.java).single())
        assertEquals(raw, projected.rows.joinToString("") { raw.substring(it.native.start, it.native.end) })
        assertEquals(reference.lineCount, projected.rows.size)
        assertEquals(2, projected.columns)
        projected.rows.forEach { row ->
            val index = row.native.index
            assertEquals(reference.getLineStart(index), row.native.start)
            assertEquals(reference.getLineEnd(index), row.native.end)
            assertEquals(reference.getLineBaseline(index), row.native.baseline)
            assertEquals(if (index == 0) 0 else 1, row.column)
            val x = if (index == 0) 0 else width + gap
            val y = if (index == 0) clear else reference.getLineTop(index) - nextTop
            assertEquals(x.toLong(), row.x)
            assertEquals(y.toLong(), row.top)
            val caret = projected.caret(row.native.start)
            assertEquals(x + reference.getPrimaryHorizontal(row.native.start), caret.left, 0f)
            assertEquals(y.toFloat(), caret.top, 0f)
            assertEquals(reference.getOffsetForHorizontal(index, caret.left - x), projected.offsetAt(row, caret.left))
        }
        val selection = projected.selection(0, source.length)
        assertEquals(projected.rows.size, selection.size)
        selection.forEach { (row, path) ->
            val bounds = RectF().also { path.computeBounds(it, true) }
            assertFalse(bounds.isEmpty)
            assertTrue(bounds.top >= row.top && bounds.bottom <= row.bottom)
        }

        // Independent native pixels first; move whole reference scanlines to
        // their expected destination without invoking any source attachment.
        val nativePixels = Bitmap.createBitmap(width, reference.height, Bitmap.Config.ARGB_8888)
        reference.draw(Canvas(nativePixels))
        val expected = Bitmap.createBitmap(width * 2 + gap, cap, Bitmap.Config.ARGB_8888)
        val expectedCanvas = Canvas(expected)
        for (row in 0 until reference.lineCount) {
            val top = reference.getLineTop(row)
            val bottom = reference.getLineBottom(row)
            val x = if (row == 0) 0 else width + gap
            val y = if (row == 0) clear else top - nextTop
            expectedCanvas.drawBitmap(nativePixels, Rect(0, top, width, bottom), Rect(x, y, x + width, y + bottom - top), null)
        }
        attachment.draws = 0
        val actual = Bitmap.createBitmap(expected.width, expected.height, Bitmap.Config.ARGB_8888)
        projected.draw(Canvas(actual))
        assertEquals(1, attachment.draws)
        fun pixels(bitmap: Bitmap) = IntArray(bitmap.width * bitmap.height).also {
            bitmap.getPixels(it, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
        }
        val expectedPixels = pixels(expected)
        assertTrue(expectedPixels.any { it == Color.RED })
        assertArrayEquals(expectedPixels, pixels(actual))
        for (y in 0 until clear) for (x in 0 until width) assertEquals(0, actual.getPixel(x, y))
        nativePixels.recycle(); expected.recycle(); actual.recycle()
    }
}
