package dev.tailwind.nativeui

import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.click
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertTrue
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
class FixedPositionTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun fixedNativeInputStaysAtTheViewportAcrossScrollAndDirectionChanges() {
        lateinit var scroll: ScrollState
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        val rtl = mutableStateOf(false)
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            scroll = rememberScrollState()
            input = rememberTextFieldState("Kept")
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.width(200.dp).height(100.dp).testTag("viewport")) {
                    Column(Modifier.width(200.dp).height(100.dp).verticalScroll(scroll)) {
                        Spacer(Modifier.height(40.dp).testTag("flow"))
                        Spacer(Modifier.height(300.dp))
                    }
                    InterceptPlatformTextInput(interceptor) {
                        BasicTextField(input, fixed(top = 5, start = 2.5).width(80.dp).height(30.dp).testTag("fixed"))
                    }
                }
            }
        }
        compose.onNodeWithTag("fixed").performTouchInput { click(center) }
        compose.onNodeWithTag("fixed").performTextInputSelection(TextRange(1, 3))
        val connection = compose.runOnIdle { requireNotNull(request).createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        for (rightToLeft in listOf(false, true)) for (amount in listOf(0, 30, 80, 150, 0)) {
            compose.runOnIdle { rtl.value = rightToLeft; runBlocking { scroll.scrollTo(amount) } }
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val fixed = compose.onNodeWithTag("fixed").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) 110 else 10).dp, fixed.left - viewport.left)
            assertEquals(20.dp, fixed.top - viewport.top)
            assertEquals(80.dp, (fixed.right - fixed.left))
            assertEquals(30.dp, (fixed.bottom - fixed.top))
            compose.onNodeWithTag("fixed").assertIsFocused()
            assertTrue(compose.onNodeWithTag("fixed").fetchSemanticsNode().config.getOrNull(SemanticsProperties.TextCompositionRange) != null)
            compose.runOnIdle { assertEquals(TextRange(2), input.selection); assertEquals("K仮t", input.text.toString()) }
        }
        compose.runOnIdle { assertTrue(connection.commitText("XX", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("KXXt", input.text.toString()) }
    }

    @Test fun opposingInsetsStretchAndTheFixedChildDoesNotSetTheNativeBoxSize() {
        compose.setContent {
            Box(Modifier.testTag("viewport")) {
                Box(Modifier.size(100.dp, 80.dp))
                Box(fixed(top = 2.5, right = 5, bottom = 5, left = 2.5).testTag("fixed"))
            }
        }
        val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
        val child = compose.onNodeWithTag("fixed").getUnclippedBoundsInRoot()
        assertEquals(100.dp, (viewport.right - viewport.left))
        assertEquals(80.dp, (viewport.bottom - viewport.top))
        assertEquals(10.dp, child.left - viewport.left)
        assertEquals(10.dp, child.top - viewport.top)
        assertEquals(70.dp, (child.right - child.left))
        assertEquals(50.dp, (child.bottom - child.top))
    }
}
