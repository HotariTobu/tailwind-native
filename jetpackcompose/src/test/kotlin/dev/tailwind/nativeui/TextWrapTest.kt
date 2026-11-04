package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.text.TextRange
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.text.style.LineBreak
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

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TextWrapTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeParagraphStrategiesReflowWithoutChangingCharactersOrOtherBreakRules() {
        val width = mutableStateOf(200)
        val pretty = mutableStateOf(false)
        val active = mutableStateOf(true)
        val scale = mutableStateOf(1f)
        val results = mutableMapOf<String, TextLayoutResult>()
        val text = "A short heading with a few words to balance across lines"
        val base = TextStyle(fontSize = 18.sp, hyphens = Hyphens.None,
            lineBreak = LineBreak(strategy = LineBreak.Strategy.Simple,
                strictness = LineBreak.Strictness.Strict, wordBreak = LineBreak.WordBreak.Phrase))
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, scale.value)) {
                val utility = base.variant(active.value) { if (pretty.value) textPretty() else textBalance() }
                val native = if (!active.value) base else base.copy(lineBreak = base.lineBreak.copy(strategy =
                    if (pretty.value) LineBreak.Strategy.HighQuality else LineBreak.Strategy.Balanced))
                assertEquals(base.hyphens, utility.hyphens)
                assertEquals(base.lineBreak.strictness, utility.lineBreak.strictness)
                assertEquals(base.lineBreak.wordBreak, utility.lineBreak.wordBreak)
                Column {
                    for ((tag, style) in listOf("plain" to base, "utility" to utility, "native" to native)) {
                        BasicText(text, Modifier.width(width.value.dp), style = style, onTextLayout = { results[tag] = it })
                    }
                }
            }
        }
        var changedBreaks = false
        var improvedBalance = false
        fun spread(layout: TextLayoutResult): Float {
            val lengths = (0 until layout.lineCount).map { layout.getLineRight(it) - layout.getLineLeft(it) }
            return lengths.max() - lengths.min()
        }
        for (fontScale in listOf(1f, 1.5f)) for (available in listOf(140, 180, 220, 260))
            for (quality in listOf(false, true)) for (enabled in listOf(true, false)) {
                compose.runOnIdle { width.value = available; pretty.value = quality; active.value = enabled; scale.value = fontScale }
                compose.waitForIdle()
                compose.runOnIdle {
                    val actual = results.getValue("utility")
                    val expected = results.getValue("native")
                    val plain = results.getValue("plain")
                    assertEquals(text, actual.layoutInput.text.text)
                    assertEquals(expected.lineCount, actual.lineCount)
                    for (line in 0 until actual.lineCount) {
                        assertEquals(expected.getLineStart(line), actual.getLineStart(line))
                        assertEquals(expected.getLineEnd(line), actual.getLineEnd(line))
                        assertEquals(expected.getLineLeft(line), actual.getLineLeft(line), .01f)
                        assertEquals(expected.getLineRight(line), actual.getLineRight(line), .01f)
                    }
                    if (enabled && !quality && actual.lineCount == plain.lineCount) {
                        changedBreaks = changedBreaks || (0 until actual.lineCount).any { actual.getLineEnd(it) != plain.getLineEnd(it) }
                        improvedBalance = improvedBalance || spread(actual) < spread(plain) - 1f
                    }
                }
            }
        assertTrue("native balancing must change actual line breaks", changedBreaks)
        assertTrue("native balancing must improve line-length balance", improvedBalance)
    }
    @Test fun changingNativeBreakStrategyKeepsInputFocusSelectionAndEditing() {
        val mode = mutableStateOf(0)
        val scale = mutableStateOf(1f)
        val focus = FocusRequester()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, scale.value)) {
                input = rememberTextFieldState("Kept")
                val style = TextStyle(fontSize = 18.sp).variant(mode.value != 0) {
                    if (mode.value == 1) textBalance() else textPretty()
                }
                BasicTextField(input, Modifier.width(120.dp).focusRequester(focus).testTag("input"), textStyle = style)
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (fontScale in listOf(1f, 2f, 1f)) for (strategy in listOf(0, 1, 2, 0)) {
            compose.runOnIdle { mode.value = strategy; scale.value = fontScale }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("KXXt")
    }

}
