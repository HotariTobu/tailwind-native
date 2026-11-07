package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.onNodeWithTag
import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk=[31,37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ElementDecorationGeometryTest {
    @get:Rule val compose=createAndroidComposeRule<ComponentActivity>()

    @Test fun ownBackgroundBeforeOrAfterSizeHasTheSameNativeBorderBox() {
        val reverse=mutableStateOf(false)
        var actual=IntSize.Zero
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val utility=if(reverse.value) Modifier.w(20).h(20).bg(Color.Red)
                    else Modifier.bg(Color.Red).w(20).h(20)
                Box(Modifier.onSizeChanged { actual=it }.then(utility))
            }
        }
        compose.runOnIdle { assertEquals(IntSize(80,80),actual);reverse.value=true }
        compose.runOnIdle { assertEquals(IntSize(80,80),actual) }
    }

    @Test fun interposedNativePaddingRetainsTheNativeModifierOrder() {
        val utility=mutableStateOf(false)
        var actual=IntSize.Zero
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val chain=if(utility.value) Modifier.bg(Color.Red).padding(3.dp).w(20).h(20)
                    else Modifier.size(80.dp).background(Color.Red).padding(3.dp)
                Box(Modifier.onSizeChanged { actual=it }.then(chain))
            }
        }
        compose.runOnIdle { assertEquals(IntSize(80,80),actual);utility.value=true }
        compose.runOnIdle { assertEquals(IntSize(80,80),actual) }
    }
    @Test fun removingTheLatestShadowRecordRevealsTheStillAttachedEarlierDeclaration() {
        val mode=mutableStateOf(0)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(80.dp).background(Color.White).testTag("scene")) {
                    val initial=Modifier.shadow(listOf(TW.ShadowLayer(10f,0f,0f,0f,1f)),Color.Red)
                    val chain=when(mode.value) {
                        0 -> Modifier.outerBoxShadowPaint(TWBoxShadowParameters(
                            listOf(TW.ShadowLayer(10f,0f,0f,0f,1f)),Color.Red,TW.Radius.None))
                        else -> initial
                    }
                    val sized=chain.w(10).h(10).bg(Color.Green)
                    val declaration=if(mode.value==1) sized.shadow(TW.Shadow.None) else sized
                    Box(Modifier.offset(20.dp,20.dp).then(declaration))
                }
            }
        }
        fun pixel():Int {
            val bounds=compose.onNodeWithTag("scene").fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val view=compose.activity.window.decorView
                val bitmap=Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
                try { view.draw(Canvas(bitmap));bitmap.getPixel(bounds.left.toInt()+65,bounds.top.toInt()+40) }
                finally { bitmap.recycle() }
            }
        }
        assertEquals(android.graphics.Color.RED,pixel())
        compose.runOnIdle { mode.value=1 }
        assertEquals(android.graphics.Color.WHITE,pixel())
        compose.runOnIdle { mode.value=2 }
        assertEquals(android.graphics.Color.RED,pixel())
        compose.runOnIdle { mode.value=1 }
        assertEquals(android.graphics.Color.WHITE,pixel())
    }

    @Test fun removingTheFirstOwnerPromotesTheExistingLaterDeclarationAcrossANativeModifier() {
        val mode=mutableStateOf(0)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(80.dp).background(Color.White).testTag("promotion-scene")) {
                    val native=Modifier.size(40.dp).background(Color.Blue)
                    val earlier=if(mode.value==1) Modifier.bg(Color.Red) else Modifier
                    // The unchanged native node separates old/new owners so removal cannot
                    // merely update the first same-class node with its successor's record.
                    val utility=earlier.drawBehind {}.w(10).h(10).bg(Color.Blue)
                    Box(Modifier.offset(20.dp,20.dp).then(if(mode.value==0) native else utility))
                }
            }
        }
        fun pixel():Int {
            val bounds=compose.onNodeWithTag("promotion-scene").fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val view=compose.activity.window.decorView
                val bitmap=Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
                try { view.draw(Canvas(bitmap));bitmap.getPixel(bounds.left.toInt()+30,bounds.top.toInt()+30) }
                finally { bitmap.recycle() }
            }
        }
        assertEquals(android.graphics.Color.BLUE,pixel())
        compose.runOnIdle { mode.value=1 }
        assertEquals(android.graphics.Color.BLUE,pixel())
        compose.runOnIdle { mode.value=2 }
        assertEquals(android.graphics.Color.BLUE,pixel())
        compose.runOnIdle { mode.value=1 }
        assertEquals(android.graphics.Color.BLUE,pixel())
    }

}
