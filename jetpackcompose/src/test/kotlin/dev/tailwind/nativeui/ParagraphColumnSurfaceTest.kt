package dev.tailwind.nativeui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.view.View
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.createFontFamilyResolver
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

internal typealias ParagraphColumnSurface = TWNativeParagraphColumnView

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphColumnSurfaceTest {
    @Test fun nativeGlyphDrawingAndSourceSelectionAcrossSoftSeams() {
        val context = RuntimeEnvironment.getApplication()
        val text = AnnotatedString("Latin abc 👩🏽‍💻 café 日本語 אבגדה العربية ".repeat(12))
        for (direction in LayoutDirection.entries) for (scale in listOf(1f, 1.5f)) {
            val measurer = TextMeasurer(createFontFamilyResolver(context), Density(1f, scale), direction)
            val flow = paragraphColumnFlow(measurer, text, TextStyle(fontSize = 18.sp, lineHeight = 25.3.sp), 380, count = 3, gap = 10, direction = direction)
            val view = ParagraphColumnSurface(context, flow)
            view.layout(0, 0, 380, flow.run.height)
            val plain = Bitmap.createBitmap(380, flow.run.height, Bitmap.Config.ARGB_8888)
            view.draw(Canvas(plain))
            var glyphs = 0
            for (y in 0 until plain.height) for (x in 0 until plain.width) if (plain.getPixel(x, y) ushr 24 != 0) glyphs++
            assertTrue(glyphs > 100)
            val reference = TextMeasurer(createFontFamilyResolver(context), Density(1f, scale), direction, cacheSize = 0)
                .measure(text, TextStyle(fontSize = 18.sp, lineHeight = 25.3.sp), constraints = Constraints(maxWidth = 120), layoutDirection = direction)
            val referenceBitmap = Bitmap.createBitmap(120, reference.size.height, Bitmap.Config.ARGB_8888)
            reference.multiParagraph.paint(androidx.compose.ui.graphics.Canvas(Canvas(referenceBitmap)), color = Color.Black)
            val firstColumn = flow.lines.filter { it.column == 0 }
            val firstX = firstColumn.first().translation.x.toInt()
            for (y in 0 until firstColumn.last().nativeBottom.toInt()) for (x in 0 until 120)
                assertEquals(referenceBitmap.getPixel(x, y), plain.getPixel(firstX + x, y))
            flow.lines.groupBy { it.column }.values.forEach { lines ->
                var pixels = 0
                val left = lines.first().translation.x.toInt()
                for (y in 0 until (lines.last().nativeBottom + lines.last().translation.y).toInt()) for (x in left until left + 120)
                    if (plain.getPixel(x, y) ushr 24 != 0) pixels++
                assertTrue("each physical column contains native glyphs", pixels > 20)
            }
            referenceBitmap.recycle()
            flow.lines.forEach { line ->
                for (offset in line.start until line.end) {
                    val native = flow.layout.getBoundingBox(offset).center
                    val physical = native + line.translation
                    if (physical.x >= line.translation.x && physical.x < line.translation.x + flow.geometry.width && native.y >= line.nativeTop && native.y < line.nativeBottom)
                        assertEquals(flow.offsetAt(physical, line), view.sourceOffset(physical))
                }
            }
            val seam = flow.lines.first { it.column == 1 }.start
            view.selection = TextRange(seam - 3, seam + 5)
            assertEquals(text.text.substring(seam - 3, seam + 5), text.subSequence(view.selection.min, view.selection.max).text)
            assertTrue(flow.selection(view.selection.start, view.selection.end).map { it.first.column }.distinct().size > 1)
            val selected = Bitmap.createBitmap(380, flow.run.height, Bitmap.Config.ARGB_8888)
            view.draw(Canvas(selected))
            var changed = 0
            for (y in 0 until plain.height) for (x in 0 until plain.width) if (plain.getPixel(x, y) != selected.getPixel(x, y)) changed++
            assertTrue(changed > 0)
            assertEquals(text, flow.layout.layoutInput.text)
            plain.recycle(); selected.recycle()
        }
    }
}
