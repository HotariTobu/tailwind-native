package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.animation.core.VectorConverter
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assertWidthIsEqualTo
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.test.StandardTestDispatcher
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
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
@OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
class TransitionPropertyTest {
    private val effects = StandardTestDispatcher()
    private val motionScale = mutableStateOf(1f)
    private val motionContext = object : MotionDurationScale {
        override val scaleFactor: Float get() = motionScale.value
    }
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>(effectContext = effects + motionContext)

    private fun advance(milliseconds: Long) {
        compose.mainClock.advanceTimeBy(milliseconds)
        compose.runOnUiThread { effects.scheduler.runCurrent() }
        compose.waitForIdle()
    }

    @Test fun selectedOpacityAnimatesWhileWidthSnapsAndNativeInputSurvives() {
        val active = mutableStateOf(false)
        val enabled = mutableStateOf(true)
        lateinit var selected: State<Float>
        lateinit var input: TextFieldState
        compose.setContent {
            input = rememberTextFieldState("漢字Kept")
            selected = TW.transition(targetValue = if (active.value) .2f else 1f,
                typeConverter = Float.VectorConverter, duration = 1000, ease = TW.Ease.Linear,
                enabled = enabled.value)
            Column {
                Box(Modifier.width(if (active.value) 160.dp else 80.dp).height(40.dp)
                    .background(Color.White).testTag("canvas")) {
                    Box(Modifier.size(20.dp).graphicsLayer { alpha = selected.value }.background(Color.Red))
                }
                BasicTextField(input, Modifier.testTag("input"))
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        val original = input
        compose.mainClock.autoAdvance = false
        compose.runOnIdle { active.value = true }
        repeat(3) { advance(16) }
        compose.onNodeWithTag("canvas").assertWidthIsEqualTo(160.dp)
        advance(400)
        val opacity = compose.runOnIdle { selected.value }
        assertTrue(opacity > .25f && opacity < .9f)
        val bounds = compose.onNodeWithTag("canvas").fetchSemanticsNode().boundsInWindow
        val density = compose.activity.resources.displayMetrics.density
        val pixel = compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                Color(bitmap.getPixel((bounds.left + 10 * density).toInt(), (bounds.top + 10 * density).toInt()))
            } finally { bitmap.recycle() }
        }
        assertEquals(1f, pixel.red, .02f)
        assertEquals(1f - opacity, pixel.green, .02f)
        assertEquals(1f - opacity, pixel.blue, .02f)

        compose.runOnIdle { enabled.value = false }
        repeat(3) { advance(16) }
        compose.runOnIdle { assertEquals(.2f, selected.value, .001f) }
        compose.runOnIdle { enabled.value = true; motionScale.value = 0f; active.value = false }
        repeat(3) { advance(16) }
        compose.runOnIdle {
            assertEquals(1f, selected.value, .001f)
            assertSame(original, input)
            assertEquals(TextRange(1, 3), input.selection)
        }
        compose.onNodeWithTag("canvas").assertWidthIsEqualTo(80.dp)
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("漢字Kept").performTextInput("X")
        compose.onNodeWithTag("input").assertTextEquals("漢Xept")
    }

    @Test fun typedNativeVectorsPreserveIndependentTransitionTimings() {
        val active = mutableStateOf(false)
        lateinit var position: State<androidx.compose.ui.geometry.Offset>
        lateinit var opacity: State<Float>
        compose.setContent {
            position = TW.transition(
                targetValue = if (active.value) androidx.compose.ui.geometry.Offset(100f, 50f) else androidx.compose.ui.geometry.Offset.Zero,
                typeConverter = androidx.compose.ui.geometry.Offset.VectorConverter, duration = 1000, ease = TW.Ease.Linear)
            opacity = TW.transition(targetValue = if (active.value) .2f else 1f,
                typeConverter = Float.VectorConverter, duration = 200, ease = TW.Ease.Linear)
            Box(Modifier.size(20.dp).graphicsLayer {
                translationX = position.value.x
                translationY = position.value.y
                alpha = opacity.value
            }.background(Color.Red))
        }
        compose.waitForIdle()
        compose.mainClock.autoAdvance = false
        compose.runOnIdle { active.value = true }
        repeat(3) { advance(16) }
        advance(400)
        compose.runOnIdle {
            assertEquals(.2f, opacity.value, .001f)
            assertTrue(position.value.x > 25f && position.value.x < 75f)
            assertEquals(position.value.x / 2, position.value.y, .001f)
        }
    }
}
