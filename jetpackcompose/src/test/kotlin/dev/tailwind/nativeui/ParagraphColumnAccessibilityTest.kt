package dev.tailwind.nativeui

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.os.Bundle
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.TextView
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextMeasurer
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
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphColumnAccessibilityTest {
    @Test fun actualSourceSelectionCopyAndCharacterScreenBoundsAreAccessibleWithoutTextViewImpersonation() {
        val controller = Robolectric.buildActivity(Activity::class.java).setup().visible()
        val activity = controller.get()
        org.robolectric.Shadows.shadowOf(activity.getSystemService(Context.ACCESSIBILITY_SERVICE) as android.view.accessibility.AccessibilityManager).setEnabled(true)
        val text = "abc 👩🏽‍💻 café 日本語 אבגדה العربية ".repeat(8)
        val flow = paragraphColumnFlow(TextMeasurer(createFontFamilyResolver(activity), Density(1f), LayoutDirection.Rtl),
            AnnotatedString(text), TextStyle(fontSize = 18.sp), 380, count = 3, gap = 10, direction = LayoutDirection.Rtl)
        val view = ParagraphColumnSurface(activity, flow)
        view.layout(0, 0, 380, flow.run.height)
        val native = TextView(activity).apply { this.text = text; setTextIsSelectable(true) }
        val events = mutableListOf<Pair<android.view.View, android.view.accessibility.AccessibilityEvent>>()
        val root = object : android.widget.LinearLayout(activity) {
            override fun requestSendAccessibilityEvent(child: android.view.View, event: android.view.accessibility.AccessibilityEvent): Boolean {
                events.add(child to android.view.accessibility.AccessibilityEvent.obtain(event))
                return super.requestSendAccessibilityEvent(child, event)
            }
        }.apply {
            orientation = android.widget.LinearLayout.VERTICAL
            addView(native, android.widget.LinearLayout.LayoutParams(380, 200))
            addView(view, android.widget.LinearLayout.LayoutParams(380, flow.run.height))
        }
        activity.setContentView(root)
        root.measure(android.view.View.MeasureSpec.makeMeasureSpec(380, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(flow.run.height + 200, android.view.View.MeasureSpec.EXACTLY))
        root.layout(0, 0, 380, flow.run.height + 200)
        native.requestFocus()
        val nativeInfo = native.createAccessibilityNodeInfo()
        var info = view.createAccessibilityNodeInfo()
        assertEquals(nativeInfo.text.toString(), info.text.toString())
        assertEquals("android.view.ViewGroup", info.className.toString())
        assertFalse(info.isEditable)
        val seam = flow.lines.first { it.column == 1 }.start
        val args = Bundle().apply {
            putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, seam - 3)
            putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, seam + 5)
        }
        assertTrue(native.performAccessibilityAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, args))
        assertTrue(view.performAccessibilityAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, args))
        info = view.createAccessibilityNodeInfo()
        val selectedNative = android.view.accessibility.AccessibilityNodeInfo.obtain()
        native.onInitializeAccessibilityNodeInfo(selectedNative)
        assertEquals(selectedNative.textSelectionStart, info.textSelectionStart)
        assertEquals(selectedNative.textSelectionEnd, info.textSelectionEnd)
        assertTrue(native.performAccessibilityAction(AccessibilityNodeInfo.ACTION_COPY, null))
        val clipboard = activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val expected = clipboard.primaryClip!!.getItemAt(0).text.toString()
        assertTrue(view.performAccessibilityAction(AccessibilityNodeInfo.ACTION_COPY, null))
        assertEquals(expected, clipboard.primaryClip!!.getItemAt(0).text.toString())
        for (extend in listOf(false, true)) {
            val reset = Bundle().apply {
                putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, 0)
                putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, 0)
            }
            native.performAccessibilityAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, reset)
            view.performAccessibilityAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, reset)
            for (action in listOf(AccessibilityNodeInfo.ACTION_NEXT_AT_MOVEMENT_GRANULARITY, AccessibilityNodeInfo.ACTION_PREVIOUS_AT_MOVEMENT_GRANULARITY)) {
                repeat(20) {
                    val movement = Bundle().apply {
                        putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_MOVEMENT_GRANULARITY_INT, AccessibilityNodeInfo.MOVEMENT_GRANULARITY_CHARACTER)
                        putBoolean(AccessibilityNodeInfo.ACTION_ARGUMENT_EXTEND_SELECTION_BOOLEAN, extend)
                    }
                    events.clear()
                    val nativeResult = native.performAccessibilityAction(action, movement)
                    fun eventData(owner: android.view.View) = events.filter { it.first === owner }.map { (_, event) ->
                        listOf(event.eventType, event.fromIndex, event.toIndex, event.itemCount, event.action, event.movementGranularity, event.text.toString())
                    }
                    val nativeEvents = eventData(native)
                    val ownedResult = view.performAccessibilityAction(action, movement)
                    assertEquals(nativeResult, ownedResult)
                    assertEquals(nativeEvents, eventData(view))
                    val nativeNode = AccessibilityNodeInfo.obtain().also { native.onInitializeAccessibilityNodeInfo(it) }
                    val ownedNode = AccessibilityNodeInfo.obtain().also { view.onInitializeAccessibilityNodeInfo(it) }
                    assertEquals(nativeNode.textSelectionStart, ownedNode.textSelectionStart)
                    assertEquals(nativeNode.textSelectionEnd, ownedNode.textSelectionEnd)
                }
            }
        }
        val locations = Bundle().apply {
            putInt(AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_ARG_START_INDEX, 0)
            putInt(AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_ARG_LENGTH, text.length)
        }
        view.addExtraDataToAccessibilityNodeInfo(info, AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_KEY, locations)
        @Suppress("DEPRECATION") val rects = info.extras.getParcelableArray(AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_KEY)!!
        val origin = IntArray(2); view.getLocationOnScreen(origin)
        for (offset in text.indices) {
            val expectedRect = flow.layout.getBoundingBox(offset).translate(flow.lineForOffset(offset).translation)
            val actual = rects[offset] as android.graphics.RectF
            assertEquals(expectedRect.left + origin[0], actual.left, 0f)
            assertEquals(expectedRect.bottom + origin[1], actual.bottom, 0f)
        }
        assertFalse(view.performAccessibilityAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, Bundle()))
        events.clear()
        native.text = "replacement"
        fun replacements(owner: android.view.View) = events.filter { it.first === owner && it.second.eventType == android.view.accessibility.AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED }.map { (_, event) ->
            listOf(event.fromIndex, event.removedCount, event.addedCount, event.beforeText?.toString(), event.text.toString())
        }
        val nativeReplacements = replacements(native)
        view.updateFlow(paragraphColumnFlow(TextMeasurer(createFontFamilyResolver(activity), Density(1f), LayoutDirection.Rtl), AnnotatedString("replacement"), TextStyle(fontSize = 18.sp), 380, count = 3, direction = LayoutDirection.Rtl))
        assertEquals(nativeReplacements, replacements(view))
        assertTrue(events.any { it.first === view && it.second.eventType == android.view.accessibility.AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED && it.second.contentChangeTypes == android.view.accessibility.AccessibilityEvent.CONTENT_CHANGE_TYPE_TEXT })
        assertEquals("replacement", AccessibilityNodeInfo.obtain().also { view.onInitializeAccessibilityNodeInfo(it) }.text.toString())
        controller.pause().stop().destroy()
    }
}
