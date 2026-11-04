package dev.tailwind.nativeui

import android.content.res.Configuration
import android.os.LocaleList
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.sp
import java.util.Locale
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertEquals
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
class TextCaseOutputTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun localeAndConditionalCaseChangesOnlyTheNativeDisplayAndKeepsSourceSelectionAndFocus() {
        val active = mutableStateOf(false)
        val mode = mutableStateOf(0)
        val source = "istanbul Straße Iİ ΟΣ🙂"
        lateinit var input: TextFieldState
        var result: (() -> TextLayoutResult?)? = null
        compose.setContent {
            input = rememberTextFieldState(source)
            val output = when (mode.value) {
                0 -> TW.uppercase(active.value)
                1 -> TW.lowercase(active.value)
                else -> TW.capitalize(active.value)
            }
            Column {
                BasicTextField(input, Modifier.testTag("input"), outputTransformation = output,
                    textStyle = TextStyle(fontSize = 20.sp), onTextLayout = { result = it })
                BasicText(TW.capitalize("hELLO wORLD 'quoted' ijssel ßeta"), Modifier.testTag("title"))
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        val original = input
        for (locale in listOf("en-US", "tr-TR", "de-DE", "nl-NL")) {
            val nativeLocale = Locale.forLanguageTag(locale)
            compose.runOnIdle {
                val configuration = Configuration(compose.activity.resources.configuration).apply { setLocales(LocaleList(nativeLocale)) }
                compose.activity.window.decorView.dispatchConfigurationChanged(configuration)
            }
            for (kind in 0..2) for (enabled in listOf(true, false, true)) {
                compose.runOnIdle { mode.value = kind; active.value = enabled }
                compose.waitForIdle()
                val expected = if (!enabled) source else when (kind) {
                    0 -> source.uppercase(nativeLocale)
                    1 -> source.lowercase(nativeLocale)
                    else -> (if (locale == "tr-TR") "İstanbul" else "Istanbul") + " Straße Iİ ΟΣ🙂"
                }
                compose.onNodeWithTag("input").assertIsFocused().assertTextEquals(expected)
                compose.runOnIdle {
                    assertSame(original, input)
                    assertEquals(source, input.text.toString())
                    assertEquals(TextRange(1, 3), input.selection)
                    assertEquals(expected, requireNotNull(result?.invoke()).layoutInput.text.text)
                }
            }
            val ij = when (locale) { "nl-NL" -> "IJssel"; "tr-TR" -> "İjssel"; else -> "Ijssel" }
            compose.onNodeWithTag("title").assertTextEquals("HELLO WORLD 'Quoted' $ij Sseta")
        }
    }

    @Test fun expandedLettersKeepNativeArrowMovementAndVisualSelectionMappedToTheOriginalCharacter() {
        lateinit var input: TextFieldState
        compose.setContent {
            input = rememberTextFieldState("abcßdef")
            BasicTextField(input, Modifier.testTag("input"), outputTransformation = TW.uppercase())
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(0))
        compose.onNodeWithTag("input").assertTextEquals("ABCSSDEF")
        for (offset in 1..7) {
            compose.onNodeWithTag("input").performKeyInput { pressKey(Key.DirectionRight) }
            compose.runOnIdle { assertEquals("native arrow boundary $offset", TextRange(offset), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(3, 5), relativeToOriginalText = false)
        compose.runOnIdle { assertEquals(TextRange(3, 4), input.selection) }
        compose.onNodeWithTag("input").performTextInput("x")
        compose.onNodeWithTag("input").assertTextEquals("ABCXDEF").assertIsFocused()
        compose.runOnIdle { assertEquals("abcxdef", input.text.toString()) }
    }

    @Test fun dutchCapitalizationKeepsTheCaretBoundaryBetweenItsTwoInitialLetters() {
        lateinit var input: TextFieldState
        compose.setContent {
            input = rememberTextFieldState("ijssel")
            BasicTextField(input, Modifier.testTag("input"), outputTransformation = TW.capitalize())
        }
        compose.runOnIdle {
            val configuration = Configuration(compose.activity.resources.configuration).apply { setLocales(LocaleList(Locale.forLanguageTag("nl-NL"))) }
            compose.activity.window.decorView.dispatchConfigurationChanged(configuration)
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(0))
        compose.onNodeWithTag("input").assertTextEquals("IJssel")
        for (offset in 1..6) {
            compose.onNodeWithTag("input").performKeyInput { pressKey(Key.DirectionRight) }
            compose.runOnIdle { assertEquals("Dutch native caret boundary $offset", TextRange(offset), input.selection) }
        }
    }

    @Test fun supplementaryCasePairsKeepNativeUnicodeCaretBoundaries() {
        lateinit var input: TextFieldState
        compose.setContent {
            input = rememberTextFieldState("\uD801\uDC28bc")
            BasicTextField(input, Modifier.testTag("input"), outputTransformation = TW.uppercase())
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(0))
        compose.onNodeWithTag("input").assertTextEquals("\uD801\uDC00BC")
        for (offset in listOf(2, 3, 4)) {
            compose.onNodeWithTag("input").performKeyInput { pressKey(Key.DirectionRight) }
            compose.runOnIdle { assertEquals(TextRange(offset), input.selection) }
        }
    }

    @Test fun uppercaseKeepsTheActiveNativeIMECompositionAndKeyboardContext() = checkNativeComposition(0)
    @Test fun lowercaseKeepsTheActiveNativeIMECompositionAndKeyboardContext() = checkNativeComposition(1)
    @Test fun capitalizationKeepsTheActiveNativeIMECompositionAndKeyboardContext() = checkNativeComposition(2)

    private fun checkNativeComposition(mode: Int) {
        val active = mutableStateOf(true)
        lateinit var input: TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            input = rememberTextFieldState("straße")
            val output = when (mode) {
                0 -> TW.uppercase(active.value)
                1 -> TW.lowercase(active.value)
                else -> TW.capitalize(active.value)
            }
            InterceptPlatformTextInput(interceptor) {
                BasicTextField(input, Modifier.testTag("input"), outputTransformation = output)
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(0, 1))
        val connection = compose.runOnIdle {
            requireNotNull(request).createInputConnection(EditorInfo())
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        for (enabled in listOf(false, true, false, true)) {
            compose.runOnIdle { active.value = enabled }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused()
            assertTrue(compose.onNodeWithTag("input").fetchSemanticsNode().config.getOrNull(SemanticsProperties.TextCompositionRange) != null)
            compose.runOnIdle {
                assertEquals("仮traße", input.text.toString())
                assertEquals(TextRange(1), input.selection)
                assertEquals("仮", connection.getTextBeforeCursor(100, 0).toString())
                val expectedAfter = when { !enabled || mode == 1 -> "traße"; mode == 0 -> "TRASSE"; else -> "Traße" }
                assertEquals(expectedAfter, connection.getTextAfterCursor(100, 0).toString())
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("変換traße", input.text.toString()) }
        compose.runOnIdle { assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("確traße", input.text.toString()) }
        for (composing in listOf("ß", "i", "I")) {
            compose.runOnIdle {
                assertTrue(connection.setSelection(0, 1))
                assertTrue(connection.setComposingText(composing, 1))
            }
            compose.waitForIdle()
            for (tag in listOf("en-US", "tr-TR")) {
                val locale = Locale.forLanguageTag(tag)
                compose.runOnIdle {
                    val configuration = Configuration(compose.activity.resources.configuration).apply { setLocales(LocaleList(locale)) }
                    compose.activity.window.decorView.dispatchConfigurationChanged(configuration)
                }
                for (enabled in listOf(false, true, false, true)) {
                    compose.runOnIdle { active.value = enabled }
                    compose.waitForIdle()
                    assertTrue(compose.onNodeWithTag("input").fetchSemanticsNode().config.getOrNull(SemanticsProperties.TextCompositionRange) != null)
                    compose.runOnIdle {
                        assertEquals(composing + "traße", input.text.toString())
                        assertEquals(TextRange(1), input.selection)
                        val prefix = when {
                            !enabled -> composing
                            mode == 0 -> composing.uppercase(locale)
                            mode == 1 -> composing.lowercase(locale)
                            else -> composing.replaceFirstChar { it.titlecase(locale) }
                        }
                        assertEquals(prefix, connection.getTextBeforeCursor(100, 0).toString())
                    }
                }
            }
            compose.runOnIdle { assertTrue(connection.setComposingText("ä", 1)) }
            compose.waitForIdle()
            compose.runOnIdle { assertEquals("ätraße", input.text.toString()) }
            compose.runOnIdle { assertTrue(connection.commitText("z", 1)) }
            compose.waitForIdle()
            compose.runOnIdle { assertEquals("ztraße", input.text.toString()) }
        }
    }
}
