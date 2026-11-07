package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.traverseAncestors
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

private class BorderFloorProbe : Modifier.Node() {
    fun geometry():TWElementGeometry? {
        var result:TWElementGeometry?=null
        traverseAncestors(TWElementScopeKey) { candidate ->
            (candidate as? TWElementScopeNode)?.elementGeometry?.let { result=it }
            true
        }
        return result
    }
}
private data class BorderFloorProbeElement(val bind:(BorderFloorProbe)->Unit):ModifierNodeElement<BorderFloorProbe>() {
    override fun create()=BorderFloorProbe().also(bind)
    override fun update(node:BorderFloorProbe) { bind(node) }
    override fun InspectorInfo.inspectableProperties() { name="testBorderFloorProbe" }
}

/** Layout declarations and a deliberately fixed paint canvas are different contracts. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[31,37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ElementBorderFloorGeometryTest {
    @get:Rule val compose=createAndroidComposeRule<ComponentActivity>()
    private fun Modifier.nativeFloorPaint(top:Float,height:Float,topStyle:TW.LineStyle):Modifier = drawWithCache {
        fun contour(f:Float)=Path().apply { addRect(Rect(2*f,top*f,40-6*f,height-8*f)) }
        fun band(a:Float,b:Float)=Path().apply { fillType=PathFillType.EvenOdd;addPath(contour(a));addPath(contour(b)) }
        val ring=band(0f,1f)
        val doubleRing=Path().apply { fillType=PathFillType.EvenOdd;addPath(band(0f,1f/3));addPath(band(2f/3,1f)) }
        val center=contour(.5f)
        val points=listOf(
            listOf(0f to 0f,40f to 0f,34f to top,2f to top),
            listOf(40f to 0f,40f to height,34f to (height-8),34f to top),
            listOf(40f to height,0f to height,2f to (height-8),34f to (height-8)),
            listOf(0f to height,0f to 0f,2f to top,2f to (height-8)))
        val regions=points.map { vertices -> Path().apply {
            moveTo(vertices[0].first,vertices[0].second)
            vertices.drop(1).forEach { lineTo(it.first,it.second) };close()
        } }
        val colors=listOf(Color.Red,Color.Blue,Color.Yellow,Color.Magenta)
        val styles=listOf(topStyle,TW.LineStyle.Dotted,TW.LineStyle.Double,TW.LineStyle.Dashed)
        val widths=listOf(top,6f,8f,2f)
        onDrawWithContent {
            drawContent()
            for(index in 0..3) clipPath(regions[index]) {
                when(styles[index]) {
                    TW.LineStyle.None -> Unit
                    TW.LineStyle.Solid -> drawPath(ring,colors[index])
                    TW.LineStyle.Double -> drawPath(doubleRing,colors[index])
                    TW.LineStyle.Dashed,TW.LineStyle.Dotted -> clipPath(ring) {
                        val dotted=styles[index]==TW.LineStyle.Dotted;val width=widths[index]
                        drawPath(center,colors[index],style=Stroke(width,
                            cap=if(dotted)StrokeCap.Round else StrokeCap.Butt,
                            pathEffect=PathEffect.dashPathEffect(if(dotted)floatArrayOf(0f,width*2) else floatArrayOf(width*3,width*3))))
                    }
                }
            }
        }
    }
    @Test fun publicBorderDeclarationsRespectTheIndependentBorderFloorInsideANativeViewport() {
        val actual=mutableStateOf(false);val reverse=mutableStateOf(false)
        val top=mutableStateOf(80f);val floor=mutableStateOf(88f)
        val style=mutableStateOf(TW.LineStyle.Solid)
        var probe:BorderFloorProbe?=null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(40.dp).background(Color.Green).clipToBounds().testTag("floor-viewport")) {
                    val borders=Modifier.borderT(Color.Red,top.value,style.value)
                        .borderR(Color.Blue,6f,TW.LineStyle.Dotted).borderB(Color.Yellow,8f,TW.LineStyle.Double)
                        .borderL(Color.Magenta,2f,TW.LineStyle.Dashed)
                    val utility=if(reverse.value)borders.w(10).h(10) else Modifier.w(10).h(10).then(borders)
                    // Independently specified native88/108 boxes, never derived from product geometry.
                    val native=Modifier.wrapContentSize(Alignment.TopStart,unbounded=true)
                        .requiredSize(40.dp,floor.value.dp).nativeFloorPaint(top.value,floor.value,style.value)
                        .padding(PaddingValues(start=2.dp,top=top.value.dp,end=6.dp,bottom=8.dp))
                    Box((if(actual.value)utility else native).then(BorderFloorProbeElement { probe=it }))
                }
            }
        }
        fun pixels():IntArray {
            val bounds=compose.onNodeWithTag("floor-viewport").fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val view=compose.activity.window.decorView
                val bitmap=Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
                try { view.draw(Canvas(bitmap));IntArray(1600).also {
                    bitmap.getPixels(it,0,40,bounds.left.toInt(),bounds.top.toInt(),40,40)
                } } finally { bitmap.recycle() }
            }
        }
        for((border,height) in listOf(80f to 88f,100f to 108f)) for(selected in TW.LineStyle.entries.filter { it!=TW.LineStyle.None }) {
            compose.runOnIdle { actual.value=false;top.value=border;floor.value=height;style.value=selected }
            val expected=pixels()
            for(order in listOf(false,true)) {
                compose.runOnIdle { reverse.value=order;actual.value=true }
                val observed=pixels()
                val geometry=compose.runOnIdle { requireNotNull(probe?.geometry()) }
                assertEquals(Size(40f,height),geometry.borderBox.size)
                assertEquals(0f,geometry.contentBox.height)
                assertEquals(border,geometry.contentBox.top-geometry.borderBox.top)
                assertArrayEquals("border=$border floor=$height style=$selected reverse=$order",expected,observed)
                compose.runOnIdle { actual.value=false }
            }
        }
    }
}
