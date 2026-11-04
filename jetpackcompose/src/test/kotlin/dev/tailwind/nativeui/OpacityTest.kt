package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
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
class OpacityTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun zeroOpacityKeepsNativeEditingAndSelectionAvailable() {
        val percent = mutableStateOf(100.0)
        lateinit var state: TextFieldState
        compose.setContent {
            state = rememberTextFieldState("native")
            BasicTextField(state, Modifier.size(180.dp, 40.dp).opacityPercent(percent.value).testTag("input"))
        }
        val input = compose.onNodeWithTag("input").performClick()
        input.performTextInputSelection(TextRange(1, 4))
        val original = state
        for (value in listOf(-1.0, 0.0, 50.0, 101.0, 100.0)) {
            compose.runOnIdle { percent.value = value }
            compose.waitForIdle()
            input.assertIsFocused().assertTextEquals("native")
            compose.runOnIdle {
                assertSame(original, state)
                assertEquals(TextRange(1, 4), state.selection)
            }
        }
        compose.runOnIdle { percent.value = 0.0 }
        input.performTextInput("X")
        input.assertIsFocused().assertTextEquals("nXve")
    }

    @Test fun finitePercentagesClampAndOverlappingChildrenCompositeAsOneGroup() {
        val percent = mutableStateOf(100.0)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(60.dp).bg(Color.White)) {
                    Box(Modifier.offset(10.dp, 10.dp).size(40.dp).opacityPercent(percent.value).testTag("group")) {
                        Box(Modifier.size(30.dp).bg(Color.Red))
                        Box(Modifier.offset(10.dp).size(30.dp).bg(Color.Blue))
                    }
                }
            }
        }
        for (value in listOf(-Double.MAX_VALUE, -1.0, 0.0, 25.0, 50.0, 100.0, 101.0, Double.MAX_VALUE)) {
            compose.runOnIdle { percent.value = value }
            compose.waitForIdle()
            val bounds = compose.onNodeWithTag("group").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val image = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(image))
                    val alpha = (value.coerceIn(0.0, 100.0) / 100 * 255).roundToInt()
                    val red = image.getPixel(bounds.left.roundToInt() + 5, bounds.top.roundToInt() + 5)
                    val overlap = image.getPixel(bounds.left.roundToInt() + 15, bounds.top.roundToInt() + 5)
                    fun assertChannels(expected: Int, actual: Int) {
                        // Native 8-bit layer compositing can round an intermediate channel by one.
                        val tolerance = if (alpha == 0 || alpha == 255) 0 else 1
                        for (shift in listOf(24, 16, 8, 0)) {
                            val wanted = (expected ushr shift) and 255
                            val observed = (actual ushr shift) and 255
                            assertTrue("percent=$value channel=$shift expected=$wanted actual=$observed",
                                kotlin.math.abs(wanted - observed) <= tolerance)
                        }
                    }
                    assertChannels(android.graphics.Color.rgb(255, 255 - alpha, 255 - alpha), red)
                    assertChannels(android.graphics.Color.rgb(255 - alpha, 255 - alpha, 255), overlap)
                } finally { image.recycle() }
            }
        }
    }
}
