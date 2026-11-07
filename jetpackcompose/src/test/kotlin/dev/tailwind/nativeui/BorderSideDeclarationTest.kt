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
import androidx.compose.ui.graphics.RectangleShape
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
        // Capture the same outer native viewport: a border-box declaration now
        // insets its original content, so observing AFTER it would crop that content.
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
                Box(Modifier.size(40.dp).testTag("sides").background(Color.Green).then(decoration))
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
                Box(Modifier.size(40.dp).testTag("sides").background(Color.Green).then(if(actual.value)
                    Modifier.borderL(Color.Red,4f).borderT(Color.Blue,6f).border(Color.Black,0f) else Modifier))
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
                Box(Modifier.size(40.dp).testTag("sides").background(Color.Green).then(if(actual.value)utility else native))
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
                Box(Modifier.size(40.dp).testTag("sides").background(Color.White).then(if(actual.value)utility else native))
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
        val borderAfterChild=mutableStateOf(false)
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
                    onDrawWithContent {
                        if(!borderAfterChild.value) drawPath(ring,Color.Red)
                        drawContent()
                        if(borderAfterChild.value) drawPath(ring,Color.Red)
                    }
                }.clip(inner)
                val utility=Modifier.bg(Color.Green).rounded(12).roundedSS(8)
                    .border(Color.Red,4f).borderS(Color.Red,8f).borderL(Color.Red,2f).overflowHidden()
                Box(Modifier.size(40.dp).testTag("sides").background(Color.White).then(if(actual.value)utility else native)) {
                    Box(Modifier.fillMaxSize().background(Color.Blue))
                }
            }
        }
        for(direction in listOf(false,true,false)) {
            compose.runOnIdle { rtl.value=direction; actual.value=false; borderAfterChild.value=false }
            val reference=pixels()
            // CSS2.2 AppendixE paints the box border before its in-flow child contents.
            // Exercise both native orders independently so this is not a product mirror.
            compose.runOnIdle { borderAfterChild.value=true }
            val nativeAfter=pixels()
            assertTrue("Native before/after border controls must expose their real edge-layer difference",!reference.contentEquals(nativeAfter))
            assertTrue("Native child core is blue in both orders",reference[20*40+20]==android.graphics.Color.BLUE && nativeAfter[20*40+20]==android.graphics.Color.BLUE)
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
                Box(Modifier.size(40.dp).testTag("sides").background(Color.White).then(if(actual.value)utility else native))
            }
        }
        val reference=pixels()
        compose.runOnIdle { actual.value=true }
        assertArrayEquals("caller native border/clip survives utility reset",reference,pixels())
    }

    @Test fun explicitPainterExtremeFiniteWidthsRetainTheVisibleFirstRunAndDoubleBand() {
        val mode=mutableStateOf(0)
        val full=mutableStateOf(false)
        val density=mutableStateOf(1f)
        val width=mutableStateOf(Float.MAX_VALUE)
        val style=mutableStateOf(TW.LineStyle.Solid)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(density.value)) {
                val nativeLarge=Modifier.drawWithCache {
                    // Independent bounded native calibration: the first dash/dot covers the viewport.
                    // Width1024 >2*hypot(160,160), period > global forward/reverse contour length320.
                    val line=Path().apply {
                        val start=if(full.value)Offset(size.width,size.height) else Offset(0f,size.height)
                        moveTo(start.x,start.y);lineTo(size.width,size.height);lineTo(start.x,start.y)
                    }
                    onDrawWithContent {
                        drawContent()
                        when(style.value) {
                            TW.LineStyle.None -> Unit
                            TW.LineStyle.Solid,TW.LineStyle.Double -> drawRect(Color.Red)
                            TW.LineStyle.Dashed,TW.LineStyle.Dotted -> {
                                val dotted=style.value==TW.LineStyle.Dotted
                                if(full.value && dotted) drawCircle(Color.Red,512f,Offset(size.width,size.height))
                                else drawPath(line,Color.Red,style=Stroke(1024f,
                                    cap=if(dotted)StrokeCap.Round else StrokeCap.Butt,
                                    pathEffect=PathEffect.dashPathEffect(if(dotted)floatArrayOf(0f,2048f) else floatArrayOf(3072f,3072f))))
                            }
                        }
                    }
                }
                val decoration=when(mode.value) {
                    0 -> if(style.value==TW.LineStyle.None || full.value && style.value==TW.LineStyle.Dashed)Modifier else Modifier.background(Color.Red)
                    1 -> nativeLarge
                    // This is a deliberately fixed native40 paint box, not a CSS
                    // layout declaration whose border floor can grow beyond the viewport.
                    else -> Modifier.borderSideStroke(listOf(TWBorderSideDeclaration(
                        if(full.value)null else setOf(TW.Edge.Top),TWBorderSide(Color.Red,width.value,style.value))),RectangleShape)
                }
                Box(Modifier.size(40.dp).testTag("sides").background(Color.Green).then(decoration))
            }
        }
        for(allSides in listOf(false,true)) for(scale in listOf(1f,2f,4f)) for(lineStyle in TW.LineStyle.entries) {
            compose.runOnIdle { full.value=allSides;density.value=scale;style.value=lineStyle;mode.value=0 }
            val reference=pixels()
            compose.runOnIdle { mode.value=1 }
            assertArrayEquals("bounded independent native first-run control density=$scale style=$lineStyle",reference,pixels())
        }
        for(allSides in listOf(false,true)) for(scale in listOf(1f,2f,4f)) for(lineStyle in TW.LineStyle.entries) for(value in listOf(Float.MAX_VALUE/16,Float.MAX_VALUE/2,Float.MAX_VALUE)) {
            compose.runOnIdle { full.value=allSides;density.value=scale;style.value=lineStyle;width.value=value;mode.value=0 }
            val reference=pixels()
            compose.runOnIdle { mode.value=2 }
            assertArrayEquals("finite allSides=$allSides width=$value density=$scale style=$lineStyle",reference,pixels())
        }
    }

    @Test fun explicitPainterExtremeTopWidthKeepsTheGlobalContourPhase() {
        val actual=mutableStateOf(false)
        val scale=mutableStateOf(1f)
        val topStyle=mutableStateOf(TW.LineStyle.Solid)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(scale.value)) {
                val reference=Modifier.drawWithCache {
                    val l=2*density;val r=6*density
                    val left=l/2;val right=size.width-r/2
                    // One global forward/reverse contour, never restarted for individual sides.
                    val center=Path().apply { moveTo(left,size.height);lineTo(right,size.height);lineTo(left,size.height) }
                    val regions=listOf(
                        Path().apply { moveTo(0f,0f);lineTo(size.width,0f);lineTo(size.width-r,size.height);lineTo(l,size.height);close() },
                        Path().apply { moveTo(size.width,0f);lineTo(size.width,size.height);lineTo(size.width-r,size.height);close() },
                        Path(),
                        Path().apply { moveTo(0f,size.height);lineTo(0f,0f);lineTo(l,size.height);close() })
                    val colors=listOf(Color.Red,Color.Blue,Color.Yellow,Color.Magenta)
                    val styles=listOf(topStyle.value,TW.LineStyle.Dotted,TW.LineStyle.Double,TW.LineStyle.Dashed)
                    val widths=listOf(1024f,6*density,8*density,2*density)
                    onDrawWithContent {
                        drawContent()
                        for(i in listOf(0,1,3)) clipPath(regions[i]) {
                            val style=styles[i];val width=widths[i]
                            when(style) {
                                TW.LineStyle.None -> Unit
                                TW.LineStyle.Solid,TW.LineStyle.Double -> drawRect(colors[i])
                                TW.LineStyle.Dashed,TW.LineStyle.Dotted -> {
                                    val dotted=style==TW.LineStyle.Dotted
                                    drawPath(center,colors[i],style=Stroke(width,
                                        cap=if(dotted)StrokeCap.Round else StrokeCap.Butt,
                                        pathEffect=PathEffect.dashPathEffect(if(dotted)floatArrayOf(0f,width*2) else floatArrayOf(width*3,width*3))))
                                }
                            }
                        }
                    }
                }
                val utility=Modifier.borderSideStroke(listOf(
                    TWBorderSideDeclaration(setOf(TW.Edge.Top),TWBorderSide(Color.Red,Float.MAX_VALUE,topStyle.value)),
                    TWBorderSideDeclaration(setOf(TW.Edge.Right),TWBorderSide(Color.Blue,6f,TW.LineStyle.Dotted)),
                    TWBorderSideDeclaration(setOf(TW.Edge.Bottom),TWBorderSide(Color.Yellow,8f,TW.LineStyle.Double)),
                    TWBorderSideDeclaration(setOf(TW.Edge.Left),TWBorderSide(Color.Magenta,2f,TW.LineStyle.Dashed))),RectangleShape)
                Box(Modifier.size(40.dp).testTag("sides").background(Color.Green).then(if(actual.value)utility else reference))
            }
        }
        // None changes the global centerline itself, so the extreme-geometry oracle applies visible top styles.
        for(density in listOf(1f,2f,4f)) for(style in listOf(TW.LineStyle.Solid,TW.LineStyle.Double,TW.LineStyle.Dashed,TW.LineStyle.Dotted)) {
            compose.runOnIdle { scale.value=density;topStyle.value=style;actual.value=false }
            val reference=pixels()
            compose.runOnIdle { actual.value=true }
            assertArrayEquals("global phase density=$density top=$style",reference,pixels())
        }
    }

}
