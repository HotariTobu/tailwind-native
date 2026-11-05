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
        val newline = source.indexOf('\n', unbounded.getLineStart(2))
        val nativeEnd = if (newline >= 0) newline + 1 else source.length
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
    @Test fun leadingFlowHelperTracksNativeTextWidthAndFontAndPreservesOriginalInput() {
        val controller = org.robolectric.Robolectric.buildActivity(android.app.Activity::class.java).setup().visible()
        val activity = controller.get()
        val root = android.widget.FrameLayout(activity)
        val editor = EditText(activity).apply {
            setPadding(0, 0, 0, 0); textSize = 20f
            setText("Native 漢字 flowing source. ".repeat(4) + "\n" + "Following paragraph native source. ".repeat(4))
        }
        root.addView(editor, android.widget.FrameLayout.LayoutParams(android.view.ViewGroup.LayoutParams.MATCH_PARENT,
            android.view.ViewGroup.LayoutParams.WRAP_CONTENT))
        activity.setContentView(root)
        var width = 240
        fun settle() {
            repeat(8) {
                root.measure(View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
                    View.MeasureSpec.makeMeasureSpec(1000, View.MeasureSpec.EXACTLY))
                root.layout(0, 0, width, 1000)
                val canceled = editor.viewTreeObserver.dispatchOnPreDraw()
                if (!canceled && !root.isLayoutRequested) return
            }
            throw AssertionError("Original native layout must converge before drawing")
        }
        settle()
        assertTrue(editor.isAttachedToWindow)
        assertTrue(editor.requestFocus())
        val input = editor.onCreateInputConnection(android.view.inputmethod.EditorInfo())!!
        editor.setSelection(7, 9)
        input.setComposingText("入力", 1)
        val source = editor.editableText
        val foreign = android.text.style.StyleSpan(android.graphics.Typeface.BOLD)
        source.setSpan(foreign, 2, 5, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        val raw = source.toString()
        val selected = editor.selectionStart to editor.selectionEnd
        val composing = android.view.inputmethod.BaseInputConnection.getComposingSpanStart(source) to
            android.view.inputmethod.BaseInputConnection.getComposingSpanEnd(source)
        assertTrue(composing.first >= 0 && composing.second > composing.first)
        fun unchanged() {
            assertSame(source, editor.editableText)
            assertEquals(raw, source.toString())
            assertEquals(selected, editor.selectionStart to editor.selectionEnd)
            assertEquals(composing, android.view.inputmethod.BaseInputConnection.getComposingSpanStart(source) to
                android.view.inputmethod.BaseInputConnection.getComposingSpanEnd(source))
            assertSame(foreign, source.getSpans(0, source.length, android.text.style.StyleSpan::class.java).single())
        }
        fun wrapped() {
            val native = editor.layout
            for (line in 0 until native.lineCount) {
                assertEquals(if (line < 3) 70f else 0f,
                    native.getPrimaryHorizontal(native.getLineStart(line)), 0.01f)
            }
            unchanged()
        }
        try {
            editor.flowAroundLeading(70, 3); settle(); wrapped()
            editor.flowAroundLeading(70, 3); settle(); wrapped()
            width = 320; settle(); wrapped()
            editor.textSize = 26f; settle(); wrapped()
            editor.flowAroundLeading(active = false); settle(); unchanged()
            assertTrue((0 until editor.layout.lineCount).all {
                kotlin.math.abs(editor.layout.getPrimaryHorizontal(editor.layout.getLineStart(it))) < 0.01f
            })
            editor.flowAroundLeading(70, 3); settle(); wrapped()
            input.finishComposingText()
            val expectedCommit = source.toString().replaceRange(editor.selectionStart, editor.selectionEnd, "確")
            input.commitText("確", 1); settle()
            assertEquals(expectedCommit, source.toString())
            assertEquals(-1, android.view.inputmethod.BaseInputConnection.getComposingSpanStart(source))
            assertSame(source, editor.editableText)
            // App-owned source replacement must not leave our span in the old buffer.
            editor.setText("Short\n" + "Replacement 漢字 paragraph. ".repeat(5) + "\nFollowing paragraph."); settle()
            assertTrue(source.getSpans(0, source.length, LeadingMarginSpan::class.java).isEmpty())
            val current = editor.editableText
            assertTrue(current.getSpans(0, current.length, LeadingMarginSpan::class.java).size == 1)
            for (line in 0 until editor.layout.lineCount) {
                assertEquals(if (line < 3) 70f else 0f,
                    editor.layout.getPrimaryHorizontal(editor.layout.getLineStart(line)), 0.01f)
            }
            val own = current.getSpans(0, current.length, LeadingMarginSpan::class.java).single()
            assertTrue(current.getSpanEnd(own) == current.length || current[current.getSpanEnd(own) - 1] == '\n')
            root.removeView(editor); root.addView(editor); settle()
            assertTrue(current.getSpans(0, current.length, LeadingMarginSpan::class.java).size == 1)
            editor.flowAroundLeading(active = false); settle()
            assertTrue(current.getSpans(0, current.length, LeadingMarginSpan::class.java).isEmpty())
            assertSame(foreign, source.getSpans(0, source.length, android.text.style.StyleSpan::class.java).single())
        } finally { editor.flowAroundLeading(active = false); controller.pause().stop().destroy() }
    }

    @Test fun leadingFlowUsesTheSameForeignIndentContractAsNativeParagraphSpan() {
        val controller = org.robolectric.Robolectric.buildActivity(android.app.Activity::class.java).setup().visible()
        val activity = controller.get()
        val root = android.widget.FrameLayout(activity)
        val text = "Native 漢字 flowing source. ".repeat(4) + "\n" + "Following native paragraph. ".repeat(4)
        fun field(): EditText = EditText(activity).apply {
            setPadding(0, 0, 0, 0); textSize = 20f; setText(text)
            root.addView(this, android.widget.FrameLayout.LayoutParams(240, android.view.ViewGroup.LayoutParams.WRAP_CONTENT))
        }
        val actual = field()
        val reference = field()
        val foreign = LeadingMarginSpan.Standard(12, 4)
        actual.editableText.setSpan(foreign, 0, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        reference.editableText.setSpan(LeadingMarginSpan.Standard(12, 4), 0, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        val paragraphEnd = text.indexOf('\n') + 1
        reference.editableText.setSpan(Region(70, 3), 0, paragraphEnd, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        activity.setContentView(root)
        fun settle() {
            repeat(8) {
                root.measure(View.MeasureSpec.makeMeasureSpec(240, View.MeasureSpec.EXACTLY),
                    View.MeasureSpec.makeMeasureSpec(1000, View.MeasureSpec.EXACTLY))
                root.layout(0, 0, 240, 1000)
                if (!actual.viewTreeObserver.dispatchOnPreDraw() && !root.isLayoutRequested) return
            }
            throw AssertionError("Native paragraph layout must converge before drawing")
        }
        try {
            actual.flowAroundLeading(70, 3); settle()
            assertEquals(reference.layout.lineCount, actual.layout.lineCount)
            for (line in 0 until reference.layout.lineCount) {
                assertEquals(reference.layout.getLineStart(line), actual.layout.getLineStart(line))
                assertEquals(reference.layout.getPrimaryHorizontal(reference.layout.getLineStart(line)),
                    actual.layout.getPrimaryHorizontal(actual.layout.getLineStart(line)), 0.01f)
            }
            // This is the native shared-first-line-count contract, not an assertion
            // that an authored first-line indent stays independently unchanged.
            assertEquals(82f, actual.layout.getPrimaryHorizontal(actual.layout.getLineStart(1)), 0.01f)
            assertEquals(0, actual.editableText.getSpanStart(foreign))
            assertEquals(text.length, actual.editableText.getSpanEnd(foreign))
            actual.flowAroundLeading(active = false); settle()
            assertEquals(4f, actual.layout.getPrimaryHorizontal(actual.layout.getLineStart(1)), 0.01f)
            assertEquals(0, actual.editableText.getSpanStart(foreign))
            assertEquals(text.length, actual.editableText.getSpanEnd(foreign))
        } finally { actual.flowAroundLeading(active = false); controller.pause().stop().destroy() }
    }

}
