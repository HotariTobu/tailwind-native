package dev.tailwind.nativeui

import android.graphics.Path
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.RectF
import android.graphics.Typeface
import android.text.Layout
import android.text.SpannableString
import android.text.Spanned
import android.text.SpannedString
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextDirectionHeuristics
import android.text.style.AbsoluteSizeSpan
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
class NativeFloatLayoutPacketTest {
    @Test fun variableWidthPacketUsesOneWholeNativeSourceForAllGeometry() {
        val raw = "aa bb cc dd ee ff gg hh ii jj אבגדה العربية 😀 café"
        val original = SpannableString(raw)
        val link = URLSpan("https://example.com/native-float")
        val size = AbsoluteSizeSpan(22)
        original.setSpan(link, 0, 5, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        original.setSpan(size, raw.indexOf('א'), raw.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        val source = SpannedString(original)
        val paint = TextPaint().apply { textSize = 16f; typeface = Typeface.MONOSPACE; density = 1.5f; linkColor = Color.BLUE }
        val left = intArrayOf(60, 60, 0)
        val right = intArrayOf(0, 0, 0)
        val result = TWNativeFloatLayoutPacket.measure(source, paint, 120, left, right) as TWNativeFloatLayoutProbe.Ready
        val packet = result.packet
        val referencePaint = TextPaint().apply { set(paint) }
        val reference = StaticLayout.Builder.obtain(source, 0, source.length, referencePaint, 120)
            .setAlignment(Layout.Alignment.ALIGN_NORMAL).setTextDirection(TextDirectionHeuristics.FIRSTSTRONG_LTR)
            .setIncludePad(false).setUseLineSpacingFromFallbacks(true).setIndents(left, right).build()
        assertSame(source, packet.source)
        assertSame(link, packet.source.getSpans(0, 5, URLSpan::class.java).single())
        assertSame(size, packet.source.getSpans(0, raw.length, AbsoluteSizeSpan::class.java).single())
        assertEquals(raw, packet.rows.joinToString("") { raw.substring(it.start, it.end) })
        assertEquals(reference.lineCount, packet.rows.size)
        assertTrue(packet.caret(0).primaryX >= 60)
        assertTrue(packet.rows.drop(2).any { packet.caret(it.start).primaryX < 60 })
        packet.rows.forEach { row ->
            assertEquals(reference.getLineStart(row.index), row.start)
            assertEquals(reference.getLineEnd(row.index), row.end)
            assertEquals(reference.getLineBaseline(row.index), row.baseline)
            assertEquals(reference.getLineLeft(row.index), row.scrollLeft, 0f)
            assertEquals(reference.getLineRight(row.index), row.scrollRight, 0f)
            val x = (row.scrollLeft + row.scrollRight) / 2
            assertEquals(reference.getOffsetForHorizontal(row.index, x), packet.offsetAt(x, (row.top + row.bottom) / 2f))
        }
        for (offset in 0..source.length) {
            assertEquals(reference.getPrimaryHorizontal(offset), packet.caret(offset).primaryX, 0f)
            assertEquals(reference.getSecondaryHorizontal(offset), packet.caret(offset).secondaryX, 0f)
        }
        val expected = Path().also { reference.getSelectionPath(1, source.length - 1, it) }
        val expectedBounds = RectF().also { expected.computeBounds(it, true) }
        val actualBounds = RectF().also { packet.selection(1, source.length - 1).computeBounds(it, true) }
        assertEquals(expectedBounds, actualBounds)
        fun pixels(draw: (Canvas) -> Unit): IntArray {
            val bitmap = Bitmap.createBitmap(120, reference.height, Bitmap.Config.ARGB_8888)
            draw(Canvas(bitmap))
            return IntArray(bitmap.width * bitmap.height).also {
                bitmap.getPixels(it, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height); bitmap.recycle()
            }
        }
        val nativePixels = pixels { reference.draw(it) }
        assertTrue(nativePixels.any { Color.alpha(it) > 0 })
        assertArrayEquals(nativePixels, pixels(packet::draw))
        left[0] = 0
        assertEquals(listOf(60, 60, 0), packet.leftIndents)
        assertEquals(16f, paint.textSize, 0f)
        assertEquals(1.5f, paint.density, 0f)
        assertEquals(raw, original.toString())
    }

    @Test fun fullyBlockedBandsRequireNativeClearanceInsteadOfInventedGlyphRows() {
        val source = SpannedString("unchanged native source")
        val result = TWNativeFloatLayoutPacket.measure(source, TextPaint(), 120, intArrayOf(80), intArrayOf(40))
        assertEquals(TWNativeFloatLayoutProbe.NeedsClearance(0, 0), result)
        assertEquals("unchanged native source", source.toString())
    }
}
