package dev.tailwind.nativeui

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.os.Looper
import android.view.MotionEvent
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

class ParagraphCallbackActivity : Activity() {
    var callback: android.view.ActionMode.Callback? = null
    override fun onWindowStartingActionMode(value: android.view.ActionMode.Callback, type: Int): android.view.ActionMode? {
        callback = value
        return super.onWindowStartingActionMode(value, type)
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphColumnInteractionTest {
    @Test @Config(sdk = [37]) fun ownedGestureSelectionDragsAndCopiesExactSourceThroughFrameworkMenu() {
        val controller = Robolectric.buildActivity(ParagraphCallbackActivity::class.java).setup().visible()
        val activity = controller.get()
        val source = androidx.compose.ui.text.AnnotatedString("alpha bravo charlie delta echo foxtrot golf hotel india juliet ".repeat(8))
        val measurer = androidx.compose.ui.text.TextMeasurer(androidx.compose.ui.text.font.createFontFamilyResolver(activity), androidx.compose.ui.unit.Density(1f), androidx.compose.ui.unit.LayoutDirection.Ltr)
        val flow = paragraphColumnFlow(measurer, source, androidx.compose.ui.text.TextStyle(fontSize = androidx.compose.ui.unit.TextUnit(20f, androidx.compose.ui.unit.TextUnitType.Sp)), 380, count = 3, gap = 10)
        val surface = ParagraphColumnSurface(activity, flow)
        activity.setContentView(surface)
        surface.layout(0, 0, 380, flow.run.height)
        fun point(offset: Int): androidx.compose.ui.geometry.Offset {
            val line = flow.lineForOffset(offset)
            return flow.layout.getBoundingBox(offset).center + line.translation
        }
        fun event(action: Int, offset: Int, down: Long) {
            val position = point(offset)
            surface.dispatchTouchEvent(MotionEvent.obtain(down, android.os.SystemClock.uptimeMillis(), action, position.x, position.y, 0))
        }
        for (target in listOf(22, flow.lines.first { it.column == 1 }.start + 7, 2)) {
            val down = android.os.SystemClock.uptimeMillis()
            event(MotionEvent.ACTION_DOWN, 8, down)
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(800))
            assertEquals("bravo", source.text.substring(surface.selection.min, surface.selection.max))
            assertNotNull("actual floating action mode", surface.mode)
            assertEquals(2, surface.handlePopups.size)
            assertTrue(surface.handlePopups.all { it.isShowing })
            surface.handlePopups.forEach { popup ->
                val handle = popup.contentView
                handle.measure(android.view.View.MeasureSpec.makeMeasureSpec(popup.width, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(popup.height, android.view.View.MeasureSpec.EXACTLY))
                handle.layout(0, 0, popup.width, popup.height)
                val pixels = android.graphics.Bitmap.createBitmap(popup.width, popup.height, android.graphics.Bitmap.Config.ARGB_8888)
                handle.draw(android.graphics.Canvas(pixels))
                assertTrue((0 until pixels.height).any { y -> (0 until pixels.width).any { x -> pixels.getPixel(x, y) ushr 24 != 0 } })
                pixels.recycle()
            }
            event(MotionEvent.ACTION_MOVE, target, down)
            assertNotNull(surface.magnifier)
            assertTrue(surface.magnifier!!.width > 0)
            val hit = surface.sourceOffset(point(target))
            val targetWord = flow.layout.getWordBoundary(hit)
            val expected = if (hit < 6) source.text.substring(targetWord.start, 11) else source.text.substring(6, targetWord.end)
            if (target == 22) assertEquals(androidx.compose.ui.text.TextRange(6, 25), surface.selection)
            if (target == 2) assertEquals(androidx.compose.ui.text.TextRange(11, 0), surface.selection)
            assertEquals(expected, source.text.substring(surface.selection.min, surface.selection.max))
            surface.mode!!.invalidateContentRect()
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(100))
            val observedCallback = activity.callback as android.view.ActionMode.Callback2
            val actualContentRect = android.graphics.Rect()
            observedCallback.onGetContentRect(surface.mode!!, surface, actualContentRect)
            val bounds = flow.selection(surface.selection.start, surface.selection.end).map { it.second.getBounds() }
            assertEquals(kotlin.math.floor(bounds.minOf { it.left }).toInt(), actualContentRect.left)
            assertEquals(kotlin.math.ceil(bounds.maxOf { it.bottom }).toInt(), actualContentRect.bottom)
            val beforeCopyMode = surface.mode
            val beforeCopySelection = surface.selection
            assertTrue(surface.mode!!.menu.performIdentifierAction(android.R.id.copy, 0))
            assertSame(beforeCopyMode, surface.mode)
            assertEquals(beforeCopySelection, surface.selection)
            val clipboard = activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            assertEquals(expected, clipboard.primaryClip!!.getItemAt(0).text.toString())
            val handle = surface.handlePopups.first().contentView
            val owner = IntArray(2); surface.getLocationOnScreen(owner)
            val handleTarget = point(3)
            handle.dispatchTouchEvent(MotionEvent.obtain(down, android.os.SystemClock.uptimeMillis(), MotionEvent.ACTION_MOVE,
                owner[0] + handleTarget.x, owner[1] + handleTarget.y, 0))
            assertEquals(surface.sourceOffset(handleTarget), surface.selection.start)
            assertTrue(surface.handlePopups.all { it.isShowing })
            event(MotionEvent.ACTION_UP, target, down)
            surface.mode?.finish()
        }
        controller.pause().stop().destroy()
    }
    @Test fun nativeReadOnlyTextViewLongPressAndCopyBaseline() {
        // SDK31 native drag enters a Magnifier path whose SurfaceInfo is absent in Robolectric.
        val targets = if (android.os.Build.VERSION.SDK_INT >= 37) listOf<Int?>(null, 22, 2) else listOf(null)
        for (target in targets) {
            val controller = Robolectric.buildActivity(Activity::class.java).setup().visible()
            val activity = controller.get()
            val native = TextView(activity).apply {
                text = "alpha bravo charlie delta echo foxtrot"
                textSize = 20f
                setTextIsSelectable(true)
            }
            var destroyedMode = false
            native.customSelectionActionModeCallback = object : android.view.ActionMode.Callback {
                override fun onCreateActionMode(mode: android.view.ActionMode, menu: android.view.Menu) = true
                override fun onPrepareActionMode(mode: android.view.ActionMode, menu: android.view.Menu) = false
                override fun onActionItemClicked(mode: android.view.ActionMode, item: android.view.MenuItem) = false
                override fun onDestroyActionMode(mode: android.view.ActionMode) { destroyedMode = true }
            }
            activity.setContentView(native)
            native.measure(android.view.View.MeasureSpec.makeMeasureSpec(400, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(250, android.view.View.MeasureSpec.EXACTLY))
            native.layout(0, 0, 400, 250)
            fun point(offset: Int): Pair<Float, Float> {
                val line = native.layout.getLineForOffset(offset)
                return native.layout.getPrimaryHorizontal(offset) + native.totalPaddingLeft to
                    (native.layout.getLineTop(line) + native.layout.getLineBottom(line)) / 2f + native.totalPaddingTop
            }
            val (x, y) = point(8)
            val time = android.os.SystemClock.uptimeMillis()
            native.dispatchTouchEvent(MotionEvent.obtain(time, time, MotionEvent.ACTION_DOWN, x, y, 0))
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(800))
            assertEquals("bravo", native.text.subSequence(native.selectionStart, native.selectionEnd).toString())
            if (target != null) {
                val (targetX, targetY) = point(target)
                native.dispatchTouchEvent(MotionEvent.obtain(time, android.os.SystemClock.uptimeMillis(), MotionEvent.ACTION_MOVE, targetX, targetY, 0))
                shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(100))
            }
            assertTrue(native.selectionEnd != native.selectionStart)
            val selected = native.text.subSequence(minOf(native.selectionStart, native.selectionEnd), maxOf(native.selectionStart, native.selectionEnd)).toString()
            println("native readonly fresh body drag target=$target selection=${native.selectionStart}:${native.selectionEnd} text=$selected")
            val beforeCopyStart = native.selectionStart
            val beforeCopyEnd = native.selectionEnd
            assertTrue(native.onTextContextMenuItem(android.R.id.copy))
            assertFalse(destroyedMode)
            assertEquals(beforeCopyStart, native.selectionStart)
            assertEquals(beforeCopyEnd, native.selectionEnd)
            val clipboard = activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            assertEquals(selected, clipboard.primaryClip!!.getItemAt(0).text.toString())
            println("native after copy target=$target selection=${native.selectionStart}:${native.selectionEnd} destroyedMode=$destroyedMode")
            native.dispatchTouchEvent(MotionEvent.obtain(time, android.os.SystemClock.uptimeMillis(), MotionEvent.ACTION_UP, x, y, 0))
            controller.pause().stop().destroy()
        }
    }
}
