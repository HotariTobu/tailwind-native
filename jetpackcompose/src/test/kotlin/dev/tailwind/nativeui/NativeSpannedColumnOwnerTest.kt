package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.os.Bundle
import android.text.Layout
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.style.RelativeSizeSpan
import android.text.style.ReplacementSpan
import android.text.style.StyleSpan
import android.text.style.URLSpan
import android.view.View
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.text.TextRange
import org.junit.Assert.*
import org.junit.Test
import org.junit.Rule
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeSpannedColumnOwnerTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private fun paint() = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
        textSize = 20f; typeface = Typeface.MONOSPACE; color = Color.BLACK; linkColor = Color.BLUE; hinting = Paint.HINTING_ON
    }
    private fun pixels(draw: (Canvas) -> Unit): IntArray {
        val image = Bitmap.createBitmap(640, 320, Bitmap.Config.ARGB_8888)
        image.eraseColor(Color.WHITE); draw(Canvas(image))
        return IntArray(640 * 320).also { image.getPixels(it, 0, 640, 0, 0, 640, 320) }
    }
    private fun size(owner: TWNativeParagraphColumnView) {
        val bounds = requireNotNull(owner.flow.physicalBounds)
        owner.measure(View.MeasureSpec.makeMeasureSpec(bounds.width.toInt(), View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(bounds.height.toInt(), View.MeasureSpec.EXACTLY))
        owner.layout(0, 0, owner.measuredWidth, owner.measuredHeight)
    }

    @Test fun existingReadOnlyOwnerDrawsWholeArabicContextAndUsesItsCaretAndAccessibilityGeometry() {
        val source = SpannableStringBuilder("العربيةالعربية")
        val p = paint()
        val flow = nativeSpannedColumnFlow(source, p, width = 40, count = 1)
        val native = requireNotNull(flow.nativeSource)
        assertSame(source, native.source)
        assertTrue(native.contextFailure, native.usesWholeContext)
        assertTrue(flow.lines.size > 1)
        val owner = TWNativeParagraphColumnView(RuntimeEnvironment.getApplication(), flow)
        size(owner)
        val expected = pixels { canvas ->
            for (line in flow.lines) {
                val advance = p.getRunAdvance(source, line.start, line.end, 0, source.length, true, line.end)
                assertTrue(advance <= 40f)
                canvas.drawTextRun(source, line.start, line.end, 0, source.length,
                    40f - advance + line.translation.x, native.nativeLayout.getLineBaseline(line.index) + line.translation.y, true, p)
            }
        }
        assertTrue(expected.any { it != Color.WHITE })
        assertArrayEquals(expected, pixels(owner::draw))
        val character = 2
        val bounds = flow.characterBounds(character)
        assertTrue(bounds.width > 0)
        assertTrue(owner.sourceOffset(bounds.center) in character..character + 1)
        owner.selection = TextRange(character, character + 1)
        val selected = owner.selectionContentRect()
        assertTrue(selected.width() > 0 && selected.height() > 0)
        val node = owner.createAccessibilityNodeInfo()
        assertEquals(source.toString(), node.text.toString())
        assertEquals(character, node.textSelectionStart)
        val key = AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_KEY
        owner.addExtraDataToAccessibilityNodeInfo(node, key, Bundle().apply {
            putInt(AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_ARG_START_INDEX, character)
            putInt(AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_ARG_LENGTH, 1)
        })
        val frame = node.extras.getParcelableArray(key)!!.single() as android.graphics.RectF
        val origin = IntArray(2); owner.getLocationOnScreen(origin)
        assertEquals(bounds.left + origin[0], frame.left, 0f)
        assertEquals(bounds.right + origin[0], frame.right, 0f)
        assertEquals(source.toString(), paragraphColumnClipboard(flow, TextRange(0, source.length)).toString())
    }

    @Test fun originalRichSpansBidiFamilyEmojiAndAttachmentOwnerRemainNativeAndDrawOnce() {
        val source = SpannableStringBuilder("العربية a\u0301 👨‍👩‍👧‍👦 link \ufffc end")
        var attachedDraws = 0
        val attachment = object : ReplacementSpan() {
            override fun getSize(paint: Paint, text: CharSequence?, start: Int, end: Int, fm: Paint.FontMetricsInt?) = 17
            override fun draw(canvas: Canvas, text: CharSequence?, start: Int, end: Int, x: Float, top: Int, y: Int, bottom: Int, paint: Paint) {
                assertSame(source, text)
                attachedDraws++
                canvas.drawRect(x, y - 11f, x + 17f, y.toFloat(), Paint().apply { color = Color.RED })
            }
        }
        var openedBy: View? = null
        val url = object : URLSpan("https://example.invalid/native") { override fun onClick(widget: View) { openedBy = widget } }
        val link = source.indexOf("link")
        val objectOffset = source.indexOf('\ufffc')
        val rich = RelativeSizeSpan(1.4f)
        val bold = StyleSpan(Typeface.BOLD)
        source.setSpan(rich, link, link + 4, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        source.setSpan(bold, link, link + 4, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        source.setSpan(url, link, link + 4, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        source.setSpan(attachment, objectOffset, objectOffset + 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        val p = paint()
        val reference = StaticLayout.Builder.obtain(source, 0, source.length, p, 320)
            .setTextDirection(TextDirectionHeuristics.FIRSTSTRONG_LTR).setIncludePad(true).setUseLineSpacingFromFallbacks(true)
            .setBreakStrategy(Layout.BREAK_STRATEGY_SIMPLE).setHyphenationFrequency(Layout.HYPHENATION_FREQUENCY_NONE).build()
        val flow = nativeSpannedColumnFlow(source, p, width = 320, count = 1)
        val native = requireNotNull(flow.nativeSource)
        assertTrue("Actual rich source must use the calibrated whole-context backend: ${native.contextFailure}", native.usesWholeContext)
        assertSame(source, native.source)
        assertEquals(0, attachedDraws)
        val owner = TWNativeParagraphColumnView(RuntimeEnvironment.getApplication(), flow)
        size(owner)
        val physical = requireNotNull(flow.physicalBounds)
        val expected = pixels { canvas -> canvas.translate(-physical.left, -physical.top); reference.draw(canvas) }
        assertEquals(1, attachedDraws)
        attachedDraws = 0
        val actual = pixels(owner::draw)
        assertEquals("Original native attachment draw owner runs once", 1, attachedDraws)
        if (!expected.contentEquals(actual)) {
            fun inkSummary(pixels: IntArray, includes: (Int) -> Boolean): String {
                val indices = pixels.indices.filter { includes(pixels[it]) }
                if (indices.isEmpty()) return "none"
                val columns = indices.map { it % 640 }
                val rows = indices.map { it / 640 }
                return "${indices.size} at x=${columns.min()}..${columns.max()}, y=${rows.min()}..${rows.max()}"
            }
            val blue: (Int) -> Boolean = { Color.blue(it) > Color.red(it) && Color.red(it) == Color.green(it) }
            val attachmentInk: (Int) -> Boolean = { it == Color.RED }
            println("RICH_RASTER physical=$physical differing=${expected.indices.count { expected[it] != actual[it] }}")
            for ((label, pixels) in listOf("expected" to expected, "actual" to actual)) {
                println("RICH_INK $label all=${inkSummary(pixels) { it != Color.WHITE }} " +
                    "blue=${inkSummary(pixels, blue)} attachment=${inkSummary(pixels, attachmentInk)}")
            }
            println("RICH_BASELINE expected=${reference.getLineBaseline(0)} actual=${native.nativeLayout.getLineBaseline(0)}")
            for (index in 0..source.length) {
                println("RICH_CARET $index native=${reference.getPrimaryHorizontal(index)}/${reference.getSecondaryHorizontal(index)} " +
                    "whole=${native.horizontal(index)}/${native.horizontal(index, primary = false)}")
            }
        }
        assertArrayEquals("Ordinary native rich/bidi/emoji baseline must be exact", expected, actual)
        for (offset in 0..source.length) {
            assertEquals("Primary native caret at $offset", reference.getPrimaryHorizontal(offset), native.horizontal(offset), 0f)
            assertEquals("Secondary native caret at $offset", reference.getSecondaryHorizontal(offset), native.horizontal(offset, primary = false), 0f)
        }
        val linkBounds = flow.characterBounds(link)
        assertTrue(owner.activateLink(Offset(linkBounds.center.x, linkBounds.center.y)))
        assertSame(owner, openedBy)
        val copy = paragraphColumnClipboard(flow, TextRange(link, link + 4)) as Spanned
        assertEquals("link", copy.toString())
        assertEquals(url.url, copy.getSpans(0, copy.length, URLSpan::class.java).single().url)
        assertSame(url, source.getSpans(link, link + 4, URLSpan::class.java).single())
        assertSame(attachment, source.getSpans(objectOffset, objectOffset + 1, ReplacementSpan::class.java).single())
        assertSame(rich, source.getSpans(link, link + 4, RelativeSizeSpan::class.java).single())
        val family = source.indexOf("👨")
        val familyBounds = flow.characterBounds(family)
        assertTrue(familyBounds.width > 0)
        for (offset in family until family + "👨‍👩‍👧‍👦".length) assertEquals(familyBounds, flow.characterBounds(offset))
    }
    @Test fun publicNativeSourceFactoryKeepsOneOwnerAndOriginalSelectionWhenWidthChanges() {
        val source = SpannableStringBuilder("العربيةالعربية")
        val p = paint()
        val width = mutableStateOf(40.dp)
        compose.setContent { TW.Columns(source, p, Modifier.width(width.value), count = 1, columnGap = 0.dp) }
        fun find(view: View): TWNativeParagraphColumnView? {
            if (view is TWNativeParagraphColumnView) return view
            if (view is ViewGroup) for (index in 0 until view.childCount) find(view.getChildAt(index))?.let { return it }
            return null
        }
        val original = compose.runOnIdle { requireNotNull(find(compose.activity.window.decorView)) }
        compose.runOnIdle {
            assertSame(source, original.flow.nativeSource?.source)
            assertTrue(original.flow.nativeSource?.usesWholeContext == true)
            original.selection = TextRange(2, 4)
            width.value = 64.dp
        }
        compose.runOnIdle {
            assertSame(original, find(compose.activity.window.decorView))
            assertSame(source, original.flow.nativeSource?.source)
            assertEquals(TextRange(2, 4), original.selection)
            assertEquals("العربيةالعربية", original.createAccessibilityNodeInfo().text.toString())
        }
    }

}
