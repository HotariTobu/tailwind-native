package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageShader
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.abs
import kotlin.math.roundToInt

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class BackgroundTextTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val patternColors = listOf(Color.Red, Color.Green, Color.Blue, Color.Yellow)
    private fun pattern(): ShaderBrush {
        val bitmap = Bitmap.createBitmap(8, 4, Bitmap.Config.ARGB_8888)
        val colors = intArrayOf(android.graphics.Color.RED, android.graphics.Color.GREEN, android.graphics.Color.BLUE, android.graphics.Color.YELLOW)
        for (y in 0..3) for (x in 0..7) bitmap.setPixel(x, y, colors[x / 2])
        return ShaderBrush(ImageShader(bitmap.asImageBitmap(), TileMode.Repeated, TileMode.Repeated))
    }

    @Test fun nativeGlyphClippingAnchorsGradientsAndImagesAcrossFontScalingAndRTL() {
        val image = pattern()
        val gradient = Brush.horizontalGradient(listOf(Color.Red, Color.Blue))
        val nativeRedShader = Brush.horizontalGradient(listOf(Color.Red, Color.Red))
        val imageMode = mutableStateOf(false)
        val rangeStyle = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val fontScale = mutableStateOf(1f)
        val box = Rect(12f, 6f, 152f, 96f)
        val text = "ABCD\nABCD"
        compose.setContent {
            val brush = if (imageMode.value) image else gradient
            val base = TextStyle(color = Color.Black, fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Black, fontSize = 32.sp)
            val annotated = if (rangeStyle.value) AnnotatedString(text,
                listOf(AnnotatedString.Range(SpanStyle(color = Color.Transparent).bgClipText(brush, paintBox = box), 0, text.length))) else AnnotatedString(text)
            CompositionLocalProvider(LocalDensity provides Density(1f, fontScale.value), LocalLayoutDirection provides
                if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Column {
                    BasicText(annotated, Modifier.size(200.dp, 120.dp).background(Color.White).testTag("actual"),
                        style = if (rangeStyle.value) base else base.copy(color = Color.Transparent).bgClipText(brush, paintBox = box))
                    BasicText(text, Modifier.size(200.dp, 120.dp).background(Color.White).testTag("mask"), style = base)
                    BasicText(text, Modifier.size(200.dp, 120.dp).background(Color.White).testTag("native-baseline"),
                        style = base.copy(brush = nativeRedShader, alpha = 1f))
                    Box(Modifier.size(140.dp, 90.dp).background(brush).testTag("paint"))
                }
            }
        }
        for (images in listOf(false, true)) for (span in listOf(false, true)) for (rightToLeft in listOf(false, true)) for (scale in listOf(1f, 1.5f)) {
            compose.runOnIdle { imageMode.value = images; rangeStyle.value = span; rtl.value = rightToLeft; fontScale.value = scale }
            val a = compose.onNodeWithTag("actual").fetchSemanticsNode().boundsInWindow
            val m = compose.onNodeWithTag("mask").fetchSemanticsNode().boundsInWindow
            val p = compose.onNodeWithTag("paint").fetchSemanticsNode().boundsInWindow
            val native = compose.onNodeWithTag("native-baseline").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    fun color(left: Float, top: Float, x: Int, y: Int) = Color(bitmap.getPixel((left + x).roundToInt(), (top + y).roundToInt()))
                    var inside = 0; var outside = 0; var mismatch = 0; var first = ""
                    var nativeEdgeDifferences = 0
                    for (y in 0..<120) for (x in 0..<200) {
                        val black = color(m.left, m.top, x, y).red
                        val shader = color(native.left, native.top, x, y).green
                        if (black > 2f/255 && black < 253f/255 && abs(black - shader) > 3f/255) nativeEdgeDifferences++
                    }
                    assertTrue("The raw native shader/black glyph control must demonstrate the edge-AA difference", nativeEdgeDifferences > 0)
                    fun maskPixel(x: Int, y: Int): Color? = if (x in 0..<200 && y in 0..<120) color(m.left, m.top, x, y) else null
                    for (y in 0..<120) for (x in 0..<200) {
                        val nearInk = (-1..1).any { dy -> (-1..1).any { dx -> maskPixel(x + dx, y + dy)?.let {
                            it.red < 254f/255 || it.green < 254f/255 || it.blue < 254f/255 } ?: false } }
                        val core = (-1..1).all { dy -> (-1..1).all { dx -> maskPixel(x + dx, y + dy)?.let {
                            it.red < 2f/255 && it.green < 2f/255 && it.blue < 2f/255 } ?: false } }
                        if (!core && nearInk) continue
                        val actual = color(a.left, a.top, x, y)
                        val localX = x - box.left.toInt()
                        val paint = if (images) patternColors[((localX % 8 + 8) % 8) / 2]
                            else if (localX < 0) Color.Red else if (localX >= 140) Color.Blue
                            else color(p.left, p.top, localX, 45)
                        val expected = if (core) paint else Color.White
                        if (core) inside++ else outside++
                        if (abs(actual.red - expected.red) > 3f/255 || abs(actual.green - expected.green) > 3f/255 || abs(actual.blue - expected.blue) > 3f/255) {
                            mismatch++
                            if (first.isEmpty()) first = "x=$x y=$y actual=$actual expected=$expected"
                        }
                    }
                    // Native shader and black text use different edge antialiasing. Inspect opaque glyph
                    // interiors and all pixels outside the one-pixel-expanded native mask instead.
                    assertTrue("images=$images span=$span rtl=$rightToLeft scale=$scale mismatches=$mismatch $first", mismatch == 0)
                    assertTrue("inside=$inside outside=$outside", inside > 100 && outside > 1000)
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun partialRangeKeepsNativeOutsideStylesAndParagraphPaintCoordinates() {
        val active = mutableStateOf(true)
        val rtl = mutableStateOf(false)
        val scale = mutableStateOf(1f)
        val colors = listOf(Color.Red.copy(alpha = 0.7f), Color.Blue.copy(alpha = 0.9f))
        val source = Brush.horizontalGradient(colors)
        val box = Rect(12f, 0f, 152f, 90f)
        // Independent public native Brush coordinates; no adapter or internal shader state.
        val reference = Brush.linearGradient(colors, Offset(box.left, 0f), Offset(box.right, 0f))
        val nativeTranslated = object : ShaderBrush() {
            override fun createShader(size: Size): android.graphics.Shader {
                val native = (Brush.horizontalGradient(colors) as ShaderBrush).createShader(box.size)
                native.setLocalMatrix(android.graphics.Matrix().apply { setTranslate(box.left, box.top) })
                return native
            }
        }
        val range = SpanStyle(color = Color.Magenta, fontWeight = FontWeight.Black, fontSize = 32.sp,
            textDecoration = TextDecoration.Underline)
        val text = "LEFT אבגד RIGHT"
        fun linkedText(style: SpanStyle): AnnotatedString = AnnotatedString.Builder(text).apply {
            addStyle(style, 5, 9)
            addLink(LinkAnnotation.Url("https://example.com/native-background", TextLinkStyles(
                style = SpanStyle(color = Color(0xFF254030), textDecoration = TextDecoration.Underline))), 0, 4)
        }.toAnnotatedString()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, scale.value), LocalLayoutDirection provides
                if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Column {
                    val actual = range.bgClipText(source, active.value, box)
                    val expected = if (active.value) range.copy(brush = reference, alpha = 1f) else range
                    val base = TextStyle(color = Color(0xFF254030), fontFamily = FontFamily.Monospace, fontSize = 24.sp)
                    BasicText(linkedText(actual),
                        Modifier.size(320.dp, 90.dp).background(Color.White).testTag("partial-actual"), style = base)
                    BasicText(linkedText(expected),
                        Modifier.size(320.dp, 90.dp).background(Color.White).testTag("partial-native"), style = base)
                    val translated = if (active.value) range.copy(brush = nativeTranslated, alpha = 1f) else range
                    BasicText(linkedText(translated),
                        Modifier.size(320.dp, 90.dp).background(Color.White).testTag("partial-translated"), style = base)
                    BasicText(AnnotatedString(text, listOf(AnnotatedString.Range(range.copy(color = Color.Black), 5, 9))),
                        Modifier.size(320.dp, 90.dp).background(Color.White).testTag("partial-mask"),
                        style = base.copy(color = Color.Transparent))
                }
            }
        }
        for (enabled in listOf(true, false)) for (rightToLeft in listOf(false, true)) for (fontScale in listOf(1f, 1.5f)) {
            compose.runOnIdle { active.value = enabled; rtl.value = rightToLeft; scale.value = fontScale }
            val actual = compose.onNodeWithTag("partial-actual").fetchSemanticsNode().boundsInWindow
            val native = compose.onNodeWithTag("partial-native").fetchSemanticsNode().boundsInWindow
            val translated = compose.onNodeWithTag("partial-translated").fetchSemanticsNode().boundsInWindow
            val mask = compose.onNodeWithTag("partial-mask").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    var ink = 0
                    var mismatch = 0
                    var first = ""
                    var translatedDifferences = 0
                    var coreDifferences = 0
                    var maskInkSamples = 0
                    var coreSamples = 0
                    var paintedCoreSamples = 0
                    var outsideDifferences = 0
                    fun isMaskInk(x: Int, y: Int): Boolean = x in 0..<320 && y in 0..<90 &&
                        bitmap.getPixel((mask.left + x).roundToInt(), (mask.top + y).roundToInt()) != android.graphics.Color.WHITE
                    fun isMaskCore(x: Int, y: Int): Boolean = x in 0..<320 && y in 0..<90 &&
                        bitmap.getPixel((mask.left + x).roundToInt(), (mask.top + y).roundToInt()) == android.graphics.Color.BLACK
                    for (y in 0..<90) for (x in 0..<320) {
                        val a = bitmap.getPixel((actual.left + x).roundToInt(), (actual.top + y).roundToInt())
                        val b = bitmap.getPixel((native.left + x).roundToInt(), (native.top + y).roundToInt())
                        val c = bitmap.getPixel((translated.left + x).roundToInt(), (translated.top + y).roundToInt())
                        if (a != c) translatedDifferences++
                        val core = (-1..1).all { dy -> (-1..1).all { dx -> isMaskCore(x + dx, y + dy) } }
                        val near = (-1..1).any { dy -> (-1..1).any { dx -> isMaskInk(x + dx, y + dy) } }
                        if (isMaskInk(x, y)) maskInkSamples++
                        if (core) {
                            coreSamples++
                            if (b != android.graphics.Color.WHITE) paintedCoreSamples++
                        }
                        if (a != b) {
                            if (core) coreDifferences++
                            if (!near) outsideDifferences++
                            mismatch++
                            if (first.isEmpty()) first = "x=$x y=$y expected=${Color(b)} actual=${Color(a)}"
                        }
                        if (b != android.graphics.Color.WHITE) ink++
                    }
                    println("PARTIAL active=$enabled rtl=$rightToLeft scale=$fontScale differences=$mismatch translated=$translatedDifferences coreDifferences=$coreDifferences outsideDifferences=$outsideDifferences maskInk=$maskInkSamples coreSamples=$coreSamples paintedCoreSamples=$paintedCoreSamples $first")
                    assertEquals("Public native local-matrix shader control", 0, translatedDifferences)
                    assertEquals("Opaque native glyph interiors", 0, coreDifferences)
                    assertEquals("All pixels outside the expanded partial-range mask", 0, outsideDifferences)
                    assertTrue("Native partial-range glyph interiors must actually paint: active=$enabled rtl=$rightToLeft scale=$fontScale maskInk=$maskInkSamples coreSamples=$coreSamples paintedCoreSamples=$paintedCoreSamples", coreSamples > 0 && paintedCoreSamples == coreSamples)
                    assertTrue("Native text must actually paint", ink > 100)
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun anchoringDoesNotMutateTheCallersNativeShaderAndInactiveVariantsPreserveStyles() {
        val source = android.graphics.LinearGradient(0f, 0f, 140f, 0f, android.graphics.Color.RED,
            android.graphics.Color.BLUE, android.graphics.Shader.TileMode.CLAMP)
        val brush = ShaderBrush(source)
        brush.applyTo(Size(140f, 90f), Paint(), 1f)
        val before = android.graphics.Matrix().also { source.getLocalMatrix(it) }
        val style = TextStyle(color = Color.Transparent, fontSize = 26.sp)
        assertSame(style, style.bgClipText(brush, false, Rect(Float.NaN, 0f, 1f, 1f)))
        val span = SpanStyle(color = Color.Blue, fontSize = 28.sp)
        assertSame(span, span.bgClipText(brush, false))
        val painted = style.bgClipText(brush, paintBox = Rect(12f, 6f, 152f, 96f))
        assertEquals(painted, style.bgClipText(brush, paintBox = Rect(12f, 6f, 152f, 96f)))
        requireNotNull(painted.brush).applyTo(Size(200f, 120f), Paint(), 1f)
        val after = android.graphics.Matrix().also { source.getLocalMatrix(it) }
        val a = FloatArray(9); val b = FloatArray(9); before.getValues(a); after.getValues(b)
        assertArrayEquals(a, b, 0f)
        assertEquals(1f, painted.alpha, 0f)
        assertEquals(26.sp, painted.fontSize)
        val empty = style.bgClipText(brush, paintBox = Rect.Zero)
        assertEquals(null, empty.brush)
        assertEquals(Color.Transparent, empty.color)
    }

    @Test fun editingKeepsTheSameNativeIMECompositionSelectionAndSourceText() {
        val image = pattern()
        val gradient = Brush.horizontalGradient(listOf(Color.Red, Color.Blue))
        val mode = mutableStateOf(0)
        val active = mutableStateOf(true)
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kept")
            val brush = if (mode.value == 0) gradient else image
            val box = if (mode.value == 2) Rect.Zero else Rect(12f, 6f, 152f, 96f)
            InterceptPlatformTextInput(interceptor) {
                BasicTextField(input, Modifier.size(200.dp, 100.dp).testTag("input"),
                    textStyle = TextStyle(color = Color.Black, fontSize = 26.sp).bgClipText(brush, active.value, box))
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        val original = input
        val connection = compose.runOnIdle { requireNotNull(request).createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        for (kind in 0..2) for (enabled in listOf(false, true)) {
            compose.runOnIdle { mode.value = kind; active.value = enabled }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K仮t")
            assertTrue(compose.onNodeWithTag("input").fetchSemanticsNode().config.getOrNull(SemanticsProperties.TextCompositionRange) != null)
            compose.runOnIdle {
                assertSame(original, input)
                assertEquals(TextRange(2), input.selection)
                assertEquals("K仮", connection.getTextBeforeCursor(100, 0).toString())
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("K変換t", input.text.toString()); assertTrue(connection.commitText("確", 1)) }
        compose.onNodeWithTag("input").assertTextEquals("K確t")
    }
}
