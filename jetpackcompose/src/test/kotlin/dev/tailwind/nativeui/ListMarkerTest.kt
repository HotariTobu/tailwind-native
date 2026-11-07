package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.Bullet
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ListMarkerTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun insideMarkerWrapsWithTheNativeParagraphAndPreservesBodyLinks() {
        val rtl = mutableStateOf(false)
        val layouts = mutableMapOf<String, TextLayoutResult>()
        compose.setContent {
            val direction = if (rtl.value) TextDirection.Rtl else TextDirection.Ltr
            val body = if (rtl.value) "אבג דהו זחט יכל מנס" else "Alpha beta gamma delta"
            val paragraph = ParagraphStyle(textDirection = direction, lineHeight = 22.sp)
            val link = LinkAnnotation.Url("https://example.invalid/")
            val original = buildAnnotatedString {
                append(body)
                addStyle(paragraph, 0, length)
                addStyle(SpanStyle(color = Color.Blue), 0, length)
                addLink(link, 0, 3)
            }
            val marker = buildAnnotatedString {
                append("12.\u00A0")
                addStyle(SpanStyle(color = Color.Red), 0, length)
            }
            val native = buildAnnotatedString {
                append("\u206812.\u00A0\u2069")
                append(body)
                addStyle(paragraph, 0, length)
                addStyle(SpanStyle(color = Color.Red), 1, 5)
                addStyle(SpanStyle(color = Color.Blue), 6, length)
                addLink(link, 6, 9)
            }
            Column {
                for ((tag, text) in listOf("inside" to original.listInside(marker), "native" to native)) {
                    BasicText(text, Modifier.width(94.dp).testTag(tag), style = TextStyle(fontSize = 18.sp),
                        onTextLayout = { layouts[tag] = it })
                }
            }
        }
        for (direction in listOf(false, true)) {
            compose.runOnIdle { rtl.value = direction }
            compose.runOnIdle {
                val actual = layouts.getValue("inside")
                val native = layouts.getValue("native")
                val text = actual.layoutInput.text
                assertTrue(native.lineCount > 1)
                assertEquals(native.layoutInput.text.text, text.text)
                assertEquals(native.layoutInput.text.spanStyles, text.spanStyles)
                assertEquals(native.layoutInput.text.paragraphStyles, text.paragraphStyles)
                assertEquals(native.layoutInput.text.getLinkAnnotations(0, text.length), text.getLinkAnnotations(0, text.length))
                assertEquals(native.lineCount, actual.lineCount)
                assertEquals(native.getLineForOffset(1), actual.getLineForOffset(6))
                for (index in text.indices) assertEquals(native.getBoundingBox(index), actual.getBoundingBox(index))
            }
        }
    }

    @Test fun nativeMarkersChangeOnlyMarkerPixelsAndFollowDirectionFontScaleAndWrapping() {
        val mode = mutableStateOf(0)
        val scale = mutableStateOf(1f)
        val direction = mutableStateOf(LayoutDirection.Ltr)
        val layouts = mutableMapOf<String, TextLayoutResult>()
        val markerBounds = mutableMapOf<Pair<Float, Int>, List<Int>>()
        val glyphHeights = mutableMapOf<Boolean, Float>()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, scale.value), LocalLayoutDirection provides direction.value) {
                val utility = when (mode.value) {
                    1 -> TW.listCircle()
                    2 -> TW.listSquare()
                    3 -> TW.listNone()
                    else -> TW.listDisc()
                }
                val native = when (mode.value) {
                    1 -> Bullet.Default.copy(drawStyle = Stroke(1f))
                    2 -> Bullet.Default.copy(shape = RectangleShape)
                    3 -> Bullet.Default.copy(alpha = 0f)
                    else -> Bullet.Default
                }
                Column {
                    for ((tag, bullet) in listOf("none" to TW.listNone(), "utility" to utility, "native" to native)) {
                        val text = buildAnnotatedString {
                            withBulletList(bullet = bullet) {
                                withBulletListItem { append("Alpha beta gamma") }
                            }
                        }
                        BasicText(text, Modifier.size(120.dp, 150.dp).bg(Color.White).testTag(tag),
                            style = TextStyle(color = Color.Black, fontSize = 16.sp,
                                textDirection = if (direction.value == LayoutDirection.Rtl) TextDirection.Rtl else TextDirection.Ltr),
                            onTextLayout = { layouts[tag] = it })
                    }
                }
            }
        }
        for (rtl in listOf(false, true)) for (fontScale in listOf(1f, 1.5f)) {
            compose.runOnIdle { direction.value = if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr; scale.value = fontScale }
            compose.waitForIdle()
            for (value in listOf(0, 1, 2, 3, 0)) {
                compose.runOnIdle { mode.value = value }
                compose.onNodeWithTag("utility").assertTextEquals("Alpha beta gamma")
                compose.waitForIdle()
                val bounds = listOf("none", "utility", "native").associateWith {
                    compose.onNodeWithTag(it).fetchSemanticsNode().boundsInWindow
                }
                compose.runOnIdle {
                    val none = layouts.getValue("none")
                    val actual = layouts.getValue("utility")
                    assertTrue("the native paragraph must actually wrap", actual.lineCount > 1)
                    assertEquals(fontScale, actual.layoutInput.density.fontScale, .001f)
                    if (value == 0) {
                        val height = actual.getBoundingBox(0).height
                        if (fontScale == 1f) glyphHeights[rtl] = height
                        else assertTrue("native glyphs must enlarge with font scale: height=$height normal=${glyphHeights.getValue(rtl)} spPixels=${with(Density(1f, fontScale)) { 16.sp.toPx() }}", height > glyphHeights.getValue(rtl))
                    }
                    assertEquals(none.lineCount, actual.lineCount)
                    for (index in actual.layoutInput.text.indices) assertEquals(none.getBoundingBox(index), actual.getBoundingBox(index))
                    val view = compose.activity.window.decorView
                    val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                    try {
                        view.draw(Canvas(bitmap))
                        fun pixels(tag: String): IntArray {
                            val rect = bounds.getValue(tag)
                            return IntArray(120 * 150).also {
                                bitmap.getPixels(it, 0, 120, rect.left.roundToInt(), rect.top.roundToInt(), 120, 150)
                            }
                        }
                        val baseline = pixels("none")
                        val painted = pixels("utility")
                        assertTrue("the native text must actually be painted", baseline.any { it != android.graphics.Color.WHITE })
                        if (!rtl || value == 3) assertArrayEquals(pixels("native"), painted)
                        val changed = painted.indices.filter { painted[it] != baseline[it] }
                        if (value == 3) assertTrue(changed.isEmpty()) else {
                            assertTrue("native marker must actually be painted", changed.size > 5)
                            val leading = (16 * fontScale).roundToInt()
                            assertTrue("only the leading marker region changes: rtl=$rtl scale=$fontScale mode=$value x=${changed.minOf { it % 120 }}..${changed.maxOf { it % 120 }}", changed.all {
                                val x = it % 120
                                if (rtl) x >= 120 - leading else x < leading
                            })
                            assertTrue("only the first line has a marker", changed.all { it / 120 < actual.getLineBottom(0) })
                            val logicalX = changed.map { if (rtl) 119 - it % 120 else it % 120 }
                            val box = listOf(logicalX.min(), logicalX.max(), changed.minOf { it / 120 }, changed.maxOf { it / 120 })
                            if (!rtl) markerBounds[fontScale to value] = box
                            else assertEquals("RTL marker must mirror the LTR margin position", markerBounds.getValue(fontScale to value), box)
                            val physicalX = (changed.minOf { it % 120 } + changed.maxOf { it % 120 }) / 2
                            val centerY = (box[2] + box[3]) / 2
                            val center = centerY * 120 + physicalX
                            if (value == 1) assertEquals("circle marker must be hollow", baseline[center], painted[center])
                            else assertTrue("disc and square markers must be filled", baseline[center] != painted[center])
                        }
                    } finally { bitmap.recycle() }
                }
            }
        }
    }
}
