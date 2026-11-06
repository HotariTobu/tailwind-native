package dev.tailwind.nativeui

import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.content.ClipboardManager
import android.content.Context
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.background
import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.UriHandler
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.click
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.font.createFontFamilyResolver
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37], qualifiers = "w400dp-h800dp-mdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphWhitespaceTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @Test fun normalAndPreLineKeepOriginalRichRangesAndUseNativeWrapping() {
        val raw = "  A \t \r\n  B   C \r D  "
        val b = raw.indexOf('B')
        val source = AnnotatedString.Builder(raw).apply {
            addStyle(SpanStyle(color = Color.Red, fontSize = 24.sp), b, b + 1)
            addLink(LinkAnnotation.Url("https://example.invalid/b"), b, b + 1)
        }.toAnnotatedString()
        val rawMapping = TWParagraphWhitespaceMapping(source, TWParagraphWhitespace.Pre)
        val context = RuntimeEnvironment.getApplication()
        val measurer = TextMeasurer(createFontFamilyResolver(context), Density(1f), LayoutDirection.Ltr)
        for ((mode, expected) in listOf(TWParagraphWhitespace.Normal to "A B C D", TWParagraphWhitespace.PreLine to "A\nB C\nD")) {
            val display = paragraphWhitespaceText(source, mode)
            assertEquals(expected, display.text)
            val mapping = TWParagraphWhitespaceMapping(source, mode)
            val mapped = rawMapping.remap(TextRange(b + 1, b), mapping)!!
            assertTrue(mapped.reversed)
            assertEquals("B", display.text.substring(mapped.min, mapped.max))
            assertEquals(TextRange(b + 1, b), mapping.remap(mapped, rawMapping))
            assertEquals(Color.Red, display.spanStyles.single().item.color)
            assertEquals(mapped.min, display.getLinkAnnotations(0, display.length).single().start)
            val flow = paragraphColumnFlow(measurer, source, TextStyle(fontSize = 20.sp), 35, count = 1, whitespace = mode)
            assertEquals(display, flow.layout.layoutInput.text)
            assertTrue(flow.layout.layoutInput.softWrap)
            assertTrue(flow.layout.lineCount > 1)
            assertEquals(raw, source.text)
            assertEquals(b, source.getLinkAnnotations(0, source.length).single().start)
        }
    }

    @Test fun modesReachTheNativeNoWrapLayoutAndRetainWhitespaceAndRichSourceRanges() {
        val context = RuntimeEnvironment.getApplication()
        for (direction in LayoutDirection.entries) for (scale in listOf(1f, 1.5f)) {
            val measurer = TextMeasurer(createFontFamilyResolver(context), Density(1f, scale), direction)
            val reference = TextMeasurer(createFontFamilyResolver(context), Density(1f, scale), direction, cacheSize = 0)
            val style = TextStyle(fontSize = 20.sp, color = Color.Blue)
            for ((raw, collapsed) in listOf("ab     cd" to "ab cd", "ab     " to "ab", "abcdefghijk" to "abcdefghijk",
                "ab\ncd" to "ab cd", " A\t B  " to "A B", "漢字 👩‍💻   B" to "漢字 👩‍💻 B")) {
                val source = AnnotatedString(raw)
                for (mode in listOf(TWParagraphWhitespace.Pre, TWParagraphWhitespace.Nowrap)) {
                    val flow = paragraphColumnFlow(measurer, source, style, 50, count = 1, direction = direction, whitespace = mode)
                    val control = AnnotatedString(if (mode == TWParagraphWhitespace.Pre) raw else collapsed)
                    val native = reference.measure(control, style, softWrap = false, overflow = androidx.compose.ui.text.style.TextOverflow.Visible, constraints = Constraints(minWidth = 50, maxWidth = 50), layoutDirection = direction)
                    assertEquals(control, flow.layout.layoutInput.text)
                    assertFalse(flow.layout.layoutInput.softWrap)
                    assertEquals(androidx.compose.ui.text.style.TextOverflow.Visible, flow.layout.layoutInput.overflow)
                    assertEquals(native.lineCount, flow.layout.lineCount)
                    for (index in control.text.indices) assertEquals(native.getBoundingBox(index), flow.layout.getBoundingBox(index))
                    assertEquals(raw, source.text)
                }
            }
        }
    }

    @Test fun publicFactoryKeepsMappedSelectionCopyAndOverflowWithOneNativeView() {
        val raw = " A          B  abcdefghijk  "
        val b = raw.indexOf('B')
        val source = AnnotatedString.Builder(raw).apply {
            addStyle(SpanStyle(color = Color.Red, fontSize = 24.sp), b, b + 1)
            addLink(LinkAnnotation.Url("https://example.invalid/b"), b, b + 1)
            addLink(LinkAnnotation.Url("https://example.invalid/a"), raw.indexOf('A'), raw.indexOf('A') + 1)
        }.toAnnotatedString()
        val currentSource = mutableStateOf(source)
        val opened = mutableListOf<String>()
        val bounded = mutableStateOf(true)
        val mode = mutableStateOf<TWParagraphWhitespace?>(TWParagraphWhitespace.Pre)
        var logicalSize = androidx.compose.ui.unit.IntSize.Zero
        var referenceOrigin = Offset.Zero
        var referenceLayout: androidx.compose.ui.text.TextLayoutResult? = null
        val style = TextStyle(fontSize = 20.sp, color = Color.Black)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides LayoutDirection.Ltr,
                LocalUriHandler provides object : UriHandler { override fun openUri(uri: String) { opened.add(uri) } }) {
                Box(Modifier.requiredSize(300.dp, 600.dp).background(Color.White).testTag("whitespace-scene")) {
                    val sizing = if (bounded.value) Modifier.width(50.dp) else Modifier.wrapContentWidth(unbounded = true)
                    TW.Columns(currentSource.value, Modifier.offset(20.dp, 20.dp).then(sizing).onGloballyPositioned { logicalSize = it.size }, style,
                        count = 1, columnGap = 0.dp, whitespace = mode.value)
                    val display = if (mode.value == TWParagraphWhitespace.Nowrap) "A B abcdefghijk" else currentSource.value.text
                    val index = display.indexOf('B')
                    val control = AnnotatedString.Builder(display).apply {
                        addStyle(SpanStyle(color = Color.Red, fontSize = 24.sp), index, index + 1)
                        addLink(LinkAnnotation.Url("https://example.invalid/b"), index, index + 1)
                        addLink(LinkAnnotation.Url("https://example.invalid/a"), display.indexOf('A'), display.indexOf('A') + 1)
                    }.toAnnotatedString()
                    BasicText(control, Modifier.offset(20.dp, 320.dp).then(sizing)
                        .onGloballyPositioned { referenceOrigin = it.positionInWindow() }, style,
                        softWrap = mode.value == null,
                        overflow = if (mode.value == null) androidx.compose.ui.text.style.TextOverflow.Clip else androidx.compose.ui.text.style.TextOverflow.Visible,
                        onTextLayout = { referenceLayout = it })
                }
            }
        }
        fun locate(view: View): TWNativeParagraphColumnView? = (view as? TWNativeParagraphColumnView) ?: (view as? ViewGroup)?.let { group ->
            (0 until group.childCount).firstNotNullOfOrNull { locate(group.getChildAt(it)) }
        }
        val original = compose.runOnIdle { locate(compose.activity.window.decorView)!! }
        compose.runOnIdle {
            original.requestFocus(); original.selection = TextRange(b, b + 1)
            var singles = 0
            val detector = android.view.GestureDetector(compose.activity,
                object : android.view.GestureDetector.SimpleOnGestureListener() {
                    override fun onDown(event: android.view.MotionEvent) = true
                    override fun onSingleTapUp(event: android.view.MotionEvent): Boolean { singles++; return true }
                })
            val base = android.os.SystemClock.uptimeMillis()
            fun nativeTap(time: Long) {
                for ((action, offset) in listOf(android.view.MotionEvent.ACTION_DOWN to 0L, android.view.MotionEvent.ACTION_UP to 20L)) {
                    val event = android.view.MotionEvent.obtain(time, time + offset, action, 10f, 10f, 0)
                    detector.onTouchEvent(event); event.recycle()
                }
            }
            nativeTap(base); nativeTap(base + 100)
            assertEquals("Independent native GestureDetector must distinguish a close double-tap from two single taps", 1, singles)
            nativeTap(base + 100 + android.view.ViewConfiguration.getDoubleTapTimeout() + 1)
            assertEquals("Separated native single-tap positive must work", 2, singles)
            val cancel = android.view.MotionEvent.obtain(base, base, android.view.MotionEvent.ACTION_CANCEL, 0f, 0f, 0)
            detector.onTouchEvent(cancel); cancel.recycle()
            original.setOnTouchListener { _, event ->
                println("WHITESPACE_DELIVERY mode=${mode.value} action=${event.actionMasked} time=${event.eventTime} local=${event.x},${event.y}")
                false
            }
        }
        fun point(letter: Char, reference: Boolean): Pair<Offset, Offset> = compose.runOnIdle {
            val layout = if (reference) requireNotNull(referenceLayout) else original.flow.layout
            val index = layout.layoutInput.text.text.indexOf(letter)
            val local = layout.getBoundingBox(index).center + if (reference) Offset.Zero else original.flow.lineForOffset(index).translation
            val origin = if (reference) referenceOrigin else IntArray(2).also { original.getLocationInWindow(it) }.let { Offset(it[0].toFloat(), it[1].toFloat()) }
            (origin + local) to local
        }
        fun tap(window: Offset): Int {
            val before = compose.runOnIdle { opened.size }
            val scene = compose.onNodeWithTag("whitespace-scene")
            val origin = scene.fetchSemanticsNode().boundsInWindow.topLeft
            scene.performTouchInput { advanceEventTime(android.view.ViewConfiguration.getDoubleTapTimeout().toLong() + 1); click(window - origin) }
            return compose.runOnIdle { opened.size - before }
        }
        for (value in listOf(TWParagraphWhitespace.Pre, TWParagraphWhitespace.Nowrap, TWParagraphWhitespace.Pre, null, TWParagraphWhitespace.Nowrap)) {
            compose.runOnIdle { mode.value = value }
            compose.runOnIdle {
                assertSame(original, locate(compose.activity.window.decorView))
                assertTrue(original.hasFocus())
                val text = original.flow.layout.layoutInput.text
                assertEquals("B", text.text.substring(original.selection.min, original.selection.max))
                assertEquals("https://example.invalid/b", (text.getLinkAnnotations(original.selection.min, original.selection.max).single().item as LinkAnnotation.Url).url)
                assertTrue(text.spanStyles.any { it.start == original.selection.min && it.item.color == Color.Red })
                assertTrue(original.performAccessibilityAction(AccessibilityNodeInfo.ACTION_COPY, null))
                val clipboard = original.context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                assertEquals("B", clipboard.primaryClip!!.getItemAt(0).text.toString())
                val point = original.flow.layout.getBoundingBox(original.selection.min).center + original.flow.lineForOffset(original.selection.min).translation
                assertTrue(original.activateLink(point))
                assertEquals("https://example.invalid/b", opened.last())
                val selected = original.selection
                original.selection = TextRange(selected.end)
                val root = compose.activity.window.decorView
                val image = android.graphics.Bitmap.createBitmap(root.width, root.height, android.graphics.Bitmap.Config.ARGB_8888)
                root.draw(android.graphics.Canvas(image))
                val location = IntArray(2); original.getLocationInWindow(location)
                assertTrue("Actual origin=${location.toList()} and reference=$referenceOrigin must be inside ${image.width}x${image.height}",
                    location[0] >= 0 && location[1] >= 0 && referenceOrigin.x >= 0 && referenceOrigin.y >= 0 &&
                        location[0] + 250 <= image.width && referenceOrigin.x.toInt() + 250 <= image.width &&
                        location[1] + 200 <= image.height && referenceOrigin.y.toInt() + 200 <= image.height)
                val origin = original.flow.physicalBounds?.let { Offset(location[0] - it.left, location[1] - it.top) }
                    ?: Offset(location[0].toFloat(), location[1].toFloat())
                assertEquals("Native physical overflow must not grow logical width", 50, logicalSize.width)
                assertEquals("Native physical overflow must not grow logical height", original.flow.run.height, logicalSize.height)
                val expected = requireNotNull(referenceLayout)
                assertEquals(expected.layoutInput.text, original.flow.layout.layoutInput.text)
                assertEquals(expected.lineCount, original.flow.layout.lineCount)
                var inkBeyondColumn = 0
                var different = 0
                for (y in 0 until 200) for (x in 0 until 250) {
                    val a = image.getPixel(origin.x.toInt() + x, origin.y.toInt() + y)
                    val e = image.getPixel(referenceOrigin.x.toInt() + x, referenceOrigin.y.toInt() + y)
                    if (x > 50 && e != android.graphics.Color.WHITE) inkBeyondColumn++
                    if (a != e) different++
                }
                image.recycle()
                original.selection = selected
                assertEquals(selected, original.selection)
                assertEquals("B", text.text.substring(original.selection.min, original.selection.max))
                if (value != null) assertTrue("Independent BasicText must actually paint overflowing glyphs", inkBeyondColumn > 20)
                assertEquals("Public factory native pixels must match independent BasicText, mode=$value", 0, different)
                assertEquals(raw, source.text)
            }
            val saved = compose.runOnIdle { original.selection }
            assertEquals("Native in-bounds link positive must receive the actual single tap, mode=$value", 1, tap(point('A', false).first))
            assertEquals("BasicText in-bounds link positive must receive the actual single tap, mode=$value", 1, tap(point('A', true).first))
            val ownB = point('B', false)
            val nativeB = point('B', true)
            if (value == TWParagraphWhitespace.Pre) {
                assertTrue("Owned link glyph must actually be outside logical50", ownB.second.x > 50)
                assertTrue("Independent native link glyph must actually be outside logical50", nativeB.second.x > 50)
            }
            val ownClicks = tap(ownB.first)
            val referenceClicks = tap(nativeB.first)
            println("WHITESPACE_TAP mode=$value ownLocal=${ownB.second} referenceLocal=${nativeB.second} own=$ownClicks native=$referenceClicks")
            assertEquals("Visible overflow must not lose native link hit behavior, mode=$value", referenceClicks, ownClicks)
            compose.runOnIdle {
                assertTrue(original.requestFocus())
                original.selection = saved
                assertEquals(saved, original.selection)
                assertEquals("B", original.flow.layout.layoutInput.text.text.substring(saved.min, saved.max))
            }
        }
        compose.runOnIdle { bounded.value = false; mode.value = TWParagraphWhitespace.Nowrap }
        val collapsedIdeal = compose.runOnIdle {
            assertSame(original, locate(compose.activity.window.decorView))
            assertEquals(requireNotNull(referenceLayout).size.width, logicalSize.width)
            assertEquals(logicalSize.width, original.flow.width)
            assertEquals("B", original.flow.layout.layoutInput.text.text.substring(original.selection.min, original.selection.max))
            logicalSize.width
        }
        compose.runOnIdle { mode.value = TWParagraphWhitespace.Pre }
        compose.runOnIdle {
            assertSame(original, locate(compose.activity.window.decorView))
            assertEquals(requireNotNull(referenceLayout).size.width, logicalSize.width)
            assertEquals(logicalSize.width, original.flow.width)
            assertTrue("Preserved whitespace must contribute to native no-wrap ideal width", logicalSize.width > collapsedIdeal)
            assertEquals("B", original.flow.layout.layoutInput.text.text.substring(original.selection.min, original.selection.max))
        }
        compose.runOnIdle { bounded.value = true; mode.value = TWParagraphWhitespace.Nowrap }
        val beforeReplacement = compose.runOnIdle { original.flow.layout.layoutInput.text.text }
        val replacedRaw = raw.replace("          ", "           ")
        val replaced = AnnotatedString.Builder(replacedRaw).apply {
            val index = replacedRaw.indexOf('B')
            addStyle(SpanStyle(color = Color.Red, fontSize = 24.sp), index, index + 1)
            addLink(LinkAnnotation.Url("https://example.invalid/b"), index, index + 1)
            addLink(LinkAnnotation.Url("https://example.invalid/a"), replacedRaw.indexOf('A'), replacedRaw.indexOf('A') + 1)
        }.toAnnotatedString()
        compose.runOnIdle { currentSource.value = replaced }
        compose.runOnIdle {
            assertSame(original, locate(compose.activity.window.decorView))
            assertEquals(beforeReplacement, original.flow.layout.layoutInput.text.text)
            assertEquals(replacedRaw, original.flow.whitespaceMapping!!.original)
            val node = original.createAccessibilityNodeInfo()
            assertEquals("Real original-source replacement remains distinguishable from unchanged display text", -1, node.textSelectionStart)
            assertEquals(-1, node.textSelectionEnd)
            assertEquals(raw, source.text)
        }
    }
}
