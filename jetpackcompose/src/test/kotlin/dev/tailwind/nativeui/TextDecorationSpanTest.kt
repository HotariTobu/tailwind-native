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
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TextDecorationSpanTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun decorationsDrawOnlyTheSelectedNativeSpanAndKeepGlyphPositions() {
        val mode = mutableStateOf(0)
        val results = mutableMapOf<String, TextLayoutResult>()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val base = SpanStyle(color = Color.Black)
                val utility = when (mode.value) {
                    1 -> base.underlineText()
                    2 -> base.lineThrough()
                    3 -> base.textDecoration(underline = true, lineThrough = true)
                    4 -> base.underlineText().lineThrough().noUnderline()
                    else -> base.variant(false) { underlineText() }
                }
                val native = base.copy(textDecoration = when (mode.value) {
                    1 -> TextDecoration.Underline
                    2 -> TextDecoration.LineThrough
                    3 -> TextDecoration.Underline + TextDecoration.LineThrough
                    else -> TextDecoration.None
                })
                Column {
                    for ((tag, span) in listOf("plain" to base, "utility" to utility, "native" to native)) {
                        BasicText(buildAnnotatedString { withStyle(span) { append("H") }; append(" H") },
                            Modifier.size(120.dp, 60.dp).bg(Color.White).testTag(tag),
                            style = TextStyle(color = Color.Black, fontSize = 30.sp),
                            onTextLayout = { results[tag] = it })
                    }
                }
            }
        }
        for (value in listOf(0, 1, 2, 3, 4, 1, 0)) {
            compose.runOnIdle { mode.value = value }
            val bounds = listOf("plain", "utility", "native").associateWith {
                compose.onNodeWithTag(it).fetchSemanticsNode().boundsInWindow
            }
            compose.runOnIdle {
                for (index in 0..2) {
                    assertEquals(results.getValue("plain").getBoundingBox(index), results.getValue("utility").getBoundingBox(index))
                }
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    fun pixels(tag: String): IntArray {
                        val rect = bounds.getValue(tag)
                        return IntArray(120 * 60).also {
                            bitmap.getPixels(it, 0, 120, rect.left.roundToInt(), rect.top.roundToInt(), 120, 60)
                        }
                    }
                    val plain = pixels("plain")
                    val utility = pixels("utility")
                    assertArrayEquals(pixels("native"), utility)
                    if (value in 1..3) assertFalse(plain.contentEquals(utility)) else assertArrayEquals(plain, utility)
                    val untouched = results.getValue("plain").getBoundingBox(2).left.roundToInt()
                    for (y in 0 until 60) for (x in untouched until 120) assertEquals(plain[y * 120 + x], utility[y * 120 + x])
                } finally { bitmap.recycle() }
            }
        }
    }
}
