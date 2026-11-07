package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.BlendMode
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.Paint
import android.util.Half
import android.view.View
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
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
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.exp
import kotlin.math.roundToInt

@RunWith(RobolectricTestRunner::class)
@Config(sdk=[31,37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class FilterSmallShadowF16Test {
    @get:Rule val compose=createAndroidComposeRule<ComponentActivity>()
    private val space=android.graphics.ColorSpace.get(android.graphics.ColorSpace.Named.EXTENDED_SRGB)
    private fun f16(w:Int,h:Int)=Bitmap.createBitmap(w,h,Bitmap.Config.RGBA_F16,true,space)
        .apply {density=Bitmap.DENSITY_NONE}
    private fun original(alpha:Float)=f16(104,64).also {
        Canvas(it).drawRect(8f,8f,32f,56f,Paint().apply {setColor(android.graphics.Color.pack(1.25f,.3f,-.1f,alpha,space))})
    }
    private fun rgba(bitmap:Bitmap,vararg points:Pair<Int,Int>):List<List<Short>> {
        val data=ByteBuffer.allocateDirect(bitmap.byteCount).order(ByteOrder.nativeOrder());bitmap.copyPixelsToBuffer(data)
        return points.map { (x,y)->(0..3).map {data.getShort(y*bitmap.rowBytes+x*8+it*2)} }
    }
    private fun expectedEdge(sourceAlpha:Float,sigma:Float,tint:Long):List<Short> {
        // Independent analytic sum for the first pixel outside a straight edge;
        // the entire vertical kernel lies inside the original rectangle here.
        val radius=kotlin.math.ceil(4*sigma.toDouble()).toInt()
        val tail=(1..radius).sumOf {exp(-it.toDouble()*it/(2*sigma.toDouble()*sigma))}
        val coverage=Half.toHalf((sourceAlpha*tail/(1+2*tail)).toFloat())
        val mask=f16(1,1)
        try {
            val bytes=ByteBuffer.allocateDirect(mask.byteCount).order(ByteOrder.nativeOrder())
            bytes.putShort(6,coverage);mask.copyPixelsFromBuffer(bytes)
            Canvas(mask).drawColor(tint,BlendMode.SRC_IN)
            return rgba(mask,0 to 0).single()
        }finally {mask.recycle()}
    }
    private fun legacyEdge(source:Bitmap,radius:Float,tint:Long):List<Short> {
        // Literal Android native mask radii for the permitted approximation
        // cases at sigma 2 and 2.01; the sampled Gaussian oracle is independent.
        val offset=IntArray(2)
        val mask=source.extractAlpha(Paint().apply {maskFilter=BlurMaskFilter(radius,BlurMaskFilter.Blur.NORMAL)},offset)
        val target=f16(source.width,source.height)
        try {
            Canvas(target).drawBitmap(mask,40f+offset[0],offset[1].toFloat(),Paint().apply {setColor(tint)})
            return rgba(target,47 to 32).single()
        }finally {mask.recycle();target.recycle()}
    }
    @Test fun sampledSoftwareShadowKeepsSubByteF16AndMonotonicSmallSigmaCoverage() {
        val sigma=mutableStateOf(.25f)
        val tint=mutableStateOf(Color.Black)
        var input=original(1f)
        lateinit var view:View
        compose.setContent {CompositionLocalProvider(LocalDensity provides Density(1f)) {
            view=LocalView.current
            Box(Modifier.size(104.dp,64.dp).testTag("small-shadow").dropShadow(tint.value,sigma.value,x=40)
                .drawWithContent {drawContext.canvas.nativeCanvas.drawBitmap(input,0f,0f,null);drawContent()})
        }}
        val bounds=compose.onNodeWithTag("small-shadow").fetchSemanticsNode().boundsInRoot
        val x=bounds.left.roundToInt();val y=bounds.top.roundToInt()
        val colors=listOf(Color.Black to android.graphics.Color.pack(0f,0f,0f,1f,space),
            Color(.2f,.6f,.9f,.7f,ColorSpaces.ExtendedSrgb) to android.graphics.Color.pack(.2f,.6f,.9f,.7f,space))
        for(alpha in listOf(1f,.5f)) {
            compose.runOnIdle {input.recycle();input=original(alpha)}
            val source=rgba(input,10 to 32).single()
            assertTrue("Independent native source contains extended red and negative blue",input.getColor(10,32).red()>1 && input.getColor(10,32).blue()<0)
            for((color,nativeColor) in colors) {
                val fractional=mutableListOf<Float>()
                for(amount in listOf(.25f,.49f,.5f,.51f,1f,1.99f,2f,2.01f)) {
                    compose.runOnIdle {sigma.value=amount;tint.value=color};compose.waitForIdle()
                    val sampled=expectedEdge(Half.toFloat(source[3]),amount,nativeColor)
                    val expected=if(amount<2f)sampled else {
                        val radius=if(amount==2f)2.5980773f else 2.615398f
                        // Android's forward legacy-radius conversion uses a
                        // rounded coefficient, not the mathematical 1/√3.
                        assertEquals(amount,.57735f*radius+.5f,0f)
                        val legacy=legacyEdge(input,radius,nativeColor)
                        if(amount==2f) {
                            val justBelow=2.598076f
                            assertTrue(.57735f*justBelow+.5f<2f)
                            assertNotEquals("The native small-mask/box boundary must be independently distinguishable",
                                legacyEdge(input,justBelow,nativeColor),legacy)
                        }
                        legacy
                    }
                    assertTrue("Independent F16 edge alpha must be positive",Half.toFloat(expected[3])>0)
                    if(amount==.25f)assertTrue(Half.toFloat(expected[3])<1f/255f)
                    compose.runOnIdle {
                        val output=f16(view.width,view.height)
                        try {
                            view.draw(Canvas(output))
                            val pixels=rgba(output,x+10 to y+32,x+47 to y+32,x+72 to y+32)
                            assertEquals("Original native F16 foreground is unchanged",source,pixels[0])
                            assertEquals("Native F16 shadow edge sigma=$amount alpha=$alpha tint=$color",expected,pixels[1])
                            assertEquals("Both sides use the same Gaussian edge",expected,pixels[2])
                            if(amount in listOf(.49f,.5f,.51f))fractional+=Half.toFloat(pixels[1][3])
                            if(amount>=1.99f)println("NATIVE_SHADOW_SIGMA_CROSSOVER sigma=$amount alpha=$alpha tint=$color sampled=${Half.toFloat(sampled[3])} actual=${Half.toFloat(pixels[1][3])}")
                        }finally {output.recycle()}
                    }
                }
                assertTrue(".49→.50→.51 software coverage must strictly increase: $fractional",fractional.zipWithNext().all { (a,b)->a<b })
            }
        }
        compose.runOnIdle {input.recycle()}
    }
}
