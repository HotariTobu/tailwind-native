package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextMotion
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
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
class FontFeatureSpanTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun numericFeaturesShapeOnlyTheNativeSpanAcrossConditionsDirectionAndFontScale() {
        val mode = mutableStateOf(0)
        val scale = mutableStateOf(1f)
        val direction = mutableStateOf(LayoutDirection.Ltr)
        val results = mutableMapOf<String, TextLayoutResult>()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, scale.value), LocalLayoutDirection provides direction.value) {
                val base = SpanStyle(color = Color.Black, fontFeatureSettings = "'liga' 0")
                val utility = when (mode.value) {
                    1 -> base.tabularNums()
                    2 -> base.proportionalNums()
                    3 -> base.tabularNums().proportionalNums().normalNums()
                    4 -> base.variant(false) { proportionalNums() }
                    5 -> base.variant(true) { proportionalNums() }
                    else -> base
                }
                val native = base.copy(fontFeatureSettings = when (mode.value) {
                    1 -> "'liga' 0, 'pnum' 0, 'tnum' 1"
                    2, 5 -> "'liga' 0, 'pnum' 1, 'tnum' 0"
                    3 -> "'liga' 0, 'afrc' 0, 'frac' 0, 'lnum' 0, 'onum' 0, 'ordn' 0, 'pnum' 0, 'tnum' 0, 'zero' 0"
                    else -> "'liga' 0"
                })
                Column {
                    for ((tag, span) in listOf("plain" to base, "utility" to utility, "native" to native)) {
                        BasicText(buildAnnotatedString {
                            withStyle(span) { append("1188") }
                            append(" ")
                            withStyle(SpanStyle(color = Color.Red, fontFeatureSettings = "'tnum' 1")) { append("1188") }
                        }, Modifier.size(260.dp, 70.dp).bg(Color.White).testTag(tag),
                            style = TextStyle(fontSize = 24.sp, textMotion = TextMotion.Animated),
                            onTextLayout = { results[tag] = it })
                    }
                }
            }
        }
        for (rtl in listOf(false, true)) for (fontScale in listOf(1f, 1.5f)) {
            compose.runOnIdle { direction.value = if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr; scale.value = fontScale }
            for (value in listOf(0, 1, 2, 3, 4, 5, 0)) {
                compose.runOnIdle { mode.value = value }
                val bounds = listOf("plain", "utility", "native").associateWith {
                    compose.onNodeWithTag(it).fetchSemanticsNode().boundsInWindow
                }
                compose.runOnIdle {
                    val actual = results.getValue("utility")
                    val plain = results.getValue("plain")
                    assertEquals("1188 1188", actual.layoutInput.text.text)
                    for (index in 0..8) assertEquals(results.getValue("native").getBoundingBox(index), actual.getBoundingBox(index))
                    val one = actual.getBoundingBox(0).width
                    val eight = actual.getBoundingBox(2).width
                    if (value == 1) assertEquals(one, eight, .01f)
                    if (value in listOf(2, 5)) assertTrue("native proportional advances must differ", one < eight)
                    for (index in 5..8) assertEquals(plain.getBoundingBox(index).width, actual.getBoundingBox(index).width, .01f)
                    assertEquals(Color.Red, actual.layoutInput.text.spanStyles.last().item.color)
                    val view = compose.activity.window.decorView
                    val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                    try {
                        view.draw(Canvas(bitmap))
                        fun pixels(tag: String): IntArray {
                            val rect = bounds.getValue(tag)
                            return IntArray(260 * 70).also {
                                bitmap.getPixels(it, 0, 260, rect.left.roundToInt(), rect.top.roundToInt(), 260, 70)
                            }
                        }
                        val painted = pixels("utility")
                        assertTrue("the native text must actually be painted", painted.any { it != android.graphics.Color.WHITE })
                        assertArrayEquals(pixels("native"), painted)
                    } finally { bitmap.recycle() }
                }
            }
        }
    }
}
