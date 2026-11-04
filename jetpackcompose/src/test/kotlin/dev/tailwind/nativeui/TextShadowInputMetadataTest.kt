package dev.tailwind.nativeui

import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.ExtractedTextRequest
import android.view.inputmethod.InputConnection
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.OutputTransformation
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.insert
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.*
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
class TextShadowInputMetadataTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun forwardedNativeInputConnectionReportsCurrentVisualCoverageAndSessionLimits() {
        val mode = mutableStateOf(0)
        val readOnly = mutableStateOf(true)
        lateinit var state: TextFieldState
        lateinit var host: View
        lateinit var focusManager: FocusManager
        val focus = FocusRequester()
        var generation = 0
        var activeGeneration: Int? = null
        var connection: InputConnection? = null
        var factoryCalls = 0
        var hostRequests = 0
        val returnedConnections = mutableListOf<InputConnection>()
        val interceptor = PlatformTextInputInterceptor { nativeRequest, next ->
            val ownGeneration = ++generation
            activeGeneration = ownGeneration
            val forwarded = object : PlatformTextInputMethodRequest {
                override fun createInputConnection(outAttributes: EditorInfo): InputConnection {
                    // Delegate the actual native request and return its exact object unchanged.
                    val native = nativeRequest.createInputConnection(outAttributes)
                    factoryCalls++
                    returnedConnections += native
                    if (activeGeneration == ownGeneration) connection = native
                    return native
                }
            }
            try { next.startInputMethod(forwarded) }
            finally {
                if (activeGeneration == ownGeneration) {
                    activeGeneration = null
                    connection = null
                }
            }
        }
        compose.setContent {
            state = rememberTextFieldState("ABCDE")
            host = LocalView.current
            focusManager = LocalFocusManager.current
            val caller = remember {
                OutputTransformation {
                    when (mode.value) {
                        0 -> { insert(0, "<"); append(">") }
                        1 -> insert(2, "--")
                        2 -> replace(1, 3, "")
                        3 -> replace(1, 3, "X")
                        4 -> replace(1, 2, "XYZ")
                        5 -> replace(0, length, "MASK")
                        6 -> { insert(1, "--"); replace(4, 6, "X"); append("!") }
                    }
                }
            }
            InterceptPlatformTextInput(interceptor) {
                BasicTextField(state, Modifier.width(280.dp).height(80.dp).focusRequester(focus).testTag("native-input-metadata"),
                    readOnly = readOnly.value, textStyle = TextStyle(color = Color.Black, fontSize = 24.sp), outputTransformation = caller)
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.waitForIdle()
        compose.onNodeWithTag("native-input-metadata").assertIsFocused()
        compose.runOnIdle {
            assertNull("readonly native field must not fabricate an input session", activeGeneration)
            assertNull(connection)
            assertEquals(0, factoryCalls)
        }
        println("NATIVE_CONNECTION readonly-initial active=$activeGeneration factories=$factoryCalls")
        compose.runOnIdle { readOnly.value = false }
        compose.waitForIdle()
        compose.runOnIdle {
            assertNotNull("normal native focus must start its real input session", activeGeneration)
            if (connection == null) {
                // Robolectric has no external IME process. Exercise the same PUBLIC host entry
                // point an IME invokes, once for this real native session (never request factory
                // directly, never establish an extra synthetic session/connection).
                val before = factoryCalls
                assertNotNull(host.onCreateInputConnection(EditorInfo()))
                hostRequests++
                assertEquals(before + 1, factoryCalls)
            }
            assertNotNull(connection)
            assertTrue(returnedConnections.last() === connection)
        }
        val originalState = state
        val originalConnection = requireNotNull(connection)
        val startGeneration = activeGeneration
        val mismatches = mutableListOf<String>()
        var checked = 0
        fun compare(label: String) {
            val native = compose.onNodeWithTag("native-input-metadata").fetchSemanticsNode().config
            val nativeSelection = native[SemanticsProperties.TextSelectionRange]
            val nativeText = native[SemanticsProperties.EditableText].text
            compose.runOnIdle {
                assertTrue(originalState === state)
                assertTrue("the pass-through adapter must keep the native connection", originalConnection === connection)
                assertEquals(startGeneration, activeGeneration)
                val extracted = requireNotNull(connection).getExtractedText(ExtractedTextRequest(), 0)
                val actual = TextRange(extracted.selectionStart, extracted.selectionEnd)
                val coverage = actual.min == nativeSelection.min && actual.max == nativeSelection.max
                val textMatches = extracted.text.toString() == nativeText
                println("NATIVE_CONNECTION $label raw=${state.selection} extracted=$actual native=$nativeSelection coverage=$coverage textMatches=$textMatches text=${extracted.text}")
                if (!coverage || !textMatches) mismatches += "$label raw=${state.selection} extracted=$actual native=$nativeSelection coverage=$coverage textMatches=$textMatches"
                checked++
            }
        }
        val ranges = (0..5).map { TextRange(it) } + listOf(
            TextRange(0, 1), TextRange(0, 2), TextRange(0, 5), TextRange(1, 2), TextRange(1, 3), TextRange(2, 3),
            TextRange(2, 4), TextRange(3, 5), TextRange(4, 5), TextRange(5, 0), TextRange(3, 1), TextRange(4, 2))
        for (value in 0..6) for (range in ranges) {
            compose.runOnIdle { mode.value = value; state.edit { selection = range } }
            compose.waitForIdle()
            compare("mode=$value")
        }
        compose.runOnIdle { mode.value = 0; state.edit { selection = TextRange(1, 3) } }
        compose.waitForIdle()
        compose.runOnIdle { assertTrue(originalConnection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        compare("CJK-start")
        compose.runOnIdle { assertTrue(originalConnection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compare("CJK-update")
        compose.runOnIdle { assertTrue(originalConnection.commitText("確", 1)) }
        compose.waitForIdle()
        compare("CJK-commit")
        compose.runOnIdle { focusManager.clearFocus(force = true) }
        compose.waitForIdle()
        compose.runOnIdle {
            assertNull("lost focus must retire the captured connection, rather than expose stale data", activeGeneration)
            assertNull(connection)
            state.edit { selection = TextRange(0) }
        }
        compose.waitForIdle()
        compose.runOnIdle {
            val retired = originalConnection.getExtractedText(ExtractedTextRequest(), 0)
            println("NATIVE_CONNECTION lost-focus active=$activeGeneration captured=$connection retired=${retired?.selectionStart},${retired?.selectionEnd}")
            readOnly.value = true
            focus.requestFocus()
        }
        compose.waitForIdle()
        compose.onNodeWithTag("native-input-metadata").assertIsFocused()
        compose.runOnIdle {
            assertNull("readonly focus must not reuse the retired session", activeGeneration)
            assertNull(connection)
            println("NATIVE_CONNECTION readonly-final factories=$factoryCalls hostImeRequests=$hostRequests")
        }
        assertEquals("native extracted-text coverage/text must match actual native output in all $checked comparisons; failures=${mismatches.size}: ${mismatches.take(20)}", emptyList<String>(), mismatches)
    }
}
