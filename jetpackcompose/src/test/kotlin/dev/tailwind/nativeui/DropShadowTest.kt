package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.RenderNode
import android.graphics.HardwareRenderer
import android.graphics.PixelFormat
import android.media.ImageReader
import android.view.View
import android.view.ViewGroup
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.InternalComposeUiApi
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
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
class DropShadowTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @OptIn(InternalComposeUiApi::class)
    private fun invalidateDrawingLayers(view: View) {
        (view as? ViewRootForTest)?.invalidateDescendants()
        if (view is ViewGroup) for (index in 0 until view.childCount) invalidateDrawingLayers(view.getChildAt(index))
        view.invalidate()
    }

    private var hardwareCapture = false
    private fun pixel(x: Int, y: Int, hardware: Boolean = hardwareCapture): Color {
        val bounds = compose.onNodeWithTag("canvas").fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            if (hardware) {
                invalidateDrawingLayers(view)
                val node = RenderNode("TailwindNative.dropShadow.test")
                node.setPosition(0, 0, view.width, view.height)
                val canvas = node.beginRecording()
                assertTrue(canvas.isHardwareAccelerated)
                try { view.draw(canvas) } finally { node.endRecording() }
                val reader = ImageReader.newInstance(view.width, view.height, PixelFormat.RGBA_8888, 1)
                val renderer = HardwareRenderer()
                try {
                    renderer.setSurface(reader.surface)
                    renderer.setContentRoot(node)
                    renderer.createRenderRequest().syncAndDraw()
                    val image = requireNotNull(reader.acquireNextImage())
                    try {
                        val plane = image.planes[0]
                        val bitmap = Bitmap.createBitmap(plane.rowStride / plane.pixelStride, image.height, Bitmap.Config.ARGB_8888)
                        try {
                            bitmap.copyPixelsFromBuffer(plane.buffer)
                            return@runOnIdle Color(bitmap.getPixel((bounds.left + x).roundToInt(), (bounds.top + y).roundToInt()))
                        } finally { bitmap.recycle() }
                    } finally { image.close() }
                } finally {
                    renderer.setContentRoot(null)
                    node.discardDisplayList()
                    renderer.destroy()
                    reader.close()
                }
            }
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                Color(bitmap.getPixel((bounds.left + x).roundToInt(), (bounds.top + y).roundToInt()))
            } finally { bitmap.recycle() }
        }
    }

    @Test fun shadowFollowsAlphaHolesAndUsesPhysicalOffsets() {
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.width(100.dp).height(40.dp).bg(Color.White).testTag("canvas"), contentAlignment = AbsoluteAlignment.TopLeft) {
                    Row(Modifier.absoluteOffset(10.dp, 10.dp).dropShadow(Color.Blue, x = 40)
                        .width(30.dp).height(10.dp).testTag("content")) {
                        Box(Modifier.width(10.dp).height(10.dp).bg(Color.Red))
                        Spacer(Modifier.width(10.dp))
                        Box(Modifier.width(10.dp).height(10.dp).bg(Color.Red))
                    }
                }
            }
        }
        for (backend in listOf(false, true)) for (direction in listOf(false, true)) {
            hardwareCapture = backend
            compose.runOnIdle { rtl.value = direction }
            val content = compose.onNodeWithTag("content").getUnclippedBoundsInRoot()
            assertEquals(30.dp, content.right - content.left)
            assertEquals(10.dp, content.bottom - content.top)
            assertEquals(Color.Red, pixel(15, 15)); assertEquals(Color.Blue, pixel(55, 15))
            assertEquals(Color.White, pixel(65, 15)); assertEquals(Color.Blue, pixel(75, 15))
        }
    }

    @Test fun blurUsesGaussianStandardDeviation() {
        compose.setContent {
            Box(Modifier.width(160.dp).height(120.dp).bg(Color.White).testTag("canvas")) {
                Box(Modifier.absoluteOffset(20.dp, 20.dp).width(20.dp).height(80.dp).bg(Color.Red)
                    .dropShadow(Color.Blue, blur = 4, x = 60))
            }
        }
        for (backend in listOf(false, true)) {
            hardwareCapture = backend
            val sample = pixel(104, 60)
            assertTrue(abs(sample.red * 255 - 222) <= 12)
            assertTrue(abs(sample.green * 255 - 222) <= 12)
            assertEquals(1f, sample.blue, .01f)
            assertEquals(Color.Red, pixel(25, 60))
        }
    }

    @Test fun shadowChangesPreserveNativeInputFocusAndSelection() {
        val active = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            Box(Modifier.width(200.dp).height(80.dp).bg(Color.White).testTag("canvas")) {
                BasicTextField(input, Modifier.width(200.dp).height(40.dp)
                    .dropShadow(if (active.value) TW.DropShadow.Lg else TW.DropShadow.None).testTag("input"))
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (value in listOf(true, false, true, false)) {
            compose.runOnIdle { active.value = value }
            assertEquals(Color.White, pixel(195, 70, hardware = true))
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
    @Test fun alphaMultipliesAndChainedFiltersShadowEarlierResults() {
        val chain = mutableStateOf(false)
        compose.setContent {
            Box(Modifier.width(100.dp).height(60.dp).bg(Color.White).testTag("canvas")) {
                Row(Modifier.absoluteOffset(10.dp, 10.dp)
                    .dropShadow(listOf(
                        TW.DropShadowLayer(Color.Blue.copy(alpha = if (chain.value) 1f else .5f),x=40),
                        TW.DropShadowLayer(if (chain.value) Color.Green else Color.Transparent,y=20)))
                    .width(30.dp).height(10.dp)) {
                    Box(Modifier.width(10.dp).height(10.dp).bg(Color.Red.copy(alpha = if (chain.value) 1f else .5f)))
                    Spacer(Modifier.width(10.dp))
                    Box(Modifier.width(10.dp).height(10.dp).bg(Color.Red.copy(alpha = if (chain.value) 1f else .5f)))
                }
            }
        }
        for (backend in listOf(false, true)) {
            hardwareCapture = backend
            compose.runOnIdle { chain.value = false }
            val sample = pixel(55, 15)
            assertTrue(abs(sample.red * 255 - 191) <= 2 && abs(sample.green * 255 - 191) <= 2)
            assertEquals(1f, sample.blue, .01f)
            compose.runOnIdle { chain.value = true }
            assertEquals(Color.Blue, pixel(55, 15))
            assertEquals(Color.Green, pixel(55, 35)); assertEquals(Color.Green, pixel(75, 35)); assertEquals(Color.Green, pixel(15, 35))
            assertEquals(Color.White, pixel(65, 35))
        }
    }

    @Test fun overflowingContentCanCastShadowBackIntoVisibleBounds() {
        compose.setContent {
            Box(Modifier.width(100.dp).height(60.dp).bg(Color.White).testTag("canvas")) {
                Box(Modifier.absoluteOffset(150.dp, 10.dp).width(10.dp).height(10.dp).bg(Color.Red)
                    .dropShadow(Color.Blue, x = -100))
            }
        }
        for (backend in listOf(false, true)) {
            hardwareCapture = backend
            assertEquals(Color.Blue, pixel(55, 15))
            assertEquals(Color.White, pixel(45, 15))
        }
    }

    @Test fun fractionalShadowsKeepOriginalPaintAndReachEarlierOverflow() {
        val sigma = mutableStateOf(0f)
        val sourceCanvases = mutableListOf<Boolean>()
        val paintPasses = mutableListOf<Boolean>()
        val widePaint = android.graphics.Paint().apply {
            val space = android.graphics.ColorSpace.get(android.graphics.ColorSpace.Named.EXTENDED_SRGB)
            setColor(android.graphics.Color.pack(1.25f, .4f, -.1f, 1f, space))
        }
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.width(128.dp).height(64.dp).bg(Color.White).testTag("canvas")) {
                    val shadows = if (sigma.value == 0f) emptyList() else listOf(
                        TW.DropShadowLayer(Color.Black, sigma.value, x = 20),
                        TW.DropShadowLayer(Color.Black, y = 20),
                    )
                    Box(Modifier.width(32.dp).height(48.dp)
                        .drawWithContent {
                            val hardware = drawContext.canvas.nativeCanvas.isHardwareAccelerated
                            val before = sourceCanvases.size
                            drawContent()
                            assertEquals(listOf(hardware), sourceCanvases.subList(before, sourceCanvases.size))
                            paintPasses += hardware
                        }
                        .dropShadow(shadows).drawWithContent {
                        val canvas = drawContext.canvas.nativeCanvas
                        sourceCanvases += canvas.isHardwareAccelerated
                        canvas.drawRect(8f, 0f, 16f, 4f, widePaint)
                        drawRect(Color.Black, Offset(8f, 8f),
                            Size(8f, 16f))
                        drawRect(Color.Black, Offset(60f, 8f),
                            Size(8f, 16f))
                        drawContent()
                    })
                }
            }
        }

        for (hardware in listOf(false, true)) {
            compose.runOnIdle { sigma.value = 0f }
            fun sample(x: Int, y: Int): Color {
                val before = compose.runOnIdle { paintPasses.size }
                val color = pixel(x, y, hardware)
                compose.runOnIdle { assertTrue(hardware in paintPasses.drop(before)) }
                return color
            }
            val sourceColor = sample(10, 2)
            assertTrue(sourceColor != Color.White && sourceColor != Color.Black)
            assertEquals(Color.Black, sample(10, 12))
            assertEquals(Color.Black, sample(62, 12))
            assertEquals(Color.White, sample(27, 12))
            assertEquals(Color.White, sample(79, 12))
            assertEquals(Color.White, sample(83, 32))

            val expected = if (hardware) listOf(24, 27, 28) else listOf(25, 27, 29)
            for ((value, coverage) in listOf(.49f, .5f, .51f).zip(expected)) {
                compose.runOnIdle { sigma.value = value }
                val edge = Color(255 - coverage, 255 - coverage, 255 - coverage)
                assertEquals("Visible source color", sourceColor, sample(10, 2))
                assertEquals("Original shape", Color.Black, sample(10, 12))
                assertEquals("Original overflow", Color.Black, sample(62, 12))
                assertEquals("First shadow", edge, sample(27, 12))
                assertEquals("Fractional shadow from overflow", edge, sample(79, 12))
                val firstInterior = sample(83, 12)
                assertTrue("First shadow has an opaque interior", firstInterior.red < .02f)
                assertEquals("Second layer shadows the first layer's overflow", firstInterior, sample(83, 32))
            }
        }
    }

    @Test fun hardwareDropShadowMatchesTheSoftwareSilhouetteAndBlur() {
        val blur = mutableStateOf(0)
        val recordedHardware = mutableListOf<Boolean>()
        compose.setContent {
            Box(Modifier.width(160.dp).height(120.dp).bg(Color.White).testTag("canvas")) {
                Row(Modifier.absoluteOffset(20.dp, 20.dp).width(30.dp).height(80.dp)
                    .drawWithContent { recordedHardware += drawContext.canvas.nativeCanvas.isHardwareAccelerated; drawContent() }
                    .dropShadow(Color.Blue, blur = blur.value, x = 60)) {
                    Box(Modifier.width(10.dp).height(80.dp).bg(Color.Red))
                    Spacer(Modifier.width(10.dp))
                    Box(Modifier.width(10.dp).height(80.dp).bg(Color.Red))
                }
            }
        }
        for (sigma in listOf(0, 4, 0)) {
            compose.runOnIdle { blur.value = sigma }
            for (point in listOf(25 to 60, 85 to 60, 95 to 60, 105 to 60, 114 to 60)) {
                val software = pixel(point.first, point.second)
                compose.runOnIdle { recordedHardware.clear() }
                val hardware = pixel(point.first, point.second, hardware = true)
                compose.runOnIdle { assertTrue("Shadow source must use the RenderNode canvas", recordedHardware.any { it }) }
                assertTrue("$point sigma=$sigma software=$software hardware=$hardware",
                    abs(software.red - hardware.red) <= .025f && abs(software.green - hardware.green) <= .025f &&
                        abs(software.blue - hardware.blue) <= .025f && abs(software.alpha - hardware.alpha) <= .025f)
            }
        }
    }

    @Test fun tinyShadowBlurDoesNotAcquireANativeMinimumOrBlurTheOriginalContent() {
        val blur = mutableStateOf(.1f)
        compose.setContent {
            Box(Modifier.width(100.dp).height(80.dp).bg(Color.White).testTag("canvas")) {
                Box(Modifier.absoluteOffset(10.dp, 20.dp).width(20.dp).height(20.dp).bg(Color.Red)
                    .dropShadow(Color.Blue, blur = blur.value, x = 40))
            }
        }
        for (sigma in listOf(.1f, .01f, 1e-30f, 0f, .1f)) {
            compose.runOnIdle { blur.value = sigma }
            compose.waitForIdle()
            for (backend in listOf(false, true)) {
                hardwareCapture = backend
                val outside = pixel(49, 30)
                assertEquals("sigma=$sigma hardware=$backend must not acquire a stronger blur", 1f, outside.red, 1f / 255)
                assertEquals(1f, outside.green, 1f / 255)
                assertEquals(Color.Blue, pixel(50, 30))
                assertEquals("original content remains sharp and unmodified", Color.Red, pixel(10, 30))
            }
        }
    }

    @Test fun selfBlurUsesSpecifiedGaussianInBothModifierOrdersWithoutChangingLayout() {
        val afterBackground = mutableStateOf(false)
        compose.setContent {
            Box(Modifier.width(160.dp).height(120.dp).bg(Color.White).testTag("canvas")) {
                val base = Modifier.absoluteOffset(20.dp, 20.dp).width(20.dp).height(80.dp)
                Box((if (afterBackground.value) base.bg(Color.Blue).blur(4) else base.blur(4).bg(Color.Blue)).testTag("selfBlur"))
            }
        }
        for (after in listOf(false, true)) {
            compose.runOnIdle { afterBackground.value = after }
            compose.waitForIdle()
            val bounds = compose.onNodeWithTag("selfBlur").getUnclippedBoundsInRoot()
            assertEquals(20.dp, bounds.left); assertEquals(20.dp, bounds.top)
            assertEquals(20.dp, bounds.right - bounds.left); assertEquals(80.dp, bounds.bottom - bounds.top)
            for (backend in listOf(false, true)) {
                hardwareCapture = backend
                val sample = pixel(44, 60)
                assertTrue("sigma=4 hardware=$backend afterBackground=$after actual=$sample", abs(sample.red * 255 - 222) <= 12)
                assertTrue(abs(sample.green * 255 - 222) <= 12)
                assertEquals(1f, sample.blue, .01f)
            }
        }
    }

    @Test fun softwareGaussianPreservesNativeExtendedColorComponents() {
        val space = android.graphics.ColorSpace.get(android.graphics.ColorSpace.Named.EXTENDED_SRGB)
        val bitmap = Bitmap.createBitmap(40, 40, Bitmap.Config.RGBA_F16, true, space)
        try {
            val color = android.graphics.Color.pack(1.5f, -.1f, .25f, 1f, space)
            Canvas(bitmap).drawColor(color, android.graphics.BlendMode.SRC)
            val before = bitmap.getColor(20, 20)
            assertTrue(before.red() > 1 && before.green() < 0)
            gaussianBlurPixels(bitmap, 4f)
            val after = bitmap.getColor(20, 20)
            assertEquals(before.red(), after.red(), .003f)
            assertEquals(before.green(), after.green(), .003f)
            assertEquals(before.blue(), after.blue(), .003f)
        } finally { bitmap.recycle() }
    }

    @Test fun changingSelfBlurKeepsNativeInputBoundsFocusAndSelection() {
        val sigma = mutableStateOf(0f)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kept")
            Box(Modifier.width(200.dp).height(80.dp).bg(Color.White).testTag("canvas")) {
                BasicTextField(input, Modifier.width(160.dp).height(50.dp).blur(sigma.value).testTag("blurInput"))
            }
        }
        compose.onNodeWithTag("blurInput").performClick().performTextInputSelection(TextRange(1, 3))
        val initial = compose.onNodeWithTag("blurInput").getUnclippedBoundsInRoot()
        for (amount in listOf(4f, .1f, 0f, 8f)) {
            compose.runOnIdle { sigma.value = amount }
            compose.waitForIdle()
            compose.onNodeWithTag("blurInput").assertIsFocused().assertTextEquals("Kept")
            assertEquals(initial, compose.onNodeWithTag("blurInput").getUnclippedBoundsInRoot())
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
            pixel(20, 20, hardware = false)
            pixel(20, 20, hardware = true)
        }
        compose.onNodeWithTag("blurInput").performTextInput("XX")
        compose.onNodeWithTag("blurInput").assertTextEquals("KXXt")
    }

    @Test fun grayscaleUsesTheCSSLuminanceWeightsRatherThanSaturateZero() {
        val gray = grayscaleMatrix()
        assertEquals(.2126f, gray[0], .000001f)
        assertEquals(.7152f, gray[1], .000001f)
        assertEquals(.0722f, gray[2], .000001f)
        for (row in 1..2) for (column in 0..2) {
            assertEquals(gray[column], gray[row * 5 + column], .000001f)
        }
        val amount = mutableStateOf(100)
        compose.setContent {
            Box(Modifier.width(80.dp).height(60.dp).bg(Color.White).testTag("canvas")) {
                Box(Modifier.absoluteOffset(10.dp, 10.dp).width(40.dp).height(40.dp)
                    .bg(Color(0xff0000bb)).grayscalePercent(amount.value))
            }
        }
        for ((percent, expected) in listOf(100 to listOf(14, 14, 14), 0 to listOf(0, 0, 187), 200 to listOf(14, 14, 14))) {
            compose.runOnIdle { amount.value = percent }
            compose.waitForIdle()
            for (backend in listOf(false, true)) {
                val actual = pixel(30, 30, hardware = backend)
                assertEquals(expected[0].toFloat(), actual.red * 255, 1f)
                assertEquals(expected[1].toFloat(), actual.green * 255, 1f)
                assertEquals(expected[2].toFloat(), actual.blue * 255, 1f)
            }
        }
    }

    @Test fun colorFiltersIncludeTheBackgroundAndComposeInCanonicalOrder() {
        val mode = mutableStateOf(0)
        val afterBackground = mutableStateOf(true)
        fun filter(modifier: Modifier): Modifier = when (mode.value) {
            0 -> modifier.brightnessPercent(50)
            1 -> modifier.contrastPercent(0)
            2 -> modifier.grayscalePercent()
            3 -> modifier.hueRotate(180)
            4 -> modifier.invert()
            5 -> modifier.saturate(0)
            6 -> modifier.sepia()
            7 -> modifier.brightnessPercent(50).invert()
            else -> modifier.invert().brightnessPercent(50)
        }
        compose.setContent {
            Box(Modifier.width(80.dp).height(60.dp).bg(Color.White).testTag("canvas")) {
                val base = Modifier.absoluteOffset(10.dp, 10.dp).width(40.dp).height(40.dp)
                Box(if (afterBackground.value) filter(base.bg(Color.Red)) else filter(base).bg(Color.Red))
            }
        }
        val expected = listOf(0x800000, 0x808080, 0x363636, 0x006d6d, 0x00ffff,
            0x363636, 0x645945, 0x80ffff, 0x80ffff)
        for (after in listOf(true, false)) for (index in expected.indices) {
            compose.runOnIdle { afterBackground.value = after; mode.value = index }
            compose.waitForIdle()
            for (backend in listOf(false, true)) {
                val actual = pixel(30, 30, hardware = backend)
                assertEquals("filter=$index afterBackground=$after hardware=$backend", ((expected[index] shr 16) and 255).toFloat(), actual.red * 255, 1f)
                assertEquals(((expected[index] shr 8) and 255).toFloat(), actual.green * 255, 1f)
                assertEquals((expected[index] and 255).toFloat(), actual.blue * 255, 1f)
            }
        }
    }

    @Test fun changingColorFiltersKeepNativeInputBoundsFocusSelectionAndBackground() {
        val mode = mutableStateOf(0)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kept")
            Box(Modifier.width(200.dp).height(80.dp).bg(Color.White).testTag("canvas")) {
                val base = Modifier.width(160.dp).height(50.dp).bg(Color.Green).testTag("colorInput")
                val styled = when (mode.value) {
                    1 -> base.brightnessPercent(50)
                    2 -> base.invert()
                    3 -> base.contrastPercent(0)
                    4 -> base.sepia()
                    else -> base
                }
                BasicTextField(input, styled)
            }
        }
        compose.onNodeWithTag("colorInput").performClick().performTextInputSelection(TextRange(1, 3))
        val initial = compose.onNodeWithTag("colorInput").getUnclippedBoundsInRoot()
        val expected = listOf(0x00ff00, 0x008000, 0xff00ff, 0x808080, 0xc4af88)
        for (value in listOf(0, 1, 2, 3, 4, 0)) {
            compose.runOnIdle { mode.value = value }
            compose.waitForIdle()
            compose.onNodeWithTag("colorInput").assertIsFocused().assertTextEquals("Kept")
            assertEquals(initial, compose.onNodeWithTag("colorInput").getUnclippedBoundsInRoot())
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
            for (backend in listOf(false, true)) {
                val sample = pixel(150, 45, hardware = backend)
                assertEquals(((expected[value] shr 16) and 255).toFloat(), sample.red * 255, 1f)
                assertEquals(((expected[value] shr 8) and 255).toFloat(), sample.green * 255, 1f)
                assertEquals((expected[value] and 255).toFloat(), sample.blue * 255, 1f)
                assertEquals("outside the control remains unchanged", Color.White, pixel(175, 60, hardware = backend))
            }
        }
        compose.onNodeWithTag("colorInput").performTextInput("XX")
        compose.onNodeWithTag("colorInput").assertTextEquals("KXXt")
    }

}
