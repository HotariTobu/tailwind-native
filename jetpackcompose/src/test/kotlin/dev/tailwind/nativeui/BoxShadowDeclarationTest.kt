package dev.tailwind.nativeui

import android.view.inputmethod.EditorInfo
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.remember
import androidx.compose.ui.composed
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import org.junit.Assert.assertArrayEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[31,37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class BoxShadowDeclarationTest {
    @get:Rule val compose=createAndroidComposeRule<ComponentActivity>()
    private fun pixels():IntArray {
        val b=compose.onNodeWithTag("shadow-scene").fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view=compose.activity.window.decorView
            val bitmap=Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
            try { view.draw(Canvas(bitmap));IntArray(80*80).also {
                bitmap.getPixels(it,0,80,b.left.roundToInt(),b.top.roundToInt(),80,80)
            } } finally { bitmap.recycle() }
        }
    }
    @Test fun outerNoneReplacesEarlierWholeLayerList() {
        val mode=mutableStateOf(0)
        val layer=TW.ShadowLayer(8f,0f,0f,0f,1f)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(80.dp).background(Color.White).testTag("shadow-scene")) {
                    val decoration=when(mode.value) {
                        0 -> Modifier.drawBehind { drawRect(Color.Red,Offset(20f,0f),Size(8f,20f)) }
                        1 -> Modifier.shadow(listOf(layer),Color.Red)
                        2 -> Modifier.shadow(listOf(layer),Color.Red).shadow(TW.Shadow.None)
                        else -> Modifier
                    }
                    Box(Modifier.offset(20.dp,20.dp).size(20.dp).then(decoration).background(Color.Green))
                }
            }
        }
        val positive=pixels()
        compose.runOnIdle { mode.value=1 }
        assertArrayEquals("independent zero-blur outer rectangle",positive,pixels())
        compose.runOnIdle { mode.value=3 }
        val expected=pixels()
        compose.runOnIdle { mode.value=2 }
        assertArrayEquals("later none removes earlier whole outer declaration",expected,pixels())
    }
    @Test fun insetNoneReplacesEarlierWholeLayerList() {
        val mode=mutableStateOf(0)
        val layer=TW.ShadowLayer(4f,0f,0f,0f,1f)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(80.dp).background(Color.White).testTag("shadow-scene")) {
                    val decoration=when(mode.value) {
                        0 -> Modifier.drawBehind { drawRect(Color.Red,Offset.Zero,Size(4f,20f)) }
                        1 -> Modifier.insetShadow(listOf(layer),Color.Red)
                        2 -> Modifier.insetShadow(listOf(layer),Color.Red).insetShadow(TW.InsetShadow.None)
                        else -> Modifier
                    }
                    Box(Modifier.offset(20.dp,20.dp).size(20.dp).background(Color.Green).then(decoration))
                }
            }
        }
        val positive=pixels()
        compose.runOnIdle { mode.value=1 }
        assertArrayEquals("independent zero-blur inset rectangle",positive,pixels())
        compose.runOnIdle { mode.value=3 }
        val expected=pixels()
        compose.runOnIdle { mode.value=2 }
        assertArrayEquals("later none removes earlier whole inset declaration",expected,pixels())
    }
    @Test fun wholeOuterReplacementKeepsIndependentInsetAndEveryLateLayer() {
        val actual=mutableStateOf(false)
        val enabled=mutableStateOf(true)
        val old=listOf(TW.ShadowLayer(8f,0f,0f,0f,1f))
        val late=listOf(TW.ShadowLayer(4f,0f,0f,0f,1f),TW.ShadowLayer(0f,4f,0f,0f,1f))
        val inset=listOf(TW.ShadowLayer(4f,0f,0f,0f,1f))
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val utility=Modifier.shadow(old,Color.Red).composed {
                    shadow(if(enabled.value)late else emptyList(),Color.Blue)
                }.insetShadow(inset,Color.Red)
                val native=Modifier.drawBehind {
                    if(enabled.value) {
                        drawRect(Color.Blue,Offset(20f,0f),Size(4f,20f))
                        drawRect(Color.Blue,Offset(0f,20f),Size(20f,4f))
                    }
                    drawRect(Color.Red,Offset.Zero,Size(4f,20f))
                }
                Box(Modifier.size(80.dp).background(Color.White).testTag("shadow-scene")) {
                    Box(Modifier.offset(20.dp,20.dp).size(20.dp).background(Color.Green).then(if(actual.value)utility else native))
                }
            }
        }
        for(active in listOf(true,false,true,false)) {
            compose.runOnIdle { enabled.value=active;actual.value=false }
            val expected=pixels()
            compose.runOnIdle { actual.value=true }
            assertArrayEquals("whole outer list and independent inset active=$active",expected,pixels())
        }
    }
    @Test fun conditionalResetAndChildShadowOwnersRemainSeparate() {
        val actual=mutableStateOf(false)
        val active=mutableStateOf(false)
        val layer=listOf(TW.ShadowLayer(8f,0f,0f,0f,1f))
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(80.dp).background(Color.White).testTag("shadow-scene")) {
                    val parent=if(actual.value)Modifier.shadow(layer,Color.Red).composed { variant(active.value) { shadow(TW.Shadow.None) } }
                        else Modifier.drawBehind { if(!active.value)drawRect(Color.Red,Offset(40f,0f),Size(8f,40f)) }
                    Box(Modifier.offset(10.dp,10.dp).size(40.dp).then(parent).background(Color.Green)) {
                        val child=if(actual.value)Modifier.shadow(layer,Color.Blue)
                            else Modifier.drawBehind { drawRect(Color.Blue,Offset(20f,0f),Size(8f,20f)) }
                        Box(Modifier.offset(5.dp,5.dp).size(20.dp).then(child).background(Color.Yellow))
                    }
                }
            }
        }
        for(reset in listOf(false,true,false,true)) {
            compose.runOnIdle { active.value=reset;actual.value=false }
            val expected=pixels()
            compose.runOnIdle { actual.value=true }
            assertArrayEquals("child native owner must retain its shadow reset=$reset",expected,pixels())
        }
    }
    @Test fun declarationChangesRetainOriginalNativeInputConnectionCompositionAndAccessibility() {
        val reset=mutableStateOf(false)
        val inset=mutableStateOf(false)
        val earlyOwner=mutableStateOf(true)
        lateinit var state:TextFieldState
        var producer:Any?=null
        var request:PlatformTextInputMethodRequest?=null
        var requests=0
        var platform:android.view.View?=null
        val interceptor=PlatformTextInputInterceptor { value,_ -> request=value;requests++;awaitCancellation() }
        val layers=listOf(TW.ShadowLayer(4f,0f,0f,0f,1f),TW.ShadowLayer(0f,4f,0f,0f,.5f))
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                platform=LocalView.current
                state=rememberTextFieldState("Keep")
                producer=remember { Any() }
                InterceptPlatformTextInput(interceptor) {
                    BasicTextField(state,Modifier.testTag("shadow-input").size(160.dp,80.dp)
                        .then(if(earlyOwner.value) Modifier.bg(Color.Transparent) else Modifier)
                        .drawBehind {}
                        .shadow(layers,Color.Red).insetShadow(layers,Color.Blue).composed {
                            shadow(if(reset.value)emptyList() else layers,Color.Blue)
                                .insetShadow(if(inset.value)emptyList() else layers,Color.Red)
                        })
                }
            }
        }
        compose.onNodeWithTag("shadow-input").performClick().performTextInputSelection(TextRange(1,3))
        val originalState=state;val originalProducer=producer
        val originalId=compose.onNodeWithTag("shadow-input").fetchSemanticsNode().id
        val originalRequest=compose.runOnIdle { requireNotNull(request) }
        val connection=compose.runOnIdle { originalRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮",1)) }
        compose.waitForIdle()
        val composition=compose.runOnIdle { requireNotNull(state.composition) }
        val nativeClass=compose.runOnIdle {
            val node=requireNotNull(platform!!.accessibilityNodeProvider.createAccessibilityNodeInfo(originalId))
            assertTrue(node.isEditable);assertEquals("K仮p",node.text.toString());node.className.toString()
        }
        for(outerNone in listOf(true,false,true,false)) for(innerNone in listOf(true,false)) {
            compose.runOnIdle { reset.value=outerNone;inset.value=innerNone;earlyOwner.value=outerNone }
            compose.waitForIdle()
            compose.onNodeWithTag("shadow-input").assertIsFocused().assertTextEquals("K仮p")
            assertEquals(originalId,compose.onNodeWithTag("shadow-input").fetchSemanticsNode().id)
            compose.runOnIdle {
                assertSame(originalState,state);assertSame(originalProducer,producer);assertSame(originalRequest,request)
                assertEquals(1,requests);assertEquals(composition,state.composition);assertEquals(TextRange(2),state.selection)
                assertEquals("K仮",connection.getTextBeforeCursor(100,0).toString())
                assertEquals("p",connection.getTextAfterCursor(100,0).toString())
                val node=requireNotNull(platform!!.accessibilityNodeProvider.createAccessibilityNodeInfo(originalId))
                assertTrue(node.isEditable);assertEquals(nativeClass,node.className.toString());assertEquals("K仮p",node.text.toString())
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換",1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("K変換p",state.text.toString());assertTrue(connection.commitText("確",1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("shadow-input").assertIsFocused().assertTextEquals("K確p")
    }

}
