package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk=[31,37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeVisibilityReferenceTest {
    @get:Rule val compose=createAndroidComposeRule<ComponentActivity>()
    @Test fun nativeFactorySingleTapFocusAndHide() {
        val hidden=mutableStateOf(false)
        val empty=object:Shape {
            override fun createOutline(size:Size,layoutDirection:LayoutDirection,density:Density)=Outline.Rectangle(Rect.Zero)
        }
        fun Modifier.nativeVisibility(hidden:Boolean):Modifier=graphicsLayer {
            alpha=if(hidden)0f else 1f;clip=hidden;shape=empty
        }.focusProperties {if(hidden)canFocus=false}.semantics {if(hidden)hideFromAccessibility()}
        compose.setContent {
            Column {
                BasicTextField(rememberTextFieldState("control"),Modifier.size(180.dp,40.dp).testTag("control"))
                BasicTextField(rememberTextFieldState("native"),Modifier.size(180.dp,40.dp)
                    .nativeVisibility(hidden.value).nativeVisibility(false).testTag("field"))
            }
        }
        // These are single-tap focus checks, not a double-tap selection gesture.
        compose.onNodeWithTag("control").performTouchInput {advanceEventTime(android.view.ViewConfiguration.getDoubleTapTimeout().toLong()+1);click(center)}
        compose.onNodeWithTag("control").assertIsFocused()
        for(value in listOf(false,true,false)) {
            compose.runOnIdle {hidden.value=value}
            compose.waitForIdle()
            if(!value) {
                compose.onNodeWithTag("field").performTouchInput {advanceEventTime(android.view.ViewConfiguration.getDoubleTapTimeout().toLong()+1);click(center)}
                compose.onNodeWithTag("field").assertIsFocused()
            }
        }
    }
}
