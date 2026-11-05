package dev.tailwind.nativeui

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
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
@Config(sdk = [37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphColumnKeyboardTest {
    @Test fun keyboardAndTapFollowActualNativeReadonlySelectionPolicy() {
        val controller = Robolectric.buildActivity(Activity::class.java).setup().visible().windowFocusChanged(true)
        val activity = controller.get()
        androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().setInTouchMode(true)
        val source = "alpha bravo charlie delta echo"
        val flow = paragraphColumnFlow(TextMeasurer(createFontFamilyResolver(activity), Density(1f), LayoutDirection.Ltr),
            AnnotatedString(source), TextStyle(fontSize = 20.sp), 380, count = 2, gap = 10)
        val view = TWNativeParagraphColumnView(activity, flow)
        activity.setContentView(view)
        view.measure(View.MeasureSpec.makeMeasureSpec(380, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(flow.run.height, View.MeasureSpec.EXACTLY))
        view.layout(0, 0, 380, flow.run.height)
        fun gesture(offset: Int, long: Boolean) {
            val point = flow.layout.getBoundingBox(offset).center + flow.lineForOffset(offset).translation
            val down = android.os.SystemClock.uptimeMillis()
            view.dispatchTouchEvent(MotionEvent.obtain(down, down, MotionEvent.ACTION_DOWN, point.x, point.y, 0).apply { this.source = android.view.InputDevice.SOURCE_TOUCHSCREEN })
            shadowOf(android.os.Looper.getMainLooper()).idleFor(Duration.ofMillis(if (long) 800 else 20))
            view.dispatchTouchEvent(MotionEvent.obtain(down, android.os.SystemClock.uptimeMillis(), MotionEvent.ACTION_UP, point.x, point.y, 0).apply { this.source = android.view.InputDevice.SOURCE_TOUCHSCREEN })
            shadowOf(android.os.Looper.getMainLooper()).idleFor(Duration.ofMillis(100))
        }
        fun shortcut(code: Int) = view.dispatchKeyShortcutEvent(KeyEvent(0, 0, KeyEvent.ACTION_DOWN, code, 0, KeyEvent.META_CTRL_ON))
        fun clipboard() = (activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).primaryClip!!.getItemAt(0).text.toString()
        try {
            gesture(8, true)
            assertTrue(view.hasFocus())
            assertNotNull("actual floating mode", view.mode)
            assertEquals(TextRange(6, 11), view.selection)
            gesture(17, false)
            assertNull(view.mode)
            assertTrue(view.selection.collapsed)
            assertEquals(view.sourceOffset(flow.layout.getBoundingBox(17).center + flow.lineForOffset(17).translation), view.selection.end)
            androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
            assertTrue(shortcut(KeyEvent.KEYCODE_A))
            assertEquals(TextRange(0, source.length), view.selection)
            assertTrue(shortcut(KeyEvent.KEYCODE_C))
            assertEquals(source, clipboard())
            gesture(8, true)
            assertNotNull(view.mode)
            assertTrue(shortcut(KeyEvent.KEYCODE_C))
            assertNull(view.mode)
            assertTrue(view.selection.collapsed)
            assertEquals(11, view.selection.end)
            assertEquals("bravo", clipboard())
        } finally { controller.pause().stop().destroy() }
    }
}
