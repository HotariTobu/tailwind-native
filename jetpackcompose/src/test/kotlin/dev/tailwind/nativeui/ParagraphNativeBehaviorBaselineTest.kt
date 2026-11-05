package dev.tailwind.nativeui

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.os.Bundle
import android.os.Looper
import android.text.Selection
import android.text.Spannable
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.StyleSpan
import android.text.style.URLSpan
import android.text.method.LinkMovementMethod
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.TextView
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
@Config(sdk = [37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphNativeBehaviorBaselineTest {
    private fun <T> native(text: CharSequence, block: (Activity, TextView) -> T): T {
        val controller = Robolectric.buildActivity(Activity::class.java).setup().visible().windowFocusChanged(true)
        val activity = controller.get()
        androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().setInTouchMode(true)
        org.robolectric.shadows.ShadowPausedAsyncTask.overrideExecutor(java.util.concurrent.Executor { it.run() })
        shadowOf(activity.getSystemService(Context.ACCESSIBILITY_SERVICE) as android.view.accessibility.AccessibilityManager).setEnabled(true)
        val view = TextView(activity).apply {
            this.text = text; setTextIsSelectable(true)
            setTextClassifier(android.view.textclassifier.TextClassifier.NO_OP)
            setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX, 20f)
            setPadding(8, 6, 8, 10); includeFontPadding = false
        }
        activity.setContentView(view)
        view.measure(View.MeasureSpec.makeMeasureSpec(220, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(100, View.MeasureSpec.EXACTLY))
        view.layout(0, 0, 220, 100); view.requestFocus()
        return try { block(activity, view) } finally { controller.pause().stop().destroy() }
    }
    private fun gesture(view: TextView, offset: Int, long: Boolean) {
        val line = view.layout.getLineForOffset(offset)
        val x = view.layout.getPrimaryHorizontal(offset) + view.totalPaddingLeft
        val y = (view.layout.getLineTop(line) + view.layout.getLineBottom(line)) / 2f + view.totalPaddingTop
        val down = android.os.SystemClock.uptimeMillis()
        view.dispatchTouchEvent(MotionEvent.obtain(down, down, MotionEvent.ACTION_DOWN, x, y, 0).apply { source = android.view.InputDevice.SOURCE_TOUCHSCREEN })
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(if (long) 800 else 20))
        view.dispatchTouchEvent(MotionEvent.obtain(down, android.os.SystemClock.uptimeMillis(), MotionEvent.ACTION_UP, x, y, 0).apply { source = android.view.InputDevice.SOURCE_TOUCHSCREEN })
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(100))
    }
    @Test fun ctrlAAndCtrlCCopyTheActualRichNativeSource() {
        val source = SpannableString("alpha bravo link charlie").apply {
            setSpan(StyleSpan(android.graphics.Typeface.BOLD), 6, 11, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            setSpan(ForegroundColorSpan(android.graphics.Color.RED), 6, 11, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            setSpan(URLSpan("https://example.invalid/link"), 12, 16, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        native(source) { activity, view ->
            androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
            view.requestFocus()
            fun shortcut(code: Int) = view.dispatchKeyShortcutEvent(KeyEvent(0, 0, KeyEvent.ACTION_DOWN, code, 0, KeyEvent.META_CTRL_ON))
            assertTrue(shortcut(KeyEvent.KEYCODE_A))
            assertEquals(0, view.selectionStart); assertEquals(source.length, view.selectionEnd)
            assertTrue(shortcut(KeyEvent.KEYCODE_C))
            val copied = (activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).primaryClip!!.getItemAt(0).text
            assertEquals(source.toString(), copied.toString()); assertTrue(copied is Spanned)
            val styled = copied as Spanned
            assertEquals(1, styled.getSpans(0, styled.length, StyleSpan::class.java).size)
            assertEquals(1, styled.getSpans(0, styled.length, ForegroundColorSpan::class.java).size)
            assertEquals("https://example.invalid/link", styled.getSpans(0, styled.length, URLSpan::class.java).single().url)
        }
    }
    @Test fun singleTapAfterSelectionUsesActualNativeDeselectPolicy() {
        native("alpha bravo charlie delta") { _, view ->
            var created = false; var destroyed = false
            view.customSelectionActionModeCallback = object : android.view.ActionMode.Callback {
                override fun onCreateActionMode(mode: android.view.ActionMode, menu: android.view.Menu): Boolean { created = true; return true }
                override fun onPrepareActionMode(mode: android.view.ActionMode, menu: android.view.Menu) = false
                override fun onActionItemClicked(mode: android.view.ActionMode, item: android.view.MenuItem) = false
                override fun onDestroyActionMode(mode: android.view.ActionMode) { destroyed = true }
            }
            gesture(view, 8, true); assertTrue(created)
            val before = view.selectionStart to view.selectionEnd
            gesture(view, 17, false)
            println("native single tap before=$before after=${view.selectionStart}:${view.selectionEnd} destroyed=$destroyed")
            assertTrue(destroyed); assertEquals(view.selectionStart, view.selectionEnd)
        }
    }
    @Test fun urlSpanUsesPublicMovementMethodAndARecordedCallback() {
        var clicks = 0
        val source = SpannableString("alpha bravo link charlie").apply {
            setSpan(object : URLSpan("https://example.invalid/link") { override fun onClick(widget: View) { clicks++ } }, 12, 16, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        native(source) { _, view ->
            view.movementMethod = LinkMovementMethod.getInstance()
            gesture(view, 14, false); assertEquals(1, clicks)
        }
    }
    @Test fun nativeReadingGranularitiesAndRangesAreObservableWithoutPrivateHooks() {
        val source = "Alpha beta gamma delta\nSecond line office ffi\n\n日本語 אבגדה العربية\nFinal paragraph words. ".repeat(2)
        native(source) { _, view ->
            val node = AccessibilityNodeInfo.obtain().also { view.onInitializeAccessibilityNodeInfo(it) }
            println("native granularities=${node.movementGranularities} lines=${view.layout.lineCount} height=${view.height} padding=${view.totalPaddingTop}:${view.totalPaddingBottom}")
            for (granularity in listOf(AccessibilityNodeInfo.MOVEMENT_GRANULARITY_WORD, AccessibilityNodeInfo.MOVEMENT_GRANULARITY_LINE,
                AccessibilityNodeInfo.MOVEMENT_GRANULARITY_PARAGRAPH, AccessibilityNodeInfo.MOVEMENT_GRANULARITY_PAGE)) {
                assertTrue(node.movementGranularities and granularity != 0)
                Selection.setSelection(view.text as Spannable, 0)
                val ranges = mutableListOf<Pair<Int, Int>>()
                repeat(6) {
                    val args = Bundle().apply {
                        putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_MOVEMENT_GRANULARITY_INT, granularity)
                        putBoolean(AccessibilityNodeInfo.ACTION_ARGUMENT_EXTEND_SELECTION_BOOLEAN, true)
                    }
                    if (view.performAccessibilityAction(AccessibilityNodeInfo.ACTION_NEXT_AT_MOVEMENT_GRANULARITY, args)) ranges.add(view.selectionStart to view.selectionEnd)
                }
                println("native granularity=$granularity ranges=$ranges"); assertTrue(ranges.isNotEmpty())
            }
        }
    }
    @Test fun nativeLinkLongPressExposesActualMenuWithoutLaunchingExternalNavigation() {
        val source = SpannableString("alpha bravo link charlie").apply {
            setSpan(URLSpan("https://example.invalid/link"), 12, 16, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        native(source) { _, view ->
            var active: android.view.ActionMode? = null
            view.movementMethod = LinkMovementMethod.getInstance()
            view.customSelectionActionModeCallback = object : android.view.ActionMode.Callback {
                override fun onCreateActionMode(mode: android.view.ActionMode, menu: android.view.Menu): Boolean { active = mode; return true }
                override fun onPrepareActionMode(mode: android.view.ActionMode, menu: android.view.Menu) = false
                override fun onActionItemClicked(mode: android.view.ActionMode, item: android.view.MenuItem) = false
                override fun onDestroyActionMode(mode: android.view.ActionMode) {}
            }
            gesture(view, 14, true)
            val mode = active
            println("native URL longpress selection=${view.selectionStart}:${view.selectionEnd} menu=" + mode?.menu?.let { menu -> (0 until menu.size()).map { menu.getItem(it).itemId to menu.getItem(it).title.toString() } })
            assertNotNull("actual URL native selection mode", mode)
        }
    }

}
