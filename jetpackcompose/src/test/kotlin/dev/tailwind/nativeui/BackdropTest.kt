package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.RenderNode
import android.graphics.HardwareRenderer
import android.graphics.PixelFormat
import android.media.ImageReader
import android.view.View
import android.view.ViewGroup
import androidx.compose.ui.InternalComposeUiApi
import androidx.compose.ui.platform.ViewRootForTest
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.roundToInt

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class BackdropTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @OptIn(InternalComposeUiApi::class)
    private fun invalidateDrawingLayers(view: View) {
        (view as? ViewRootForTest)?.invalidateDescendants()
        if (view is ViewGroup) for (index in 0 until view.childCount) invalidateDrawingLayers(view.getChildAt(index))
        view.invalidate()
    }

    private fun capture(view: View, hardware: Boolean): Bitmap {
        if (!hardware) return Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888).also { view.draw(Canvas(it)) }
        invalidateDrawingLayers(view)
        val node = RenderNode("TailwindNative.backdrop.test")
        node.setPosition(0, 0, view.width, view.height)
        val canvas = node.beginRecording()
        org.junit.Assert.assertTrue(canvas.isHardwareAccelerated)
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


    @Test fun invertSamplesThePositionedBackdropAndKeepsForegroundAndOutsidePixelsUnchanged() {
        val moved = mutableStateOf(false)
        val enabled = mutableStateOf(true)
        val changed = mutableStateOf(false)
        compose.setContent {
            val source = TW.rememberBackdrop()
            Box(Modifier.size(160.dp).background(Color.White).testTag("root")) {
                Box(Modifier.size(120.dp).backdropSource(source).background(if (changed.value) Color.Green else Color.Red)) {
                    Box(Modifier.absoluteOffset(x = 60.dp).size(60.dp, 120.dp).background(Color.Blue))
                }
                Box(Modifier.absoluteOffset(x = if (moved.value) 70.dp else 20.dp, y = 20.dp)
                    .size(40.dp).testTag("receiver").variant(enabled.value) { backdropInvert(source) }) {
                    Box(Modifier.size(8.dp).background(Color.Magenta))
                }
            }
        }
        for ((move, active, update) in listOf(Triple(false, true, false), Triple(true, true, false),
            Triple(false, true, true), Triple(false, false, true), Triple(false, true, false))) {
            compose.runOnIdle { moved.value = move; enabled.value = active; changed.value = update }
            compose.waitForIdle()
            val root = compose.onNodeWithTag("root").fetchSemanticsNode().boundsInWindow
            val receiver = compose.onNodeWithTag("receiver").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    fun pixel(x: Float, y: Float) = bitmap.getPixel(x.roundToInt(), y.roundToInt())
                    val background = if (move) android.graphics.Color.BLUE else if (update) android.graphics.Color.GREEN else android.graphics.Color.RED
                    val expected = if (active) background xor 0x00ffffff else background
                    assertEquals("only the backdrop is inverted", expected,
                        pixel(receiver.center.x, receiver.center.y))
                    assertEquals("foreground remains magenta", android.graphics.Color.MAGENTA,
                        pixel(receiver.left + 2, receiver.top + 2))
                    assertEquals("source outside the receiver remains unchanged",
                        if (update) android.graphics.Color.GREEN else android.graphics.Color.RED,
                        pixel(root.left + 2, root.top + 2))
                } finally { bitmap.recycle() }
            }
        }
    }
    @Test fun transformedReceiversSampleTheSourceInItsOwnCoordinates() {
        val angle = mutableStateOf(0f)
        val zoom = mutableStateOf(1f)
        val sourceZoom = mutableStateOf(1f)
        var receiver: LayoutCoordinates? = null
        var root: LayoutCoordinates? = null
        compose.setContent {
            val source = TW.rememberBackdrop()
            Box(Modifier.size(200.dp).background(Color.White).onGloballyPositioned { root = it }) {
                Box(Modifier.size(120.dp).graphicsLayer { scaleX = sourceZoom.value; scaleY = sourceZoom.value }
                    .backdropSource(source).background(Color.Red)) {
                    Box(Modifier.absoluteOffset(x = 60.dp).size(60.dp, 120.dp).background(Color.Blue))
                }
                Box(Modifier.absoluteOffset(x = 40.dp, y = 30.dp).size(40.dp)
                    .graphicsLayer { rotationZ = angle.value; scaleX = zoom.value; scaleY = zoom.value }
                    .onGloballyPositioned { receiver = it }.backdropInvert(source))
            }
        }
        for ((rotation, scale, sourceScale) in listOf(Triple(0f, 1f, 1f), Triple(90f, 1f, 1f),
            Triple(90f, 1.5f, 1f), Triple(0f, 1.5f, 1.25f), Triple(0f, 1f, 1f))) {
            compose.runOnIdle { angle.value = rotation; zoom.value = scale; sourceZoom.value = sourceScale }
            compose.waitForIdle()
            compose.runOnIdle {
                val target = requireNotNull(receiver)
                val container = requireNotNull(root)
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    for (x in listOf(.2f, .8f)) for (y in listOf(.2f, .8f)) {
                        val point = target.localToWindow(Offset(target.size.width * x, target.size.height * y))
                        val local = container.windowToLocal(point)
                        val expected = if (local.x < container.size.width * .3f) android.graphics.Color.CYAN else android.graphics.Color.YELLOW
                        assertEquals("rotation=$rotation scale=$scale sourceScale=$sourceScale local=$local", expected,
                            bitmap.getPixel(point.x.roundToInt(), point.y.roundToInt()))
                    }
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun backdropColorFiltersComposeInTailwindOrderAndLeaveForegroundUntouched() {
        val mode = mutableStateOf(0)
        compose.setContent {
            val source = TW.rememberBackdrop()
            Box(Modifier.size(120.dp).testTag("colorRoot")) {
                Box(Modifier.size(120.dp).backdropSource(source).background(Color.Red))
                val filter = when (mode.value) {
                    0 -> Modifier.backdropBrightnessPercent(source, 50)
                    1 -> Modifier.backdropContrastPercent(source, 0)
                    2 -> Modifier.backdropGrayscalePercent(source)
                    3 -> Modifier.backdropHueRotate(source, 180)
                    4 -> Modifier.backdropInvert(source)
                    5 -> Modifier.backdropSaturate(source, 0)
                    6 -> Modifier.backdropSepia(source)
                    7 -> Modifier.backdropBrightnessPercent(source, 50).backdropInvert(source)
                    8 -> Modifier.backdropInvert(source).backdropBrightnessPercent(source, 50)
                    9 -> Modifier.backdropInvert(source).backdropOpacity(source, 50)
                    else -> Modifier.backdropBrightnessPercent(source, 0).backdropBrightnessPercent(source, 100)
                }
                Box(Modifier.absoluteOffset(x = 20.dp, y = 20.dp).size(60.dp).then(filter).testTag("colors")) {
                    Box(Modifier.size(8.dp).background(Color.Magenta))
                }
            }
        }
        val expected = listOf(0x800000, 0x808080, 0x363636, 0x006d6d, 0x00ffff,
            0x363636, 0x645945, 0x80ffff, 0x80ffff, 0x808080, 0xff0000)
        for (index in expected.indices) {
            compose.runOnIdle { mode.value = index }
            compose.waitForIdle()
            val bounds = compose.onNodeWithTag("colors").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    val actual = bitmap.getPixel(bounds.center.x.roundToInt(), bounds.center.y.roundToInt())
                    for (shift in listOf(0, 8, 16)) assertEquals("mode=$index channel=$shift",
                        ((expected[index] shr shift) and 255).toFloat(), ((actual shr shift) and 255).toFloat(), 1f)
                    assertEquals("foreground remains unchanged", android.graphics.Color.MAGENTA,
                        bitmap.getPixel(bounds.left.roundToInt() + 2, bounds.top.roundToInt() + 2))
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun changingBackdropFiltersPreservesNativeInputFocusSelectionAndEditing() {
        val mode = mutableStateOf(0)
        lateinit var state: TextFieldState
        compose.setContent {
            val source = TW.rememberBackdrop()
            state = rememberTextFieldState("Kept")
            Box(Modifier.size(160.dp)) {
                Box(Modifier.size(160.dp).backdropSource(source).background(Color.Red))
                BasicTextField(state, Modifier.size(120.dp, 60.dp).testTag("input")
                    .variant(mode.value != 0) { backdropInvert(source) }
                    .variant(mode.value >= 2) { backdropBrightnessPercent(source, 50) }
                    .variant(mode.value == 3) { backdropOpacity(source, 50).backdropBlur(source, 4) })
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        for (value in listOf(1, 2, 3, 0, 2)) {
            compose.runOnIdle { mode.value = value }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(TextRange(1, 3), state.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun backdropBlurSamplesBeyondTheReceiverAndClipsOnlyTheFilteredResult() {
        val radius = mutableStateOf(0)
        val inverted = mutableStateOf(false)
        compose.setContent {
            val source = TW.rememberBackdrop()
            Box(Modifier.size(140.dp).testTag("blurRoot")) {
                Box(Modifier.size(120.dp).backdropSource(source).background(Color.Red)) {
                    Box(Modifier.absoluteOffset(x = 60.dp).size(60.dp, 120.dp).background(Color.Blue))
                }
                Box(Modifier.absoluteOffset(x = 60.dp, y = 20.dp).size(40.dp)
                    .backdropBlur(source, radius.value).variant(inverted.value) { backdropInvert(source) }.testTag("blur")) {
                    Box(Modifier.size(8.dp).background(Color.Magenta))
                }
            }
        }
        var previousRed = -1
        for (hardware in listOf(false, true)) for ((amount, invert) in listOf(0 to false, 4 to false, 8 to false, 4 to true, 0 to false)) {
            compose.runOnIdle { radius.value = amount; inverted.value = invert }
            compose.waitForIdle()
            val bounds = compose.onNodeWithTag("blur").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = capture(view, hardware)
                try {
                    val unit = bounds.width / 40
                    val pixel = bitmap.getPixel((bounds.left + 2 * unit).roundToInt(), bounds.center.y.roundToInt())
                    val red = android.graphics.Color.red(pixel)
                    val blue = android.graphics.Color.blue(pixel)
                    if (amount == 0) assertEquals(android.graphics.Color.BLUE, pixel)
                    else if (!invert) {
                        org.junit.Assert.assertTrue("red outside the receiver contributes to blur", red in 30..130)
                        org.junit.Assert.assertTrue("larger sigma spreads farther", red > previousRed)
                        assertEquals(255f, (red + blue).toFloat(), 1f)
                        assertEquals(0, android.graphics.Color.green(pixel))
                    } else {
                        assertEquals(255, android.graphics.Color.green(pixel))
                        org.junit.Assert.assertTrue(red in 125..225 && blue in 30..130)
                    }
                    if (!invert) previousRed = red
                    assertEquals("outside the receiver is not filtered", android.graphics.Color.RED,
                        bitmap.getPixel((bounds.left - 2 * unit).roundToInt(), bounds.center.y.roundToInt()))
                    assertEquals("foreground stays sharp and unfiltered", android.graphics.Color.MAGENTA,
                        bitmap.getPixel((bounds.left + 2 * unit).roundToInt(), (bounds.top + 2 * unit).roundToInt()))
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun translucentBackdropBlurKeepsItsColorAndScalesWithTheReceiverOnBothBackends() {
        val scale = mutableStateOf(1f)
        compose.setContent {
            val source = TW.rememberBackdrop()
            Box(Modifier.size(160.dp).background(Color.White)) {
                Box(Modifier.size(120.dp).backdropSource(source)) {
                    Box(Modifier.size(60.dp, 120.dp).background(Color.Red.copy(alpha = .5f)))
                }
                Box(Modifier.absoluteOffset(x = 60.dp, y = 20.dp).size(40.dp)
                    .graphicsLayer { scaleX = scale.value; scaleY = scale.value; transformOrigin = TransformOrigin(0f, 0f) }
                    .backdropBlur(source, 4).testTag("translucentBlur"))
            }
        }
        for (hardware in listOf(false, true)) {
            var referenceGreen: Int? = null
            for (zoom in listOf(1f, 1.5f, 1f)) {
                compose.runOnIdle { scale.value = zoom }
                compose.waitForIdle()
                val bounds = compose.onNodeWithTag("translucentBlur").fetchSemanticsNode().boundsInWindow
                compose.runOnIdle {
                    val bitmap = capture(compose.activity.window.decorView, hardware)
                    try {
                        val unit = bounds.width / 40
                        val pixel = bitmap.getPixel((bounds.left + 2 * unit).roundToInt(), bounds.center.y.roundToInt())
                        val red = android.graphics.Color.red(pixel)
                        val green = android.graphics.Color.green(pixel)
                        val blue = android.graphics.Color.blue(pixel)
                        assertEquals("translucent red must not acquire a dark halo", 255f, red.toFloat(), 1f)
                        assertEquals(green, blue)
                        org.junit.Assert.assertTrue("blurred alpha contributes beyond the source edge", green in 205..240)
                        if (referenceGreen == null) referenceGreen = green
                        else assertEquals("sigma scales with receiver, hardware=$hardware zoom=$zoom", referenceGreen!!.toFloat(), green.toFloat(), 4f)
                    } finally { bitmap.recycle() }
                }
            }
        }
    }

    @Test fun subpixelBackdropBlurDoesNotJumpToALargerNativeMinimum() {
        val radius = mutableStateOf(.1f)
        compose.setContent {
            val source = TW.rememberBackdrop()
            Box(Modifier.size(140.dp)) {
                Box(Modifier.size(120.dp).backdropSource(source).background(Color.Red)) {
                    Box(Modifier.absoluteOffset(x = 60.dp).size(60.dp, 120.dp).background(Color.Blue))
                }
                Box(Modifier.absoluteOffset(x = 60.dp, y = 20.dp).size(40.dp)
                    .backdropBlur(source, radius.value).testTag("subpixelBlur"))
            }
        }
        for (value in listOf(.1f, .01f, .0001f, 1e-30f, 0f, .1f)) {
            compose.runOnIdle { radius.value = value }
            compose.waitForIdle()
            val bounds = compose.onNodeWithTag("subpixelBlur").fetchSemanticsNode().boundsInWindow
            for (hardware in listOf(false, true)) compose.runOnIdle {
                val bitmap = capture(compose.activity.window.decorView, hardware)
                try {
                    val pixel = bitmap.getPixel(bounds.left.roundToInt(), bounds.center.y.roundToInt())
                    assertEquals("sigma=$value hardware=$hardware must not bleed red at this tiny radius", 0f,
                        android.graphics.Color.red(pixel).toFloat(), 1f)
                    assertEquals(255f, android.graphics.Color.blue(pixel).toFloat(), 1f)
                } finally { bitmap.recycle() }
            }
        }
    }

}
