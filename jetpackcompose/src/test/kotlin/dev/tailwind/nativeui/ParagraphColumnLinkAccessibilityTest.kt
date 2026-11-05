package dev.tailwind.nativeui

import android.os.Looper
import android.text.Spanned
import android.text.style.ClickableSpan
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.UriHandler
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.LinkInteractionListener
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphColumnLinkAccessibilityTest {
    @get:Rule val compose = androidx.compose.ui.test.junit4.v2.createAndroidComposeRule<ComponentActivity>()
    @Test fun actualFactoryFrameworkSpansActivateCurrentLinksAndRejectReplacedCallbacksAndSources() {
        val events = mutableListOf<String>()
        fun source(url: String = "https://example.invalid/one", listener: LinkInteractionListener? = null) = AnnotatedString.Builder().apply {
            append("alpha link bravo action")
            addLink(LinkAnnotation.Url(url, linkInteractionListener = listener), 6, 10)
            addLink(LinkAnnotation.Clickable("action", linkInteractionListener = LinkInteractionListener { events.add("action") }), 17, 23)
        }.toAnnotatedString()
        val text = mutableStateOf(source())
        val handler = mutableStateOf(0)
        val count = mutableStateOf(2)
        compose.setContent {
            val generation = handler.value
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalUriHandler provides object : UriHandler {
                override fun openUri(uri: String) { events.add("handler$generation:$uri") }
            }) { TW.Columns(text.value, Modifier.width(300.dp), TextStyle(fontSize = 18.sp), count = count.value) }
        }
        fun locate(view: View): TWNativeParagraphColumnView? = if (view is TWNativeParagraphColumnView) view else
            (view as? ViewGroup)?.let { group -> (0 until group.childCount).firstNotNullOfOrNull { locate(group.getChildAt(it)) } }
        val owner = compose.runOnIdle { locate(compose.activity.window.decorView)!! }
        compose.runOnIdle {
            assertTrue(owner.isAttachedToWindow)
            shadowOf(compose.activity.getSystemService(android.content.Context.ACCESSIBILITY_SERVICE) as android.view.accessibility.AccessibilityManager).setEnabled(true)
            owner.selection = TextRange(0, 5)
            // Public testing connection only. It is absent from all production code.
            AccessibilityNodeInfo().setQueryFromAppProcessEnabled(owner, true)
        }
        fun span(offset: Int) = compose.runOnIdle {
            val node = owner.createAccessibilityNodeInfo()
            node.setQueryFromAppProcessEnabled(owner, true)
            assertEquals("android.view.View", node.className.toString())
            assertEquals(text.value.text, node.text.toString())
            val accessible = node.text as Spanned
            accessible.getSpans(offset, offset + 1, ClickableSpan::class.java).single()
        }
        fun click(span: ClickableSpan) = compose.runOnIdle { span.onClick(owner); shadowOf(Looper.getMainLooper()).idle() }
        val initialFlow = compose.runOnIdle { owner.flow }
        val original = span(7)
        click(original)
        click(span(19))
        compose.runOnIdle {
            assertEquals(listOf("handler0:https://example.invalid/one", "action"), events)
            assertSame(initialFlow, owner.flow)
            assertEquals(TextRange(0, 5), owner.selection)
        }
        compose.runOnIdle { handler.value = 1; count.value = 3 }
        click(original)
        compose.runOnIdle { assertEquals("handler1:https://example.invalid/one", events.last()) }
        compose.runOnIdle { text.value = source(listener = LinkInteractionListener { events.add("listenerA") }) }
        val beforeOld = compose.runOnIdle { events.size }
        click(original)
        compose.runOnIdle { assertEquals("old wrapper cannot match a new annotation callback", beforeOld, events.size) }
        val listenerA = span(7)
        click(listenerA)
        compose.runOnIdle { assertEquals("listenerA", events.last()) }
        compose.runOnIdle { text.value = source(listener = LinkInteractionListener { events.add("listenerB") }) }
        val beforeListenerUpdate = compose.runOnIdle { events.size }
        click(listenerA)
        compose.runOnIdle { assertEquals(beforeListenerUpdate, events.size) }
        val listenerB = span(7)
        click(listenerB)
        compose.runOnIdle { assertEquals("listenerB", events.last()) }
        compose.runOnIdle { text.value = source("https://example.invalid/two") }
        val beforeSource = compose.runOnIdle { events.size }
        click(listenerB)
        compose.runOnIdle { assertEquals(beforeSource, events.size) }
        click(span(7))
        compose.runOnIdle {
            assertEquals("handler1:https://example.invalid/two", events.last())
            assertSame(owner, locate(compose.activity.window.decorView))
            assertEquals(TextRange(0, 5), owner.selection)
            assertEquals(text.value, owner.flow.layout.layoutInput.text)
        }
    }
}
