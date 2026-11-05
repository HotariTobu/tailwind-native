package dev.tailwind.nativeui

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.MotionEvent
import android.widget.TextView
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.createFontFamilyResolver
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.sp
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.Duration

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphColumnLifecycleTest {
    @Test fun actualEmptyAndWhitespaceLongPressMatchesNativeMenuAvailability() {
        fun nativeMenu(source: String): Boolean {
            val controller = Robolectric.buildActivity(Activity::class.java).setup().visible().windowFocusChanged(true)
            val activity = controller.get()
            androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().setInTouchMode(true)
            org.robolectric.shadows.ShadowPausedAsyncTask.overrideExecutor(java.util.concurrent.Executor { it.run() })
            var created = false
            val native = TextView(activity).apply { text = source; textSize = 18f; setTextIsSelectable(true); setTextClassifier(android.view.textclassifier.TextClassifier.NO_OP) }
            native.customSelectionActionModeCallback = object : android.view.ActionMode.Callback {
                override fun onCreateActionMode(mode: android.view.ActionMode, menu: android.view.Menu): Boolean { created = true; return true }
                override fun onPrepareActionMode(mode: android.view.ActionMode, menu: android.view.Menu) = false
                override fun onActionItemClicked(mode: android.view.ActionMode, item: android.view.MenuItem) = false
                override fun onDestroyActionMode(mode: android.view.ActionMode) {}
            }
            activity.setContentView(native)
            native.measure(android.view.View.MeasureSpec.makeMeasureSpec(380, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(100, android.view.View.MeasureSpec.EXACTLY))
            native.layout(0, 0, 380, 100)
            native.requestFocus()
            val down = android.os.SystemClock.uptimeMillis()
            native.dispatchTouchEvent(MotionEvent.obtain(down, down, MotionEvent.ACTION_DOWN, native.totalPaddingLeft + 1f, native.totalPaddingTop + native.lineHeight / 2f, 0).apply { this.source = android.view.InputDevice.SOURCE_TOUCHSCREEN })
            shadowOf(android.os.Looper.getMainLooper()).idleFor(Duration.ofMillis(800))
            native.dispatchTouchEvent(MotionEvent.obtain(down, android.os.SystemClock.uptimeMillis(), MotionEvent.ACTION_UP, native.totalPaddingLeft + 1f, native.totalPaddingTop + native.lineHeight / 2f, 0).apply { this.source = android.view.InputDevice.SOURCE_TOUCHSCREEN })
            shadowOf(android.os.Looper.getMainLooper()).idleFor(Duration.ofMillis(100))
            println("native blank length=${source.length} menu=$created selection=${native.selectionStart}:${native.selectionEnd}")
            controller.pause().stop().destroy()
            return created
        }
        assertTrue("native word-positive mode in this same fixture", nativeMenu("alpha bravo"))
        val baselines = listOf("", "   ").associateWith { nativeMenu(it) }
        for ((source, expected) in baselines) {
            val controller = Robolectric.buildActivity(Activity::class.java).setup().visible()
            val activity = controller.get()
            val measurer = TextMeasurer(createFontFamilyResolver(activity), Density(1f), LayoutDirection.Ltr)
            val flow = paragraphColumnFlow(measurer, AnnotatedString(source), TextStyle(fontSize = 18.sp), 380, count = 3)
            val view = TWNativeParagraphColumnView(activity, flow)
            activity.setContentView(view); view.layout(0, 0, 380, flow.run.height)
            val down = android.os.SystemClock.uptimeMillis()
            view.dispatchTouchEvent(MotionEvent.obtain(down, down, MotionEvent.ACTION_DOWN, 1f, flow.run.height / 2f, 0).apply { this.source = android.view.InputDevice.SOURCE_TOUCHSCREEN })
            shadowOf(android.os.Looper.getMainLooper()).idleFor(Duration.ofMillis(800))
            assertEquals("blank source length=${source.length}", expected, view.mode != null)
            controller.pause().stop().destroy()
        }
    }
    @Test fun bidiHandleEdgesUseTheNativePrimaryOrSecondaryCaretForEachSelectedSide() {
        val controller = Robolectric.buildActivity(Activity::class.java).setup().visible()
        val activity = controller.get()
        val text = "alpha אבגדה bravo العربية charlie אבג delta"
        val native = TextView(activity).apply {
            this.text = text; typeface = android.graphics.Typeface.DEFAULT
            setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX, 20f)
            includeFontPadding = false; setPadding(0, 0, 0, 0)
            breakStrategy = android.text.Layout.BREAK_STRATEGY_SIMPLE
            hyphenationFrequency = android.text.Layout.HYPHENATION_FREQUENCY_NONE
        }
        activity.setContentView(native)
        native.measure(android.view.View.MeasureSpec.makeMeasureSpec(120, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(500, android.view.View.MeasureSpec.EXACTLY))
        native.layout(0, 0, 120, 500)
        val flow = paragraphColumnFlow(TextMeasurer(createFontFamilyResolver(activity), Density(1f), LayoutDirection.Ltr), AnnotatedString(text), TextStyle(fontSize = 20.sp), 380, count = 3, gap = 10)
        val view = TWNativeParagraphColumnView(activity, flow)
        for (offset in 0..text.length) for (start in listOf(true, false)) {
            val nativeLine = native.layout.getLineForOffset(offset)
            val rtl = native.layout.isRtlCharAt((if (start) offset else offset - 1).coerceIn(0, text.lastIndex))
            val paragraphRtl = native.layout.getParagraphDirection(nativeLine) < 0
            val expected = if (rtl == paragraphRtl) native.layout.getPrimaryHorizontal(offset) else native.layout.getSecondaryHorizontal(offset)
            assertEquals(expected, view.handleAnchor(offset, start).x - flow.lineForOffset(offset).translation.x, 0.01f)
        }
        controller.pause().stop().destroy()
    }
    @Test fun emptySourceAndSelectionAreSafeAndHighlightMatchesActualNativeTheme() {
        val controller = Robolectric.buildActivity(Activity::class.java).setup().visible()
        val activity = controller.get()
        val measurer = TextMeasurer(createFontFamilyResolver(activity), Density(1f), LayoutDirection.Ltr)
        val flow = paragraphColumnFlow(measurer, AnnotatedString(""), TextStyle(fontSize = 18.sp), 380, count = 3)
        val view = TWNativeParagraphColumnView(activity, flow)
        activity.setContentView(view)
        view.layout(0, 0, 380, flow.run.height)
        assertEquals(0, view.sourceOffset(Offset(200f, 80f)))
        view.selection = TextRange.Zero
        view.selectionContentRect()
        assertEquals(TextView(activity).highlightColor, view.selectionHighlightColor)
        val bitmap = Bitmap.createBitmap(380, flow.run.height.coerceAtLeast(1), Bitmap.Config.ARGB_8888)
        view.draw(Canvas(bitmap)); bitmap.recycle()
        controller.pause().stop().destroy()
    }
    @Test fun existingPopupDrawableChangesOnNativeBidiRunReflowAndIsDismissedOnSourceClear() {
        val controller = Robolectric.buildActivity(Activity::class.java).setup().visible()
        val activity = controller.get()
        val measurer = TextMeasurer(createFontFamilyResolver(activity), Density(1f), LayoutDirection.Ltr)
        fun flow(text: String) = paragraphColumnFlow(measurer, AnnotatedString(text), TextStyle(fontSize = 20.sp), 380, count = 2, gap = 10)
        val view = TWNativeParagraphColumnView(activity, flow("alpha bravo charlie delta"))
        activity.setContentView(view); view.layout(0, 0, 380, view.flow.run.height)
        val point = view.flow.layout.getBoundingBox(8).center
        val down = android.os.SystemClock.uptimeMillis()
        view.dispatchTouchEvent(MotionEvent.obtain(down, down, MotionEvent.ACTION_DOWN, point.x, point.y, 0).apply { this.source = android.view.InputDevice.SOURCE_TOUCHSCREEN })
        shadowOf(android.os.Looper.getMainLooper()).idleFor(Duration.ofMillis(800))
        val popup = view.handlePopups.first()
        fun fingerprint(drawable: android.graphics.drawable.Drawable): List<Int> {
            val bitmap = Bitmap.createBitmap(drawable.intrinsicWidth, drawable.intrinsicHeight, Bitmap.Config.ARGB_8888)
            drawable.setBounds(0, 0, bitmap.width, bitmap.height); drawable.draw(Canvas(bitmap))
            val pixels = IntArray(bitmap.width * bitmap.height); bitmap.getPixels(pixels, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
            bitmap.recycle(); return pixels.toList()
        }
        val attrs = activity.obtainStyledAttributes(intArrayOf(android.R.attr.textSelectHandleLeft, android.R.attr.textSelectHandleRight))
        assertEquals(fingerprint(attrs.getDrawable(0)!!), fingerprint(popup.contentView.background))
        view.updateFlow(flow("אבגדה אבגדה אבגדה אבגדה"))
        assertFalse(popup.isShowing)
        val rtlPoint = view.flow.layout.getBoundingBox(8).center
        val nextDown = android.os.SystemClock.uptimeMillis()
        view.dispatchTouchEvent(MotionEvent.obtain(nextDown, nextDown, MotionEvent.ACTION_DOWN, rtlPoint.x, rtlPoint.y, 0).apply { this.source = android.view.InputDevice.SOURCE_TOUCHSCREEN })
        shadowOf(android.os.Looper.getMainLooper()).idleFor(Duration.ofMillis(800))
        assertSame(popup, view.handlePopups.first())
        assertEquals(fingerprint(attrs.getDrawable(1)!!), fingerprint(popup.contentView.background))
        attrs.recycle()
        assertTrue(popup.isShowing)
        view.updateFlow(flow("")); view.selectionContentRect()
        assertTrue(view.handlePopups.none { it.isShowing })
        val cleared = android.view.accessibility.AccessibilityNodeInfo.obtain().also { view.onInitializeAccessibilityNodeInfo(it) }
        assertEquals(-1, cleared.textSelectionStart)
        assertEquals(-1, cleared.textSelectionEnd)
        controller.pause().stop().destroy()
    }
}
