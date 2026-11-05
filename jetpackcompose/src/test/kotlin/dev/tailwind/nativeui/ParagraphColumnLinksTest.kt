package dev.tailwind.nativeui

import android.view.View
import android.view.ViewGroup
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.UriHandler
import androidx.compose.ui.text.*
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphColumnLinksTest {
    @get:Rule val compose = androidx.compose.ui.test.junit4.v2.createAndroidComposeRule<ComponentActivity>()
    @Test fun publicFactoryLinksUseCanonicalNativeHitStylesAndActualUriHandler() {
        val clicks = mutableListOf<LinkAnnotation>()
        val uris = mutableListOf<String>()
        val source = AnnotatedString.Builder().apply {
            append("alpha bravo link destination delta echo")
            addLink(LinkAnnotation.Url("https://example.invalid/listener", TextLinkStyles(SpanStyle(color = Color.Blue, fontSize = 24.sp)), LinkInteractionListener { clicks.add(it) }), 12, 16)
            addLink(LinkAnnotation.Url("https://example.invalid/uri"), 17, 28)
        }.toAnnotatedString()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalUriHandler provides object : UriHandler {
                override fun openUri(uri: String) { uris.add(uri) }
            }) { TW.Columns(source, Modifier.width(280.dp), TextStyle(fontSize = 18.sp), count = 2, columnGap = 10.dp) }
        }
        fun locate(view: View): TWNativeParagraphColumnView? = if (view is TWNativeParagraphColumnView) view else
            (view as? ViewGroup)?.let { group -> (0 until group.childCount).firstNotNullOfOrNull { locate(group.getChildAt(it)) } }
        val view = compose.runOnIdle { locate(compose.activity.window.decorView)!! }
        fun tap(offset: Int) = compose.runOnIdle {
            val point = view.flow.layout.getBoundingBox(offset).center + view.flow.lineForOffset(offset).translation
            val now = android.os.SystemClock.uptimeMillis()
            view.dispatchTouchEvent(MotionEvent.obtain(now, now, MotionEvent.ACTION_DOWN, point.x, point.y, 0))
            view.dispatchTouchEvent(MotionEvent.obtain(now, now + 20, MotionEvent.ACTION_UP, point.x, point.y, 0))
        }
        compose.runOnIdle {
            assertEquals(source.text, view.flow.layout.layoutInput.text.text)
            assertTrue(view.flow.layout.layoutInput.text.spanStyles.any { it.start == 12 && it.end == 16 && it.item.fontSize == 24.sp })
            assertEquals(2, view.flow.layout.layoutInput.text.getLinkAnnotations(0, source.length).size)
        }
        tap(14)
        compose.runOnIdle { assertEquals(1, clicks.size); assertTrue(uris.isEmpty()) }
        tap(20)
        compose.runOnIdle { assertEquals(listOf("https://example.invalid/uri"), uris) }
        tap(2)
        compose.runOnIdle {
            assertEquals(1, clicks.size); assertEquals(1, uris.size)
            val before = view.selection
            assertFalse(view.activateLink(androidx.compose.ui.geometry.Offset(view.width - 1f, view.height - 1f)))
            assertEquals(before, view.selection)
        }
    }
}
