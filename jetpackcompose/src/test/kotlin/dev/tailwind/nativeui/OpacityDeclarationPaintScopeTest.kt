package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.roundToInt

@RunWith(RobolectricTestRunner::class)
@Config(sdk=[31,37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class OpacityDeclarationPaintScopeTest {
    @get:Rule val compose=createAndroidComposeRule<ComponentActivity>()
    @Test fun interveningBackgroundAndCallerAlphaMatchIndependentNativeScopes() {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column(Modifier.bg(Color.White)) {
                    repeat(3) { order -> Row {
                        repeat(3) { reference ->
                            val nativePrefix=if(order==0)Modifier.graphicsLayer {alpha=.5f}else Modifier
                            val nativeSuffix=if(order==2)Modifier.graphicsLayer {alpha=.5f}else Modifier
                            val base=Modifier.size(40.dp).testTag("scope$order-$reference").then(nativePrefix)
                            val chain=when(reference) {
                                0 -> base.opacityPercent(50).bg(Color.Red)
                                    .then(if(order==1)Modifier.graphicsLayer {alpha=.5f}else Modifier)
                                    .opacityPercent(25)
                                1 -> base.graphicsLayer {alpha=.25f}.bg(Color.Red)
                                    .then(if(order==1)Modifier.graphicsLayer {alpha=.5f}else Modifier)
                                else -> base.bg(Color.Red)
                                    .then(if(order==1)Modifier.graphicsLayer {alpha=.5f}else Modifier)
                                    .graphicsLayer {alpha=.25f}
                            }.then(nativeSuffix)
                            Box(chain) {
                                Box(Modifier.size(20.dp).bg(Color.Blue))
                                Box(Modifier.offset(10.dp,10.dp).size(20.dp).bg(Color.Green))
                            }
                        }
                    } }
                }
            }
        }
        compose.waitForIdle()
        val bounds=(0..2).map { order -> (0..2).map {reference ->compose.onNodeWithTag("scope$order-$reference").fetchSemanticsNode().boundsInWindow} }
        compose.runOnIdle {
            val view=compose.activity.window.decorView
            val bitmap=Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                for(order in 0..2) {
                    val pixels=(0..2).map { reference -> listOf(35 to 35,5 to 5,15 to 15).map { (x,y) ->
                        bitmap.getPixel(bounds[order][reference].left.roundToInt()+x,bounds[order][reference].top.roundToInt()+y)
                    } }
                    println("NATIVE_OPACITY_SCOPE order=$order utility=${pixels[0]} nativeFirst=${pixels[1]} nativeLatest=${pixels[2]}")
                    assertNotEquals("Native first/latest scopes must independently differ",pixels[1],pixels[2])
                    assertEquals("First owner preserves its outer group across caller drawing modifiers",pixels[1],pixels[0])
                }
            } finally {bitmap.recycle()}
        }
    }
}
