package dev.tailwind.nativeui

import android.app.Activity
import android.content.Context
import android.text.Spanned
import android.text.style.ClickableSpan
import android.view.View
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityManager
import android.widget.FrameLayout
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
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

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphWhitespaceAccessibilityTest {
    @Test fun displayChangesPublishTextEventsWhileOriginalSourceSelectionMapsAndMetadataRefreshes() {
        val controller = Robolectric.buildActivity(Activity::class.java).setup().visible().windowFocusChanged(true)
        val activity = controller.get()
        shadowOf(activity.getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager).setEnabled(true)
        val measurer = TextMeasurer(createFontFamilyResolver(activity), Density(1f), LayoutDirection.Ltr)
        fun source(raw: String = " A    B ", url: String = "https://example.invalid/one") = AnnotatedString.Builder(raw).apply {
            val index = raw.indexOf('B'); addLink(LinkAnnotation.Url(url), index, index + 1)
        }.toAnnotatedString()
        var original = source()
        fun flow(mode: TWParagraphWhitespace?) = paragraphColumnFlow(measurer, original, TextStyle(fontSize = 20.sp), 200,
            count = 1, whitespace = mode)
        val owner = TWNativeParagraphColumnView(activity, flow(TWParagraphWhitespace.Pre))
        val events = mutableListOf<AccessibilityEvent>()
        val parent = object : FrameLayout(activity) {
            override fun requestSendAccessibilityEvent(child: View, event: AccessibilityEvent): Boolean {
                if (child === owner) events.add(AccessibilityEvent.obtain(event))
                return super.requestSendAccessibilityEvent(child, event)
            }
        }.apply { addView(owner, FrameLayout.LayoutParams(320, 100)) }
        activity.setContentView(parent)
        parent.measure(View.MeasureSpec.makeMeasureSpec(320, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(100, View.MeasureSpec.EXACTLY))
        parent.layout(0, 0, 320, 100)
        fun textEvents() = events.count { it.eventType == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED &&
            it.contentChangeTypes and AccessibilityEvent.CONTENT_CHANGE_TYPE_TEXT != 0 }
        fun assertMappedLink() {
            val node = owner.createAccessibilityNodeInfo()
            val text = node.text as Spanned
            assertEquals(owner.flow.layout.layoutInput.text.text, text.toString())
            val span = text.getSpans(0, text.length, ClickableSpan::class.java).single()
            assertEquals("B", text.subSequence(text.getSpanStart(span), text.getSpanEnd(span)).toString())
            assertEquals(text.getSpanStart(span), owner.selection.min)
            assertEquals(text.getSpanEnd(span), owner.selection.max)
        }
        try {
            assertTrue(owner.isAttachedToWindow)
            owner.selection = TextRange(original.text.indexOf('B'), original.text.indexOf('B') + 1)
            var previous = original.text
            for (mode in listOf(TWParagraphWhitespace.Normal, TWParagraphWhitespace.PreLine, TWParagraphWhitespace.Nowrap, TWParagraphWhitespace.Pre, null, TWParagraphWhitespace.Nowrap)) {
                events.clear()
                owner.updateFlow(flow(mode))
                val display = if (mode?.collapsesSpaces == true) "A B" else original.text
                assertEquals(display, owner.flow.layout.layoutInput.text.text)
                assertEquals(if (display == previous) 0 else 1, textEvents())
                assertEquals("B", display.substring(owner.selection.min, owner.selection.max))
                assertMappedLink()
                previous = display
            }
            events.clear()
            val before = owner.selection
            original = source(url = "https://example.invalid/two")
            owner.updateFlow(flow(TWParagraphWhitespace.Nowrap))
            assertEquals(before, owner.selection)
            assertEquals(1, textEvents())
            assertMappedLink()
            events.clear()
            original = source(raw = " A      B ", url = "https://example.invalid/two")
            owner.updateFlow(flow(TWParagraphWhitespace.Nowrap))
            assertEquals("A B", owner.flow.layout.layoutInput.text.text)
            assertEquals("No visible text or link change must fabricate a TEXT event", 0, textEvents())
            val node = owner.createAccessibilityNodeInfo()
            assertEquals(-1, node.textSelectionStart)
            assertEquals(-1, node.textSelectionEnd)
        } finally { controller.pause().stop().destroy() }
    }
}
