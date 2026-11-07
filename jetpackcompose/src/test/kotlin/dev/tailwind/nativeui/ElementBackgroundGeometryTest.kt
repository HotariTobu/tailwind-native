package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.border as nativeBorder
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertArrayEquals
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
class ElementBackgroundGeometryTest {
    @get:Rule val compose=createAndroidComposeRule<ComponentActivity>()
    private fun pixels():IntArray {
        val bounds=compose.onNodeWithTag("background-geometry").fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view=compose.activity.window.decorView
            val bitmap=Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
            try { view.draw(Canvas(bitmap));IntArray(80*80).also {
                bitmap.getPixels(it,0,80,bounds.left.toInt(),bounds.top.toInt(),80,80)
            } } finally { bitmap.recycle() }
        }
    }
    @Test fun omittedColorInsetsUseActualContentBoxAndExplicitZeroOverridesIt() {
        val actual=mutableStateOf(false);val zero=mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(80.dp).background(Color.White).testTag("background-geometry")) {
                    val overrides=if(zero.value)PaddingValues(0.dp) else null
                    val utility=Modifier.w(20).h(20).p(4).border(Color.Blue,4f)
                        .bg(Color.Red,clip=BackgroundBox.Content,border=overrides,padding=overrides)
                    val native=Modifier.size(80.dp).nativeBorder(4.dp,Color.Blue).drawBehind {
                        drawRect(Color.Red,if(zero.value)Offset.Zero else Offset(20f,20f),
                            if(zero.value)Size(80f,80f) else Size(40f,40f))
                    }
                    Box(if(actual.value)utility else native)
                }
            }
        }
        for(explicitZero in listOf(false,true,false)) {
            compose.runOnIdle { actual.value=false;zero.value=explicitZero }
            val expected=pixels()
            assertEquals(android.graphics.Color.BLUE,expected[40*80+2])
            assertEquals(android.graphics.Color.RED,expected[40*80+40])
            assertEquals(if(explicitZero)android.graphics.Color.RED else android.graphics.Color.WHITE,expected[10*80+10])
            compose.runOnIdle { actual.value=true }
            val observed=pixels()
            if(!expected.contentEquals(observed)) {
                fun bounds(values:IntArray,color:Int):String {
                    val indices=values.indices.filter { values[it]==color }
                    return if(indices.isEmpty()) "none" else "${indices.minOf { it%80 }},${indices.minOf { it/80 }}..${indices.maxOf { it%80 }},${indices.maxOf { it/80 }} count=${indices.size}"
                }
                println("BACKGROUND_GEOMETRY zero=$explicitZero expectedBlue=${bounds(expected,android.graphics.Color.BLUE)} actualBlue=${bounds(observed,android.graphics.Color.BLUE)} expectedRed=${bounds(expected,android.graphics.Color.RED)} actualRed=${bounds(observed,android.graphics.Color.RED)} actualGreen=${bounds(observed,android.graphics.Color.GREEN)}")
            }
            assertArrayEquals("explicitZero=$explicitZero",expected,observed)
        }
    }
    @Test fun omittedImageOriginUsesActualPaddingBoxWhileExplicitZeroUsesBorderDimensions() {
        val source=Bitmap.createBitmap(2,1,Bitmap.Config.ARGB_8888).apply {
            setPixel(0,0,android.graphics.Color.RED);setPixel(1,0,android.graphics.Color.GREEN)
        }.asImageBitmap()
        val actual=mutableStateOf(false);val zero=mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(80.dp).background(Color.White).testTag("background-geometry")) {
                    val overrides=if(zero.value)PaddingValues(0.dp) else null
                    val utility=Modifier.w(20).h(20).p(4).border(Color.Blue,4f)
                        .bgImage(source,size=TW.BackgroundSize.Fraction(.5f,.5f),repeat=TW.BackgroundRepeat.NoRepeat,
                            filterQuality=FilterQuality.None,border=overrides,padding=overrides)
                    val native=Modifier.size(80.dp).nativeBorder(4.dp,Color.Blue).drawBehind {
                        drawImage(source,dstOffset=if(zero.value)IntOffset.Zero else IntOffset(4,4),
                            dstSize=if(zero.value)IntSize(40,40) else IntSize(36,36),filterQuality=FilterQuality.None)
                    }
                    Box(if(actual.value)utility else native)
                }
            }
        }
        for(explicitZero in listOf(false,true,false)) {
            compose.runOnIdle { actual.value=false;zero.value=explicitZero }
            val expected=pixels()
            assertEquals(if(explicitZero)android.graphics.Color.GREEN else android.graphics.Color.RED,expected[10*80+21])
            compose.runOnIdle { actual.value=true }
            val observed=pixels()
            if(!expected.contentEquals(observed)) {
                fun bounds(values:IntArray,color:Int):String {
                    val indices=values.indices.filter { values[it]==color }
                    return if(indices.isEmpty()) "none" else "${indices.minOf { it%80 }},${indices.minOf { it/80 }}..${indices.maxOf { it%80 }},${indices.maxOf { it/80 }} count=${indices.size}"
                }
                println("BACKGROUND_GEOMETRY zero=$explicitZero expectedBlue=${bounds(expected,android.graphics.Color.BLUE)} actualBlue=${bounds(observed,android.graphics.Color.BLUE)} expectedRed=${bounds(expected,android.graphics.Color.RED)} actualRed=${bounds(observed,android.graphics.Color.RED)} actualGreen=${bounds(observed,android.graphics.Color.GREEN)}")
            }
            assertArrayEquals("explicitZero=$explicitZero",expected,observed)
        }
    }
    @Test fun fixedImageUsesCanonicalOwnerCoordinatesAcrossInterposedNativePadding() {
        val source=Bitmap.createBitmap(2,1,Bitmap.Config.ARGB_8888).apply {
            setPixel(0,0,android.graphics.Color.RED);setPixel(1,0,android.graphics.Color.GREEN)
        }.asImageBitmap()
        val actual=mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(80.dp).background(Color.White).testTag("background-geometry").queryViewport()) {
                    val utility=Modifier.w(10).h(10).padding(3.dp)
                        .bgImage(source,size=TW.BackgroundSize.Fraction(1f,1f),repeat=TW.BackgroundRepeat.NoRepeat,
                            filterQuality=FilterQuality.None,attachment=TW.BackgroundAttachment.Fixed)
                    val native=Modifier.size(40.dp).drawBehind {
                        clipRect(0f,0f,40f,40f) {
                            drawImage(source,dstOffset=IntOffset(-10,0),dstSize=IntSize(80,80),filterQuality=FilterQuality.None)
                        }
                    }
                    Box(Modifier.offset(10.dp,0.dp).then(if(actual.value)utility else native))
                }
            }
        }
        val expected=pixels()
        assertEquals(android.graphics.Color.RED,expected[10*80+38])
        assertEquals(android.graphics.Color.GREEN,expected[10*80+42])
        compose.runOnIdle { actual.value=true }
        assertArrayEquals(expected,pixels())
    }

    @Test fun fixedImageKeepsViewportCoordinatesWhenOwnedPaddingMovesTheNativeForeground() {
        val source=Bitmap.createBitmap(2,1,Bitmap.Config.ARGB_8888).apply {
            setPixel(0,0,android.graphics.Color.RED);setPixel(1,0,android.graphics.Color.GREEN)
        }.asImageBitmap()
        val actual=mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(80.dp).background(Color.White).testTag("background-geometry").queryViewport()) {
                    val utility=Modifier.w(20).h(20).p(4).border(Color.Blue,4f)
                        .bgImage(source,size=TW.BackgroundSize.Fraction(1f,1f),repeat=TW.BackgroundRepeat.NoRepeat,
                            filterQuality=FilterQuality.None,attachment=TW.BackgroundAttachment.Fixed)
                    val native=Modifier.size(80.dp).nativeBorder(4.dp,Color.Blue).drawBehind {
                        drawImage(source,dstSize=IntSize(80,80),filterQuality=FilterQuality.None)
                    }
                    Box(if(actual.value)utility else native)
                }
            }
        }
        val expected=pixels()
        assertEquals(android.graphics.Color.RED,expected[40*80+38])
        assertEquals(android.graphics.Color.GREEN,expected[40*80+42])
        compose.runOnIdle { actual.value=true }
        assertArrayEquals(expected,pixels())
    }

}
