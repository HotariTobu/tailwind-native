package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.border as nativeBorder
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class BorderSideDeclarationTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private fun pixels(): IntArray {
        val bounds = compose.onNodeWithTag("sides").fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                val w = bounds.width.roundToInt(); val h = bounds.height.roundToInt()
                IntArray(w*h).also { bitmap.getPixels(it,0,w,bounds.left.roundToInt(),bounds.top.roundToInt(),w,h) }
            } finally { bitmap.recycle() }
        }
    }
    @Test fun conditionalLogicalZeroClearsOnlyItsNativeSideAcrossDirectionChanges() {
        val actual = mutableStateOf(false)
        val active = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides
                if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val decoration = if (actual.value) Modifier.border(Color.Red,4f)
                    .composed { variant(active.value) { borderS(Color.Blue,0f) } }
                else Modifier.drawWithContent {
                    drawContent()
                    // Four independent native rectangular bands. Zero start must not erase any other side.
                    drawRect(Color.Red, Offset.Zero, Size(size.width,4f))
                    drawRect(Color.Red, Offset(0f,size.height-4f),Size(size.width,4f))
                    if (!active.value || rtl.value) drawRect(Color.Red,Offset.Zero,Size(4f,size.height))
                    if (!active.value || !rtl.value) drawRect(Color.Red,Offset(size.width-4f,0f),Size(4f,size.height))
                }
                Box(Modifier.size(40.dp).background(Color.Green).then(decoration).testTag("sides"))
            }
        }
        for (direction in listOf(false,true,false)) for (enabled in listOf(false,true,false,true)) {
            compose.runOnIdle { rtl.value=direction; active.value=enabled; actual.value=false }
            val reference=pixels()
            compose.runOnIdle { actual.value=true }
            assertArrayEquals("rtl=$direction active=$enabled",reference,pixels())
        }
    }
    @Test fun laterFullZeroClearsEarlierPhysicalEdges() {
        val actual=mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(40.dp).background(Color.Green).then(if(actual.value)
                    Modifier.borderL(Color.Red,4f).borderT(Color.Blue,6f).border(Color.Black,0f) else Modifier).testTag("sides"))
            }
        }
        val reference=pixels()
        compose.runOnIdle { actual.value=true }
        assertArrayEquals(reference,pixels())
    }
    @Test fun asymmetricBorderStylesMatchExplicitNativeEllipticalRingsAndCornerTransitions() {
        val actual=mutableStateOf(false)
        val chosenStyle=mutableStateOf(TW.LineStyle.Solid)
        val rounded=mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val style=chosenStyle.value
                val native=Modifier.drawWithCache {
                    fun contour(f:Float):Path {
                        val t=4*f;val r=6*f;val b=8*f;val l=2*f
                        return Path().apply {
                            if(rounded.value) addRoundRect(RoundRect(l,t,40-r,40-b,
                                CornerRadius(12-l,12-t),CornerRadius(12-r,12-t),
                                CornerRadius(12-r,12-b),CornerRadius(12-l,12-b)))
                            else addRect(Rect(l,t,40-r,40-b))
                        }
                    }
                    fun band(a:Float,b:Float)=Path().apply {
                        fillType=PathFillType.EvenOdd;addPath(contour(a));addPath(contour(b))
                    }
                    val ring=if(style==TW.LineStyle.Double) Path().apply {
                        fillType=PathFillType.EvenOdd; addPath(band(0f,1f/3));addPath(band(2f/3,1f))
                    } else band(0f,1f)
                    val vertices=listOf(
                        listOf(0f to 0f,40f to 0f,34f to 4f,2f to 4f),
                        listOf(40f to 0f,40f to 40f,34f to 32f,34f to 4f),
                        listOf(40f to 40f,0f to 40f,2f to 32f,34f to 32f),
                        listOf(0f to 40f,0f to 0f,2f to 4f,2f to 32f))
                    val regions=vertices.map { points->Path().apply {
                        moveTo(points[0].first,points[0].second)
                        points.drop(1).forEach { lineTo(it.first,it.second) };close()
                    } }
                    val colors=listOf(Color.Red,Color.Blue,Color.Yellow,Color.Magenta)
                    onDrawWithContent {
                        drawContent()
                        for(i in 0..3) clipPath(regions[i]) {
                            when(style) {
                                TW.LineStyle.Dashed,TW.LineStyle.Dotted -> clipPath(ring) {
                                    val width=listOf(4f,6f,8f,2f)[i]
                                    val dotted=style==TW.LineStyle.Dotted
                                    drawPath(contour(.5f),colors[i],style=Stroke(width,
                                        cap=if(dotted) StrokeCap.Round else StrokeCap.Butt,
                                        pathEffect=PathEffect.dashPathEffect(if(dotted) floatArrayOf(0f,width*2) else floatArrayOf(width*3,width*3))))
                                }
                                TW.LineStyle.None -> Unit
                                else -> drawPath(ring,colors[i])
                            }
                        }
                    }
                }
                val utility=Modifier.rounded(if(rounded.value) 12 else 0)
                    .border(Color.Red,4f,style=style).borderR(Color.Blue,6f,style)
                    .borderB(Color.Yellow,8f,style).borderL(Color.Magenta,2f,style)
                Box(Modifier.size(40.dp).background(Color.Green).then(if(actual.value)utility else native).testTag("sides"))
            }
        }
        for(curved in listOf(false,true)) for(lineStyle in listOf(TW.LineStyle.Solid,TW.LineStyle.Double,TW.LineStyle.Dashed,TW.LineStyle.Dotted)) {
            compose.runOnIdle { rounded.value=curved; chosenStyle.value=lineStyle; actual.value=false }
            val reference=pixels()
            compose.runOnIdle { actual.value=true }
            assertArrayEquals("rounded=$curved style=$lineStyle",reference,pixels())
        }
    }

    @Test fun equalTranslucentSidesMatchOneNativePaintIncludingNativeDashCornerGaps() {
        val actual=mutableStateOf(false)
        val selected=mutableStateOf(TW.LineStyle.Solid)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val native=Modifier.drawWithCache {
                    fun contour(f:Float)=Path().apply { addRect(Rect(6*f,6*f,40f,40f)) }
                    fun band(a:Float,b:Float)=Path().apply {
                        fillType=PathFillType.EvenOdd;addPath(contour(a));addPath(contour(b))
                    }
                    val full=band(0f,1f)
                    val double=Path().apply { fillType=PathFillType.EvenOdd
                        addPath(band(0f,1f/3));addPath(band(2f/3,1f)) }
                    val center=contour(.5f)
                    onDrawWithContent {
                        drawContent()
                        val color=Color.Red.copy(alpha=.5f)
                        when(selected.value) {
                            TW.LineStyle.None -> Unit
                            TW.LineStyle.Solid -> drawPath(full,color)
                            TW.LineStyle.Double -> drawPath(double,color)
                            TW.LineStyle.Dashed,TW.LineStyle.Dotted -> clipPath(full) {
                                val dotted=selected.value==TW.LineStyle.Dotted
                                drawPath(center,color,style=Stroke(6f,
                                    cap=if(dotted)StrokeCap.Round else StrokeCap.Butt,
                                    pathEffect=PathEffect.dashPathEffect(if(dotted)floatArrayOf(0f,12f) else floatArrayOf(18f,18f))))
                            }
                        }
                    }
                }
                val utility=Modifier.borderEdges(setOf(TW.Edge.Top,TW.Edge.Left),Color.Red.copy(alpha=.5f),6f,selected.value)
                Box(Modifier.size(40.dp).background(Color.White).then(if(actual.value)utility else native).testTag("sides"))
            }
        }
        for(style in TW.LineStyle.entries) {
            compose.runOnIdle { selected.value=style; actual.value=false }
            val reference=pixels()
            compose.runOnIdle { actual.value=true }
            val image=pixels()
            assertArrayEquals("native full-array alpha/phase style=$style",reference,image)
            assertTrue("no double-painted half-alpha style=$style",image.all { android.graphics.Color.green(it)>=127 })
        }
    }

    @Test fun logicalAndPhysicalBorderWidthsDefineTheNativeOverflowPaddingCurve() {
        val actual=mutableStateOf(false)
        val rtl=mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),LocalLayoutDirection provides
                if(rtl.value)LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val radii=if(rtl.value)listOf(12f,8f,12f,12f) else listOf(8f,12f,12f,12f)
                val right=if(rtl.value)8f else 4f
                val outer=object:Shape {
                    override fun createOutline(size:Size,layoutDirection:LayoutDirection,density:Density):Outline =
                        Outline.Rounded(RoundRect(0f,0f,40f,40f,CornerRadius(radii[0]),CornerRadius(radii[1]),
                            CornerRadius(radii[2]),CornerRadius(radii[3])))
                }
                val inner=object:Shape {
                    override fun createOutline(size:Size,layoutDirection:LayoutDirection,density:Density):Outline =
                        Outline.Rounded(RoundRect(2f,4f,40f-right,36f,
                            CornerRadius(radii[0]-2f,radii[0]-4f),CornerRadius((radii[1]-right).coerceAtLeast(0f),radii[1]-4f),
                            CornerRadius(radii[2]-right,radii[2]-4f),CornerRadius(radii[3]-2f,radii[3]-4f)))
                }
                val native=Modifier.background(Color.Green,outer).drawWithCache {
                    val ring=Path().apply {
                        fillType=PathFillType.EvenOdd
                        addRoundRect((outer.createOutline(size,layoutDirection,this@drawWithCache) as Outline.Rounded).roundRect)
                        addRoundRect((inner.createOutline(size,layoutDirection,this@drawWithCache) as Outline.Rounded).roundRect)
                    }
                    onDrawWithContent { drawContent();drawPath(ring,Color.Red) }
                }.clip(inner)
                val utility=Modifier.bg(Color.Green).rounded(12).roundedSS(8)
                    .border(Color.Red,4f).borderS(Color.Red,8f).borderL(Color.Red,2f).overflowHidden()
                Box(Modifier.size(40.dp).background(Color.White).then(if(actual.value)utility else native).testTag("sides")) {
                    Box(Modifier.fillMaxSize().background(Color.Blue))
                }
            }
        }
        for(direction in listOf(false,true,false)) {
            compose.runOnIdle { rtl.value=direction; actual.value=false }
            val reference=pixels()
            compose.runOnIdle { actual.value=true }
            assertArrayEquals("native border padding curve rtl=$direction",reference,pixels())
        }
    }

    @Test fun nativeCallerBorderAndClipRemainIndependentOfUtilityResets() {
        val actual=mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val native=Modifier.clip(CircleShape).nativeBorder(2.dp,Color.Blue).background(Color.Green)
                val utility=Modifier.clip(CircleShape).border(Color.Red,4f)
                    .nativeBorder(2.dp,Color.Blue).rounded(TW.Radius.Full)
                    .borderS(Color.Yellow,8f).border(Color.Black,0f).rounded(TW.Radius.None).bg(Color.Green)
                Box(Modifier.size(40.dp).background(Color.White).then(if(actual.value)utility else native).testTag("sides"))
            }
        }
        val reference=pixels()
        compose.runOnIdle { actual.value=true }
        assertArrayEquals("caller native border/clip survives utility reset",reference,pixels())
    }

}
