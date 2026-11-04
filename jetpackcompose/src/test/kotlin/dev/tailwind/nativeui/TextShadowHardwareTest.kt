package dev.tailwind.nativeui

import android.view.inputmethod.EditorInfo
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.text.withLink
import kotlinx.coroutines.awaitCancellation
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.foundation.text.input.insert
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.HardwareRenderer
import android.graphics.PixelFormat
import android.graphics.RenderNode
import android.media.ImageReader
import android.view.View
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.foundation.OverscrollEffect
import androidx.compose.foundation.overscroll
import androidx.compose.foundation.rememberPlatformOverscrollFactory
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.remember
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.InternalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.graphics.drawscope.Fill
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.layout.AlignmentLine
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implements
import org.robolectric.annotation.GraphicsMode

@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TextShadowHardwareTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private var callerTransformations = 0
    private fun checkTransformationBound() {
        callerTransformations++
        check(callerTransformations < 500) { "Native shadow parameter composition failed to settle; caller transformations=$callerTransformations" }
    }


    @OptIn(InternalComposeUiApi::class)
    private fun invalidateLayers(view: View) {
        (view as? ViewRootForTest)?.invalidateDescendants()
        if (view is ViewGroup) for (index in 0 until view.childCount) invalidateLayers(view.getChildAt(index))
        view.invalidate()
    }

    private fun captureHardware(): Bitmap {
        val view = compose.activity.window.decorView
        invalidateLayers(view)
        val node = RenderNode("TailwindNative.nativeTextShadow.hardware")
        node.setPosition(0, 0, view.width, view.height)
        val recording = node.beginRecording()
        assertTrue("the control must be recorded on a real hardware Canvas", recording.isHardwareAccelerated)
        try { view.draw(recording) } finally { node.endRecording() }
        val reader = ImageReader.newInstance(view.width, view.height, PixelFormat.RGBA_8888, 1)
        val renderer = HardwareRenderer()
        try {
            renderer.setSurface(reader.surface)
            renderer.setContentRoot(node)
            renderer.createRenderRequest().syncAndDraw()
            val image = requireNotNull(reader.acquireNextImage())
            try {
                val plane = image.planes[0]
                return Bitmap.createBitmap(plane.rowStride / plane.pixelStride, image.height, Bitmap.Config.ARGB_8888)
                    .also { it.copyPixelsFromBuffer(plane.buffer) }
            } finally { image.close() }
        } finally {
            renderer.setContentRoot(null)
            node.discardDisplayList()
            renderer.destroy()
            reader.close()
        }
    }

    @Test fun callbackNativeTextFirstBackgroundKeepsHardware() = compareNativeHardware(false, true)
    @Test fun callbackNativeTextLastBackgroundKeepsHardware() = compareNativeHardware(false, false)
    @Test fun callbackNativeInputFirstBackgroundKeepsHardware() = compareNativeHardware(true, true)
    @Test fun callbackNativeInputLastBackgroundKeepsHardware() = compareNativeHardware(true, false)

    private fun compareNativeHardware(editable: Boolean, before: Boolean) {
        val active = mutableStateOf(false)
        val observedHardware = mutableListOf<Boolean>()
        var textLayout: (() -> TextLayoutResult?)? = null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val state = rememberTextFieldState("H")
                val base = Modifier.width(180.dp).height(80.dp)
                val effect = Modifier.graphicsLayer { renderEffect = BlurEffect(4f, 4f, TileMode.Decal) }
                val complete = if (before) base.bg(Color.White).then(effect) else base.then(effect).bg(Color.White)
                val style = TextStyle(color = Color.Black, fontSize = 30.sp)
                val modifier = TW.textShadowMask(complete, { textLayout?.invoke() }, style,
                    listOf(TW.TextShadow(Color.Blue, x = 100), TW.TextShadow(Color.Red, x = 140)), active = active.value)
                val observed = modifier.drawWithContent {
                    observedHardware += drawContext.canvas.nativeCanvas.isHardwareAccelerated
                    drawContent()
                }.testTag("native-effect")
                if (editable) BasicTextField(state, observed, textStyle = style, onTextLayout = { textLayout = it })
                else BasicText("H", observed, style, onTextLayout = { result -> textLayout = { result } })
            }
        }
        run {
            compose.runOnIdle { active.value = false }
            compose.waitForIdle()
            val bounds = compose.onNodeWithTag("native-effect").fetchSemanticsNode().boundsInWindow
            val baseline = compose.runOnIdle {
                observedHardware.clear()
                val bitmap = captureHardware()
                try {
                    assertTrue("unmodified native text uses hardware rendering", observedHardware.any { it })
                    (0 until 60).flatMap { y -> (0 until 65).map { x -> bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y) } }
                } finally { bitmap.recycle() }
            }
            assertTrue("native BlurEffect must produce a visible blurred glyph", baseline.count { android.graphics.Color.red(it) in 20..230 } > 100)
            compose.runOnIdle { active.value = true }
            compose.waitForIdle()
            val shadowed = compose.runOnIdle {
                observedHardware.clear()
                val bitmap = captureHardware()
                try {
                    var colored = 0
                    for (y in 0 until 60) for (x in 95 until 175) {
                        val pixel = bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y)
                        if (android.graphics.Color.blue(pixel) - android.graphics.Color.green(pixel) > 40) colored++
                    }
                    assertTrue("callback mask must paint an actual shadow on hardware", colored > 20)
                    (0 until 60).flatMap { y -> (0 until 65).map { x -> bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y) } }
                } finally { bitmap.recycle() }
            }
            assertEquals("native BlurEffect foreground must remain pixel-exact: input=$editable shadowBeforeLayer=$before", baseline, shadowed)
            compose.runOnIdle { assertTrue("text shadows must preserve the native hardware Canvas", observedHardware.any { it }) }
        }
    }
    @Test fun callbackNativeInputScrollOriginAndViewportMatchHardwareGlyphs() {
        val active = mutableStateOf(false)
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        lateinit var scroll: androidx.compose.foundation.ScrollState
        var textLayout: (() -> TextLayoutResult?)? = null
        var firstBaseline = AlignmentLine.Unspecified
        val source = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        val focus = FocusRequester()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                state = rememberTextFieldState(source)
                scroll = rememberScrollState()
                Box(Modifier.width(180.dp).height(90.dp).bg(Color.White)) {
                    val complete = Modifier.width(80.dp).height(45.dp).focusRequester(focus).onPlaced { firstBaseline = it[FirstBaseline] }
                    val style = TextStyle(color = if (active.value) Color.Transparent else Color.Black, fontSize = 30.sp)
                    val shadow = TW.textShadowMask(complete,
                        { textLayout?.invoke() },
                        style, listOf(TW.TextShadow(Color.Blue)), origin = { Offset(-scroll.value.toFloat(), firstBaseline - requireNotNull(textLayout?.invoke()).firstBaseline) },
                        clipToBounds = true, active = active.value)
                    BasicTextField(state, shadow.testTag("scrolled-callback"),
                        textStyle = style,
                        lineLimits = androidx.compose.foundation.text.input.TextFieldLineLimits.SingleLine,
                        scrollState = scroll, cursorBrush = SolidColor(Color.Transparent), onTextLayout = { textLayout = it })
                }
            }
        }
        val original = state
        compose.runOnIdle { focus.requestFocus() }
        compose.waitForIdle()
        for (position in listOf(0, source.length, source.length / 2)) {
            compose.runOnIdle { active.value = false }
            compose.onNodeWithTag("scrolled-callback").performTextInputSelection(TextRange(position))
            compose.waitForIdle()
            val bounds = compose.onNodeWithTag("scrolled-callback").fetchSemanticsNode().boundsInWindow
            val native = compose.runOnIdle {
                assertTrue("native input exposes its actual first baseline", firstBaseline != AlignmentLine.Unspecified)
                val bitmap = captureHardware()
                try { (0 until 70).flatMap { y -> (0 until 130).map { x -> bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y) } } }
                finally { bitmap.recycle() }
            }
            val beforeScroll = scroll.value
            if (position == source.length) assertTrue("the standard field really scrolls", beforeScroll > 0)
            compose.runOnIdle { active.value = true }
            compose.waitForIdle()
            compose.onNodeWithTag("scrolled-callback").assertIsFocused().assertTextEquals(source)
            val painted = compose.runOnIdle {
                assertTrue(original === state)
                assertEquals(TextRange(position), state.selection)
                assertEquals("mask wiring must not change the native scroll", beforeScroll, scroll.value)
                val bitmap = captureHardware()
                try { (0 until 70).flatMap { y -> (0 until 130).map { x -> bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y) } } }
                finally { bitmap.recycle() }
            }
            fun inkBounds(pixels: List<Int>, blue: Boolean): String {
                val ink = pixels.indices.filter { if (blue) android.graphics.Color.green(pixels[it]) < 100 && android.graphics.Color.blue(pixels[it]) > 200 else android.graphics.Color.red(pixels[it]) < 100 }
                return if (ink.isEmpty()) "empty" else "${ink.minOf { it % 130 }},${ink.minOf { it / 130 }}..${ink.maxOf { it % 130 }},${ink.maxOf { it / 130 }} count=${ink.size}"
            }
            println("ORIGIN cursor=$position scroll=$beforeScroll nativeBaseline=$firstBaseline paragraphBaseline=${textLayout?.invoke()?.firstBaseline} paragraphSize=${textLayout?.invoke()?.size} nativeInk=${inkBounds(native, false)} maskInk=${inkBounds(painted, true)}")
            for ((label, pixels) in listOf("native" to native, "mask" to painted)) {
                val png = Bitmap.createBitmap(pixels.toIntArray(), 130, 70, Bitmap.Config.ARGB_8888)
                try { java.io.File("/tmp/tailwind-native-callback-origin-$position-$label.png").outputStream().use { png.compress(Bitmap.CompressFormat.PNG, 100, it) } }
                finally { png.recycle() }
            }
            var glyphPixels = 0
            for (y in 0 until 70) for (x in 0 until 130) {
                val a = native[y * 130 + x]; val b = painted[y * 130 + x]
                if (x < 80 && y < 45) {
                    assertTrue("native glyph origin must match callback shadow at ($x,$y) cursor=$position native=${android.graphics.Color.red(a)},${android.graphics.Color.green(a)},${android.graphics.Color.blue(a)} mask=${android.graphics.Color.red(b)},${android.graphics.Color.green(b)},${android.graphics.Color.blue(b)}", kotlin.math.abs(android.graphics.Color.red(a) - android.graphics.Color.red(b)) <= 2)
                    assertTrue(kotlin.math.abs(android.graphics.Color.green(a) - android.graphics.Color.green(b)) <= 2)
                    assertEquals(255, android.graphics.Color.blue(b))
                    if (android.graphics.Color.red(a) < 100) glyphPixels++
                } else assertEquals("the native input viewport remains clipped", android.graphics.Color.WHITE, b)
            }
            assertTrue("compare actual visible native glyphs", glyphPixels > 50)
        }
    }

    @Test
    @Config(shadows = [FrameworkEdgeEffectShadow::class])
    fun callbackNativeOverscrollAncestorKeepsVisibleHardwareStretch() {
        assertTrue("platform animations must be enabled for a real stretch baseline", android.animation.ValueAnimator.areAnimatorsEnabled())
        val standalone = android.widget.EdgeEffect(compose.activity)
        standalone.setSize(180, 120)
        assertTrue("the real framework EdgeEffect must accept a pull", standalone.onPullDistance(.5f, .5f) > 0f)
        assertTrue(standalone.distance > 0f)
        lateinit var nativeEffect: OverscrollEffect
        lateinit var callbackEffect: OverscrollEffect
        var layout: TextLayoutResult? = null
        val hardware = mutableListOf<Boolean>()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val factory = rememberPlatformOverscrollFactory()
                nativeEffect = remember(factory) { factory.createOverscrollEffect() }
                callbackEffect = remember(factory) { factory.createOverscrollEffect() }
                val style = TextStyle(color = Color.Black, fontSize = 30.sp)
                Column {
                    Box(Modifier.width(180.dp).height(120.dp).bg(Color.White).overscroll(nativeEffect).testTag("native-edge")) {
                        BasicText("H", Modifier.padding(start = 20.dp, top = 40.dp)
                            .drawWithContent { hardware += drawContext.canvas.nativeCanvas.isHardwareAccelerated; drawContent() }, style)
                    }
                    Box(Modifier.width(180.dp).height(120.dp).bg(Color.White).overscroll(callbackEffect).testTag("callback-edge")) {
                        BasicText("H", TW.textShadowMask(Modifier.padding(start = 20.dp, top = 40.dp), { layout }, style, listOf(TW.TextShadow(Color.Blue, x = 100)))
                            .drawWithContent { hardware += drawContext.canvas.nativeCanvas.isHardwareAccelerated; drawContent() },
                            style, onTextLayout = { checkTransformationBound(); layout = it })
                    }
                }
            }
        }
        val nativeBounds = compose.onNodeWithTag("native-edge").fetchSemanticsNode().boundsInWindow
        val callbackBounds = compose.onNodeWithTag("callback-edge").fetchSemanticsNode().boundsInWindow
        fun crop(bitmap: Bitmap, left: Float, top: Float): List<Int> =
            (0 until 120).flatMap { y -> (0 until 80).map { x -> bitmap.getPixel(left.roundToInt() + x, top.roundToInt() + y) } }
        val initial = compose.runOnIdle {
            val bitmap = captureHardware()
            try { crop(bitmap, nativeBounds.left, nativeBounds.top) } finally { bitmap.recycle() }
        }
        compose.runOnIdle {
            hardware.clear()
            nativeEffect.applyToScroll(Offset(0f, 60f), NestedScrollSource.UserInput) { Offset.Zero }
            callbackEffect.applyToScroll(Offset(0f, 60f), NestedScrollSource.UserInput) { Offset.Zero }
            assertTrue("native overscroll must have actual pull tension", nativeEffect.isInProgress)
            assertTrue(callbackEffect.isInProgress)
            // Capture immediately: an intervening software traversal ends platform stretch.
            val bitmap = captureHardware()
            try {
                val native = crop(bitmap, nativeBounds.left, nativeBounds.top)
                val callback = crop(bitmap, callbackBounds.left, callbackBounds.top)
                assertTrue("the native hardware stretch must actually change glyph pixels", initial.zip(native).count { it.first != it.second } > 30)
                fun firstInkY(pixels: List<Int>) = pixels.indices.filter { android.graphics.Color.red(pixels[it]) < 100 }.minOf { it / 80 }
                assertTrue("top-edge stretch must visibly displace native glyphs", firstInkY(native) > firstInkY(initial))
                assertEquals("callback shadows preserve actual native stretched foreground pixels", native, callback)
                assertTrue("native stretch foreground stays on hardware", hardware.isNotEmpty() && hardware.all { it })
                assertTrue(nativeEffect.isInProgress && callbackEffect.isInProgress)
            } finally { bitmap.recycle() }
        }
    }

    @Test fun independentNativeMaskFollowsCurrentStrokeLocalFillAndDecorationsWithoutBackgroundShadow() {
        val mode = mutableStateOf(0)
        var sourceLayout: TextLayoutResult? = null
        val source = buildAnnotatedString {
            withStyle(SpanStyle(drawStyle = Fill, textDecoration = TextDecoration.None, background = Color.Red)) { append("A") }
            append(" A")
        }
        val reference = AnnotatedString(source.text,
            spanStyles = source.spanStyles.map { AnnotatedString.Range(it.item.copy(background = Color.Transparent), it.start, it.end, it.tag) })
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val style = TextStyle(color = Color.Transparent, fontSize = 30.sp,
                    drawStyle = when (mode.value) { 1 -> Stroke(4f); 2 -> Stroke(2f); else -> Fill },
                    textDecoration = when (mode.value) {
                        1 -> TextDecoration.Underline
                        2 -> TextDecoration.combine(listOf(TextDecoration.Underline, TextDecoration.LineThrough))
                        else -> TextDecoration.None
                    })
                Column {
                    BasicText(reference, Modifier.width(200.dp).height(80.dp).bg(Color.White).testTag("style-reference"),
                        style.copy(color = Color.Black))
                    BasicText(source, TW.textShadowMask(Modifier.width(200.dp).height(80.dp).bg(Color.White),
                        { sourceLayout }, style, listOf(TW.TextShadow(Color.Blue, x = 100)))
                        .testTag("style-source"), style, onTextLayout = { sourceLayout = it })
                }
            }
        }
        for (value in listOf(0, 1, 2, 0, 2, 1)) {
            compose.runOnIdle { mode.value = value }
            compose.waitForIdle()
            val referenceBounds = compose.onNodeWithTag("style-reference").fetchSemanticsNode().boundsInWindow
            val sourceBounds = compose.onNodeWithTag("style-source").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val bitmap = captureHardware()
                try {
                    var ink = 0
                    for (y in 0 until 65) for (x in 0 until 80) {
                        val expected = bitmap.getPixel(referenceBounds.left.roundToInt() + x, referenceBounds.top.roundToInt() + y)
                        val actual = bitmap.getPixel(sourceBounds.left.roundToInt() + x + 100, sourceBounds.top.roundToInt() + y)
                        assertTrue("current native Stroke/Fill/span/decoration coverage mode=$value at($x,$y)", kotlin.math.abs(android.graphics.Color.red(expected) - android.graphics.Color.red(actual)) <= 2)
                        assertTrue(kotlin.math.abs(android.graphics.Color.green(expected) - android.graphics.Color.green(actual)) <= 2)
                        assertEquals(255, android.graphics.Color.blue(actual))
                        if (android.graphics.Color.red(expected) < 100) ink++
                    }
                    assertTrue("compare actual native glyph/decorative ink", ink > 100)
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun lateNativeFontDefersStaleMaskAndResumesWithPublishedLayout() {
        val loaded = kotlinx.coroutines.CompletableDeferred<android.graphics.Typeface>()
        val font = object : androidx.compose.ui.text.font.AndroidFont(
            androidx.compose.ui.text.font.FontLoadingStrategy.Async,
            object : androidx.compose.ui.text.font.AndroidFont.TypefaceLoader {
                override fun loadBlocking(context: android.content.Context, font: androidx.compose.ui.text.font.AndroidFont): android.graphics.Typeface? = null
                override suspend fun awaitLoad(context: android.content.Context, font: androidx.compose.ui.text.font.AndroidFont): android.graphics.Typeface = loaded.await()
            }
        ) {
            override val weight = androidx.compose.ui.text.font.FontWeight.Normal
            override val style = androidx.compose.ui.text.font.FontStyle.Normal
        }
        val family = androidx.compose.ui.text.font.FontFamily(font)
        var latest: TextLayoutResult? = null
        val published = mutableStateOf<TextLayoutResult?>(null)
        val hardware = mutableListOf<Boolean>()
        val resolver = androidx.compose.ui.text.font.createFontFamilyResolver(compose.activity, kotlinx.coroutines.Dispatchers.Default)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), androidx.compose.ui.platform.LocalFontFamilyResolver provides resolver) {
                val style = TextStyle(color = Color.Black, fontSize = 30.sp, fontFamily = family)
                BasicText("WWWW", TW.textShadowMask(Modifier.width(300.dp).height(80.dp).bg(Color.White),
                    { published.value }, style, listOf(TW.TextShadow(Color.Blue, x = 160)))
                    .drawWithContent { hardware += drawContext.canvas.nativeCanvas.isHardwareAccelerated; drawContent() }
                    .testTag("late-font"), style, onTextLayout = { latest = it })
            }
        }
        compose.runOnIdle { published.value = requireNotNull(latest) }
        compose.waitForIdle()
        val original = requireNotNull(latest)
        val bounds = compose.onNodeWithTag("late-font").fetchSemanticsNode().boundsInWindow
        fun crop(bitmap: Bitmap, offset: Int): List<Int> = (0 until 65).flatMap { y ->
            (0 until 130).map { x -> bitmap.getPixel(bounds.left.roundToInt() + offset + x, bounds.top.roundToInt() + y) }
        }
        val fallback = compose.runOnIdle {
            val image = captureHardware()
            try {
                assertTrue("fallback font must already have actual shadow ink", crop(image, 160).count { android.graphics.Color.red(it) < 100 } > 50)
                crop(image, 0)
            } finally { image.recycle() }
        }
        compose.runOnIdle { loaded.complete(android.graphics.Typeface.MONOSPACE) }
        compose.waitUntil(5_000) { original.multiParagraph.intrinsics.hasStaleResolvedFonts }
        compose.waitForIdle()
        compose.runOnIdle {
            assertTrue("native fallback paragraph becomes stale", original.multiParagraph.intrinsics.hasStaleResolvedFonts)

            val image = captureHardware()
            try {
                assertTrue("resolved font changes real native glyph pixels", crop(image, 0) != fallback)
                assertTrue("stale publication must not reuse cached fallback shadow", crop(image, 160).all { it == android.graphics.Color.WHITE })
            } finally { image.recycle() }
            assertTrue("new native callback is current", latest !== original && !requireNotNull(latest).multiParagraph.intrinsics.hasStaleResolvedFonts)
            published.value = latest
        }
        compose.waitForIdle()
        compose.runOnIdle {
            val image = captureHardware()
            try {
                val native = crop(image, 0)
                val shadow = crop(image, 160)
                assertTrue("new font has actual native ink", native.count { android.graphics.Color.red(it) < 100 } > 50)
                native.zip(shadow).forEach { (expected, actual) ->
                    assertTrue(kotlin.math.abs(android.graphics.Color.red(expected) - android.graphics.Color.red(actual)) <= 2)
                    assertTrue(kotlin.math.abs(android.graphics.Color.green(expected) - android.graphics.Color.green(actual)) <= 2)
                    assertEquals(255, android.graphics.Color.blue(actual))
                }
                assertTrue(hardware.isNotEmpty() && hardware.all { it })
            } finally { image.recycle() }
        }
    }

    @Test fun multipleShadowUpdatesKeepTheExistingNativeImeComposition() {
        val enabled = mutableStateOf(true)
        val blur = mutableStateOf(0)
        var layout: (() -> TextLayoutResult?)? = null
        val focus = FocusRequester()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { next, _ -> request = next; awaitCancellation() }
        compose.setContent {
            input = rememberTextFieldState("Kott")
            InterceptPlatformTextInput(interceptor) {
                val style = TextStyle(color = Color.Black, fontSize = 20.sp)
                BasicTextField(input, TW.textShadowMask(Modifier.width(220.dp).height(50.dp).focusRequester(focus).testTag("input"),
                    { layout?.invoke() }, style, if (blur.value == 0) emptyList() else
                        listOf(TW.TextShadow(Color.Blue, blur = blur.value, x = 3), TW.TextShadow(Color.Red, x = -3)),
                    active = enabled.value), textStyle = style, onTextLayout = { checkTransformationBound(); layout = it })
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        val connection = compose.runOnIdle { requireNotNull(request).createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        val original = input
        for (active in listOf(false, true, true, false, true)) {
            compose.runOnIdle { enabled.value = active; blur.value = if (active) 3 else 0 }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused()
            assertTrue(compose.onNodeWithTag("input").fetchSemanticsNode().config.getOrNull(SemanticsProperties.TextCompositionRange) != null)
            compose.runOnIdle {
                assertTrue(original === input)
                assertEquals("K仮t", input.text.toString())
                assertEquals(TextRange(2), input.selection)
                assertEquals("K仮", connection.getTextBeforeCursor(100, 0).toString())
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("K変換t", input.text.toString()); assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K確t")
    }


    @Test fun multipleShadowRendererUsesTheCssGaussianRadiusAndKeepsTinyBlurSharp() {
        val blur = mutableStateOf<Number>(0)
        var layout: TextLayoutResult? = null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val style = TextStyle(color = Color.Transparent, fontSize = 30.sp)
                BasicText("H", TW.textShadowMask(Modifier.width(160.dp).height(60.dp).bg(Color.Green),
                    { layout }, style, listOf(TW.TextShadow(Color.Blue, blur = blur.value, x = 60))).testTag("gaussian"),
                    style, onTextLayout = { checkTransformationBound(); layout = it })
            }
        }
        fun alpha(): List<Int> {
            val bounds = compose.onNodeWithTag("gaussian").fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val bitmap = captureHardware()
                try {
                    (0 until 60).flatMap { y -> (0 until 160).map { x -> android.graphics.Color.blue(bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y)) } }
                } finally { bitmap.recycle() }
            }
        }
        compose.waitForIdle()
        val sharp = alpha()
        assertTrue(sharp.count { it == 255 } > 50)
        compose.runOnIdle { blur.value = 4 }
        compose.waitForIdle()
        val soft = alpha()
        val sigma = 2.0
        val radius = 8
        val kernel = (-radius..radius).map { kotlin.math.exp(-(it * it) / (2 * sigma * sigma)) }
        val total = kernel.sum()
        var samples = 0
        for (y in 0 until 60) for (x in 45 until 110) {
            var expected = 0.0
            for (dy in -radius..radius) for (dx in -radius..radius) {
                val sx = x + dx; val sy = y + dy
                if (sx in 0 until 160 && sy in 0 until 60) expected += sharp[sy * 160 + sx] * kernel[dx + radius] * kernel[dy + radius] / (total * total)
            }
            assertTrue("CSS blur 4 must render Gaussian sigma 2 at ($x,$y): expected=$expected actual=${soft[y * 160 + x]}", kotlin.math.abs(expected - soft[y * 160 + x]) <= 2)
            if (expected in 1.0..254.0) samples++
        }
        assertTrue("compare actual Gaussian edge pixels", samples > 100)
        compose.runOnIdle { blur.value = 1e-30 }
        compose.waitForIdle()
        assertEquals("tiny blur must not acquire the native 0.5px blur floor", sharp, alpha())
        for (broad in listOf<Number>(128, 10_000, Float.MAX_VALUE)) {
            compose.runOnIdle { blur.value = broad }
            compose.waitForIdle()
            val actual = alpha()
            val standardDeviation = broad.toDouble() / 2
            for ((x, y) in listOf(60 to 20, 80 to 30, 90 to 10)) {
                var expected = 0.0
                for (sy in 0 until 60) for (sx in 0 until 160) {
                    val d2 = (x - sx).toDouble() * (x - sx) + (y - sy).toDouble() * (y - sy)
                    expected += sharp[sy * 160 + sx] * kotlin.math.exp(-d2 / (2 * standardDeviation * standardDeviation)) /
                        (2 * Math.PI * standardDeviation * standardDeviation)
                }
                assertTrue("broad Gaussian blur=$broad at($x,$y) expected=$expected actual=${actual[y * 160 + x]}",
                    kotlin.math.abs(expected - actual[y * 160 + x]) <= 2)
            }
        }
    }


    @Test fun nativeLinkHoverDecorationMatchesShadowAndRetainsOneNativeClickTarget() {
        val hovered = mutableStateOf(false)
        var layout: TextLayoutResult? = null
        var clicks = 0
        val text = buildAnnotatedString {
            withLink(androidx.compose.ui.text.LinkAnnotation.Clickable("native-link",
                androidx.compose.ui.text.TextLinkStyles(
                    style = SpanStyle(color = Color.Transparent, textDecoration = TextDecoration.None),
                    hoveredStyle = SpanStyle(textDecoration = TextDecoration.Underline)),
                androidx.compose.ui.text.LinkInteractionListener { clicks++ })) { append("AA") }
        }
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val style = TextStyle(color = Color.Transparent, fontSize = 30.sp)
                Column {
                    BasicText("AA", Modifier.width(200.dp).height(70.dp).bg(Color.White).testTag("link-reference"),
                        style.copy(color = Color.Black, textDecoration = if (hovered.value) TextDecoration.Underline else TextDecoration.None))
                    BasicText(text, TW.textShadowMask(Modifier.width(200.dp).height(70.dp).bg(Color.White),
                        { layout }, style, listOf(TW.TextShadow(Color.Blue, x = 100))).testTag("native-link"),
                        style, onTextLayout = { checkTransformationBound(); layout = it })
                }
            }
        }
        for (hover in listOf(false, true, false)) {
            if (hover) compose.onNodeWithTag("native-link").performMouseInput { enter(Offset(10f, 20f)) }
            else if (hovered.value) compose.onNodeWithTag("native-link").performMouseInput { exit() }
            compose.runOnIdle { hovered.value = hover }
            compose.waitForIdle()
            val reference = compose.onNodeWithTag("link-reference").fetchSemanticsNode().boundsInWindow
            val source = compose.onNodeWithTag("native-link").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val actual = requireNotNull(layout)
                assertTrue("native callback retains link annotations", actual.layoutInput.text.hasLinkAnnotations(0, 2))
                assertTrue("actual native link state is resolved into a span", actual.layoutInput.text.spanStyles.any {
                    it.item.textDecoration == if (hover) TextDecoration.Underline else TextDecoration.None
                })
                val bitmap = captureHardware()
                try {
                    var ink = 0
                    for (y in 0 until 60) for (x in 0 until 70) {
                        val expected = bitmap.getPixel(reference.left.roundToInt() + x, reference.top.roundToInt() + y)
                        val shadow = bitmap.getPixel(source.left.roundToInt() + x + 100, source.top.roundToInt() + y)
                        assertTrue("native resolved link coverage hover=$hover at($x,$y)", kotlin.math.abs(android.graphics.Color.red(expected) - android.graphics.Color.red(shadow)) <= 2)
                        assertTrue(kotlin.math.abs(android.graphics.Color.green(expected) - android.graphics.Color.green(shadow)) <= 2)
                        assertEquals(255, android.graphics.Color.blue(shadow))
                        if (android.graphics.Color.red(expected) < 100) ink++
                    }
                    assertTrue(ink > 100)
                } finally { bitmap.recycle() }
            }
        }
        compose.onAllNodes(hasClickAction()).assertCountEquals(1)
        compose.onNode(hasClickAction()).performClick()
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @Test fun multipleLayersUseFirstListedOnTopAndKeepDistinctOffsets() {
        val reverse = mutableStateOf(false)
        var layout: TextLayoutResult? = null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val style = TextStyle(color = Color.Transparent, fontSize = 30.sp)
                val overlapping = listOf(TW.TextShadow(Color.Blue.copy(alpha = .5f), x = 60), TW.TextShadow(Color.Red, x = 60))
                val layers = (if (reverse.value) overlapping.reversed() else overlapping) + TW.TextShadow(Color.Green, x = 100)
                BasicText("H", TW.textShadowMask(Modifier.width(160.dp).height(60.dp).bg(Color.White), { layout }, style, layers)
                    .testTag("stacked-shadows"), style, onTextLayout = { checkTransformationBound(); layout = it })
            }
        }
        for (flipped in listOf(false, true, false)) {
            compose.runOnIdle { reverse.value = flipped }
            compose.waitForIdle()
            val bounds = compose.onNodeWithTag("stacked-shadows").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val bitmap = captureHardware()
                try {
                    var overlap = 0
                    var separate = 0
                    for (y in 0 until 60) for (x in 0 until 30) {
                        val pixel = bitmap.getPixel(bounds.left.roundToInt() + x + 60, bounds.top.roundToInt() + y)
                        if (android.graphics.Color.green(pixel) < 3) {
                            overlap++
                            assertTrue(kotlin.math.abs(android.graphics.Color.red(pixel) - if (flipped) 255 else 127) <= 2)
                            assertTrue(kotlin.math.abs(android.graphics.Color.blue(pixel) - if (flipped) 0 else 128) <= 2)
                        }
                        val second = bitmap.getPixel(bounds.left.roundToInt() + x + 100, bounds.top.roundToInt() + y)
                        if (second == android.graphics.Color.GREEN) separate++
                    }
                    assertTrue("overlapping native glyph interiors must actually paint", overlap > 50)
                    assertTrue("distinct third-layer offset must also paint", separate > 50)
                } finally { bitmap.recycle() }
            }
        }
    }







    @Test fun taggedNativeBackgroundOverrideRetainsResolvedLinkHoverStyleAndAllowsNativeOrder() {
        val hover = mutableStateOf(false)
        val paintBackground = mutableStateOf(false)
        var layout: TextLayoutResult? = null
        val overrideTag = "dev.tailwind.nativeui.text-shadow-background"
        val original = buildAnnotatedString {
            withLink(androidx.compose.ui.text.LinkAnnotation.Clickable("background-link",
                androidx.compose.ui.text.TextLinkStyles(
                    style = SpanStyle(background = Color.Red, textDecoration = TextDecoration.None),
                    hoveredStyle = SpanStyle(background = Color.Green, textDecoration = TextDecoration.Underline)), null)) { append("H") }
        }
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val style = TextStyle(color = Color.Black, fontSize = 30.sp)
                val background = if (hover.value) Color.Green else Color.Red
                val reference = buildAnnotatedString {
                    withStyle(SpanStyle(background = background,
                        textDecoration = if (hover.value) TextDecoration.Underline else TextDecoration.None)) { append("H") }
                }
                Column {
                    // Independent native oracle: background-only native text, then native glyph shadow.
                    // Applying TextPaint.shadow directly to an opaque BackgroundColorSpan also shadows its rectangle.
                    Box(Modifier.width(160.dp).height(60.dp).bg(Color.White).testTag("prepared-reference")) {
                        BasicText(reference, style = style.copy(color = Color.Transparent))
                        BasicText("H", style = style.copy(textDecoration = if (hover.value) TextDecoration.Underline else TextDecoration.None)
                            .textShadow(Color.Blue, x = 2, y = 2))
                    }
                    val base = Modifier.width(160.dp).height(60.dp).bg(Color.White)
                    val shadows = TW.textShadow(original, base, { layout }, style,
                        listOf(TW.TextShadow(Color.Blue.copy(alpha = .5f), x = 2, y = 2), TW.TextShadow(Color.Green, x = -2, y = 2)))
                    BasicText(shadows.text, (if (paintBackground.value) shadows.modifier else base).testTag("prepared-native"),
                        shadows.style, onTextLayout = { checkTransformationBound(); layout = it })
                    BasicText("H", Modifier.width(160.dp).height(60.dp).bg(Color.White).testTag("native-sharp-glyph"),
                        style.copy(textDecoration = if (hover.value) TextDecoration.Underline else TextDecoration.None))
                    BasicText(reference, Modifier.width(160.dp).height(60.dp).bg(Color.White).testTag("native-only-background"),
                        style.copy(color = Color.Transparent))
                }
            }
        }
        for (hovered in listOf(false, true, false)) {
            if (hovered) compose.onNodeWithTag("prepared-native").performMouseInput { enter(Offset(10f, 20f)) }
            else if (hover.value) compose.onNodeWithTag("prepared-native").performMouseInput { exit() }
            compose.runOnIdle { hover.value = hovered; paintBackground.value = false }
            compose.waitForIdle()
            val referenceBounds = compose.onNodeWithTag("prepared-reference").fetchSemanticsNode().boundsInWindow
            val nativeBounds = compose.onNodeWithTag("prepared-native").fetchSemanticsNode().boundsInWindow
            val glyphBounds = compose.onNodeWithTag("native-sharp-glyph").fetchSemanticsNode().boundsInWindow
            val backgroundBounds = compose.onNodeWithTag("native-only-background").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val input = requireNotNull(layout).layoutInput.text
                val spans = input.spanStyles
                assertEquals(overrideTag, spans.last().tag)
                assertEquals(Color.Transparent, spans.last().item.background)
                assertTrue("native link scope retains resolved current background before our tagged override", spans.dropLast(1).any {
                    it.item.background == if (hovered) Color.Green else Color.Red
                })
                val bitmap = captureHardware()
                try {
                    var exposed = 0
                    val expectedBackground = if (hovered) android.graphics.Color.GREEN else android.graphics.Color.RED
                    for (y in 0 until 45) for (x in 0 until 30) {
                        val expected = bitmap.getPixel(referenceBounds.left.roundToInt() + x, referenceBounds.top.roundToInt() + y)
                        val native = bitmap.getPixel(nativeBounds.left.roundToInt() + x, nativeBounds.top.roundToInt() + y)
                        if (expected == expectedBackground && native == android.graphics.Color.WHITE) exposed++
                    }
                    assertTrue("tagged last override must actually make the native internal background transparent", exposed > 100)
                } finally { bitmap.recycle() }
                paintBackground.value = true
            }
            compose.waitForIdle()
            compose.runOnIdle {
                val bitmap = captureHardware()
                try {
                    var differences = 0
                    val pairs = mutableMapOf<String, Int>()
                    for (y in 0 until 50) for (x in 0 until 40) {
                        fun glyphAlpha(px: Int, py: Int): Double = if (px !in 0 until 160 || py !in 0 until 60) 0.0 else
                            1 - android.graphics.Color.red(bitmap.getPixel(glyphBounds.left.roundToInt() + px, glyphBounds.top.roundToInt() + py)) / 255.0
                        val foreground = glyphAlpha(x, y)
                        val shadow = glyphAlpha(x - 2, y - 2) * .5
                        val secondShadow = glyphAlpha(x + 2, y - 2)
                        val backgroundPixel = bitmap.getPixel(backgroundBounds.left.roundToInt() + x, backgroundBounds.top.roundToInt() + y)
                        fun component(channel: Int) = (((backgroundPixel shr (channel * 8) and 255) * (1 - shadow) * (1 - secondShadow) +
                            (if (channel == 0) 255 else 0) * shadow +
                            (if (channel == 1) 255 else 0) * secondShadow * (1 - shadow)) * (1 - foreground)).roundToInt()
                        val expected = android.graphics.Color.rgb(component(2), component(1), component(0))
                        val native = bitmap.getPixel(nativeBounds.left.roundToInt() + x, nativeBounds.top.roundToInt() + y)
                        if ((0..2).any { channel -> kotlin.math.abs((expected shr (channel * 8) and 255) - (native shr (channel * 8) and 255)) > 2 }) {
                            differences++
                            val key = "${Integer.toHexString(expected)}→${Integer.toHexString(native)}"
                            pairs[key] = (pairs[key] ?: 0) + 1
                        }
                    }
                    assertEquals("CSS-zero native glyph-coverage→recovered background→original native foreground hover=$hovered pairs=${pairs.entries.sortedByDescending { it.value }.take(15)}", 0, differences)
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun nativeSelectionParametersRestoreSmallOffsetLayersAndKeepTransformedImeAndCursor() {
        val mode = mutableStateOf(0)
        var layout: (() -> TextLayoutResult?)? = null
        var firstBaseline = AlignmentLine.Unspecified
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        val focus = FocusRequester()
        val originalColors = androidx.compose.foundation.text.selection.TextSelectionColors(Color.Magenta, Color.Yellow)
        var observedColors: androidx.compose.foundation.text.selection.TextSelectionColors? = null
        var request: PlatformTextInputMethodRequest? = null
        var requestCount = 0
        var nativeConnection: android.view.inputmethod.InputConnection? = null
        lateinit var host: android.view.View
        val interceptor = PlatformTextInputInterceptor { next, handler ->
            request = next; requestCount++
            handler.startInputMethod(object : PlatformTextInputMethodRequest {
                override fun createInputConnection(outAttributes: EditorInfo): android.view.inputmethod.InputConnection =
                    next.createInputConnection(outAttributes).also { nativeConnection = it }
            })
        }
        // Supplied by the native caller for this specific output transformation. The utility must
        // receive the actual visual range, not map raw state indices itself.
        val suppliedVisualRange = mutableStateOf(TextRange.Zero)
        val visualSelection: () -> TextRange = { suppliedVisualRange.value }
        fun publishNativeVisualRange() {
            val nativeRange = compose.onNodeWithTag("native-selected-config").fetchSemanticsNode().config[SemanticsProperties.TextSelectionRange]
            compose.runOnIdle { suppliedVisualRange.value = nativeRange }
        }
        val origin: () -> Offset = { Offset(0f, firstBaseline - requireNotNull(layout?.invoke()).firstBaseline) }
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                androidx.compose.ui.platform.LocalCursorBlinkEnabled provides false,
                androidx.compose.foundation.text.selection.LocalTextSelectionColors provides
                    if (mode.value == 1) androidx.compose.foundation.text.selection.TextSelectionColors(originalColors.handleColor, Color.Transparent) else originalColors) {
                host = androidx.compose.ui.platform.LocalView.current
                state = rememberTextFieldState("HH")
                val style = TextStyle(color = if (mode.value == 0) Color.Transparent else Color.Black, fontSize = 30.sp)
                val complete = Modifier.width(220.dp).height(80.dp).bg(Color.White).focusRequester(focus)
                    .onPlaced { firstBaseline = it[FirstBaseline] }
                val shadows = TW.textShadowInput(state, complete, style,
                    listOf(TW.TextShadow(Color.Blue.copy(alpha = .5f), x = 2, y = 2), TW.TextShadow(Color.Green, x = -2, y = 2)),
                    origin = origin, active = mode.value == 2, onTextLayout = { checkTransformationBound(); layout = it },
                    outputTransformation = androidx.compose.foundation.text.input.OutputTransformation { checkTransformationBound(); insert(0, "<"); append(">") })
                InterceptPlatformTextInput(interceptor) {
                    shadows.Provide {
                        observedColors = androidx.compose.foundation.text.selection.LocalTextSelectionColors.current
                        BasicTextField(shadows.state, shadows.modifier.testTag("native-selected-config"), readOnly = shadows.readOnly,
                            textStyle = shadows.style, cursorBrush = SolidColor(Color.Magenta), onTextLayout = shadows.onTextLayout,
                            outputTransformation = shadows.outputTransformation)
                    }
                }
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.waitForIdle()
        val connection = compose.runOnIdle {
            if (nativeConnection == null) requireNotNull(host.onCreateInputConnection(EditorInfo()))
            requireNotNull(nativeConnection)
        }
        val initialRequests = requestCount
        val originalState = state
        val bounds = compose.onNodeWithTag("native-selected-config").fetchSemanticsNode().boundsInWindow
        val width = 180; val height = 65
        fun pixels(): List<Int> = compose.runOnIdle {
            val bitmap = captureHardware()
            try { (0 until height).flatMap { y -> (0 until width).map { x -> bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y) } } }
            finally { bitmap.recycle() }
        }
        for (range in listOf(TextRange(0, 1), TextRange(1, 2), TextRange(0, 2), TextRange(2, 0))) {
            compose.runOnIdle { state.edit { selection = range }; mode.value = 0 }
            compose.waitForIdle()
            publishNativeVisualRange()
            compose.waitForIdle()
            val nativeBackground = pixels()
            assertTrue("real transformed native selection background must paint", nativeBackground.count { it == android.graphics.Color.YELLOW } > 100)
            compose.runOnIdle { mode.value = 1 }
            compose.waitForIdle()
            val glyphs = pixels()
            compose.runOnIdle { mode.value = 2 }
            compose.waitForIdle()
            val actual = pixels()
            var shadowOverSelection = 0
            for (y in 0 until height) for (x in 0 until width) {
                fun alpha(px: Int, py: Int): Double = if (px !in 0 until width || py !in 0 until height) 0.0 else
                    1 - android.graphics.Color.red(glyphs[py * width + px]) / 255.0
                val foreground = alpha(x, y)
                val blue = alpha(x - 2, y - 2) * .5
                val green = alpha(x + 2, y - 2)
                val background = nativeBackground[y * width + x]
                fun component(channel: Int) = (((background shr (channel * 8) and 255) * (1 - blue) * (1 - green) +
                    (if (channel == 0) 255 else 0) * blue +
                    (if (channel == 1) 255 else 0) * green * (1 - blue)) * (1 - foreground)).roundToInt()
                val expected = android.graphics.Color.rgb(component(2), component(1), component(0))
                val observed = actual[y * width + x]
                assertTrue("native transformed selection/layer paint order range=$range at($x,$y) expected=${Integer.toHexString(expected)} observed=${Integer.toHexString(observed)} bg=${Integer.toHexString(background)} f=$foreground blue=$blue green=$green origin=${origin()} visual=${visualSelection()}", (0..2).all {
                    kotlin.math.abs((expected shr (it * 8) and 255) - (observed shr (it * 8) and 255)) <= 2
                })
                if (background == android.graphics.Color.YELLOW && (blue > .2 || green > .2) && foreground < .5) shadowOverSelection++
            }
            assertTrue("actual small-offset shadows must remain visible over native selection", shadowOverSelection > 5)
            compose.onNodeWithTag("native-selected-config").assertIsFocused().assertTextEquals("<HH>")
            compose.runOnIdle {
                assertTrue(originalState === state)
                assertEquals(range, state.selection)
                assertEquals(suppliedVisualRange.value, visualSelection())
                assertEquals("<HH>", requireNotNull(layout?.invoke()).layoutInput.text.text)
                assertEquals(originalColors.handleColor, requireNotNull(observedColors).handleColor)
                assertEquals(Color.Transparent, requireNotNull(observedColors).backgroundColor)
                assertEquals(initialRequests, requestCount)
            }
        }
        compose.onNodeWithTag("native-selected-config").performTextInputSelection(TextRange(0, 1))
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        publishNativeVisualRange()
        compose.waitForIdle()
        compose.runOnIdle { mode.value = 1 }
        compose.waitForIdle()
        val nativeBeforeCursor = compose.runOnIdle { connection.getTextBeforeCursor(100, 0).toString() }
        assertTrue("native input connection must expose actual composing text", nativeBeforeCursor.endsWith("仮"))
        for (value in listOf(1, 2, 1, 2)) {
            compose.runOnIdle { mode.value = value }
            compose.waitForIdle()
            compose.onNodeWithTag("native-selected-config").assertIsFocused()
            assertTrue(compose.onNodeWithTag("native-selected-config").fetchSemanticsNode().config.getOrNull(SemanticsProperties.TextCompositionRange) != null)
            compose.runOnIdle {
                assertTrue(originalState === state)
                assertEquals("仮H", state.text.toString())
                assertEquals(TextRange(1), state.selection)
                assertEquals(nativeBeforeCursor, connection.getTextBeforeCursor(100, 0).toString())
                assertEquals(initialRequests, requestCount)
            }
        }
        compose.runOnIdle { mode.value = 1 }
        compose.waitForIdle()
        val originalCursorPixels = pixels().mapIndexedNotNull { index, color -> if (color == android.graphics.Color.MAGENTA) index else null }
        assertTrue("native caret must actually paint", originalCursorPixels.size > 10)
        compose.runOnIdle { mode.value = 2 }
        compose.waitForIdle()
        val configuredCursorPixels = pixels().mapIndexedNotNull { index, color -> if (color == android.graphics.Color.MAGENTA) index else null }
        assertEquals("native cursor position/coverage remains unchanged above the text shadows", originalCursorPixels, configuredCursorPixels)
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        publishNativeVisualRange()
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("変換H", state.text.toString()); assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("native-selected-config").assertIsFocused().assertTextEquals("<確H>")
        compose.runOnIdle { assertEquals("確H", state.text.toString()); assertEquals(initialRequests, requestCount) }
    }



    @Test fun publicParametersKeepLocalNativeShadowOverridesAndExplicitNone() {
        val none = mutableStateOf(false)
        val active = mutableStateOf(true)
        var layout: TextLayoutResult? = null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val local = if (none.value) SpanStyle().textShadowNone() else SpanStyle().textShadow(Color.Blue, x = 60)
                val text = buildAnnotatedString { withStyle(local) { append("H") }; append(" H") }
                val style = TextStyle(color = Color.Transparent, fontSize = 30.sp)
                Column {
                    BasicText(text, Modifier.width(200.dp).height(60.dp).bg(Color.White).testTag("local-native-shadow"), style)
                    val shadows = TW.textShadow(text, Modifier.width(200.dp).height(60.dp).bg(Color.White), { layout }, style,
                        listOf(TW.TextShadow(Color.Green, x = 60), TW.TextShadow(Color.Red, x = 110)), active = active.value)
                    BasicText(shadows.text, shadows.modifier.testTag("local-config-shadow"), shadows.style, onTextLayout = { checkTransformationBound(); layout = it })
                }
            }
        }
        for ((clear, enabled) in listOf(false to true, true to true, false to false, true to false, false to true)) {
            compose.runOnIdle { none.value = clear; active.value = enabled }
            compose.waitForIdle()
            val reference = compose.onNodeWithTag("local-native-shadow").fetchSemanticsNode().boundsInWindow
            val configured = compose.onNodeWithTag("local-config-shadow").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val bitmap = captureHardware()
                try {
                    var nativeBlue = 0; var green = 0; var red = 0
                    for (y in 0 until 55) {
                        for (x in 50 until 87) {
                            val expected = bitmap.getPixel(reference.left.roundToInt() + x, reference.top.roundToInt() + y)
                            val actual = bitmap.getPixel(configured.left.roundToInt() + x, configured.top.roundToInt() + y)
                            assertEquals("local native shadow/none overrides inherited layers clear=$clear active=$enabled at($x,$y)", expected, actual)
                            if (android.graphics.Color.blue(actual) - android.graphics.Color.red(actual) > 30) nativeBlue++
                        }
                        for (x in 90 until 120) {
                            val actual = bitmap.getPixel(configured.left.roundToInt() + x, configured.top.roundToInt() + y)
                            if (actual == android.graphics.Color.GREEN) green++
                        }
                        for (x in 140 until 175) {
                            val actual = bitmap.getPixel(configured.left.roundToInt() + x, configured.top.roundToInt() + y)
                            if (actual == android.graphics.Color.RED) red++
                        }
                    }
                    if (clear) assertEquals(0, nativeBlue) else assertTrue("original native local blue shadow remains", nativeBlue > 30)
                    if (enabled) {
                        assertTrue("unoverridden run retains inherited first layer", green > 30)
                        assertTrue("unoverridden run retains inherited second layer", red > 30)
                    } else { assertEquals(0, green); assertEquals(0, red) }
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun publicReadOnlyInputUsesSuppliedIdentityVisualSelectionWithoutStartingIme() {
        val mode = mutableStateOf(0)
        val focused = mutableStateOf(false)
        var layout: (() -> TextLayoutResult?)? = null
        var firstBaseline = AlignmentLine.Unspecified
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        val focus = FocusRequester()
        var sessions = 0
        val monitor = PlatformTextInputInterceptor { request, next -> sessions++; next.startInputMethod(request) }
        val colors = androidx.compose.foundation.text.selection.TextSelectionColors(Color.Magenta, Color.Yellow)
        val point: () -> Offset = { Offset(0f, firstBaseline - requireNotNull(layout?.invoke()).firstBaseline) }
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                androidx.compose.foundation.text.selection.LocalTextSelectionColors provides
                    if (mode.value == 1) androidx.compose.foundation.text.selection.TextSelectionColors(colors.handleColor, Color.Transparent) else colors) {
                state = rememberTextFieldState("HH")
                val style = TextStyle(color = if (mode.value == 0) Color.Transparent else Color.Black, fontSize = 30.sp)
                val base = Modifier.width(200.dp).height(80.dp).bg(Color.White).focusRequester(focus)
                    .onPlaced { firstBaseline = it[FirstBaseline] }.onFocusChanged { focused.value = it.isFocused }
                val shadows = TW.textShadowInput(state, base, style,
                    listOf(TW.TextShadow(Color.Blue.copy(alpha = .5f), x = 2, y = 2), TW.TextShadow(Color.Green, x = -2, y = 2)),
                    readOnly = true, selection = { checkTransformationBound(); if (focused.value) state.selection else null },
                    origin = point, active = mode.value == 2, onTextLayout = { checkTransformationBound(); layout = it })
                InterceptPlatformTextInput(monitor) {
                    shadows.Provide {
                        BasicTextField(shadows.state, shadows.modifier.testTag("readonly-config"), readOnly = shadows.readOnly,
                            textStyle = shadows.style, outputTransformation = shadows.outputTransformation, onTextLayout = shadows.onTextLayout)
                    }
                }
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.waitForIdle()
        val original = state
        val bounds = compose.onNodeWithTag("readonly-config").fetchSemanticsNode().boundsInWindow
        val width = 150; val height = 65
        fun pixels(): List<Int> = compose.runOnIdle {
            val bitmap = captureHardware()
            try { (0 until height).flatMap { y -> (0 until width).map { x -> bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y) } } }
            finally { bitmap.recycle() }
        }
        for (range in listOf(TextRange(0, 1), TextRange(1, 2), TextRange(2, 0))) {
            compose.runOnIdle { state.edit { selection = range }; mode.value = 0 }
            compose.waitForIdle()
            val background = pixels()
            assertTrue(background.count { it == android.graphics.Color.YELLOW } > 100)
            compose.runOnIdle { mode.value = 1 }
            compose.waitForIdle()
            val glyphs = pixels()
            compose.runOnIdle { mode.value = 2 }
            compose.waitForIdle()
            val actual = pixels()
            var visibleShadows = 0
            for (y in 0 until height) for (x in 0 until width) {
                fun alpha(px: Int, py: Int): Double = if (px !in 0 until width || py !in 0 until height) 0.0 else 1 - android.graphics.Color.red(glyphs[py * width + px]) / 255.0
                val foreground = alpha(x, y); val blue = alpha(x - 2, y - 2) * .5; val green = alpha(x + 2, y - 2)
                val bg = background[y * width + x]
                fun component(channel: Int) = (((bg shr (channel * 8) and 255) * (1 - blue) * (1 - green) +
                    (if (channel == 0) 255 else 0) * blue + (if (channel == 1) 255 else 0) * green * (1 - blue)) * (1 - foreground)).roundToInt()
                val expected = android.graphics.Color.rgb(component(2), component(1), component(0))
                assertTrue("supplied native readonly selection paint order range=$range at($x,$y)", (0..2).all {
                    kotlin.math.abs((expected shr (it * 8) and 255) - (actual[y * width + x] shr (it * 8) and 255)) <= 2
                })
                if (bg == android.graphics.Color.YELLOW && (blue > .2 || green > .2) && foreground < .5) visibleShadows++
            }
            assertTrue(visibleShadows > 5)
            compose.onNodeWithTag("readonly-config").assertIsFocused().assertTextEquals("HH")
            compose.runOnIdle { assertTrue(original === state); assertEquals(range, state.selection); assertEquals(0, sessions) }
        }
    }

    @Test fun publicInputObservesNativeAffinityOnlySelectionWithUnchangedRawState() {
        val mode = mutableStateOf(2)
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        lateinit var host: android.view.View
        var connection: android.view.inputmethod.InputConnection? = null
        var requests = 0
        var layout: (() -> TextLayoutResult?)? = null
        var firstBaseline = AlignmentLine.Unspecified
        val focus = FocusRequester()
        val monitor = PlatformTextInputInterceptor { native, next ->
            requests++
            next.startInputMethod(object : PlatformTextInputMethodRequest {
                override fun createInputConnection(outAttributes: EditorInfo): android.view.inputmethod.InputConnection = native.createInputConnection(outAttributes).also { connection = it }
            })
        }
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                androidx.compose.foundation.text.selection.LocalTextSelectionColors provides
                    androidx.compose.foundation.text.selection.TextSelectionColors(Color.Magenta, if (mode.value == 1) Color.Transparent else Color.Yellow)) {
                host = androidx.compose.ui.platform.LocalView.current
                state = rememberTextFieldState("AB")
                val style = TextStyle(color = if (mode.value == 0) Color.Transparent else Color.Black, fontSize = 30.sp)
                val shadows = TW.textShadowInput(state,
                    Modifier.width(220.dp).height(80.dp).bg(Color.White).focusRequester(focus).onPlaced { firstBaseline = it[FirstBaseline] },
                    style, listOf(TW.TextShadow(Color.Blue.copy(alpha = .5f), x = 2, y = 2), TW.TextShadow(Color.Green, x = -2, y = 2)),
                    active = mode.value == 2, origin = { Offset(0f, firstBaseline - requireNotNull(layout?.invoke()).firstBaseline) },
                    outputTransformation = androidx.compose.foundation.text.input.OutputTransformation { checkTransformationBound(); insert(1, "--") },
                    onTextLayout = { assertEquals(1f, density); layout = it })
                InterceptPlatformTextInput(monitor) {
                    shadows.Provide { BasicTextField(shadows.state, shadows.modifier.testTag("affinity-shadow"),
                        textStyle = shadows.style, outputTransformation = shadows.outputTransformation,
                        onTextLayout = shadows.onTextLayout, cursorBrush = SolidColor(Color.Transparent)) }
                }
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.waitForIdle()
        val nativeConnection = compose.runOnIdle {
            if (connection == null) requireNotNull(host.onCreateInputConnection(EditorInfo()))
            requireNotNull(connection)
        }
        compose.runOnIdle { state.edit { selection = TextRange(0, 1) } }
        compose.waitForIdle()
        val raw = state.selection
        val before = compose.runOnIdle { nativeConnection.getExtractedText(android.view.inputmethod.ExtractedTextRequest(), 0).let { TextRange(it.selectionStart, it.selectionEnd) } }
        val bounds = compose.onNodeWithTag("affinity-shadow").fetchSemanticsNode().boundsInWindow
        val width = 170; val height = 65
        fun pixels(): List<Int> = compose.runOnIdle {
            val bitmap = captureHardware()
            try { (0 until height).flatMap { y -> (0 until width).map { x -> bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y) } } }
            finally { bitmap.recycle() }
        }
        val previousPixels = pixels()
        compose.onNodeWithTag("affinity-shadow").performKeyInput {
            keyDown(androidx.compose.ui.input.key.Key.ShiftLeft)
            keyDown(androidx.compose.ui.input.key.Key.DirectionRight)
            keyUp(androidx.compose.ui.input.key.Key.DirectionRight)
            keyUp(androidx.compose.ui.input.key.Key.ShiftLeft)
        }
        compose.waitForIdle()
        val after = compose.runOnIdle { nativeConnection.getExtractedText(android.view.inputmethod.ExtractedTextRequest(), 0).let { TextRange(it.selectionStart, it.selectionEnd) } }
        compose.runOnIdle {
            assertEquals("native key event changes only output affinity", raw, state.selection)
            assertTrue("native visual selection really changes across inserted text", before != after)
            assertEquals("AB", state.text.toString())
            assertTrue(connection === nativeConnection)
            assertEquals(1, requests)
        }
        val configured = pixels()
        assertTrue("native affinity-only transition must change actual highlighted pixels", previousPixels.zip(configured).count { it.first != it.second } > 20)
        compose.runOnIdle { mode.value = 0 }
        compose.waitForIdle()
        val background = pixels()
        compose.runOnIdle { mode.value = 1 }
        compose.waitForIdle()
        val glyphs = pixels()
        for (y in 0 until height) for (x in 0 until width) {
            fun alpha(px: Int, py: Int): Double = if (px !in 0 until width || py !in 0 until height) 0.0 else 1 - android.graphics.Color.red(glyphs[py * width + px]) / 255.0
            val foreground = alpha(x, y); val blue = alpha(x - 2, y - 2) * .5; val green = alpha(x + 2, y - 2)
            val bg = background[y * width + x]
            fun channel(c: Int) = (((bg shr (c * 8) and 255) * (1 - blue) * (1 - green) +
                (if (c == 0) 255 else 0) * blue + (if (c == 1) 255 else 0) * green * (1 - blue)) * (1 - foreground)).roundToInt()
            val expected = android.graphics.Color.rgb(channel(2), channel(1), channel(0))
            assertTrue("live native affinity highlight/layers at($x,$y) before=$before after=$after", (0..2).all {
                kotlin.math.abs((expected shr (it * 8) and 255) - (configured[y * width + x] shr (it * 8) and 255)) <= 2
            })
        }
        compose.runOnIdle { assertEquals(raw, state.selection); assertTrue(connection === nativeConnection); assertEquals(1, requests) }
    }

    @Test fun publicInputKeepsNativeBackgroundAndHighlightDuringStaleLayoutThenRecovers() {
        val active = mutableStateOf(true)
        val mode = mutableStateOf(2)
        val hold = mutableStateOf(false)
        val widthDp = mutableStateOf(220)
        var frozen: TextLayoutResult? = null
        var latestGetter: (() -> TextLayoutResult?)? = null
        var latestDensity: Density? = null
        var callback: (Density.(() -> TextLayoutResult?) -> Unit)? = null
        val frozenGetter: () -> TextLayoutResult? = { frozen }
        val delivery: Density.(() -> TextLayoutResult?) -> Unit = { getter ->
            latestGetter = getter; latestDensity = this
            requireNotNull(callback).invoke(this, if (hold.value) frozenGetter else getter)
        }
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        lateinit var host: android.view.View
        var connection: android.view.inputmethod.InputConnection? = null
        var requests = 0
        var nativeStyleBackground = Color.Unspecified
        var providedBackground = Color.Unspecified
        var layout: (() -> TextLayoutResult?)? = null
        var firstBaseline = AlignmentLine.Unspecified
        val focus = FocusRequester()
        val monitor = PlatformTextInputInterceptor { native, next ->
            requests++
            next.startInputMethod(object : PlatformTextInputMethodRequest {
                override fun createInputConnection(outAttributes: EditorInfo): android.view.inputmethod.InputConnection = native.createInputConnection(outAttributes).also { connection = it }
            })
        }
        val originalBackground = Color.Cyan.copy(alpha = .4f)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                androidx.compose.foundation.text.selection.LocalTextSelectionColors provides
                    androidx.compose.foundation.text.selection.TextSelectionColors(Color.Magenta, if (mode.value == 1) Color.Transparent else Color.Yellow)) {
                host = androidx.compose.ui.platform.LocalView.current
                state = rememberTextFieldState("HH")
                val style = TextStyle(color = if (mode.value == 0) Color.Transparent else Color.Black, fontSize = 30.sp,
                    background = if (mode.value == 1) Color.Transparent else originalBackground)
                val shadows = TW.textShadowInput(state,
                    Modifier.width(widthDp.value.dp).height(80.dp).bg(Color.White).focusRequester(focus).onPlaced { firstBaseline = it[FirstBaseline] },
                    style, listOf(TW.TextShadow(Color.Blue.copy(alpha = .5f), x = 2, y = 2), TW.TextShadow(Color.Green, x = -2, y = 2)),
                    active = active.value && mode.value == 2,
                    origin = { Offset(0f, firstBaseline - requireNotNull(layout?.invoke()).firstBaseline) },
                    outputTransformation = androidx.compose.foundation.text.input.OutputTransformation {
                        checkTransformationBound()
                        addStyle(SpanStyle(background = if (mode.value == 1) Color.Transparent else Color.Red.copy(alpha = .5f)), length - 1, length)
                    }, onTextLayout = { checkTransformationBound(); layout = it })
                callback = shadows.onTextLayout
                nativeStyleBackground = shadows.style.background
                InterceptPlatformTextInput(monitor) {
                    shadows.Provide {
                        providedBackground = androidx.compose.foundation.text.selection.LocalTextSelectionColors.current.backgroundColor
                        BasicTextField(shadows.state, shadows.modifier.testTag("stale-layout-shadow"),
                            textStyle = shadows.style, outputTransformation = shadows.outputTransformation,
                            onTextLayout = delivery, cursorBrush = SolidColor(Color.Transparent))
                    }
                }
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.waitForIdle()
        val nativeConnection = compose.runOnIdle {
            if (connection == null) requireNotNull(host.onCreateInputConnection(EditorInfo()))
            requireNotNull(connection)
        }
        compose.runOnIdle {
            state.edit { selection = TextRange(0, 1) }
            frozen = requireNotNull(latestGetter?.invoke())
            hold.value = true
            widthDp.value = 221
        }
        compose.waitForIdle()
        compose.runOnIdle { state.edit { replace(0, length, "HHH"); selection = TextRange(0, 2) } }
        compose.waitForIdle()
        val bounds = compose.onNodeWithTag("stale-layout-shadow").fetchSemanticsNode().boundsInWindow
        val width = 180; val height = 65
        fun pixels(): List<Int> = compose.runOnIdle {
            val bitmap = captureHardware()
            try { (0 until height).flatMap { y -> (0 until width).map { x -> bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y) } } }
            finally { bitmap.recycle() }
        }
        compose.runOnIdle {
            assertEquals("HH", requireNotNull(frozen).layoutInput.text.text)
            assertEquals("HHH", nativeConnection.getExtractedText(android.view.inputmethod.ExtractedTextRequest(), 0).text.toString())
            assertEquals("invalid metadata restores the ORIGINAL native style background", originalBackground, nativeStyleBackground)
            assertEquals("invalid metadata retains ORIGINAL native highlight color", Color.Yellow, providedBackground)
        }
        val fallback = pixels()
        compose.runOnIdle { active.value = false }
        compose.waitForIdle()
        assertEquals("stale callback fallback is pixel-exact to the unmodified native backgrounds/highlight/glyphs", pixels(), fallback)
        compose.runOnIdle { active.value = true }
        compose.waitForIdle()
        assertEquals(fallback, pixels())
        compose.runOnIdle {
            hold.value = false
            // Deliver the queued REAL native lazy getter with its ORIGINAL density receiver.
            requireNotNull(callback).invoke(requireNotNull(latestDensity), requireNotNull(latestGetter))
        }
        compose.waitForIdle()
        compose.runOnIdle {
            assertEquals(Color.Transparent, nativeStyleBackground)
            assertEquals(Color.Transparent, providedBackground)
            assertEquals(TextRange(0, 2), state.selection)
            assertTrue(connection === nativeConnection)
            assertEquals(1, requests)
        }
        val recovered = pixels()
        compose.runOnIdle { mode.value = 0 }
        compose.waitForIdle()
        val background = pixels()
        compose.runOnIdle { mode.value = 1 }
        compose.waitForIdle()
        val glyphs = pixels()
        for (y in 0 until height) for (x in 0 until width) {
            fun alpha(px: Int, py: Int): Double = if (px !in 0 until width || py !in 0 until height) 0.0 else 1 - android.graphics.Color.red(glyphs[py * width + px]) / 255.0
            val foreground = alpha(x, y); val blue = alpha(x - 2, y - 2) * .5; val green = alpha(x + 2, y - 2)
            val bg = background[y * width + x]
            fun channel(c: Int) = (((bg shr (c * 8) and 255) * (1 - blue) * (1 - green) +
                (if (c == 0) 255 else 0) * blue + (if (c == 1) 255 else 0) * green * (1 - blue)) * (1 - foreground)).roundToInt()
            val expected = android.graphics.Color.rgb(channel(2), channel(1), channel(0))
            assertTrue("native translucent global/inline bg + native highlight + recovered layers at($x,$y)", (0..2).all {
                kotlin.math.abs((expected shr (it * 8) and 255) - (recovered[y * width + x] shr (it * 8) and 255)) <= 2
            })
        }
        compose.runOnIdle { mode.value = 2; assertTrue(nativeConnection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("stale-layout-shadow").assertIsFocused()
        compose.runOnIdle {
            assertEquals("仮H", state.text.toString())
            assertTrue(state.composition != null)
            assertTrue(connection === nativeConnection)
            assertEquals(1, requests)
        }
    }

    @Test
    @Config(qualifiers = "w1600dp-h600dp-mdpi")
    fun wideNativeViewportKeepsZeroAndTinyShadowGlyphCoverageSharp() {
        val blur = mutableStateOf<Number>(0)
        var layout: TextLayoutResult? = null
        var clipWidth = 0
        val text = "H仮H"
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val reference = buildAnnotatedString { withStyle(SpanStyle(textDecoration = TextDecoration.Underline)) { append(text) } }
                val source = buildAnnotatedString { withStyle(SpanStyle(background = Color.Red.copy(alpha = .3f), textDecoration = TextDecoration.Underline)) { append(text) } }
                Column {
                    BasicText(reference, Modifier.width(1400.dp).height(90.dp).bg(Color.White).testTag("wide-native-glyph"),
                        TextStyle(color = Color.Black, fontSize = 30.sp))
                    val shadows = TW.textShadow(source, Modifier.width(1400.dp).height(90.dp).bg(Color.White), { layout },
                        TextStyle(color = Color.Transparent, fontSize = 30.sp), listOf(TW.TextShadow(Color.Blue, blur = blur.value, x = 100)))
                    BasicText(shadows.text, shadows.modifier.drawWithContent {
                        assertTrue(drawContext.canvas.nativeCanvas.isHardwareAccelerated)
                        clipWidth = drawContext.canvas.nativeCanvas.clipBounds.width()
                        drawContent()
                    }.testTag("wide-native-shadow"), shadows.style, onTextLayout = { layout = it })
                }
            }
        }
        for (radius in listOf<Number>(0, 1e-30)) {
            compose.runOnIdle { blur.value = radius }
            compose.waitForIdle()
            val reference = compose.onNodeWithTag("wide-native-glyph").fetchSemanticsNode().boundsInWindow
            val source = compose.onNodeWithTag("wide-native-shadow").fetchSemanticsNode().boundsInWindow
            compose.onNodeWithTag("wide-native-shadow").assertTextEquals(text)
            compose.runOnIdle {
                val bitmap = captureHardware()
                try {
                    assertTrue("real native hardware viewport must exceed the former1020px working cap: $clipWidth", clipWidth > 1020)
                    var ink = 0
                    for (y in 0 until 70) for (x in 0 until 200) {
                        val expected = bitmap.getPixel(reference.left.roundToInt() + x, reference.top.roundToInt() + y)
                        val actual = bitmap.getPixel(source.left.roundToInt() + x + 100, source.top.roundToInt() + y)
                        assertTrue("native sharp CJK/glyph/underline coverage blur=$radius viewport=$clipWidth at($x,$y) expected=${Integer.toHexString(expected)} actual=${Integer.toHexString(actual)}", (1..2).all {
                            kotlin.math.abs((expected shr (it * 8) and 255) - (actual shr (it * 8) and 255)) <= 2
                        })
                        assertEquals(255, android.graphics.Color.blue(actual))
                        if (android.graphics.Color.red(expected) < 100) ink++
                    }
                    assertTrue("actual native glyph/decorative ink must be compared", ink > 100)
                    val background = bitmap.getPixel(source.left.roundToInt() + 1, source.top.roundToInt() + 2)
                    assertEquals(255, android.graphics.Color.red(background))
                    assertTrue("original native inline background remains present", android.graphics.Color.green(background) < 230)
                } finally { bitmap.recycle() }
            }
        }
    }

}

@Implements(android.widget.EdgeEffect::class)
class FrameworkEdgeEffectShadow
