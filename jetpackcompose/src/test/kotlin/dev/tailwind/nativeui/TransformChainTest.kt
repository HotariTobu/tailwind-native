package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.*
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.platform.*
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.*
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
class TransformChainTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun orderedDepthMatchesIndependentBrowserRasters() {
        val reversed = mutableStateOf(false); val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val origin = TransformOrigin(0f, 0f)
                val transform = if (reversed.value) Modifier.rotate3D(x = 30, y = 45, origin = origin).translateZ(10, perspective = 300, origin = origin)
                    else Modifier.translateZ(10, origin = origin).rotate3D(x = 30, y = 45, perspective = 300, origin = origin)
                Box(Modifier.size(320.dp, 240.dp).bg(Color.White).testTag("scene"), contentAlignment = AbsoluteAlignment.TopLeft) {
                    Box(Modifier.absoluteOffset(80.dp, 80.dp).size(80.dp, 60.dp).then(transform).bg(Color.Red))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        for (reverse in listOf(false, true)) for (direction in listOf(false, true)) {
            compose.runOnIdle { reversed.value = reverse; rtl.value = direction }
            val name = if (reverse) "rotation-before-depth" else "depth-before-rotation"
            val oracle = javaClass.classLoader!!.getResourceAsStream("transform-chain/$name.png").use { BitmapFactory.decodeStream(it) }!!
            val bounds = compose.onNodeWithTag("scene").fetchSemanticsNode().boundsInWindow
            var red = 0; var white = 0; var mismatches = 0
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    for (y in 4 until 236 step 4) for (x in 4 until 316 step 4) {
                        val expected = oracle.getPixel(x, y)
                        if (expected != android.graphics.Color.RED && expected != android.graphics.Color.WHITE) continue
                        if (!(-2..2).all { dy -> (-2..2).all { dx -> oracle.getPixel(x + dx, y + dy) == expected } }) continue
                        if (expected == android.graphics.Color.RED) red++ else white++
                        val actual = bitmap.getPixel((bounds.left + x * density).roundToInt(), (bounds.top + y * density).roundToInt())
                        if (actual != expected) mismatches++
                    }
                } finally { bitmap.recycle(); oracle.recycle() }
            }
            assertTrue(red > 100 && white > 100)
            assertEquals("Browser raster reversed=$reverse RTL=$direction", 0, mismatches)
        }
    }

    @Test fun cameraPlaneDoesNotCullVisibleNativeOverflowWhenLayoutCornersAreBehind() {
        compose.setContent {
            Box(Modifier.size(320.dp, 240.dp).bg(Color.White).testTag("overflow-scene"), contentAlignment = AbsoluteAlignment.TopLeft) {
                Box(Modifier.absoluteOffset(250.dp, 80.dp).size(80.dp, 60.dp)
                    .translateZ(25, origin = TransformOrigin(0f, 0f))
                    .rotateY(-60, perspective = 40, origin = TransformOrigin(0f, 0f))) {
                    // This is ordinary native overflow, outside the parent's layout box.
                    Box(Modifier.absoluteOffset((-60).dp, 0.dp).size(80.dp, 60.dp).bg(Color.Red))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        val bounds = compose.onNodeWithTag("overflow-scene").fetchSemanticsNode().boundsInWindow
        // Independent scalar CSS point sequence. All layout X in [0,80] has
        // negative W, but overflowing source (-40,20) is in front of the camera.
        val x = -40.0; val y = 20.0; val depth = 100.0
        val rotatedX = kotlin.math.cos(Math.PI / 3) * x - kotlin.math.sin(Math.PI / 3) * depth
        val rotatedZ = kotlin.math.sin(Math.PI / 3) * x + kotlin.math.cos(Math.PI / 3) * depth
        val w = 1 - rotatedZ / 40
        assertTrue(w > 0)
        val pixelX = (bounds.left + (250 + rotatedX / w) * density).roundToInt()
        val pixelY = (bounds.top + (80 + y / w) * density).roundToInt()
        compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                assertEquals("Visible native overflow must survive a behind-camera layout box", android.graphics.Color.RED, bitmap.getPixel(pixelX, pixelY))
            } finally { bitmap.recycle() }
        }
    }

    @Test fun cameraFreeOrderedDepthPreservesNativeInverseSemanticsAndPhysicalTargets() {
        val reversed = mutableStateOf(false); val rtl = mutableStateOf(false)
        var rootCoordinates: LayoutCoordinates? = null
        var sourceCoordinates: LayoutCoordinates? = null
        var clicks = 0
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val origin = TransformOrigin(0f, 0f)
                val transform = if (reversed.value) Modifier.rotate3D(x = 30, y = 45, origin = origin).translateZ(10, origin = origin)
                    else Modifier.translateZ(10, origin = origin).rotate3D(x = 30, y = 45, origin = origin)
                Box(Modifier.size(320.dp, 240.dp).bg(Color.White).testTag("orthographic-scene")
                    .onGloballyPositioned { rootCoordinates = it }, contentAlignment = AbsoluteAlignment.TopLeft) {
                    Box(Modifier.absoluteOffset(80.dp, 80.dp).size(80.dp, 60.dp).then(transform)
                        .onGloballyPositioned { sourceCoordinates = it }.clickable { clicks++ }.bg(Color.Red).testTag("orthographic-plane"))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        val originalNode = compose.onNodeWithTag("orthographic-plane").fetchSemanticsNode().id
        for (reverse in listOf(false, true)) for (direction in listOf(false, true)) {
            compose.runOnIdle { reversed.value = reverse; rtl.value = direction }
            assertEquals(originalNode, compose.onNodeWithTag("orthographic-plane").fetchSemanticsNode().id)
            val bounds = compose.onNodeWithTag("orthographic-scene").fetchSemanticsNode().boundsInWindow
            for (source in listOf(Offset(5f, 5f), Offset(40f, 30f), Offset(75f, 55f))) {
                // Independent scalar 3D point sequence; no production matrix/factor helper.
                val depth = if (reverse) 0.0 else 40.0
                val x = kotlin.math.cos(Math.PI / 4) * source.x + kotlin.math.sin(Math.PI / 4) * depth
                val z = -kotlin.math.sin(Math.PI / 4) * source.x + kotlin.math.cos(Math.PI / 4) * depth
                val y = kotlin.math.cos(Math.PI / 6) * source.y - kotlin.math.sin(Math.PI / 6) * z
                val point = Offset((80 + x).toFloat() * density, (80 + y).toFloat() * density)
                compose.runOnIdle {
                    val inverse = requireNotNull(sourceCoordinates).localPositionOf(requireNotNull(rootCoordinates), point)
                    assertEquals("Native inverse X reversed=$reverse RTL=$direction", source.x * density, inverse.x, 0.002f * density)
                    assertEquals("Native inverse Y reversed=$reverse RTL=$direction", source.y * density, inverse.y, 0.002f * density)
                    val view = compose.activity.window.decorView
                    val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                    try {
                        view.draw(Canvas(bitmap))
                        assertEquals("Native paint positive reversed=$reverse RTL=$direction source=$source", android.graphics.Color.RED,
                            bitmap.getPixel((bounds.left + point.x).roundToInt(), (bounds.top + point.y).roundToInt()))
                    } finally { bitmap.recycle() }
                }
                val before = clicks
                compose.onNodeWithTag("orthographic-scene").performTouchInput { click(point) }
                compose.runOnIdle { assertEquals("Physical target reversed=$reverse RTL=$direction source=$source", before + 1, clicks) }
            }
        }
    }

    @OptIn(ExperimentalComposeUiApi::class)
    @Test fun orderedDepthKeepsTheOriginalInputConnectionCompositionAndSelection() {
        val enabled = mutableStateOf(false); val reversed = mutableStateOf(false)
        val requester = FocusRequester()
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        var identity: Any? = null
        compose.setContent {
            input = rememberTextFieldState("Kept")
            identity = remember { Any() }
            val origin = TransformOrigin(0f, 0f)
            val depth = if (enabled.value) 10 else 0
            val x = if (enabled.value) 30 else 0; val y = if (enabled.value) 45 else 0
            val transform = if (reversed.value) Modifier.rotate3D(x = x, y = y, origin = origin).translateZ(depth, perspective = 300, origin = origin)
                else Modifier.translateZ(depth, origin = origin).rotate3D(x = x, y = y, perspective = 300, origin = origin)
            InterceptPlatformTextInput(interceptor) {
                BasicTextField(input, Modifier.size(160.dp, 60.dp).then(transform).focusRequester(requester).testTag("input"))
            }
        }
        val original = input; val local = identity
        compose.runOnIdle { requester.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        val connection = compose.runOnIdle { requireNotNull(request).createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        for ((active, reverse) in listOf(true to false, true to true, false to true, true to false)) {
            compose.runOnIdle { enabled.value = active; reversed.value = reverse }
            compose.onNodeWithTag("input").assertIsFocused()
            compose.runOnIdle {
                assertSame(original, input); assertSame(local, identity)
                assertEquals("K仮t", input.text.toString())
                assertEquals("K仮", connection.getTextBeforeCursor(100, 0).toString())
                assertEquals("t", connection.getTextAfterCursor(100, 0).toString())
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)); assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K確t")
    }
}
