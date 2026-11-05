package dev.tailwind.nativeui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.AndroidFont
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontLoadingStrategy
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CompletableDeferred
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
class ParagraphColumnAsyncFontTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @Test fun actualAsyncNativeTypefaceRefreshesCanonicalAndFullSourcePaintWithoutReplacingViewOrSelection() {
        val pending = CompletableDeferred<Typeface>()
        val text = AnnotatedString("WW ".repeat(16))
        var reference: TextLayoutResult? = null
        compose.setContent {
            val family = remember { FontFamily(ControlledAsyncFont(pending)) }
            val style = TextStyle(fontFamily = family, fontSize = 40.sp, color = Color.Black)
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    TW.Columns(text, Modifier.width(300.dp), style, count = 2, columnGap = 10.dp)
                    BasicText(text, Modifier.width(145.dp), style, onTextLayout = { reference = it })
                }
            }
        }
        fun locate(view: View): TWNativeParagraphColumnView? = if (view is TWNativeParagraphColumnView) view else
            (view as? ViewGroup)?.let { group -> (0 until group.childCount).firstNotNullOfOrNull { locate(group.getChildAt(it)) } }
        val original = compose.runOnIdle { locate(compose.activity.window.decorView)!! }
        val fallback = compose.runOnIdle { original.flow.layout }
        val fallbackPaint = compose.runOnIdle { original.paintFragments.first().layout }
        val before = compose.runOnIdle { fallback.getHorizontalPosition(2, true) }
        compose.runOnIdle { original.selection = TextRange(1, 5); pending.complete(Typeface.MONOSPACE) }
        try {
            compose.waitUntil(timeoutMillis = 5_000) {
                compose.runOnIdle { original.flow.layout.getHorizontalPosition(2, true) != before && reference!!.getHorizontalPosition(2, true) != before }
            }
        } finally {
            compose.runOnIdle { println("ASYNC native before=$before reference=${reference!!.getHorizontalPosition(2, true)} canonical=${original.flow.layout.getHorizontalPosition(2, true)} stale=${original.flow.layout.multiParagraph.intrinsics.hasStaleResolvedFonts} clone=${original.paintFragments.first().layout.getHorizontalPosition(2, true)} cloneStale=${original.paintFragments.first().layout.multiParagraph.intrinsics.hasStaleResolvedFonts}") }
        }
        compose.runOnIdle {
            assertSame(original, locate(compose.activity.window.decorView))
            assertEquals(TextRange(1, 5), original.selection)
            assertTrue(fallback.multiParagraph.intrinsics.hasStaleResolvedFonts)
            assertTrue(fallbackPaint.multiParagraph.intrinsics.hasStaleResolvedFonts)
            assertFalse(original.flow.layout.multiParagraph.intrinsics.hasStaleResolvedFonts)
            assertTrue(original.paintFragments.all { !it.layout.multiParagraph.intrinsics.hasStaleResolvedFonts })
            assertNotSame(fallback, original.flow.layout)
            assertNotSame(fallbackPaint, original.paintFragments.first().layout)
            val native = reference!!
            for (offset in text.indices) {
                assertEquals(native.getBoundingBox(offset), original.flow.layout.getBoundingBox(offset))
                original.paintFragments.forEach { assertEquals(native.getBoundingBox(offset), it.layout.getBoundingBox(offset)) }
            }
            val firstColumn = original.flow.lines.filter { it.column == 0 }
            val h = kotlin.math.ceil(firstColumn.last().nativeBottom.toDouble()).toInt()
            val actual = Bitmap.createBitmap(original.width, original.height, Bitmap.Config.ARGB_8888)
            original.draw(Canvas(actual))
            val expected = Bitmap.createBitmap(145, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(expected)
            canvas.drawPath(native.getPathForRange(1, 5).asAndroidPath(), Paint().apply { color = TextView(compose.activity).highlightColor })
            native.multiParagraph.paint(androidx.compose.ui.graphics.Canvas(canvas), color = Color.Black)
            for (y in 0 until h) for (x in 0 until 145) assertEquals(expected.getPixel(x, y), actual.getPixel(x, y))
            actual.recycle(); expected.recycle()
        }
    }
    private class ControlledAsyncFont(pending: CompletableDeferred<Typeface>) : AndroidFont(FontLoadingStrategy.Async,
        object : AndroidFont.TypefaceLoader {
            override fun loadBlocking(context: Context, font: AndroidFont): Typeface? = null
            override suspend fun awaitLoad(context: Context, font: AndroidFont): Typeface = pending.await()
        }) {
        override val weight = FontWeight.Normal
        override val style = FontStyle.Normal
    }
}
