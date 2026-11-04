package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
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
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.em
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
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
class PreflightTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun explicitNativeTextStyleKeepsItsColorAndSizeAcrossPreflightChanges() {
        val dark = mutableStateOf(false)
        val scale = mutableStateOf(1f)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        var latestLayout: (() -> androidx.compose.ui.text.TextLayoutResult?)? = null
        var nativeLayout: (() -> androidx.compose.ui.text.TextLayoutResult?)? = null
        compose.setContent {
            val density = LocalDensity.current.density
            CompositionLocalProvider(LocalDensity provides Density(density, scale.value)) {
                TWPreflight(dark = dark.value) {
                    input = rememberTextFieldState()
                    Box(Modifier.size(200.dp, 200.dp).bg(Color(0.2f, 0.4f, 0.6f))) {
                        BasicTextField(input, Modifier.size(180.dp, 80.dp).testTag("input"),
                            textStyle = TextStyle(color = Color.Red, fontSize = 24.sp).preflight(),
                            lineLimits = TextFieldLineLimits.SingleLine,
                            onTextLayout = { getResult -> latestLayout = getResult })
                        val reference = rememberTextFieldState("Kott")
                        BasicTextField(reference, Modifier.absoluteOffset(y = 100.dp).size(180.dp, 80.dp),
                            textStyle = TextStyle(color = Color.Red, fontSize = 24.sp, lineHeight = 1.5.em,
                                lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None, LineHeightStyle.Mode.Fixed),
                                platformStyle = PlatformTextStyle(includeFontPadding = false)),
                            lineLimits = TextFieldLineLimits.SingleLine,
                            onTextLayout = { getResult -> nativeLayout = getResult })
                    }
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        val bounds = compose.onNodeWithTag("input").fetchSemanticsNode().boundsInWindow
        compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                var redPixels = 0
                for (y in bounds.top.roundToInt() until bounds.bottom.roundToInt()) for (x in bounds.left.roundToInt() until bounds.right.roundToInt()) {
                    val pixel = bitmap.getPixel(x, y)
                    if (android.graphics.Color.red(pixel) > 200 && android.graphics.Color.green(pixel) < 50 && android.graphics.Color.blue(pixel) < 50) redPixels++
                }
                assertTrue(redPixels > 0)
                val background = bitmap.getPixel(bounds.right.roundToInt() - 2, bounds.bottom.roundToInt() - 2)
                assertEquals(android.graphics.Color.rgb(51, 102, 153), background)
            } finally { bitmap.recycle() }
        }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (fontScale in listOf(1f, 2f, 1f)) for (theme in listOf(false, true)) {
            compose.runOnIdle { dark.value = theme; scale.value = fontScale }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            val area = compose.onNodeWithTag("input").getUnclippedBoundsInRoot()
            assertEquals(180.dp, area.right - area.left)
            assertEquals(80.dp, area.bottom - area.top)
            compose.runOnIdle {
                val result = requireNotNull(latestLayout?.invoke())
                assertEquals(Color.Red, result.layoutInput.style.color)
                assertEquals(fontScale, result.layoutInput.density.fontScale, .001f)
                val native = requireNotNull(nativeLayout?.invoke())
                assertEquals(fontScale, native.layoutInput.density.fontScale, .001f)
                assertEquals(native.getLineBottom(0) - native.getLineTop(0), result.getLineBottom(0) - result.getLineTop(0), 1f)
                assertEquals(TextRange(1, 3), input.selection)
            }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
}
