package dev.tailwind.nativeui

import android.app.Activity
import android.content.Context
import android.os.Looper
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ClickableSpan
import android.text.style.URLSpan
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

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphNativeLinkAccessibilityTest {
    @Test fun actualPublicAppQueryConnectionDispatchesNativeAndOwnedClickableSpans() {
        val controller = Robolectric.buildActivity(Activity::class.java).setup().visible().windowFocusChanged(true)
        val activity = controller.get()
        shadowOf(activity.getSystemService(Context.ACCESSIBILITY_SERVICE) as android.view.accessibility.AccessibilityManager).setEnabled(true)
        val clicks = mutableListOf<String>()
        fun source(owner: String) = SpannableString("alpha link bravo action").apply {
            setSpan(object : URLSpan("https://example.invalid/$owner") {
                override fun onClick(widget: View) { clicks.add("$owner:url") }
            }, 6, 10, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            setSpan(object : ClickableSpan() {
                override fun onClick(widget: View) { clicks.add("$owner:action") }
            }, 17, 23, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        val native = TextView(activity).apply { text = source("native"); setTextIsSelectable(true) }
        val original = source("owned")
        val owned = object : View(activity) {
            override fun onInitializeAccessibilityNodeInfo(info: AccessibilityNodeInfo) {
                super.onInitializeAccessibilityNodeInfo(info)
                info.text = original
            }
        }.apply { importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES }
        val parent = android.widget.LinearLayout(activity).apply {
            orientation = android.widget.LinearLayout.VERTICAL
            addView(native, android.widget.LinearLayout.LayoutParams(320, 100))
            addView(owned, android.widget.LinearLayout.LayoutParams(320, 100))
        }
        activity.setContentView(parent)
        parent.measure(View.MeasureSpec.makeMeasureSpec(320, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(200, View.MeasureSpec.EXACTLY))
        parent.layout(0, 0, 320, 200)
        try {
            // Enable the host's real-node mode before creating the nodes whose text is queried.
            AccessibilityNodeInfo().setQueryFromAppProcessEnabled(native, true)
            for ((owner, view) in listOf("native" to native, "owned" to owned)) {
                assertTrue(view.isAttachedToWindow)
                val node = view.createAccessibilityNodeInfo()
                // Public testing/debugging connection only; production uses ordinary service queries.
                node.setQueryFromAppProcessEnabled(view, true)
                val text = node.text as Spanned
                val spans = text.getSpans(0, text.length, ClickableSpan::class.java)
                assertEquals(2, spans.size)
                if (owner == "owned") assertEquals("android.view.View", node.className.toString())
                val originalText = if (owner == "native") native.text as Spanned else original
                val originals = originalText.getSpans(0, originalText.length, ClickableSpan::class.java)
                for ((index, span) in spans.withIndex()) {
                    assertNotSame("framework accessibility span wrapper", originals[index], span)
                    val before = clicks.size
                    span.onClick(view)
                    shadowOf(Looper.getMainLooper()).idle()
                    assertEquals("actual framework dispatch $owner", before + 1, clicks.size)
                }
                assertEquals(listOf("$owner:url", "$owner:action"), clicks.takeLast(2))
            }
        } finally { controller.pause().stop().destroy() }
    }
}
