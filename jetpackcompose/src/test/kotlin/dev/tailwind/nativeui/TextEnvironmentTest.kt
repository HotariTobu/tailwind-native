package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.clickable
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.withStyle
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
import kotlin.math.roundToInt

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TextEnvironmentTest {
    private val motionScale = mutableStateOf(1f)
    private val motionContext = object : androidx.compose.ui.MotionDurationScale {
        override val scaleFactor: Float get() = motionScale.value
    }
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>(effectContext = motionContext)

    @Test fun nativeRangeAndParagraphVariantsComposeWithFocusDirectionDarkModeAndThemedWidthRanges() {
        val rtl = mutableStateOf(false)
        val dark = mutableStateOf(false)
        val width = mutableStateOf(119f)
        val source = MutableInteractionSource()
        lateinit var input: TextFieldState
        lateinit var clearFocus: () -> Unit
        var result: TextLayoutResult? = null
        compose.setContent {
            input = rememberTextFieldState("Kept")
            val manager = LocalFocusManager.current
            clearFocus = { manager.clearFocus() }
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr,
                LocalTWDarkTheme provides dark.value) {
                TWTheme(breakpoints = mapOf("md" to 120f, "lg" to 200f)) {
                    val span = SpanStyle(color = Color.Blue, fontSize = 16.sp)
                        .dark { at(TW.Breakpoint.Md, width.value) { below(TW.Breakpoint.Lg, width.value) { copy(color = Color.Red) } } }
                        .focus(source) { copy(fontSize = 24.sp) }
                    val base = ParagraphStyle(textAlign = TextAlign.Start)
                        .ltr { copy(textDirection = TextDirection.Ltr) }.rtl { copy(textDirection = TextDirection.Rtl) }
                    val paragraph = base.focus(source) { at(TW.Breakpoint.Md, TW.Breakpoint.Lg, width.value) { indent(2) } }
                        .below(TW.Breakpoint.Md, width.value) { indent(-1) }
                    val text = buildAnnotatedString {
                        withStyle(paragraph) { withStyle(span) { append("H") }; append("H\n") }
                        withStyle(base) { append("HH") }
                    }
                    Column {
                        BasicText(text, Modifier.width(160.dp).height(80.dp).testTag("text"),
                            TextStyle(color = Color.Blue, fontSize = 16.sp), onTextLayout = { result = it })
                        BasicTextField(input, Modifier.width(160.dp).height(60.dp).testTag("input"), interactionSource = source)
                    }
                }
            }
        }
        for (focused in listOf(false, true, false)) {
            if (focused) compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
            else compose.runOnIdle { clearFocus() }
            for (isDark in listOf(false, true)) for (rightToLeft in listOf(false, true)) for (points in listOf(119f, 120f, 199f, 200f)) {
                compose.runOnIdle { dark.value = isDark; rtl.value = rightToLeft; width.value = points }
                compose.waitForIdle()
                val node = compose.onNodeWithTag("input")
                if (focused) node.assertIsFocused() else node.assertIsNotFocused()
                node.assertTextEquals("Kept")
                compose.onNodeWithTag("text").assertTextEquals("HH\nHH")
                val bounds = compose.onNodeWithTag("text").fetchSemanticsNode().boundsInWindow
                compose.runOnIdle {
                    if (focused) assertEquals(TextRange(1, 3), input.selection)
                    val layout = requireNotNull(result)
                    val inRange = points >= 120 && points < 200
                    val indent = if (points < 120) -4 else if (focused && inRange) 8 else 0
                    // Native line bounds clamp negative leading overflow; glyph boxes retain it.
                    val first = if (rightToLeft) layout.size.width - maxOf(layout.getBoundingBox(0).right, layout.getBoundingBox(1).right)
                        else minOf(layout.getBoundingBox(0).left, layout.getBoundingBox(1).left)
                    val second = if (rightToLeft) layout.size.width - maxOf(layout.getBoundingBox(3).right, layout.getBoundingBox(4).right)
                        else minOf(layout.getBoundingBox(3).left, layout.getBoundingBox(4).left)
                    assertEquals(with(layout.layoutInput.density) { indent.sp.toPx() }, first, 1f)
                    assertEquals(0f, second, 1f)
                    val selected = layout.getBoundingBox(0).width
                    val untouched = layout.getBoundingBox(1).width
                    if (focused) assertTrue("only selected span enlarges on real input focus", selected > untouched + 1)
                    else assertEquals(selected, untouched, 1f)
                    val view = compose.activity.window.decorView
                    val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                    try {
                        view.draw(Canvas(bitmap))
                        var red = 0; var blue = 0
                        for (y in bounds.top.roundToInt() until bounds.bottom.roundToInt())
                            for (x in bounds.left.roundToInt() until bounds.right.roundToInt()) {
                                when (bitmap.getPixel(x, y)) {
                                    android.graphics.Color.RED -> red++
                                    android.graphics.Color.BLUE -> blue++
                                }
                            }
                        if (isDark && inRange) assertTrue("dark and range conditions both match", red > 5)
                        else assertEquals(0, red)
                        assertTrue("unselected characters keep their color", blue > 5)
                    } finally { bitmap.recycle() }
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
    @Test fun nativeHoverAndPressVariantsCombineWithMotionPreferencesAndKeepEditingState() {
        val source = MutableInteractionSource()
        var clicks = 0
        lateinit var input: TextFieldState
        var result: TextLayoutResult? = null
        compose.setContent {
            input = rememberTextFieldState("Kept")
            val span = SpanStyle(color = Color.Blue).hover(source) { copy(color = Color.Red) }
                .pressed(source) { motionSafe { copy(color = Color.Green) } }
                .motionReduce { copy(color = Color.Blue) }
            val paragraph = ParagraphStyle().hover(source) { indent(2) }
                .pressed(source) { motionSafe { indent(4) } }.motionReduce { indent(0) }
            val text = buildAnnotatedString {
                withStyle(paragraph) { withStyle(span) { append("H") }; append("H\n") }
                append("HH")
            }
            Column {
                Box(Modifier.width(160.dp).height(80.dp).focusProperties { canFocus = false }
                    .clickable(interactionSource = source, indication = null) { clicks++ }.testTag("button")) {
                    BasicText(text, Modifier.width(160.dp).height(80.dp).testTag("label"),
                        TextStyle(color = Color.Blue, fontSize = 20.sp), onTextLayout = { result = it })
                }
                BasicTextField(input, Modifier.width(160.dp).height(60.dp).testTag("editing"))
            }
        }
        compose.onNodeWithTag("editing").performClick().performTextInputSelection(TextRange(1, 3))
        fun assertStyle(expected: Int, indent: Int) {
            compose.waitForIdle()
            compose.onNodeWithTag("editing").assertIsFocused().assertTextEquals("Kept")
            compose.onNodeWithTag("label", useUnmergedTree = true).assertTextEquals("HH\nHH")
            val bounds = compose.onNodeWithTag("label", useUnmergedTree = true).fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                assertEquals(TextRange(1, 3), input.selection)
                val layout = requireNotNull(result)
                assertEquals(with(layout.layoutInput.density) { indent.sp.toPx() }, layout.getBoundingBox(0).left, 1f)
                assertEquals(0f, layout.getBoundingBox(3).left, 1f)
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    var selected = 0; var blue = 0
                    for (y in bounds.top.roundToInt() until bounds.bottom.roundToInt())
                        for (x in bounds.left.roundToInt() until bounds.right.roundToInt()) {
                            val pixel = bitmap.getPixel(x, y)
                            if (pixel == expected) selected++
                            if (pixel == android.graphics.Color.BLUE) blue++
                        }
                    assertTrue("selected span reflects the native interaction and motion setting", selected > 5)
                    assertTrue("other runs keep their original blue", blue > 5)
                } finally { bitmap.recycle() }
            }
        }
        assertStyle(android.graphics.Color.BLUE, 0)
        compose.onNodeWithTag("button").performMouseInput { enter(center) }
        assertStyle(android.graphics.Color.RED, 8)
        compose.runOnIdle { motionScale.value = 0f }
        assertStyle(android.graphics.Color.BLUE, 0)
        compose.runOnIdle { motionScale.value = 1f }
        assertStyle(android.graphics.Color.RED, 8)
        compose.onNodeWithTag("button").performMouseInput { exit() }
        assertStyle(android.graphics.Color.BLUE, 0)
        compose.onNodeWithTag("button").performTouchInput { down(center) }
        assertStyle(android.graphics.Color.GREEN, 16)
        compose.runOnIdle { motionScale.value = 0f }
        assertStyle(android.graphics.Color.BLUE, 0)
        compose.runOnIdle { motionScale.value = 1f }
        assertStyle(android.graphics.Color.GREEN, 16)
        compose.onNodeWithTag("button").performTouchInput { up() }
        assertStyle(android.graphics.Color.BLUE, 0)
        compose.runOnIdle { assertEquals(1, clicks) }
        compose.onNodeWithTag("editing").performTextInput("XX")
        compose.onNodeWithTag("editing").assertTextEquals("KXXt")
    }

}
