package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.createFontFamilyResolver
import androidx.compose.ui.text.style.TextAlign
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
@Config(sdk = [37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphColumnInkOverflowTest {
    private fun compare(style: TextStyle, label: String) {
        val context = RuntimeEnvironment.getApplication()
        val text = AnnotatedString("ffff\n\n\n\n\n\nTAIL")
        val measurer = TextMeasurer(createFontFamilyResolver(context), Density(1f), LayoutDirection.Ltr)
        val natural = measurer.measure(text, style, constraints = Constraints(minWidth = 100, maxWidth = 100))
        val flow = paragraphColumnFlow(measurer, text, style, 240, count = 2, gap = 40, fill = TWColumnFill.Auto,
            height = kotlin.math.ceil(natural.getLineBottom(0).toDouble()).toInt())
        val reference = TextMeasurer(createFontFamilyResolver(context), Density(1f), LayoutDirection.Ltr, cacheSize = 0)
            .measure(text, style, constraints = Constraints(minWidth = 100, maxWidth = 100))
        val first = flow.lines.filter { it.column == 0 }
        val actual = Bitmap.createBitmap(320, flow.run.height + 80, Bitmap.Config.ARGB_8888)
        val view = TWNativeParagraphColumnView(context, flow)
        view.layout(0, 0, 240, flow.run.height)
        Canvas(actual).apply { translate(40f, 40f); view.draw(this) }
        val expected = Bitmap.createBitmap(320, flow.run.height + 80, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(expected)
        canvas.translate(40f, 40f)
        canvas.clipRect(-40f, first.first().nativeTop, 280f, first.last().nativeBottom)
        reference.multiParagraph.paint(androidx.compose.ui.graphics.Canvas(canvas), color = style.color,
            shadow = style.shadow, decoration = style.textDecoration, drawStyle = style.drawStyle)
        var positiveInk = 0
        var different = 0
        for (y in 42 until 40 + first.last().nativeBottom.toInt() - 2) for (x in 140 until 155) {
            if (expected.getPixel(x, y) ushr 24 != 0) positiveInk++
            if (actual.getPixel(x, y) != expected.getPixel(x, y)) different++
        }
        println("native $label gapInk=$positiveInk differing=$different")
        assertTrue("native $label produces real gap ink", positiveInk > 0)
        assertEquals("$label ink must overflow column horizontally", 0, different)
        actual.recycle(); expected.recycle()
    }
    private val base = TextStyle(fontSize = 48.sp, fontFamily = FontFamily.Serif, textAlign = TextAlign.Right, color = Color.Black)
    @Test fun italicNativeInkIsNotCutAtColumnEdges() = compare(base.copy(fontStyle = FontStyle.Italic), "italic")
    @Test fun shadowNativeInkIsNotCutAtColumnEdges() = compare(base.copy(shadow = Shadow(Color.Red, Offset(18f, 0f), 8f)), "shadow")
    @Test fun strokeNativeInkIsNotCutAtColumnEdges() = compare(base.copy(drawStyle = Stroke(10f)), "stroke")
}
