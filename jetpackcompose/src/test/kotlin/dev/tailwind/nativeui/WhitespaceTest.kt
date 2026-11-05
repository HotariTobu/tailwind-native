package dev.tailwind.nativeui

import android.content.ClipboardManager
import android.content.Context
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.text.selection.SelectionState
import androidx.compose.foundation.text.selection.rememberSelectionState
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.click
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.LinkInteractionListener
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.assertEquals
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class WhitespaceTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeOutputCollapsePreservesSourceFocusAndSelectionAcrossModesAndConditions() {
        val source = " A  \t B \n 漢\u00a0字\u200d  C D\rE\u200b\nF "
        val normal = "A B 漢\u00a0字\u200d C D E\u200bF"
        val preLine = "A B\n漢\u00a0字\u200d C D E\u200b\nF"
        val active = mutableStateOf(false)
        val preserve = mutableStateOf(false)
        lateinit var input: TextFieldState
        var layout: (() -> TextLayoutResult?)? = null
        compose.setContent {
            input = rememberTextFieldState(source)
            val output = TW.whitespaceCollapse(preserve.value, active.value)
            BasicTextField(input, Modifier.testTag("input").width(120.dp),
                outputTransformation = output, textStyle = TextStyle(fontSize = 20.sp),
                onTextLayout = { layout = it })
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 2))
        val original = input
        for (preserving in listOf(false, true, false)) for (enabled in listOf(true, false, true)) {
            compose.runOnIdle { preserve.value = preserving; active.value = enabled }
            val expected = if (!enabled) source else if (preserving) preLine else normal
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals(expected)
            compose.runOnIdle {
                assertSame(original, input)
                assertEquals(source, input.text.toString())
                assertEquals(TextRange(1, 2), input.selection)
                assertEquals(expected, requireNotNull(layout?.invoke()).layoutInput.text.text)
            }
            compose.onNodeWithTag("input").performTextInputSelection(TextRange(0, source.length))
            compose.onNodeWithTag("input").performSemanticsAction(SemanticsActions.CopyText) { action -> assertTrue(action()) }
            compose.waitForIdle()
            compose.runOnIdle {
                val clipboard = compose.activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                assertEquals(expected, requireNotNull(clipboard.primaryClip).getItemAt(0).text.toString())
                assertEquals(source, input.text.toString())
            }
            compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 2))
        }
        compose.onNodeWithTag("input").performTextInput("Z")
        compose.runOnIdle { assertEquals(source.replaceRange(1, 2, "Z"), input.text.toString()) }
    }

    @Test fun collapsedMultilineNativeGlyphPositionsMatchIndependentNormalizedControl() {
        val source = " A  \t B\nC  D "
        var output: (() -> TextLayoutResult?)? = null
        var control: TextLayoutResult? = null
        compose.setContent {
            val input = rememberTextFieldState(source)
            val style = TextStyle(fontSize = 20.sp)
            Column {
                BasicTextField(input, Modifier.testTag("input").width(70.dp),
                    outputTransformation = TW.whitespaceCollapse(), textStyle = style,
                    onTextLayout = { output = it })
                BasicText("A B C D", Modifier.width(70.dp), style, onTextLayout = { control = it })
            }
        }
        compose.runOnIdle {
            val actual = requireNotNull(output?.invoke())
            val expected = requireNotNull(control)
            assertEquals(expected.lineCount, actual.lineCount)
            for (index in expected.layoutInput.text.indices) {
                assertEquals("glyph $index", expected.getBoundingBox(index), actual.getBoundingBox(index))
            }
        }
    }
    @Test fun nativeIMEKeepsOriginalCompositionAcrossWhitespaceModesAndConditions() {
        val active = mutableStateOf(true)
        val preserve = mutableStateOf(false)
        lateinit var input: TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            input = rememberTextFieldState("A  B\nC")
            val output = TW.whitespaceCollapse(preserve.value, active.value)
            InterceptPlatformTextInput(interceptor) {
                BasicTextField(input, Modifier.testTag("input"), outputTransformation = output)
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(3, 4))
        val original = input
        val initialRequest = compose.runOnIdle { requireNotNull(request) }
        val connection = compose.runOnIdle { initialRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        for (preserving in listOf(false, true, false)) for (enabled in listOf(false, true, false, true)) {
            compose.runOnIdle { preserve.value = preserving; active.value = enabled }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused()
            assertTrue(compose.onNodeWithTag("input").fetchSemanticsNode().config
                .getOrNull(SemanticsProperties.TextCompositionRange) != null)
            compose.runOnIdle {
                assertSame(original, input)
                assertSame(initialRequest, request)
                assertEquals("A  仮\nC", input.text.toString())
                assertEquals(TextRange(4), input.selection)
                assertEquals(if (enabled) "A 仮" else "A  仮", connection.getTextBeforeCursor(100, 0).toString())
                assertEquals(if (enabled && !preserving) " C" else "\nC", connection.getTextAfterCursor(100, 0).toString())
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("A  変換\nC", input.text.toString()) }
        compose.runOnIdle { assertTrue(connection.commitText("確定", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("A  確定\nC", input.text.toString()) }
        compose.onNodeWithTag("input").assertIsFocused()
    }

    @Test fun readonlyNativeDataKeepsRichRangesSelectionAndLiveLinksWithCorrectShaping() {
        val active = mutableStateOf(true)
        val preserve = mutableStateOf(false)
        val fontSize = mutableStateOf(16)
        var clicks = 0
        val rich = SpanStyle(color = Color.Red, fontWeight = FontWeight.Bold)
        val paragraph = ParagraphStyle(textAlign = TextAlign.Center)
        val link = LinkAnnotation.Clickable("kept-link", linkInteractionListener = LinkInteractionListener { clicks++ })
        val source = buildAnnotatedString {
            append(" A \t B\nC ")
            addStyle(rich, 5, 6)
            addLink(link, 5, 6)
            addStringAnnotation("payload", "kept", 5, 6)
            addStyle(paragraph, 0, length)
        }
        lateinit var selection: SelectionState
        var actual: TextLayoutResult? = null
        var control: TextLayoutResult? = null
        compose.setContent {
            selection = rememberSelectionState()
            val display = source.whitespaceCollapse(preserve.value, active.value)
            val normalized = if (!active.value) source else buildAnnotatedString {
                append(if (preserve.value) "A B\nC" else "A B C")
                addStyle(rich, 2, 3)
                addLink(link, 2, 3)
                addStringAnnotation("payload", "kept", 2, 3)
                addStyle(paragraph, 0, length)
            }
            val style = TextStyle(fontSize = fontSize.value.sp)
            Column {
                SelectionContainer(selection) {
                    BasicText(display, Modifier.testTag("readonly").width(90.dp), style, onTextLayout = { actual = it })
                }
                BasicText(normalized, Modifier.width(90.dp), style, onTextLayout = { control = it })
            }
        }
        var smallGlyphHeight = 0f
        for (size in listOf(16, 32)) for (preserving in listOf(false, true)) for (enabled in listOf(true, false)) {
            compose.runOnIdle { selection.clear(); fontSize.value = size; preserve.value = preserving; active.value = enabled }
            compose.waitForIdle()
            val index = if (enabled) 2 else 5
            compose.runOnIdle {
                val layout = requireNotNull(actual)
                val reference = requireNotNull(control)
                assertEquals(reference.layoutInput.text, layout.layoutInput.text)
                assertEquals(reference.lineCount, layout.lineCount)
                for (offset in layout.layoutInput.text.indices) assertEquals(reference.getBoundingBox(offset), layout.getBoundingBox(offset))
                assertSame(link, layout.layoutInput.text.getLinkAnnotations(index, index + 1).single().item)
                assertEquals("kept", layout.layoutInput.text.getStringAnnotations("payload", index, index + 1).single().item)
                assertEquals(" A \t B\nC ", source.text)
                assertSame(source, source.whitespaceCollapse(active = false))
                assertSame(source, source.whitespaceCollapse(preserveLineBreaks = true, active = false))
                if (size == 16) smallGlyphHeight = layout.getBoundingBox(0).height
                else assertTrue(layout.getBoundingBox(0).height > smallGlyphHeight)
                selection.select(TextRange(index, index + 1))
            }
            compose.waitForIdle()
            compose.runOnIdle { assertEquals("B", selection.selectedTexts.joinToString("") { it.text }); selection.clear() }
            compose.waitForIdle()
            val before = clicks
            compose.onNodeWithTag("readonly").performTouchInput { click(requireNotNull(actual).getBoundingBox(index).center) }
            compose.runOnIdle { assertEquals(before + 1, clicks) }
        }
    }

}
