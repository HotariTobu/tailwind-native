package io.github.hotaritobu.tailwind.jetpackcompose

import android.os.Build
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.width
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Verifies API 31 (minSdk) runtime fallback paths where newer Android framework APIs (API 33
 * RuntimeShader, API 34 UiModeManager.contrast, API 35 TEXT_RUN_FLAG_*, API 36
 * HighContrastTextStateChangeListener) are unavailable.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [31], qualifiers = "w800dp-h1200dp-xhdpi")
class Api31RuntimeSafetyTest {
    @get:Rule val composeRule = createComposeRule()

    @Test
    fun contrastMoreFallsBackSafelyOnApi31() {
        assertEquals(31, Build.VERSION.SDK_INT)
        composeRule.setContent {
            Box(
                modifier =
                    Modifier.size(80.dp, 20.dp)
                        .contrastMore { width(160.dp) }
                        .testTag("contrast-more"),
            )
        }
        composeRule.waitForIdle()
        val bounds = composeRule.onNodeWithTag("contrast-more").getUnclippedBoundsInRoot()
        assertEquals(80f, bounds.width.value, 1f)
    }

    @Test
    fun filtersAndBackdropSkipApi33RuntimeShaderOnApi31() {
        assertEquals(31, Build.VERSION.SDK_INT)
        composeRule.setContent {
            val backdrop = TW.rememberBackdrop()
            Box(modifier = Modifier.size(120.dp).backdropSource(backdrop).bg(Color.Blue)) {
                Box(
                    modifier =
                        Modifier.size(60.dp)
                            .bg(Color.Red)
                            .blur(4)
                            .brightnessPercent(120)
                            .contrastPercent(110)
                            .grayscalePercent(50)
                            .saturate(125)
                            .hueRotate(45)
                            .dropShadow(Color.Black, blur = 4, x = 2, y = 2)
                            .backdropBlur(backdrop, 4)
                            .backdropBrightnessPercent(backdrop, 110)
                            .testTag("filtered"),
                )
            }
        }
        composeRule.waitForIdle()
        val bounds = composeRule.onNodeWithTag("filtered").getUnclippedBoundsInRoot()
        assertEquals(60f, bounds.width.value, 1f)
    }

    @Test
    fun textIntrinsicMeasurementRunsSafelyOnApi31() {
        assertEquals(31, Build.VERSION.SDK_INT)
        composeRule.setContent {
            var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
            Column(modifier = Modifier.size(200.dp)) {
                BasicText(
                    text = "super\u00ADcalifragilistic",
                    modifier = Modifier.wMin(layout).testTag("w-min"),
                    onTextLayout = { layout = it },
                )
            }
        }
        composeRule.waitForIdle()
        val bounds = composeRule.onNodeWithTag("w-min").getUnclippedBoundsInRoot()
        assertTrue(bounds.width.value > 0f)
    }
}
