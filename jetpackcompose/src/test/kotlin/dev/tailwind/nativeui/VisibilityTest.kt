package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.clickable
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.click
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertSame
import org.junit.Assert.assertEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class VisibilityTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun showingAnElementPreservesItsNativeFocusAndAccessibilityRestrictions() {
        val hidden = mutableStateOf(false)
        val first = FocusRequester()
        val second = FocusRequester()
        compose.setContent {
            Column {
                BasicTextField(rememberTextFieldState("First"), Modifier.invisible(hidden.value).semantics { hideFromAccessibility() }
                    .focusProperties { canFocus = false }.focusRequester(first).testTag("first"))
                BasicTextField(rememberTextFieldState("Second"), Modifier.focusProperties { canFocus = false }.semantics { hideFromAccessibility() }
                    .invisible(hidden.value).focusRequester(second).testTag("second"))
            }
        }
        for (invisible in listOf(false, true, false)) {
            compose.runOnIdle {
                hidden.value = invisible
            }
            compose.waitForIdle()
            compose.runOnIdle { first.requestFocus() }
            compose.onNodeWithTag("first").assertIsNotFocused()
            compose.runOnIdle { second.requestFocus() }
            compose.onNodeWithTag("second").assertIsNotFocused()
            for (tag in listOf("first", "second")) {
                compose.onNodeWithTag(tag, useUnmergedTree = true)
                    .assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.HideFromAccessibility))
            }
        }
    }
    @Test fun hidingTheFocusedNativeFieldEndsFocusAndShowingKeepsItsValueAndState() {
        val hidden = mutableStateOf(false)
        val requester = FocusRequester()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState("Kept")
            BasicTextField(input, Modifier.focusRequester(requester).invisible(hidden.value).testTag("input"))
        }
        compose.runOnIdle { requester.requestFocus() }
        compose.onNodeWithTag("input").assertIsFocused()
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        val original = input
        for (invisible in listOf(true, false, true, false)) {
            compose.runOnIdle { hidden.value = invisible }
            compose.waitForIdle()
            compose.runOnIdle { assertSame(original, input); assertEquals("Kept", input.text.toString()) }
            if (invisible) {
                compose.onNodeWithTag("input", useUnmergedTree = true).assertIsNotFocused()
            } else {
                compose.runOnIdle { requester.requestFocus() }
                compose.onNodeWithTag("input").assertIsFocused()
                compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
            }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun anInvisibleOverlapDoesNotInterceptPhysicalPointerInput() {
        var under = 0
        var over = 0
        val hidden = mutableStateOf(true)
        compose.setContent {
            Box(Modifier.size(80.dp).testTag("stack")) {
                Box(Modifier.size(80.dp).clickable { under++ })
                Box(Modifier.size(80.dp).invisible(hidden.value).clickable { over++ })
            }
        }
        compose.onNodeWithTag("stack").performTouchInput { click(center) }
        compose.runOnIdle { assertEquals(1, under); assertEquals(0, over); hidden.value = false }
        compose.onNodeWithTag("stack").performTouchInput { click(center) }
        compose.runOnIdle { assertEquals(1, under); assertEquals(1, over) }
    }

}
