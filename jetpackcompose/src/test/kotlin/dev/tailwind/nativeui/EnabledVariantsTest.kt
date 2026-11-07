package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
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
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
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

 @Test fun enabledStateStylesReachTheOriginalTextAndParagraphLayout() {
    val enabled = mutableStateOf(true)
    val state = TextFieldState("Original")
    var inputLayout: (() -> TextLayoutResult?)? = null
    var paragraphLayout: TextLayoutResult? = null
    rule.setContent {
        val active = enabled.value
        val inputStyle = TextStyle().enabled(active) { copy(color = Color.Blue) }
            .disabled(active) { copy(color = Color.Red) }
        val span = SpanStyle().enabled(active) { copy(fontWeight = FontWeight.Normal) }
            .disabled(active) { copy(fontWeight = FontWeight.Bold) }
        val paragraph = ParagraphStyle().enabled(active) { copy(textAlign = TextAlign.Left) }
            .disabled(active) { copy(textAlign = TextAlign.Right) }
        Column {
            BasicTextField(state, Modifier.testTag("styled-input"), enabled = active, textStyle = inputStyle,
                onTextLayout = { inputLayout = it })
            BasicText(buildAnnotatedString {
                withStyle(paragraph) { withStyle(span) { append("Label") } }
            }, Modifier.width(160.dp), onTextLayout = { paragraphLayout = it })
        }
    }
    fun assertStyles(active: Boolean) {
        val input = rule.onNodeWithTag("styled-input").assertTextEquals("Original")
        if (active) input.assertIsEnabled() else input.assertIsNotEnabled()
        rule.runOnIdle {
            assertEquals(if (active) Color.Blue else Color.Red, inputLayout?.invoke()?.layoutInput?.style?.color)
            val layout = requireNotNull(paragraphLayout)
            assertEquals(if (active) FontWeight.Normal else FontWeight.Bold,
                layout.layoutInput.text.spanStyles.single().item.fontWeight)
            assertEquals(if (active) TextAlign.Left else TextAlign.Right,
                layout.layoutInput.text.paragraphStyles.single().item.textAlign)
            assertEquals(!active, layout.getLineLeft(0) > 0f)
        }
    }
    assertStyles(true)
    rule.runOnIdle { enabled.value = false }
    assertStyles(false)
    rule.runOnIdle { enabled.value = true }
    assertStyles(true)
 }
}
