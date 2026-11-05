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

/** Geometry/drawing prototype only; interaction and accessibility are not implemented. */
internal class ParagraphColumnSurface(context: Context, val flow: TWParagraphColumnFlow) : View(context) {
    var selection = TextRange.Zero
    var mode: android.view.ActionMode? = null
    var createdModes = 0
    var contentRectCalls = 0
    var contentRect = android.graphics.Rect()
    private var word = TextRange.Zero
    private var selecting = false
    private val actions = object : android.view.ActionMode.Callback2() {
        override fun onCreateActionMode(mode: android.view.ActionMode, menu: android.view.Menu): Boolean {
            createdModes++
            menu.add(0, android.R.id.copy, 0, android.R.string.copy)
            return true
        }
        override fun onPrepareActionMode(mode: android.view.ActionMode, menu: android.view.Menu) = false
        override fun onActionItemClicked(mode: android.view.ActionMode, item: android.view.MenuItem): Boolean {
            if (item.itemId != android.R.id.copy) return false
            val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
            clipboard.setPrimaryClip(android.content.ClipData.newPlainText(null,
                flow.layout.layoutInput.text.text.substring(selection.min, selection.max)))
            return true
        }
        override fun onDestroyActionMode(mode: android.view.ActionMode) { this@ParagraphColumnSurface.mode = null }
        override fun onGetContentRect(mode: android.view.ActionMode, view: View, outRect: android.graphics.Rect) {
            contentRectCalls++
            val bounds = flow.selection(selection.start, selection.end).map { it.second.getBounds() }
            outRect.set(kotlin.math.floor(bounds.minOf { it.left }).toInt(), kotlin.math.floor(bounds.minOf { it.top }).toInt(),
                kotlin.math.ceil(bounds.maxOf { it.right }).toInt(), kotlin.math.ceil(bounds.maxOf { it.bottom }).toInt())
            contentRect = android.graphics.Rect(outRect)
        }
    }
    private val gestures = android.view.GestureDetector(context, object : android.view.GestureDetector.SimpleOnGestureListener() {
        override fun onDown(event: android.view.MotionEvent): Boolean { selecting = false; return true }
        override fun onLongPress(event: android.view.MotionEvent) {
            word = flow.layout.getWordBoundary(sourceOffset(Offset(event.x, event.y)))
            selection = word
            selecting = true
            mode?.finish()
            mode = startActionMode(actions, android.view.ActionMode.TYPE_FLOATING)
            invalidate()
        }
    })
    override fun onTouchEvent(event: android.view.MotionEvent): Boolean {
        gestures.onTouchEvent(event)
        if (selecting && event.actionMasked == android.view.MotionEvent.ACTION_MOVE) {
            val offset = sourceOffset(Offset(event.x, event.y))
            val targetWord = flow.layout.getWordBoundary(offset)
            selection = if (offset < word.start) TextRange(word.end, targetWord.start) else TextRange(word.start, targetWord.end)
            mode?.invalidateContentRect()
            invalidate()
        }
        if (event.actionMasked == android.view.MotionEvent.ACTION_CANCEL) selecting = false
        return true
    }
    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val highlight = Paint().apply { color = 0x663399ff }
        flow.selection(selection.start, selection.end).forEach { (_, path) -> canvas.drawPath(path.asAndroidPath(), highlight) }
        flow.lines.groupBy { it.column }.values.forEach { lines ->
            val first = lines.first()
            canvas.save()
            canvas.translate(first.translation.x, first.translation.y)
            canvas.clipRect(0f, first.nativeTop, flow.geometry.width.toFloat(), lines.last().nativeBottom)
            flow.layout.multiParagraph.paint(androidx.compose.ui.graphics.Canvas(canvas), color = Color.Black)
            canvas.restore()
        }
    }
    fun sourceOffset(point: Offset): Int {
        val column = flow.lines.groupBy { it.column }.values.minBy { lines ->
            val x = lines.first().translation.x
            when { point.x < x -> x - point.x; point.x > x + flow.geometry.width -> point.x - x - flow.geometry.width; else -> 0f }
        }
        val line = column.minBy { line ->
            val top = line.nativeTop + line.translation.y
            val bottom = line.nativeBottom + line.translation.y
            when { point.y < top -> top - point.y; point.y > bottom -> point.y - bottom; else -> 0f }
        }
        return flow.offsetAt(point, line)
    }
}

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
