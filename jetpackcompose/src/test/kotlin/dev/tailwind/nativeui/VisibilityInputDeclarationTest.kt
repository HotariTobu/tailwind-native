package dev.tailwind.nativeui

import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@OptIn(ExperimentalComposeUiApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[31,37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class VisibilityInputDeclarationTest {
    @get:Rule val compose=createAndroidComposeRule<ComponentActivity>()
    private fun exercise(utility:Boolean) {
        val hidden=mutableStateOf(false)
        val earlier=mutableStateOf(true)
        val requester=FocusRequester()
        lateinit var state:TextFieldState
        var producer:Any?=null
        var request:PlatformTextInputMethodRequest?=null
        var starts=0
        val interceptor=PlatformTextInputInterceptor { value,_ ->request=value;starts++;awaitCancellation()}
        val empty=object:Shape {
            override fun createOutline(size:Size,layoutDirection:LayoutDirection,density:Density)=Outline.Rectangle(Rect.Zero)
        }
        fun Modifier.nativeVisibility(value:Boolean):Modifier=graphicsLayer {alpha=if(value)0f else 1f;clip=value;shape=empty}
            .focusProperties {if(value)canFocus=false}.semantics {if(value)hideFromAccessibility()}
        compose.setContent {
            InterceptPlatformTextInput(interceptor) {
                producer=remember {Any()}
                state=rememberTextFieldState("Kept")
                val visibility=if(utility)Modifier.invisible(earlier.value).invisible(hidden.value)
                    else Modifier.nativeVisibility(hidden.value).nativeVisibility(false)
                BasicTextField(state,Modifier.size(180.dp,40.dp).then(visibility).focusRequester(requester).testTag("ime"))
            }
        }
        compose.runOnIdle {requester.requestFocus()}
        compose.onNodeWithTag("ime").assertIsFocused()
            .assert(SemanticsMatcher.keyNotDefined(SemanticsProperties.HideFromAccessibility))
        val originalState=state
        val originalProducer=producer
        val originalRequest=compose.runOnIdle {requireNotNull(request)}
        val connection=compose.runOnIdle {originalRequest.createInputConnection(EditorInfo())}
        compose.runOnIdle {assertTrue(connection.setSelection(1,3));assertTrue(connection.setComposingText("仮",1))}
        compose.waitForIdle()
        compose.runOnIdle {
            assertEquals("K仮t",state.text.toString());assertEquals(TextRange(1,2),state.composition)
            earlier.value=false
        }
        compose.waitForIdle()
        compose.onNodeWithTag("ime").assertIsFocused()
        compose.runOnIdle {
            assertSame(originalRequest,request);assertEquals(1,starts)
            assertSame(originalState,state);assertSame(originalProducer,producer)
            assertEquals(TextRange(1,2),state.composition)
            hidden.value=true
        }
        compose.waitForIdle()
        compose.onNodeWithTag("ime",useUnmergedTree=true).assertIsNotFocused()
            .assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.HideFromAccessibility))
        compose.runOnIdle {assertSame(originalState,state);assertSame(originalProducer,producer);assertEquals("K仮t",state.text.toString());hidden.value=false}
        compose.waitForIdle()
        compose.runOnIdle {requester.requestFocus()}
        compose.onNodeWithTag("ime").assertIsFocused()
            .assert(SemanticsMatcher.keyNotDefined(SemanticsProperties.HideFromAccessibility))
        val resumed=compose.runOnIdle {requireNotNull(request).createInputConnection(EditorInfo())}
        compose.runOnIdle {assertTrue(resumed.setSelection(1,2));assertTrue(resumed.commitText("確定",1))}
        compose.waitForIdle()
        compose.onNodeWithTag("ime").assertTextEquals("K確定t")
        compose.runOnIdle {assertSame(originalState,state);assertSame(originalProducer,producer)}
    }
    @Test fun originalNativeReferenceKeepsInputStateThroughVisibilityChanges()=exercise(false)
    @Test fun declarationsKeepTheOriginalProducerInputConnectionAndCjkState()=exercise(true)
}
