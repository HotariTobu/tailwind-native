package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.createFontFamilyResolver
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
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
class ParagraphColumnPaintIsolationTest {
    private fun paint(result: TextLayoutResult, canvas: Canvas, style: TextStyle) {
        val target = androidx.compose.ui.graphics.Canvas(canvas)
        val brush = style.brush
        if (brush != null) result.multiParagraph.paint(target, brush = brush, alpha = style.alpha, shadow = style.shadow, decoration = style.textDecoration, drawStyle = style.drawStyle)
        else result.multiParagraph.paint(target, color = style.color, shadow = style.shadow, decoration = style.textDecoration, drawStyle = style.drawStyle)
    }
    @Test fun fullSourceTransparentDrawSpansPreserveCanonicalGeometryAndUnclippedNativeInk() {
        val context = RuntimeEnvironment.getApplication()
        val raw = "ffi👩🏽‍💻日אבג\n\n\n\n\n\n\nlast office العربية 日本語 👩🏽‍💻"
        val source = AnnotatedString(raw, listOf(
            AnnotatedString.Range(SpanStyle(color = Color.Green, background = Color.Yellow), 0, 3),
            AnnotatedString.Range(SpanStyle(fontFamily = FontFamily.SansSerif, fontWeight = FontWeight.Bold), 3, 11),
        ))
        val base = TextStyle(fontSize = 24.sp, lineHeight = 20.sp, fontFamily = FontFamily.Serif,
            fontFeatureSettings = "'liga' 1, 'kern' 1", textAlign = TextAlign.Right, color = Color.Black)
        val styles = listOf(base.copy(fontStyle = FontStyle.Italic), base.copy(shadow = Shadow(Color.Red, Offset(12f, 18f), 8f)),
            base.copy(drawStyle = Stroke(6f)), base.copy(brush = Brush.linearGradient(listOf(Color.Red, Color.Blue))))
        for (scale in listOf(1f, 1.5f)) for (style in styles) {
            val measurer = TextMeasurer(createFontFamilyResolver(context), Density(1f, scale), LayoutDirection.Ltr, cacheSize = 0)
            val canonical = measurer.measure(source, style, constraints = Constraints(minWidth = 260, maxWidth = 260))
            val end = canonical.getLineEnd(0)
            assertTrue(end >= raw.indexOf('\n'))
            val flow = paragraphColumnFlow(measurer, source, style, 520, count = 2, fill = TWColumnFill.Auto,
                height = kotlin.math.ceil(canonical.getLineBottom(0).toDouble()).toInt())
            val isolated = paragraphColumnPaintFragments(flow).first().layout
            assertNotSame(canonical, isolated)
            assertEquals(source.text, isolated.layoutInput.text.text)
            assertEquals(canonical.lineCount, isolated.lineCount)
            for (line in 0 until canonical.lineCount) {
                assertEquals(canonical.getLineStart(line), isolated.getLineStart(line))
                assertEquals(canonical.getLineEnd(line), isolated.getLineEnd(line))
                assertEquals(canonical.getLineTop(line), isolated.getLineTop(line), 0f)
                assertEquals(canonical.getLineBottom(line), isolated.getLineBottom(line), 0f)
                assertEquals(canonical.getLineBaseline(line), isolated.getLineBaseline(line), 0f)
            }
            for (offset in 0..source.length) {
                assertEquals(canonical.getCursorRect(offset), isolated.getCursorRect(offset))
                assertEquals(canonical.getHorizontalPosition(offset, true), isolated.getHorizontalPosition(offset, true), 0f)
                assertEquals(canonical.getHorizontalPosition(offset, false), isolated.getHorizontalPosition(offset, false), 0f)
                if (offset < source.length) {
                    assertEquals(canonical.getBoundingBox(offset), isolated.getBoundingBox(offset))
                    assertEquals(canonical.getBidiRunDirection(offset), isolated.getBidiRunDirection(offset))
                    assertEquals(canonical.getWordBoundary(offset), isolated.getWordBoundary(offset))
                }
            }
            val width = 420
            val height = canonical.size.height + 160
            val reference = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            val candidate = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            Canvas(reference).apply { translate(80f, 80f); paint(canonical, this, style) }
            Canvas(candidate).apply { translate(80f, 80f); paint(isolated, this, style) }
            var positive = 0
            var belowFragment = 0
            for (y in 0 until 80 + canonical.getLineBottom(0).toInt() + 35) for (x in 0 until width) {
                assertEquals("selected native ink must remain pixel-identical", reference.getPixel(x, y), candidate.getPixel(x, y))
                if (candidate.getPixel(x, y) ushr 24 != 0) {
                    positive++
                    if (y >= 80 + canonical.getLineBottom(0).toInt()) belowFragment++
                }
            }
            assertTrue(positive > 100)
            if (style.shadow != null) assertTrue("shadow really overflows the native fragment bottom", belowFragment > 0)
            val lastLine = canonical.lineCount - 1
            var hidden = 0
            for (y in 80 + canonical.getLineTop(lastLine).toInt() until height) for (x in 0 until width)
                if (candidate.getPixel(x, y) ushr 24 != 0) hidden++
            assertEquals("all non-target native glyphs are transparent", 0, hidden)
            reference.recycle(); candidate.recycle()
        }
    }
}
