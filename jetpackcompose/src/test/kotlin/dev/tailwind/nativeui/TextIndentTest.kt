package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextIndent
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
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
class TextIndentTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeParagraphIndentHandlesWrappingRTLUnitsAndFontScaling() {
        val rtl = mutableStateOf(false)
        val scale = mutableStateOf(1f)
        val relative = mutableStateOf(false)
        val value = mutableStateOf(0f)
        val size = mutableStateOf(TW.TextSize.Base)
        val sizeFirst = mutableStateOf(true)
        val results = mutableMapOf<String, TextLayoutResult>()
        compose.setContent {
            val density = LocalDensity.current.density
            CompositionLocalProvider(LocalDensity provides Density(density, scale.value),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val text = if (rtl.value) "אבגדה אבגדה אבגדה אבגדה אבגדה אבגדה אבגדה" else "alpha beta gamma delta epsilon zeta eta theta iota kappa"
                val base = TextStyle(textAlign = TextAlign.Start, textDirection = if (rtl.value) TextDirection.Rtl else TextDirection.Ltr)
                val indented = if (sizeFirst.value) {
                    if (relative.value) base.text(size.value).indentEm(value.value) else base.text(size.value).indent(value.value)
                } else {
                    if (relative.value) base.indentEm(value.value).text(size.value) else base.indent(value.value).text(size.value)
                }
                val first = if (relative.value) value.value.em else (value.value * 4).sp
                Column {
                    BasicText(text, Modifier.width(160.dp), style = base.text(size.value), onTextLayout = { results["baseline"] = it })
                    BasicText(text, Modifier.width(160.dp), style = indented, onTextLayout = { results["utility"] = it })
                    BasicText(text, Modifier.width(160.dp), style = base.text(size.value).copy(textIndent = TextIndent(firstLine = first)),
                        onTextLayout = { results["native"] = it })
                }
            }
        }
        for (rightToLeft in listOf(false, true)) for (fontScale in listOf(1f, 2f)) for (emUnits in listOf(false, true))
            for (fontSize in listOf(TW.TextSize.Base, TW.TextSize.Xxl)) for (order in listOf(false, true))
                for (amount in if (emUnits) listOf(0f, .5f, -.25f) else listOf(0f, 4f, -2f)) {
                    compose.runOnIdle {
                        rtl.value = rightToLeft; scale.value = fontScale; relative.value = emUnits
                        size.value = fontSize; sizeFirst.value = order; value.value = amount
                    }
                    compose.waitForIdle()
                    compose.runOnIdle {
                        val actual = results.getValue("utility")
                        val native = results.getValue("native")
                        val expected = with(actual.layoutInput.density) {
                            if (emUnits) fontSize.points.sp.toPx() * amount else (amount * 4).sp.toPx()
                        }
                        assertTrue(actual.lineCount > 1)
                        val baseline = results.getValue("baseline")
                        val firstBox = actual.getBoundingBox(0)
                        val baselineBox = baseline.getBoundingBox(0)
                        val restBox = actual.getBoundingBox(actual.getLineStart(1))
                        val baselineRest = baseline.getBoundingBox(baseline.getLineStart(1))
                        val first = if (rightToLeft) baselineBox.right - firstBox.right else firstBox.left - baselineBox.left
                        val rest = if (rightToLeft) baselineRest.right - restBox.right else restBox.left - baselineRest.left
                        assertEquals("RTL=$rightToLeft scale=$fontScale em=$emUnits size=$fontSize amount=$amount", expected, first, 1f)
                        assertEquals(0f, rest, 1f)
                        assertEquals(native.getBoundingBox(0), actual.getBoundingBox(0))
                        assertEquals(native.lineCount, actual.lineCount)
                        for (line in 0 until actual.lineCount) {
                            assertEquals(native.getLineLeft(line), actual.getLineLeft(line), .01f)
                            assertEquals(native.getLineRight(line), actual.getLineRight(line), .01f)
                            assertEquals(native.getLineEnd(line), actual.getLineEnd(line))
                        }
                    }
                }
    }

    @Test fun changingIndentPreservesTheNativeInputFocusSelectionAndText() {
        val indent = mutableStateOf(0)
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        var getResult: (() -> TextLayoutResult?)? = null
        compose.setContent {
            state = rememberTextFieldState("Kept")
            BasicTextField(state, Modifier.width(160.dp).height(80.dp).testTag("input"),
                textStyle = TextStyle.Default.text(TW.TextSize.Base).variant(indent.value != 0) { this.indent(indent.value) },
                onTextLayout = { getResult = it })
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        for (amount in listOf(4, -2, 0)) {
            compose.runOnIdle { indent.value = amount }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle {
                assertEquals(TextRange(1, 3), state.selection)
                val layout = requireNotNull(getResult?.invoke())
                val expected = with(layout.layoutInput.density) { (amount * 4).sp.toPx() }
                assertEquals(expected, layout.getBoundingBox(0).left, 1f)
            }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
    @Test fun paragraphRangesIndentOnlyTheSelectedParagraphAndKeepWrappingAndDirection() {
        val rtl = mutableStateOf(false)
        val amount = mutableStateOf(0)
        val results = mutableMapOf<String, TextLayoutResult>()
        var secondStart = 0
        compose.setContent {
            val text = if (rtl.value) "אבגדה אבגדה אבגדה אבגדה אבגדה" else "alpha beta gamma delta epsilon zeta"
            secondStart = text.length + 1
            val direction = if (rtl.value) TextDirection.Rtl else TextDirection.Ltr
            val base = ParagraphStyle(textDirection = direction).textStart()
            val selected = base.variant(amount.value != 0) { indent(amount.value) }
            val annotated = buildAnnotatedString {
                withStyle(selected) { append(text); append("\n") }
                withStyle(base) { append(text) }
            }
            Column {
                BasicText(annotated, Modifier.width(160.dp).testTag("paragraphs"),
                    style = TextStyle(fontSize = 16.sp), onTextLayout = { results["actual"] = it })
                BasicText(text + "\n" + text, Modifier.width(160.dp),
                    style = TextStyle(fontSize = 16.sp, textDirection = direction).textStart(),
                    onTextLayout = { results["baseline"] = it })
            }
        }
        for (rightToLeft in listOf(false, true)) for (value in listOf(4, -2, 0, 3)) {
            compose.runOnIdle { rtl.value = rightToLeft; amount.value = value }
            compose.waitForIdle()
            compose.runOnIdle {
                val actual = results.getValue("actual")
                val baseline = results.getValue("baseline")
                val expected = with(actual.layoutInput.density) { (value * 4).sp.toPx() }
                fun shift(index: Int): Float {
                    val a = actual.getBoundingBox(index)
                    val b = baseline.getBoundingBox(index)
                    return if (rightToLeft) b.right - a.right else a.left - b.left
                }
                assertEquals("first paragraph receives the indent", expected, shift(0), 1f)
                assertEquals("second paragraph is unchanged", 0f, shift(secondStart), 1f)
                assertTrue(actual.getLineForOffset(secondStart) >= 2)
                val next = actual.getLineStart(1)
                val box = actual.getBoundingBox(next)
                val reference = baseline.getBoundingBox(baseline.getLineStart(1))
                assertEquals("wrapped lines retain the leading edge", 0f,
                    if (rightToLeft) reference.right - box.right else box.left - reference.left, 1f)
                assertEquals(baseDirection(rightToLeft), actual.getParagraphDirection(secondStart))
            }
        }
    }

    @Test fun paragraphJustificationChangesOnlyItsRangeAndPreservesTheLastLine() {
        val enabled = mutableStateOf(false)
        var result: TextLayoutResult? = null
        val paragraph = "alpha beta gamma delta epsilon alpha beta gamma delta epsilon"
        compose.setContent {
            val base = ParagraphStyle().textStart()
            val text = buildAnnotatedString {
                withStyle(base.variant(enabled.value) { textJustify() }) { append(paragraph); append("\n") }
                withStyle(base) { append(paragraph) }
            }
            BasicText(text, Modifier.width(160.dp).testTag("justifiedParagraphs"),
                style = TextStyle(fontSize = 20.sp), onTextLayout = { result = it })
        }
        var original: List<Float>? = null
        for (justify in listOf(false, true, false)) {
            compose.runOnIdle { enabled.value = justify }
            compose.waitForIdle()
            compose.onNodeWithTag("justifiedParagraphs").assertTextEquals(paragraph + "\n" + paragraph)
            compose.runOnIdle {
                val layout = requireNotNull(result)
                val secondLine = layout.getLineForOffset(paragraph.length + 1)
                val widths = (0 until layout.lineCount).map { layout.getLineRight(it) - layout.getLineLeft(it) }
                if (original == null) original = widths
                val baseline = requireNotNull(original)
                assertEquals(baseline.size, widths.size)
                for (line in secondLine until layout.lineCount) assertEquals(baseline[line], widths[line], .01f)
                assertEquals("last line is not stretched", baseline[secondLine - 1], widths[secondLine - 1], .01f)
                if (justify) {
                    assertEquals(layout.size.width.toFloat(), widths.first(), 1f)
                    assertTrue(widths.first() > baseline.first() + 1f)
                } else assertEquals(baseline, widths)
            }
        }
    }

    @Test fun paragraphHyphenationChangesOnlyItsRangeWithoutChangingTheSource() {
        val enabled = mutableStateOf(false)
        var result: TextLayoutResult? = null
        val paragraph = "acknowledgement acknowledgement acknowledgement"
        compose.setContent {
            val base = ParagraphStyle().hyphensNone()
            val text = buildAnnotatedString {
                withStyle(base.variant(enabled.value) { hyphensAuto() }) { append(paragraph); append("\n") }
                withStyle(base) { append(paragraph) }
            }
            BasicText(text, Modifier.width(100.dp).testTag("hyphenatedParagraphs"),
                style = TextStyle(fontSize = 20.sp, localeList = androidx.compose.ui.text.intl.LocaleList("en-US")),
                onTextLayout = { result = it })
        }
        var originalFirst: List<Int>? = null
        var originalSecond: List<Int>? = null
        for (automatic in listOf(false, true, false)) {
            compose.runOnIdle { enabled.value = automatic }
            compose.waitForIdle()
            compose.onNodeWithTag("hyphenatedParagraphs").assertTextEquals(paragraph + "\n" + paragraph)
            compose.runOnIdle {
                val layout = requireNotNull(result)
                val secondOffset = paragraph.length + 1
                val secondLine = layout.getLineForOffset(secondOffset)
                val first = (0 until secondLine).map { layout.getLineEnd(it) }
                val second = (secondLine until layout.lineCount).map { layout.getLineEnd(it) - secondOffset }
                if (originalFirst == null) { originalFirst = first; originalSecond = second }
                assertEquals("unselected paragraph retains its breaks", originalSecond, second)
                if (automatic) assertTrue("selected paragraph changes real line breaks", originalFirst != first)
                else assertEquals(originalFirst, first)
            }
        }
    }

    private fun baseDirection(rtl: Boolean) = if (rtl)
        androidx.compose.ui.text.style.ResolvedTextDirection.Rtl else androidx.compose.ui.text.style.ResolvedTextDirection.Ltr

}
