package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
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
class LuminanceMaskTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun luminanceMasksCombineBrightnessAndSourceAlpha() {
        val mode = mutableStateOf(TW.MaskMode.Luminance)
        val colors = listOf(Color.Red, Color.Green, Color.Blue, Color.White.copy(alpha = .5f), Color.Black, Color.White, Color(.5f, .5f, .5f),
            Color(.4f, .2f, .6f), Color.Red.copy(alpha = .5f), Color(.5f, .5f, .5f, .5f))
        compose.setContent {
            Box(Modifier.size(200.dp, 20.dp).bg(Color.White)) {
                Box(Modifier.size(200.dp, 20.dp).maskLayers(listOf(MaskLayer(mode = mode.value) {
                    for ((index, color) in colors.withIndex()) {
                        drawRect(color, Offset(index * size.width / colors.size, 0f), Size(size.width / colors.size, size.height))
                    }
                })).bg(Color.Red).testTag("mask"))
            }
        }
        for ((value, expected) in listOf(TW.MaskMode.Luminance to listOf(54, 182, 18, 128, 0, 255, 128, 69, 27, 64),
            TW.MaskMode.Alpha to listOf(255, 255, 255, 128, 255, 255, 255, 255, 128, 128))) {
            compose.runOnIdle { mode.value = value }
            val bounds = compose.onNodeWithTag("mask").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    for ((index, alpha) in expected.withIndex()) {
                        val color = bitmap.getPixel((bounds.left + (index + .5f) * bounds.width / colors.size).roundToInt(),
                            bounds.center.y.roundToInt())
                        assertEquals("$value stripe $index", (255 - alpha).toDouble(),
                            android.graphics.Color.green(color).toDouble(), 2.0)
                    }
                } finally { bitmap.recycle() }
            }
        }
    }
    @Test fun switchingMaskModePreservesNativeInputState() {
        val luminance = mutableStateOf(false)
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            state = androidx.compose.foundation.text.input.rememberTextFieldState()
            androidx.compose.foundation.text.BasicTextField(state,
                Modifier.size(200.dp, 40.dp).maskLayers(listOf(MaskLayer(
                    mode = if (luminance.value) TW.MaskMode.Luminance else TW.MaskMode.Alpha
                ) { drawRect(Color.White.copy(alpha = .8f)) })).testTag("input"))
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (value in listOf(true, false, true, false)) {
            compose.runOnIdle { luminance.value = value }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), state.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    private fun alphaAtCenter(tag: String): Int {
        val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                255 - android.graphics.Color.green(bitmap.getPixel(bounds.center.x.roundToInt(), bounds.center.y.roundToInt()))
            } finally { bitmap.recycle() }
        }
    }

    @Test fun gradientMaskModesPreserveColorAndAlphaAcrossAllGeometries() {
        val mode = mutableStateOf(TW.MaskMode.Alpha)
        val geometry = mutableStateOf(0)
        val color = Color(.4f, .2f, .6f, .5f)
        val stops = listOf(0f to color, 1f to color)
        compose.setContent {
            val mask = when (geometry.value) {
                0 -> Modifier.maskLinear(stops, mode = mode.value)
                1 -> Modifier.maskRadial(stops, mode = mode.value)
                else -> Modifier.maskConic(stops, mode = mode.value)
            }
            Box(Modifier.size(40.dp).bg(Color.White)) {
                Box(Modifier.size(40.dp).then(mask).bg(Color.Red).testTag("gradient"))
            }
        }
        for (kind in 0..2) for ((value, expected) in listOf(TW.MaskMode.Alpha to 128, TW.MaskMode.Luminance to 35)) {
            compose.runOnIdle { geometry.value = kind; mode.value = value }
            assertEquals("Geometry $kind, $value", expected.toDouble(), alphaAtCenter("gradient").toDouble(), 2.0)
        }
    }

    @Test fun luminanceConversionPrecedesMaskLayerComposition() {
        val operation = mutableStateOf(TW.MaskComposite.Add)
        compose.setContent {
            Box(Modifier.size(40.dp).bg(Color.White)) {
                Box(Modifier.size(40.dp).maskLayers(listOf(
                    MaskLayer(composite = operation.value, mode = TW.MaskMode.Luminance) { drawRect(Color.Red.copy(alpha = .5f)) },
                    MaskLayer { drawRect(Color.Black.copy(alpha = .5f)) }
                )).bg(Color.Red).testTag("composite"))
            }
        }
        val a = .2125 * .5
        val b = .5
        for (value in TW.MaskComposite.entries) {
            compose.runOnIdle { operation.value = value }
            val expected = when (value) {
                TW.MaskComposite.Add -> a + b * (1 - a)
                TW.MaskComposite.Subtract -> a * (1 - b)
                TW.MaskComposite.Intersect -> a * b
                TW.MaskComposite.Exclude -> a * (1 - b) + b * (1 - a)
            }
            assertEquals(value.toString(), expected * 255, alphaAtCenter("composite").toDouble(), 2.0)
        }
    }

    @Test fun gradientMaskLuminanceUsesTheInterpolatedColorSpace() {
        val interpolation = mutableStateOf(TW.GradientInterpolation.Oklab)
        compose.setContent {
            Box(Modifier.size(40.dp).bg(Color.White)) {
                Box(Modifier.size(40.dp).maskLinear(listOf(0f to Color.Black, 1f to Color.White),
                    degrees = 90, interpolation = interpolation.value, mode = TW.MaskMode.Luminance)
                    .bg(Color.Red).testTag("gradient"))
            }
        }
        val oklab = alphaAtCenter("gradient")
        compose.runOnIdle { interpolation.value = TW.GradientInterpolation.Srgb }
        val srgb = alphaAtCenter("gradient")
        assertEquals(true, oklab in 96..108)
        assertEquals(true, srgb in 124..136)
        assertEquals(true, srgb - oklab > 20)
    }

}
