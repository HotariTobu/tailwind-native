package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.Density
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
class TextShadowTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeTextShadowDrawsGlyphsWithoutShadowingItsBackground() {
        val enabled = mutableStateOf(true)
        val transparent = mutableStateOf(false)
        compose.setContent {
            val style = TextStyle(color = if (transparent.value) Color.Transparent else Color.Black, fontSize = 30.sp)
                .variant(enabled.value) { textShadow(Color.Blue, x = 60) }
            BasicText("H", Modifier.width(140.dp).height(60.dp).bg(Color.Green).testTag("text"), style = style)
        }
        for ((value, clear) in listOf(true to false, false to false, true to true)) {
            compose.runOnIdle { enabled.value = value; transparent.value = clear }
            val bounds = compose.onNodeWithTag("text").fetchSemanticsNode().boundsInWindow
            val count = compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    var blue = 0
                    for (y in 0 until 60) for (x in 60 until 100) {
                        val color = bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y)
                        if (android.graphics.Color.blue(color) > 200 && android.graphics.Color.red(color) < 20 && android.graphics.Color.green(color) < 20) blue++
                    }
                    assertEquals(android.graphics.Color.GREEN, bitmap.getPixel(bounds.left.roundToInt() + 130, bounds.top.roundToInt() + 40))
                    blue
                } finally { bitmap.recycle() }
            }
            if (value) assertTrue(count > 50) else assertEquals(0, count)
        }
    }

    @Test fun textShadowStyleChangesPreserveNativeInputFocusAndSelection() {
        val enabled = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            val style = TextStyle(color = Color.Black, fontSize = 20.sp).textShadow(Color.Blue, blur = 4, x = 3, y = 3)
                .variant(!enabled.value) { textShadowNone() }
            BasicTextField(input, Modifier.width(200.dp).height(40.dp).testTag("input"), textStyle = style)
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (value in listOf(true, false, true, false)) {
            compose.runOnIdle { enabled.value = value }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
    @Test fun zeroOffsetBlackShadowRemainsVisibleForTransparentParagraphsAndSpans() {
        val enabled = mutableStateOf(true)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val paragraph = TextStyle(color = Color.Transparent, fontSize = 30.sp)
                    .textShadow(Color.Black).variant(!enabled.value) { textShadowNone() }
                val span = SpanStyle().textShadow(Color.Black).variant(!enabled.value) { textShadowNone() }
                Column {
                    BasicText("H", Modifier.width(140.dp).height(60.dp).bg(Color.Green).testTag("paragraph"), paragraph)
                    BasicText(buildAnnotatedString { withStyle(span) { append("H") }; append(" H") },
                        Modifier.width(140.dp).height(60.dp).bg(Color.Green).testTag("span"),
                        TextStyle(color = Color.Transparent, fontSize = 30.sp))
                }
            }
        }
        for (active in listOf(true, false, true)) {
            compose.runOnIdle { enabled.value = active }
            compose.waitForIdle()
            for (tag in listOf("paragraph", "span")) {
                compose.onNodeWithTag(tag).assertTextEquals(if (tag == "span") "H H" else "H")
                val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
                compose.runOnIdle {
                    val view = compose.activity.window.decorView
                    val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                    try {
                        view.draw(Canvas(bitmap))
                        var shadow = 0
                        for (y in 0 until 60) for (x in 0 until 140) {
                            val color = bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y)
                            val dark = android.graphics.Color.red(color) < 30 && android.graphics.Color.green(color) < 80 && android.graphics.Color.blue(color) < 30
                            if (dark) {
                                shadow++
                                if (tag == "span") assertTrue("only the styled span casts a shadow", x < 30)
                            }
                        }
                        if (active) assertTrue("zero-offset black shadow must actually paint: $tag", shadow > 50)
                        else assertEquals("textShadowNone must remove it: $tag", 0, shadow)
                        assertEquals(android.graphics.Color.GREEN, bitmap.getPixel(bounds.left.roundToInt() + 130, bounds.top.roundToInt() + 40))
                    } finally { bitmap.recycle() }
                }
            }
        }
    }

    @Test fun spanShadowNoneClearsOnlyItsRunAndKeepsTheInheritedShadowOnOtherRuns() {
        val clear = mutableStateOf(true)
        var layout: TextLayoutResult? = null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val span = if (clear.value) SpanStyle().textShadowNone() else SpanStyle()
                BasicText(buildAnnotatedString { withStyle(span) { append("H") }; append(" H") },
                    Modifier.width(180.dp).height(60.dp).bg(Color.Green).testTag("text"),
                    TextStyle(color = Color.Transparent, fontSize = 30.sp).textShadow(Color.Blue, x = 60),
                    onTextLayout = { layout = it })
            }
        }
        for (none in listOf(true, false, true)) {
            compose.runOnIdle { clear.value = none }
            compose.waitForIdle()
            compose.onNodeWithTag("text").assertTextEquals("H H")
            val bounds = compose.onNodeWithTag("text").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val result = requireNotNull(layout)
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    fun count(index: Int, offset: Int, blue: Boolean): Int {
                        val box = result.getBoundingBox(index)
                        var pixels = 0
                        for (y in 0 until 60) for (x in box.left.roundToInt() + offset until box.right.roundToInt() + offset) {
                            val pixel = bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y)
                            if (blue) {
                                if (android.graphics.Color.blue(pixel) > 200 && android.graphics.Color.green(pixel) < 30) pixels++
                            } else if (pixel != android.graphics.Color.GREEN) pixels++
                        }
                        return pixels
                    }
                    if (none) assertEquals("only the first run suppresses inherited shadow", 0, count(0, 60, true))
                    else assertTrue(count(0, 60, true) > 50)
                    assertTrue("the other run keeps its inherited shadow", count(2, 60, true) > 50)
                    assertEquals("shadow-none must not create a black origin shadow", 0, count(0, 0, false))
                } finally { bitmap.recycle() }
            }
        }
    }

}
