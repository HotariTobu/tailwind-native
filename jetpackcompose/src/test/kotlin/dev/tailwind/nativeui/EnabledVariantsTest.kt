package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.click
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.unit.dp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk=[31,37])
class EnabledVariantsTest {
 @get:Rule val rule=createAndroidComposeRule<ComponentActivity>()
 @Test fun suppliedNativeEnabledStateMatchesVariantsAndRetainsInputState() {
  val active=mutableStateOf(true)
  var disabledMatches=0;var enabledMatches=0;var actions=0
  lateinit var initial:TextFieldState
  val states=mutableListOf<TextFieldState>()
  rule.setContent {
   val state=remember { TextFieldState("native").also { initial=it } };states.add(state)
   Column {
    BasicTextField(state=state,enabled=active.value,modifier=Modifier.testTag("input")
     .enabled(active.value) { enabledMatches++;this }
     .disabled(active.value) { disabledMatches++;this })
    Box(Modifier.size(40.dp).testTag("action").clickable(enabled=active.value) { actions++ })
   }
  }
  rule.onNodeWithTag("input").performClick();rule.onNodeWithTag("input").performTextInput("X")
  rule.onNodeWithTag("action").performClick();rule.runOnIdle { assertEquals(1,actions);assertTrue(enabledMatches>0);assertEquals(0,disabledMatches);active.value=false }
  rule.onNodeWithTag("input").assertIsNotEnabled();rule.onNodeWithTag("action").assertIsNotEnabled()
  rule.onNodeWithTag("action").performTouchInput { click() }
  rule.runOnIdle { assertTrue(disabledMatches>0);assertEquals(1,actions);active.value=true }
  rule.onNodeWithTag("input").assertIsEnabled();rule.onNodeWithTag("action").performClick()
  rule.runOnIdle { assertEquals(2,actions);assertTrue(initial.text.contains("X"));assertTrue(states.all { it === initial }) }
 }
}
