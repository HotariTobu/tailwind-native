package dev.tailwind.nativeui

import android.app.Activity
import android.os.Looper
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.TextView
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.robolectric.shadows.ShadowWindowManagerImpl
import java.time.Duration

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphColumnHandleCrossingTest {
    @Test fun actualNativeHandleCrossingKeepsTheOtherEndpoint() = compare("alpha bravo charlie delta echo", 11, repeatWords = true)
    @Test fun combiningCharacterAnchorMatchesNativeCrossing() = compare("alpha café charlie delta echo", 11)
    @Test fun emojiClusterAnchorMatchesNativeCrossing() = compare("alpha 👩🏽‍💻 charlie delta echo", 13)
    @Test fun bidiAnchorMatchesNativeCrossing() = compare("alpha אבגדה charlie delta echo", 11)
    private fun compare(source: String, wordEnd: Int, repeatWords: Boolean = false) {
        val controller = Robolectric.buildActivity(Activity::class.java).setup().visible().windowFocusChanged(true)
        val activity = controller.get()
        androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().setInTouchMode(true)
        org.robolectric.shadows.ShadowPausedAsyncTask.overrideExecutor(java.util.concurrent.Executor { it.run() })
        val native = TextView(activity).apply { text = source; textSize = 20f; setTextIsSelectable(true); setTextClassifier(android.view.textclassifier.TextClassifier.NO_OP) }
        var createdMode = false
        var nativeMode: android.view.ActionMode? = null
        var destroyedMode = false
        native.customSelectionActionModeCallback = object : android.view.ActionMode.Callback {
            override fun onCreateActionMode(mode: android.view.ActionMode, menu: android.view.Menu): Boolean { createdMode = true; nativeMode = mode; return true }
            override fun onPrepareActionMode(mode: android.view.ActionMode, menu: android.view.Menu) = false
            override fun onActionItemClicked(mode: android.view.ActionMode, item: android.view.MenuItem) = false
            override fun onDestroyActionMode(mode: android.view.ActionMode) { destroyedMode = true }
        }
        activity.setContentView(native)
        native.requestFocus()
        native.measure(View.MeasureSpec.makeMeasureSpec(400, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(250, View.MeasureSpec.EXACTLY))
        native.layout(0, 0, 400, 250)
        val origin = IntArray(2); native.getLocationOnScreen(origin)
        fun point(offset: Int): Pair<Float, Float> {
            val line = native.layout.getLineForOffset(offset)
            return native.layout.getPrimaryHorizontal(offset) + native.totalPaddingLeft + origin[0] to
                (native.layout.getLineTop(line) + native.layout.getLineBottom(line)) / 2f + native.totalPaddingTop + origin[1]
        }
        val down = android.os.SystemClock.uptimeMillis()
        val pressPath = android.graphics.Path()
        native.layout.getSelectionPath(6, wordEnd, pressPath)
        val pressBounds = android.graphics.RectF(); pressPath.computeBounds(pressBounds, true)
        val x = pressBounds.left + pressBounds.width() * 0.35f + native.totalPaddingLeft + origin[0]
        val y = (native.layout.getLineTop(0) + native.layout.getLineBottom(0)) / 2f + native.totalPaddingTop + origin[1]
        native.dispatchTouchEvent(MotionEvent.obtain(down, down, MotionEvent.ACTION_DOWN, x - origin[0], y - origin[1], 0).apply { this.source = android.view.InputDevice.SOURCE_TOUCHSCREEN })
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(800))
        assertEquals(6, native.selectionStart); assertEquals(wordEnd, native.selectionEnd)
        native.dispatchTouchEvent(MotionEvent.obtain(down, android.os.SystemClock.uptimeMillis(), MotionEvent.ACTION_UP, x - origin[0], y - origin[1], 0).apply { this.source = android.view.InputDevice.SOURCE_TOUCHSCREEN })
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(800))
        if (repeatWords) for ((low, high) in listOf(12 to 19, 6 to 11)) {
            val path = android.graphics.Path(); native.layout.getSelectionPath(low, high, path)
            val bounds = android.graphics.RectF(); path.computeBounds(bounds, true)
            val px = bounds.left + bounds.width() * 0.35f + origin[0]
            val py = bounds.centerY() + origin[1]
            val time = android.os.SystemClock.uptimeMillis()
            native.dispatchTouchEvent(MotionEvent.obtain(time, time, MotionEvent.ACTION_DOWN, px - origin[0], py - origin[1], 0).apply { this.source = android.view.InputDevice.SOURCE_TOUCHSCREEN })
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(800))
            native.dispatchTouchEvent(MotionEvent.obtain(time, android.os.SystemClock.uptimeMillis(), MotionEvent.ACTION_UP, px - origin[0], py - origin[1], 0).apply { this.source = android.view.InputDevice.SOURCE_TOUCHSCREEN })
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(100))
            assertEquals(low, native.selectionStart); assertEquals(high, native.selectionEnd)
        }
        fun leaves(view: View): List<View> = if (view is ViewGroup) (0 until view.childCount).flatMap { leaves(view.getChildAt(it)) } else listOf(view)
        println("native touch=${native.isInTouchMode} focus=${native.isFocused} windowFocus=${native.hasWindowFocus()} shown=${native.isShown} attached=${native.isAttachedToWindow} createdMode=$createdMode")
        val roots = (shadowOf(activity.windowManager) as ShadowWindowManagerImpl).views
        println("public roots=" + roots.map { (it.layoutParams as? WindowManager.LayoutParams)?.let { lp -> "type=${lp.type} x=${lp.x} y=${lp.y} w=${it.width} h=${it.height}" } })
        val latest = shadowOf(activity.application).latestPopupWindow
        println("public latest popup=" + latest?.let { "shown=${it.isShowing} content=${it.contentView.width}x${it.contentView.height}" })
        assertTrue("native ActionMode created", createdMode)
        val handles = roots.filter { (it.layoutParams as? WindowManager.LayoutParams)?.type == WindowManager.LayoutParams.TYPE_APPLICATION_SUB_PANEL }.flatMap { leaves(it) }
        println("public native sub-panel leaves=" + handles.map { view -> val location = IntArray(2); view.getLocationOnScreen(location); "${view.width}x${view.height}@${location.toList()}" })
        assertEquals(2, handles.size)
        val startRtl = native.layout.isRtlCharAt(native.selectionStart)
        val paragraphRtl = native.layout.getParagraphDirection(native.layout.getLineForOffset(native.selectionStart)) < 0
        val horizontal = if (startRtl == paragraphRtl) native.layout.getPrimaryHorizontal(native.selectionStart) else native.layout.getSecondaryHorizontal(native.selectionStart)
        val start = handles.minBy { view ->
            val location = IntArray(2); view.getLocationOnScreen(location)
            kotlin.math.abs(location[0] + (if (startRtl) view.width / 4 else view.width * 3 / 4) - horizontal - origin[0])
        }
        val grip = IntArray(2); start.getLocationOnScreen(grip)
        val gripX = grip[0] + start.width / 2f
        val gripY = grip[1] + start.height / 2f
        println("native prefix=" + (0..6).map { native.layout.getPrimaryHorizontal(it) } + " gripDelta=" + (horizontal + origin[0] - gripX))
        fun touch(action: Int, screenX: Float, screenY: Float, time: Long) {
            val location = IntArray(2); start.getLocationOnScreen(location)
            val event = MotionEvent.obtain(time, android.os.SystemClock.uptimeMillis(), action, screenX, screenY, 0)
            event.source = android.view.InputDevice.SOURCE_TOUCHSCREEN
            event.offsetLocation(-location[0].toFloat(), -location[1].toFloat())
            assertEquals(screenX, event.rawX, 0f)
            start.dispatchTouchEvent(event)
        }
        val handleDown = android.os.SystemClock.uptimeMillis()
        touch(MotionEvent.ACTION_DOWN, gripX, gripY, handleDown)
        val nativeRanges = mutableListOf<androidx.compose.ui.text.TextRange>()
        for (offset in listOf(22, 25, 2, 4)) {
            val (targetX, targetY) = point(offset)
            touch(MotionEvent.ACTION_MOVE, targetX, gripY + (targetY - y), handleDown)
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(40))
            println("native handle target=$offset selection=${native.selectionStart}:${native.selectionEnd}")
            nativeRanges.add(androidx.compose.ui.text.TextRange(native.selectionStart, native.selectionEnd))
            assertEquals(wordEnd, native.selectionEnd)
            assertTrue(native.selectionStart < native.selectionEnd)
        }
        touch(MotionEvent.ACTION_UP, gripX, gripY, handleDown)
        if (repeatWords) android.text.Selection.setSelection(native.text as android.text.Spannable, native.selectionEnd, native.selectionStart)
        val beforeCopy = androidx.compose.ui.text.TextRange(native.selectionStart, native.selectionEnd)
        assertTrue(nativeMode!!.menu.performIdentifierAction(android.R.id.copy, 0))
        println("active native mode after COPY before=$beforeCopy after=${native.selectionStart}:${native.selectionEnd} destroyed=$destroyedMode")
        assertTrue(destroyedMode)
        assertEquals(beforeCopy.end, native.selectionStart)
        assertEquals(beforeCopy.end, native.selectionEnd)
        controller.pause().stop().destroy()
        val ownedController = Robolectric.buildActivity(Activity::class.java).setup().visible().windowFocusChanged(true)
        val ownedActivity = ownedController.get()
        val text = androidx.compose.ui.text.AnnotatedString(source)
        val measurer = androidx.compose.ui.text.TextMeasurer(androidx.compose.ui.text.font.createFontFamilyResolver(ownedActivity), androidx.compose.ui.unit.Density(1f), androidx.compose.ui.unit.LayoutDirection.Ltr)
        val flow = paragraphColumnFlow(measurer, text, androidx.compose.ui.text.TextStyle(fontSize = androidx.compose.ui.unit.TextUnit(20f, androidx.compose.ui.unit.TextUnitType.Sp)), 820, count = 2, gap = 20)
        val owned = TWNativeParagraphColumnView(ownedActivity, flow)
        ownedActivity.setContentView(owned); owned.layout(0, 0, 820, flow.run.height)
        val bounds = flow.layout.getPathForRange(6, wordEnd).getBounds()
        val press = androidx.compose.ui.geometry.Offset(bounds.left + bounds.width * 0.35f, bounds.center.y)
        val ownedDown = android.os.SystemClock.uptimeMillis()
        owned.dispatchTouchEvent(MotionEvent.obtain(ownedDown, ownedDown, MotionEvent.ACTION_DOWN, press.x, press.y, 0))
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(800))
        owned.dispatchTouchEvent(MotionEvent.obtain(ownedDown, android.os.SystemClock.uptimeMillis(), MotionEvent.ACTION_UP, press.x, press.y, 0))
        if (repeatWords) for ((low, high) in listOf(12 to 19, 6 to 11)) {
            val bounds = flow.layout.getPathForRange(low, high).getBounds()
            val position = androidx.compose.ui.geometry.Offset(bounds.left + bounds.width * 0.35f, bounds.center.y)
            val time = android.os.SystemClock.uptimeMillis()
            owned.dispatchTouchEvent(MotionEvent.obtain(time, time, MotionEvent.ACTION_DOWN, position.x, position.y, 0))
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(800))
            owned.dispatchTouchEvent(MotionEvent.obtain(time, android.os.SystemClock.uptimeMillis(), MotionEvent.ACTION_UP, position.x, position.y, 0))
            assertEquals(androidx.compose.ui.text.TextRange(low, high), owned.selection)
            assertNotNull(owned.mode)
            assertTrue(owned.handlePopups.all { it.isShowing })
        }
        val ownedHandle = owned.handlePopups.first().contentView
        val ownedGrip = IntArray(2); ownedHandle.getLocationOnScreen(ownedGrip)
        val ownedOrigin = IntArray(2); owned.getLocationOnScreen(ownedOrigin)
        val ownedGripX = ownedGrip[0] + ownedHandle.width / 2f
        val ownedGripY = ownedGrip[1] + ownedHandle.height / 2f
        println("owned prefix=" + (0..6).map { flow.layout.getHorizontalPosition(it, true) } + " gripDelta=" + (owned.handleAnchor(6, true).x + ownedOrigin[0] - ownedGripX))
        fun ownedTouch(action: Int, screenX: Float, screenY: Float) {
            val location = IntArray(2); ownedHandle.getLocationOnScreen(location)
            val event = MotionEvent.obtain(ownedDown, android.os.SystemClock.uptimeMillis(), action, screenX, screenY, 0)
            event.source = android.view.InputDevice.SOURCE_TOUCHSCREEN
            event.offsetLocation(-location[0].toFloat(), -location[1].toFloat())
            ownedHandle.dispatchTouchEvent(event)
        }
        ownedTouch(MotionEvent.ACTION_DOWN, ownedGripX, ownedGripY)
        assertNotNull(owned.magnifier)
        assertNotNull(owned.magnifier!!.position)
        val ownedRanges = mutableListOf<androidx.compose.ui.text.TextRange>()
        for (offset in listOf(22, 25, 2, 4)) {
            ownedTouch(MotionEvent.ACTION_MOVE, ownedOrigin[0] + flow.layout.getHorizontalPosition(offset, true), ownedGripY)
            ownedRanges.add(owned.selection)
        }
        println("source=$source nativeRanges=$nativeRanges ownedRanges=$ownedRanges")
        assertEquals(nativeRanges, ownedRanges)
        ownedTouch(MotionEvent.ACTION_UP, ownedGripX, ownedGripY)
        assertNull(owned.magnifier!!.position)
        if (repeatWords) owned.selection = androidx.compose.ui.text.TextRange(owned.selection.end, owned.selection.start)
        val ownedBeforeCopy = owned.selection
        assertTrue(owned.mode!!.menu.performIdentifierAction(android.R.id.copy, 0))
        assertNull(owned.mode)
        assertEquals(androidx.compose.ui.text.TextRange(ownedBeforeCopy.end), owned.selection)
        ownedController.pause().stop().destroy()
    }
}
