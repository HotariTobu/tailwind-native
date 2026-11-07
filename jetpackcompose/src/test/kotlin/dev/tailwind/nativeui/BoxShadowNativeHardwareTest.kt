package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.HardwareRenderer
import android.graphics.PixelFormat
import android.graphics.RenderNode
import android.media.ImageReader
import android.view.View
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.InternalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow as nativeShadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@OptIn(InternalComposeUiApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[31,37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class BoxShadowNativeHardwareTest {
    @get:Rule val compose=createAndroidComposeRule<ComponentActivity>()
    private val observedHardware=mutableListOf<Boolean>()
    private fun invalidate(view:View) {
        (view as? ViewRootForTest)?.invalidateDescendants()
        if(view is ViewGroup)for(i in 0 until view.childCount)invalidate(view.getChildAt(i))
        view.invalidate()
    }
    private fun pixels():IntArray {
        val b=compose.onNodeWithTag("native-shadow-scene").fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view=compose.activity.window.decorView
            observedHardware.clear();invalidate(view)
            val node=RenderNode("TailwindNative.boxShadow.native")
            node.setPosition(0,0,view.width,view.height)
            val recording=node.beginRecording()
            assertTrue(recording.isHardwareAccelerated)
            try { view.draw(recording) } finally { node.endRecording() }
            val reader=ImageReader.newInstance(view.width,view.height,PixelFormat.RGBA_8888,1)
            val renderer=HardwareRenderer()
            try {
                renderer.setSurface(reader.surface);renderer.setContentRoot(node)
                renderer.setLightSourceGeometry(view.width/2f,0f,600f,80f)
                renderer.setLightSourceAlpha(.3f,.5f)
                renderer.createRenderRequest().syncAndDraw()
                val image=requireNotNull(reader.acquireNextImage())
                try {
                    val plane=image.planes[0]
                    val bitmap=Bitmap.createBitmap(plane.rowStride/plane.pixelStride,image.height,Bitmap.Config.ARGB_8888)
                    try {
                        bitmap.copyPixelsFromBuffer(plane.buffer)
                        assertTrue("original native foreground must retain the true hardware Canvas",observedHardware.isNotEmpty() && observedHardware.all { it })
                        IntArray(80*80).also { bitmap.getPixels(it,0,80,b.left.roundToInt(),b.top.roundToInt(),80,80) }
                    } finally { bitmap.recycle() }
                } finally { image.close() }
            } finally {
                renderer.setContentRoot(null);node.discardDisplayList();renderer.destroy();reader.close()
            }
        }
    }
    @Test fun nativeElevationShadowsKeepTheirOriginalPositionAroundLatestUtilityPaint() {
        val mode=mutableStateOf(0)
        val position=mutableStateOf(0)
        val rtl=mutableStateOf(false)
        val old=listOf(TW.ShadowLayer(8f,0f,0f,0f,1f))
        val late=listOf(TW.ShadowLayer(4f,0f,0f,0f,1f))
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),LocalLayoutDirection provides
                if(rtl.value)LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val native=Modifier.nativeShadow(8.dp,RectangleShape,clip=false,ambientColor=Color.Blue,spotColor=Color.Blue)
                val reference=Modifier.outerBoxShadowPaint(TWBoxShadowParameters(late,Color.Red,TW.Radius.None))
                val utility=when(position.value) {
                    0 -> native.shadow(old,Color.Blue).shadow(late,Color.Red)
                    1 -> Modifier.shadow(old,Color.Blue).then(native).shadow(late,Color.Red)
                    else -> Modifier.shadow(old,Color.Blue).shadow(late,Color.Red).then(native)
                }
                val decoration=when(mode.value) {
                    0 -> Modifier
                    1 -> native
                    2 -> if(position.value==0)native.then(reference) else reference.then(native)
                    else -> utility
                }
                Box(Modifier.size(80.dp).background(Color.White).testTag("native-shadow-scene")) {
                    Box(Modifier.offset(20.dp,20.dp).size(20.dp).then(decoration).background(Color.Green).drawWithContent {
                        observedHardware.add(drawContext.canvas.nativeCanvas.isHardwareAccelerated);drawContent()
                    })
                }
            }
        }
        val plain=pixels()
        compose.runOnIdle { mode.value=1 }
        val native=pixels()
        assertFalse("the independent native elevation shadow must actually render",plain.contentEquals(native))
        for(direction in listOf(false,true))for(place in 0..2) {
            compose.runOnIdle { rtl.value=direction;position.value=place;mode.value=2 }
            val expected=pixels()
            compose.runOnIdle { mode.value=3 }
            assertArrayEquals("native graph position=$place rtl=$direction",expected,pixels())
        }
    }
}
