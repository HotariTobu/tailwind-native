package dev.tailwind.nativeui

import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.foundation.layout.width
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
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
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphColumnFactoryTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @Test fun rangedKeepReflowsTheSameNativeSourceAndSelection() {
        val source = AnnotatedString("😀abcdefgh " + "abcdefghij ".repeat(4).trimEnd() + "\n" + "klmnopqrst ".repeat(5).trimEnd())
        val ranges = mutableStateOf(emptyList<TWParagraphFragmentationRange>())
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                TW.Columns(source, Modifier.width(380.dp), TextStyle(fontFamily = FontFamily.Monospace, fontSize = 17.sp, lineHeight = 24.sp),
                    count = 3, columnGap = 10.dp, fragmentation = TWParagraphFragmentation(widows = 1, orphans = 1),
                    fragmentationRanges = ranges.value)
            }
        }
        fun locate(view: View): TWNativeParagraphColumnView? = if (view is TWNativeParagraphColumnView) view else
            (view as? ViewGroup)?.let { group -> (0 until group.childCount).firstNotNullOfOrNull { locate(group.getChildAt(it)) } }
        val original = compose.runOnIdle { locate(compose.activity.window.decorView)!! }
        val nativeRanges = compose.runOnIdle { original.flow.lines.map { it.start to it.end } }
        val firstParagraphLines = compose.runOnIdle { original.flow.lines.count { it.start < source.text.indexOf('\n') + 1 } }
        compose.runOnIdle {
            assertEquals(3, original.flow.run.columns)
            assertTrue(original.flow.layout.lineCount >= 10)
            original.selection = TextRange(1, source.length - 1)
            ranges.value = listOf(TWParagraphFragmentationRange(1, 2, TWParagraphFragmentation(avoidInside = true)))
        }
        compose.runOnIdle {
            assertSame(original, locate(compose.activity.window.decorView))
            assertEquals(2, original.flow.run.columns)
            assertEquals(TextRange(1, source.length - 1), original.selection)
            assertEquals(source, original.flow.layout.layoutInput.text)
            assertEquals(nativeRanges, original.flow.lines.map { it.start to it.end })
            assertEquals(List(firstParagraphLines) { 0 } + List(nativeRanges.size - firstParagraphLines) { 1 }, original.flow.lines.map { it.column })
            assertEquals(source.text, original.flow.lines.joinToString("") { source.text.substring(it.start, it.end) })
        }
    }
    @Test fun publicFactoryPreservesViewAndSelectionThroughReflowAndSpanChangesAndMatchesNativeReplacement() {
        val raw = "alpha bravo 👩🏽‍💻 café 日本語 אבגדה العربية ".repeat(8)
        val source = mutableStateOf(AnnotatedString(raw))
        val columns = mutableStateOf(2)
        val scale = mutableStateOf(1f)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, scale.value), LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                TW.Columns(source.value, Modifier.width(380.dp), TextStyle(fontSize = 18.sp, color = Color.Blue), count = columns.value, columnGap = 10.dp)
            }
        }
        fun locate(view: View): TWNativeParagraphColumnView? = if (view is TWNativeParagraphColumnView) view else
            (view as? ViewGroup)?.let { group -> (0 until group.childCount).firstNotNullOfOrNull { locate(group.getChildAt(it)) } }
        val original = compose.runOnIdle { locate(compose.activity.window.decorView)!! }
        compose.runOnIdle {
            val bitmap = android.graphics.Bitmap.createBitmap(original.width, original.height, android.graphics.Bitmap.Config.ARGB_8888)
            original.draw(android.graphics.Canvas(bitmap))
            assertTrue((0 until bitmap.height).any { y -> (0 until bitmap.width).any { x -> val pixel = bitmap.getPixel(x, y); android.graphics.Color.alpha(pixel) > 0 && android.graphics.Color.blue(pixel) > android.graphics.Color.red(pixel) } })
            bitmap.recycle()
            original.selection = TextRange(6, 20)
        }
        for (count in listOf(3, 1, 2)) for (direction in listOf(true, false)) for (fontScale in listOf(1f, 1.5f)) {
            compose.runOnIdle { columns.value = count; rtl.value = direction; scale.value = fontScale }
            compose.runOnIdle {
                assertSame(original, locate(compose.activity.window.decorView))
                assertEquals(TextRange(6, 20), original.selection)
                assertEquals(fontScale, original.flow.layout.layoutInput.density.fontScale, 0f)
                assertEquals(if (direction) LayoutDirection.Rtl else LayoutDirection.Ltr, original.flow.layout.layoutInput.layoutDirection)
                assertEquals(Color.Blue, original.flow.layout.layoutInput.style.color)
            }
        }
        compose.runOnIdle { source.value = AnnotatedString(raw, listOf(AnnotatedString.Range(SpanStyle(color = Color.Red, fontSize = 24.sp), 0, 25))) }
        compose.runOnIdle {
            assertSame(original, locate(compose.activity.window.decorView))
            assertEquals(TextRange(6, 20), original.selection)
            assertEquals(source.value, original.flow.layout.layoutInput.text)
        }
        val native = compose.runOnIdle { TextView(compose.activity).apply { text = raw; setTextIsSelectable(true); android.text.Selection.setSelection(text as android.text.Spannable, 6, 20) } }
        compose.runOnIdle { native.text = "replacement"; source.value = AnnotatedString("replacement") }
        compose.runOnIdle {
            val nativeNode = AccessibilityNodeInfo.obtain().also { native.onInitializeAccessibilityNodeInfo(it) }
            val node = AccessibilityNodeInfo.obtain().also { original.onInitializeAccessibilityNodeInfo(it) }
            assertEquals(nativeNode.textSelectionStart, node.textSelectionStart)
            assertEquals(nativeNode.textSelectionEnd, node.textSelectionEnd)
            assertSame(original, locate(compose.activity.window.decorView))
        }
    }
}
