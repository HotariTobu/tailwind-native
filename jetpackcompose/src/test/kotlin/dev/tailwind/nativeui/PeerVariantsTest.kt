package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.roundToInt

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class PeerVariantsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private fun pixel(tag: String): Int {
        val bounds=compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view=compose.activity.window.decorView
            val bitmap=Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
            try {view.draw(Canvas(bitmap));bitmap.getPixel(bounds.center.x.roundToInt(),bounds.center.y.roundToInt())}
            finally {bitmap.recycle()}
        }
    }

    @Test fun nativeModifierRegistrationsFollowOwnerRemovalRenameReorderAndSinglePeerConditions() {
        val shown=mutableStateOf(true)
        val index=mutableStateOf(0)
        val name=mutableStateOf<String?>("source")
        val otherOwner=mutableStateOf(false)
        lateinit var scope:TWPeerScope
        lateinit var other:TWPeerScope
        compose.setContent {
            scope=rememberPeerScope();other=rememberPeerScope()
            Column {
                if(shown.value) key("source") {
                    Box(Modifier.size(20.dp).peer(if(otherOwner.value) other else scope,index.value,
                        name.value,checked=true,invalid=false))
                }
                Box(Modifier.size(20.dp).peer(scope,0,"source",selected=true))
                Box(Modifier.size(20.dp).bg(Color.Red).peerWhen(
                    TW.PeerCondition.All(listOf(TW.PeerCondition.Checked,TW.PeerCondition.Not(TW.PeerCondition.Invalid))),
                    scope,1,"source") {bg(Color.Green)}.testTag("consumer"))
            }
        }
        assertEquals(Color.Green.toArgb(),pixel("consumer"))
        compose.runOnIdle {
            assertFalse(scope.matches(TW.PeerCondition.All(listOf(TW.PeerCondition.Checked,TW.PeerCondition.Selected)),1,"source"))
            assertTrue(scope.matches(TW.PeerCondition.Any(listOf(TW.PeerCondition.Checked,TW.PeerCondition.Selected)),1,"source"))
            assertFalse(scope.matches(TW.PeerCondition.Checked,0,"source"))
            assertFalse(other.matches(TW.PeerCondition.Checked,1,"source"))
            assertFalse(scope.matches(TW.PeerCondition.Valid,1))
            index.value=2
        }
        compose.waitForIdle()
        assertEquals(Color.Red.toArgb(),pixel("consumer"))
        compose.runOnIdle {assertTrue(scope.matches(TW.PeerCondition.Checked,3,"source"));index.value=0;name.value="renamed"}
        compose.waitForIdle()
        assertEquals(Color.Red.toArgb(),pixel("consumer"))
        compose.runOnIdle {assertTrue(scope.matches(TW.PeerCondition.Checked,1,"renamed"));name.value="source";otherOwner.value=true}
        compose.waitForIdle()
        compose.runOnIdle {
            assertFalse(scope.matches(TW.PeerCondition.Checked,1,"source"))
            assertTrue(other.matches(TW.PeerCondition.Checked,1,"source"))
            shown.value=false
        }
        compose.waitForIdle()
        compose.runOnIdle {
            assertFalse(other.matches(TW.PeerCondition.Checked,1,"source"))
            assertTrue(scope.matches(TW.PeerCondition.Selected,1,"source"))
            shown.value=true;otherOwner.value=false
        }
        compose.waitForIdle()
        assertEquals(Color.Green.toArgb(),pixel("consumer"))
    }

    @Test fun reusedNativeModifierSitesOwnIndependentRemovalAndEqualIndicesAreDeterministic() {
        val first=mutableStateOf(true)
        val second=mutableStateOf(true)
        lateinit var scope:TWPeerScope
        compose.setContent {
            scope=rememberPeerScope()
            val shared=Modifier.peer(scope,0,"shared",checked=true)
            Column {
                if(first.value) key("first") {Box(Modifier.size(20.dp).then(shared))}
                if(second.value) key("second") {Box(Modifier.size(20.dp).then(shared))}
            }
        }
        compose.runOnIdle {assertTrue(scope.matches(TW.PeerCondition.Checked,1,"shared"));first.value=false}
        compose.waitForIdle()
        compose.runOnIdle {
            assertTrue(scope.matches(TW.PeerCondition.Checked,1,"shared"))
            assertFalse(scope.matches(TW.PeerCondition.Checked,0,"shared"));second.value=false
        }
        compose.waitForIdle()
        compose.runOnIdle {assertFalse(scope.matches(TW.PeerCondition.Checked,1,"shared"))}
    }

    @Test fun actualNativeKeyedCollectionReorderKeepsFocusedInputAndSelection() {
        val order=mutableStateOf(listOf(0,1))
        lateinit var scope:TWPeerScope
        lateinit var state:TextFieldState
        compose.setContent {
            scope=rememberPeerScope();state=rememberTextFieldState("Kept入力")
            Column {
                order.value.forEachIndexed {index,item->key(item) {
                    if(item==0) Box(Modifier.size(20.dp).peer(scope,index,"source",checked=true))
                    else Column {
                        BasicTextField(state,Modifier.peerChecked(scope,index,"source") {bg(Color.Green)}.testTag("input"))
                        Box(Modifier.size(20.dp).bg(Color.Red).peerChecked(scope,index,"source") {bg(Color.Green)}.testTag("order-indicator"))
                    }
                }}
            }
        }
        val original=state
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1,3))
        assertEquals(Color.Green.toArgb(),pixel("order-indicator"))
        val selection=state.selection;val text=state.text.toString()
        compose.runOnIdle {order.value=listOf(1,0)}
        compose.waitForIdle()
        assertEquals(Color.Red.toArgb(),pixel("order-indicator"))
        compose.onNodeWithTag("input").assertIsFocused()
        compose.runOnIdle {assertSame(original,state);assertEquals(text,state.text.toString());assertEquals(selection,state.selection)}
        compose.runOnIdle {order.value=listOf(0,1)}
        compose.waitForIdle()
        assertEquals(Color.Green.toArgb(),pixel("order-indicator"))
        compose.onNodeWithTag("input").assertIsFocused()
    }

    @Test fun actualNativeHoverPressFocusAndInputDrivePeersWithoutReplacingTheFocusedField() {
        lateinit var scope:TWPeerScope
        lateinit var state:TextFieldState
        val enabled=mutableStateOf(true)
        var clicks=0
        compose.setContent {
            scope=rememberPeerScope()
            state=rememberTextFieldState("Kept")
            val buttonSource=remember {MutableInteractionSource()}
            val fieldSource=remember {MutableInteractionSource()}
            Column {
                Box(Modifier.size(60.dp).peer(scope,0,"button",source=buttonSource,enabled=enabled.value)
                    .clickable(interactionSource=buttonSource,indication=null,enabled=enabled.value) {clicks++}
                    .testTag("button"))
                BasicTextField(state,Modifier.peer(scope,1,"input",source=fieldSource,
                    invalid=state.text.contains('!'),placeholderShown=false,readOnly=false,required=true)
                    .testTag("input"),interactionSource=fieldSource)
                Box(Modifier.size(20.dp).bg(Color.White).peerPressed(scope,2,"button") {bg(Color.Red)}.testTag("pressed"))
                Box(Modifier.size(20.dp).bg(Color.White).peerFocus(scope,2,"input") {bg(Color.Blue)}.testTag("focused"))
            }
        }
        val original=state
        compose.onNodeWithTag("button").performMouseInput {enter(Offset(10f,10f))}
        compose.waitForIdle()
        compose.runOnIdle {assertTrue(scope.matches(TW.PeerCondition.Hover,2,"button"))}
        compose.onNodeWithTag("button").performMouseInput {exit()}
        compose.onNodeWithTag("button").performTouchInput {down(center)}
        compose.waitForIdle()
        assertEquals(Color.Red.toArgb(),pixel("pressed"))
        compose.runOnIdle {assertTrue(scope.matches(TW.PeerCondition.Pressed,2,"button"))}
        compose.onNodeWithTag("button").performTouchInput {up()}
        compose.waitForIdle()
        compose.runOnIdle {assertEquals(1,clicks);assertFalse(scope.matches(TW.PeerCondition.Pressed,2,"button"))}
        compose.onNodeWithTag("input").performClick().assertIsFocused()
        compose.waitForIdle()
        assertEquals(Color.Blue.toArgb(),pixel("focused"))
        compose.runOnIdle {assertTrue(scope.matches(TW.PeerCondition.Focus,2,"input"))}
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1,3))
        compose.onNodeWithTag("input").performTextInput("入力!")
        compose.waitForIdle()
        val text=state.text.toString();val selection=state.selection
        compose.runOnIdle {
            assertTrue(scope.matches(TW.PeerCondition.All(listOf(TW.PeerCondition.Invalid,
                TW.PeerCondition.Required,TW.PeerCondition.Not(TW.PeerCondition.PlaceholderShown))),2,"input"))
            assertFalse(scope.matches(TW.PeerCondition.Valid,2,"input"));enabled.value=false
        }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertIsFocused()
        compose.runOnIdle {
            assertSame(original,state);assertEquals(text,state.text.toString());assertEquals(selection,state.selection)
            assertTrue(scope.matches(TW.PeerCondition.Disabled,2,"button"))
        }
        compose.onNodeWithTag("button").performClick()
        compose.runOnIdle {assertEquals(1,clicks)}
    }
}
