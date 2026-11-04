package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.resolveDefaults
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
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
import kotlin.math.ceil
import kotlin.math.floor

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ColumnDefaultsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun normalGapTracksTheSameNativeTextStyleAndFontScaleAsTheStandardTextChildren() {
        val size = mutableStateOf(0)
        val scale = mutableStateOf(1f)
        val width = mutableStateOf(200)
        val explicit = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        compose.setContent {
            val density = Density(1f, scale.value)
            val direction = if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr
            val style = if (size.value == 0) TextStyle.Default else TextStyle(fontSize = size.value.sp)
            CompositionLocalProvider(LocalDensity provides density, LocalLayoutDirection provides direction) {
                Column {
                Layout(content = {
                    BasicText("M", Modifier.fillMaxWidth().height(80.dp).testTag("first"), style = style.copy(color = Color.Blue))
                    BasicText("M", Modifier.fillMaxWidth().height(80.dp).testTag("second"), style = style.copy(color = Color.Blue))
                }, modifier = Modifier.width(width.value.dp).testTag("parent"),
                    measurePolicy = TW.columns(count = 2, columnGap = if (explicit.value) 7.dp else null, textStyle = style))
                val referenceGap = if (explicit.value) 7.dp else with(density) { resolveDefaults(style, direction).fontSize.roundToPx().toDp() }
                Row(Modifier.width(width.value.dp), horizontalArrangement = Arrangement.spacedBy(referenceGap)) {
                    BasicText("M", Modifier.weight(1f).height(80.dp).testTag("reference"), style = style.copy(color = Color.Blue))
                    BasicText("M", Modifier.weight(1f).height(80.dp), style = style.copy(color = Color.Blue))
                }
                }
            }
        }
        val counts = mutableMapOf<String, Int>()
        for (points in listOf(0, 20, 40)) for (fontScale in listOf(1f, 1.5f)) for (available in listOf(200, 300))
            for (fixed in listOf(false, true)) for (rightToLeft in listOf(false, true)) {
                compose.runOnIdle { size.value = points; scale.value = fontScale; width.value = available; explicit.value = fixed; rtl.value = rightToLeft }
                val first = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
                val second = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
                val density = Density(1f, fontScale)
                val font = resolveDefaults(if (points == 0) TextStyle.Default else TextStyle(fontSize = points.sp), LayoutDirection.Ltr).fontSize
                val expected = if (fixed) 7.dp else with(density) { font.roundToPx().toDp() }
                assertEquals(expected, if (rightToLeft) first.left - second.right else second.left - first.right)
                val bounds = compose.onNodeWithTag("first").fetchSemanticsNode().boundsInWindow
                val referenceBounds = compose.onNodeWithTag("reference").fetchSemanticsNode().boundsInWindow
                val pixels = compose.runOnIdle {
                    val view = compose.activity.window.decorView
                    val image = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                    try {
                        view.draw(Canvas(image))
                        fun count(region: androidx.compose.ui.geometry.Rect): Int {
                            var count = 0
                            for (y in floor(region.top).toInt().coerceAtLeast(0) until ceil(region.bottom).toInt().coerceAtMost(image.height))
                                for (x in floor(region.left).toInt().coerceAtLeast(0) until ceil(region.right).toInt().coerceAtMost(image.width)) {
                                    val pixel = image.getPixel(x, y)
                                    if (android.graphics.Color.blue(pixel) > 180 && android.graphics.Color.red(pixel) < 80 && android.graphics.Color.green(pixel) < 80) count++
                                }
                            return count
                        }
                        count(bounds) to count(referenceBounds)
                    } finally { image.recycle() }
                }
                val (blue, referenceBlue) = pixels
                assertTrue("the standard native text actually draws its glyph", blue > 0)
                // Native font scaling is nonlinear; the standard Row is the raster oracle.
                assertEquals("column layout must preserve the native font raster at every font/density/proposal", referenceBlue, blue)
                val key = "$fontScale/$available/$fixed/$rightToLeft"
                if (points == 20) counts[key] = blue
                if (points == 40) assertTrue("font updates reach the native glyph, alongside the gap", blue > requireNotNull(counts[key]))
            }
    }
}
