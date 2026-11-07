package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.text.SpannableStringBuilder
import android.text.TextPaint
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontSynthesis
import androidx.compose.ui.text.font.createFontFamilyResolver
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.sp
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeWholeContextTextTest {
    @Test fun nativeWholeContextPacketKeepsArabicGlyphShapeCaretGeometryAndOriginalSource() {
        val text = "العربيةالعربية"
        val original = SpannableStringBuilder(text)
        val measurer = TextMeasurer(createFontFamilyResolver(RuntimeEnvironment.getApplication()), Density(1f), LayoutDirection.Rtl)
        val style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 20.sp, color = Color.Black)
        val wide = measurer.measure(AnnotatedString(text), style, softWrap = false, overflow = TextOverflow.Visible)
        val native = measurer.measure(AnnotatedString(text), style, softWrap = true, overflow = TextOverflow.Visible, constraints = Constraints(maxWidth = 40))
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            typeface = wide.layoutInput.fontFamilyResolver.resolve(FontFamily.Monospace, FontWeight.Normal, FontStyle.Normal, FontSynthesis.All).value as Typeface
            textSize = 20f; color = android.graphics.Color.BLACK; hinting = Paint.HINTING_ON
        }
        val packet = TWNativeWholeContextText(original, paint, 0, original.length, true)
        assertSame(original, packet.source)
        fun bitmap(draw: (Canvas) -> Unit): IntArray {
            val image = Bitmap.createBitmap(512, 512, Bitmap.Config.ARGB_8888)
            image.eraseColor(android.graphics.Color.WHITE); draw(Canvas(image))
            return IntArray(512 * 512).also { image.getPixels(it, 0, 512, 0, 0, 512, 512) }
        }
        val positive = bitmap { wide.multiParagraph.paint(androidx.compose.ui.graphics.Canvas(it), color = Color.Black) }
        val independentPositive = bitmap { canvas -> canvas.drawTextRun(original, 0, original.length, 0, original.length,
            wide.getLineLeft(0), wide.getLineBaseline(0), true, paint) }
        assertArrayEquals("Independent ordinary native whole-source paint must calibrate exactly", positive, independentPositive)
        assertTrue(positive.any { it != android.graphics.Color.WHITE })
        val rows = (0 until native.lineCount).map { line -> packet.row(native.getLineStart(line), native.getLineEnd(line),
            native.getLineRight(line), native.getLineTop(line), native.getLineBaseline(line), native.getLineBottom(line)) }
        val actual = bitmap { canvas -> rows.forEach { packet.draw(canvas, it) } }
        val reference = bitmap { canvas -> rows.forEach { row -> canvas.drawTextRun(original, row.start, row.end, 0,
            original.length, row.left, row.baseline, true, paint) } }
        assertArrayEquals("Actual native glyph/font packet must match full-context native drawing", reference, actual)
        for (row in rows) {
            assertEquals(row.right, packet.caret(row, row.start), 0f)
            assertEquals(row.left, packet.caret(row, row.end), 0f)
            for (offset in row.start..row.end) {
                val x = packet.caret(row, offset)
                assertEquals("Native caret and inverse must use the same original whole-word context", offset, packet.offset(row, x))
            }
            val selected = requireNotNull(packet.selection(row, row.start, row.end))
            assertEquals(row.left, selected.left, 0f); assertEquals(row.right, selected.right, 0f)
            assertTrue("Native full-context row advance must respect the original 40px box", row.right - row.left <= 40f)
        }
        assertEquals(text, original.toString())
        assertSame(original, packet.source)
        assertEquals(20f, paint.textSize, 0f)
    }
}
