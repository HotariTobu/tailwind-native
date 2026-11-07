package dev.tailwind.nativeui

import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class OverflowWrapInputTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @Test fun intrinsicPolicyChangesKeepOriginalNativeInputConnectionAndComposition() {
        val policy = mutableStateOf(TWOverflowWrap.Normal)
        val active = mutableStateOf(true)
        val layout = mutableStateOf<TextLayoutResult?>(null)
        lateinit var state: TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            state = rememberTextFieldState("A  B\nC")
            InterceptPlatformTextInput(interceptor) {
                BasicTextField(state, Modifier.testTag("overflow-input").textIntrinsic(layout.value, overflowWrap = policy.value, active = active.value),
                    onTextLayout = { current -> layout.value = current() })
            }
        }
        compose.onNodeWithTag("overflow-input").performClick().performTextInputSelection(TextRange(3, 4))
        val original = state
        val originalRequest = compose.runOnIdle { requireNotNull(request) }
        val connection = compose.runOnIdle { originalRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        for (mode in TWOverflowWrap.entries) for (enabled in listOf(false, true)) {
            compose.runOnIdle { policy.value = mode; active.value = enabled }
            compose.waitForIdle()
            compose.onNodeWithTag("overflow-input").assertIsFocused()
            compose.runOnIdle {
                assertSame(original, state)
                assertSame(originalRequest, request)
                assertEquals("A  仮\nC", state.text.toString())
                assertEquals(TextRange(4), state.selection)
                assertEquals("A  仮", connection.getTextBeforeCursor(100, 0).toString())
                assertEquals("\nC", connection.getTextAfterCursor(100, 0).toString())
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("A  変換\nC", state.text.toString()) }
        compose.runOnIdle { assertTrue(connection.commitText("確定", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("A  確定\nC", state.text.toString()) }
    }
}
