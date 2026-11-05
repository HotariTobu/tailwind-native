package dev.tailwind.nativeui

import android.app.Activity
import android.os.Bundle
import android.text.Selection
import android.text.Spannable
import android.view.View
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.TextView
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
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphColumnTraversalTest {
    @Test fun allNativeReadingGranularitiesMatchSourceRangesInBothDirections() {
        exercise("Alpha beta gamma delta\nSecond line office ffi\n\n日本語 אבגדה العربية\nFinal paragraph words. ".repeat(2), 1, 1f, false)
    }
    @Test fun multicolumnRtlAndFontScaleRetainNativeReadingOffsets() {
        exercise("אבגדה אבגד הוזחט כלמנ סעדפץ\nالعربية نص طويل للاختبار\n\nאבגד הוזחט כלמנ\n".repeat(3), 3, 1.5f, true)
    }
    private fun exercise(source: String, count: Int, scale: Float, rtl: Boolean) {
        val controller = Robolectric.buildActivity(Activity::class.java).setup().visible().windowFocusChanged(true)
        val activity = controller.get()
        val originalFlags = activity.applicationInfo.flags
        activity.applicationInfo.flags = originalFlags or android.content.pm.ApplicationInfo.FLAG_SUPPORTS_RTL
        assertTrue(activity.applicationInfo.targetSdkVersion >= 17)
        assertTrue(activity.applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_SUPPORTS_RTL != 0)
        org.robolectric.Shadows.shadowOf(activity.getSystemService(android.content.Context.ACCESSIBILITY_SERVICE) as android.view.accessibility.AccessibilityManager).setEnabled(true)
        val native = TextView(activity).apply {
            text = source; setTextIsSelectable(true)
            setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX, with(Density(1f, scale)) { 20.sp.toPx() })
            textDirection = if (rtl) View.TEXT_DIRECTION_RTL else View.TEXT_DIRECTION_LTR
            includeFontPadding = false; setPadding(0, 0, 0, 0)
            breakStrategy = android.text.Layout.BREAK_STRATEGY_SIMPLE
            hyphenationFrequency = android.text.Layout.HYPHENATION_FREQUENCY_NONE
        }
        val flow = paragraphColumnFlow(TextMeasurer(createFontFamilyResolver(activity), Density(1f, scale), if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr),
            AnnotatedString(source), TextStyle(fontSize = 20.sp), 220 * count, count = count, gap = 0, direction = if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr)
        val owned = TWNativeParagraphColumnView(activity, flow)
        val events = mutableListOf<Pair<View, android.view.accessibility.AccessibilityEvent>>()
        val parent = object : android.widget.FrameLayout(activity) {
            override fun requestSendAccessibilityEvent(child: View, event: android.view.accessibility.AccessibilityEvent): Boolean {
                events.add(child to android.view.accessibility.AccessibilityEvent.obtain(event))
                return super.requestSendAccessibilityEvent(child, event)
            }
        }
        parent.addView(native); parent.addView(owned)
        activity.setContentView(parent)
        native.layoutDirection = if (rtl) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR
        native.textDirection = if (rtl) View.TEXT_DIRECTION_FIRST_STRONG_RTL else View.TEXT_DIRECTION_FIRST_STRONG_LTR
        val width = View.MeasureSpec.makeMeasureSpec(220, View.MeasureSpec.EXACTLY)
        val height = View.MeasureSpec.makeMeasureSpec(100, View.MeasureSpec.EXACTLY)
        val totalWidth = View.MeasureSpec.makeMeasureSpec(220 * count, View.MeasureSpec.EXACTLY)
        parent.measure(totalWidth, height); parent.layout(0, 0, 220 * count, 100)
        native.measure(width, height); native.layout(0, 0, 220, 100)
        owned.measure(totalWidth, height); owned.layout(0, 0, 220 * count, 100)
        try {
            assertEquals(if (rtl) View.TEXT_DIRECTION_FIRST_STRONG_RTL else View.TEXT_DIRECTION_FIRST_STRONG_LTR, native.textDirection)
            assertEquals("nativePx=${native.textSize} density=${flow.layout.layoutInput.density} width=${native.layout.width}:${flow.layout.size.width}", native.layout.lineCount, flow.layout.lineCount)
            repeat(native.layout.lineCount) {
                assertEquals("native line$it", native.layout.getLineStart(it), flow.layout.getLineStart(it))
                val nativeDirection = native.layout.getParagraphDirection(it)
                val measuredDirection = flow.layout.getParagraphDirection(flow.layout.getLineStart(it))
                assertEquals("native paragraph direction line$it", if (nativeDirection == 1) androidx.compose.ui.text.style.ResolvedTextDirection.Ltr else androidx.compose.ui.text.style.ResolvedTextDirection.Rtl, measuredDirection)
            }
            val info = AccessibilityNodeInfo.obtain().also { owned.onInitializeAccessibilityNodeInfo(it) }
            assertEquals(31, info.movementGranularities)
            var sawNativeUndefinedLineSelection = false
            for (granularity in listOf(1, 2, 4, 8, 16)) for (forward in listOf(true, false)) for (extend in listOf(true, false)) {
                val initial = if (forward) 0 else source.length
                Selection.setSelection(native.text as Spannable, initial)
                owned.selection = TextRange(initial)
                var nativeSelection = initial to initial
                repeat(25) {
                    val args = Bundle().apply {
                        putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_MOVEMENT_GRANULARITY_INT, granularity)
                        putBoolean(AccessibilityNodeInfo.ACTION_ARGUMENT_EXTEND_SELECTION_BOOLEAN, extend)
                    }
                    val action = if (forward) AccessibilityNodeInfo.ACTION_NEXT_AT_MOVEMENT_GRANULARITY else AccessibilityNodeInfo.ACTION_PREVIOUS_AT_MOVEMENT_GRANULARITY
                    assertTrue(native.requestFocus())
                    assertTrue(native.hasFocus())
                    if (nativeSelection.first < 0) Selection.removeSelection(native.text as Spannable)
                    else Selection.setSelection(native.text as Spannable, nativeSelection.first, nativeSelection.second)
                    events.clear()
                    val expected = native.performAccessibilityAction(action, args)
                    nativeSelection = native.selectionStart to native.selectionEnd
                    if (rtl && granularity == 4 && forward && extend && expected && nativeSelection == (-1 to -1)) sawNativeUndefinedLineSelection = true
                    fun eventData(owner: View) = events.filter { it.first === owner }.map { (_, event) ->
                        listOf(event.eventType, event.fromIndex, event.toIndex, event.itemCount, event.action, event.movementGranularity, event.text.toString())
                    }
                    val nativeEvents = eventData(native)
                    assertTrue(owned.requestFocus())
                    assertTrue(owned.hasFocus())
                    events.clear()
                    val actual = owned.performAccessibilityAction(action, args)
                    val label = "granularity=$granularity forward=$forward extend=$extend step=$it"
                    assertEquals(label, expected, actual)
                    assertEquals("$label events", nativeEvents, eventData(owned))
                    val actualInfo = AccessibilityNodeInfo.obtain().also { owned.onInitializeAccessibilityNodeInfo(it) }
                    assertEquals(label, nativeSelection, actualInfo.textSelectionStart to actualInfo.textSelectionEnd)
                }
            }
            if (rtl) assertTrue("native trailing-empty RTL line clears selection", sawNativeUndefinedLineSelection)
        } finally { activity.applicationInfo.flags = originalFlags; controller.pause().stop().destroy() }
    }
    @Test fun emptySourceAndUnknownGranularityDoNotCreateTraversalOrSelection() {
        val controller = Robolectric.buildActivity(Activity::class.java).setup().visible()
        val activity = controller.get()
        val flow = paragraphColumnFlow(TextMeasurer(createFontFamilyResolver(activity), Density(1f), LayoutDirection.Ltr), AnnotatedString(""), TextStyle(fontSize = 20.sp), 300, count = 3)
        try {
            for (granularity in listOf(1, 2, 4, 8, 16, 32)) for (forward in listOf(true, false))
                assertNull(paragraphColumnTraversal(flow, granularity, 0, forward, java.util.Locale.US, 100))
        } finally { controller.pause().stop().destroy() }
    }

}
