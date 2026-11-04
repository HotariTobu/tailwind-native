package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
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
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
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
}
