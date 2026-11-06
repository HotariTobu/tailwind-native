package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Build
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import java.io.File
import kotlin.math.roundToInt
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Public native Stroke/PathEffect and Paint.getFillPath only; no utility declarations. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[31,37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeBorderStrokeCalibrationTest {
    @get:Rule val compose=createAndroidComposeRule<ComponentActivity>()
    private fun pixels(tag:String,width:Int=48,height:Int=24):IntArray {
        val b=compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view=compose.activity.window.decorView
            val bitmap=Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
            try { view.draw(Canvas(bitmap)); IntArray(width*height).also {
                bitmap.getPixels(it,0,width,b.left.roundToInt(),b.top.roundToInt(),width,height)
            } } finally { bitmap.recycle() }
        }
    }
    @Test fun nativeDashStrokeAndMaterializedPathAreCalibratedAtDifferentNativePositions() {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    for(materialized in listOf(false,true)) repeat(3) { position ->
                        Box(Modifier.size(48.dp,24.dp).background(Color.White).drawWithCache {
                            val path=Path().apply { addRect(Rect(0f,3f,48f,22.5f)) }
                            val effect=PathEffect.dashPathEffect(floatArrayOf(0f,12f))
                            val ring=Path().apply {
                                fillType=PathFillType.EvenOdd
                                addRect(Rect(0f,0f,48f,24f)); addRect(Rect(0f,6f,48f,21f))
                            }
                            val top=Path().apply { addRect(Rect(0f,0f,48f,6f)) }
                            val bottom=Path().apply { addRect(Rect(0f,21f,48f,24f)) }
                            val fill=android.graphics.Path()
                            val paint=android.graphics.Paint().apply {
                                style=android.graphics.Paint.Style.STROKE; strokeWidth=6f
                                strokeCap=android.graphics.Paint.Cap.ROUND
                                pathEffect=android.graphics.DashPathEffect(floatArrayOf(0f,12f),0f)
                            }
                            paint.getFillPath(path.asAndroidPath(),fill)
                            onDrawWithContent {
                                drawContent()
                                if(materialized) drawPath(fill.asComposePath(),Color.Red)
                                else {
                                    clipPath(top) { clipPath(ring) { drawPath(path,Color.Red,style=Stroke(6f,cap=StrokeCap.Round,pathEffect=effect)) } }
                                    clipPath(bottom) { clipPath(ring) { drawPath(path,Color.Blue,style=Stroke(3f,cap=StrokeCap.Round,
                                        pathEffect=PathEffect.dashPathEffect(floatArrayOf(0f,6f)))) } }
                                }
                            }
                        }.testTag("native-$materialized-$position"))
                    }
                }
            }
        }
        val samples=listOf(false,true).associateWith { kind -> (0..2).map { pixels("native-$kind-$it") } }
        val report=JSONObject()
        for(kind in listOf(false,true)) {
            val first=samples.getValue(kind)[0]
            assertTrue("native positive must contain red",first.any { it==android.graphics.Color.RED })
            val comparisons=JSONArray()
            for(position in 1..2) {
                val next=samples.getValue(kind)[position]
                val differences=JSONArray()
                for(i in first.indices) if(first[i]!=next[i]) differences.put(JSONObject().put("index",i)
                    .put("first",first[i].toUInt().toString(16)).put("next",next[i].toUInt().toString(16)))
                comparisons.put(JSONObject().put("position",position).put("differences",differences))
            }
            report.put(if(kind)"materialized" else "stroke",comparisons)
        }
        File("/tmp/tw-native-border-path-masked-stroke-${Build.VERSION.SDK_INT}.json").writeText(report.toString())
    }
    @Test fun nativeClosedDashCornerCoverageIsNotAssumedToBeFullyOpaque() {
        val styles=listOf("Solid","Double","Dashed","Dotted")
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    for(style in styles) Box(Modifier.size(40.dp).background(Color.White).drawWithCache {
                        fun contour(f:Float)=Path().apply { addRect(Rect(6*f,6*f,40f,40f)) }
                        fun band(a:Float,b:Float)=Path().apply {
                            fillType=PathFillType.EvenOdd;addPath(contour(a));addPath(contour(b))
                        }
                        val ring=band(0f,1f)
                        val double=Path().apply { fillType=PathFillType.EvenOdd
                            addPath(band(0f,1f/3));addPath(band(2f/3,1f)) }
                        val center=contour(.5f)
                        onDrawWithContent {
                            drawContent()
                            if(style=="Solid" || style=="Double") drawPath(if(style=="Double")double else ring,Color.Red.copy(alpha=.5f))
                            else clipPath(ring) {
                                val dotted=style=="Dotted"
                                drawPath(center,Color.Red.copy(alpha=.5f),style=Stroke(6f,
                                    cap=if(dotted)StrokeCap.Round else StrokeCap.Butt,
                                    pathEffect=PathEffect.dashPathEffect(if(dotted)floatArrayOf(0f,12f) else floatArrayOf(18f,18f))))
                            }
                        }
                    }.testTag("native-corner-$style"))
                }
            }
        }
        val report=JSONObject()
        for(style in styles) {
            val image=pixels("native-corner-$style",40,40)
            assertTrue("native positive $style",image.any { android.graphics.Color.green(it)<255 })
            assertTrue("one native paint cannot exceed half opacity $style",image.all { android.graphics.Color.green(it)>=127 })
            report.put(style,JSONObject().put("corner",image[41].toUInt().toString(16))
                .put("minGreen",image.minOf { android.graphics.Color.green(it) }))
        }
        File("/tmp/tw-native-border-corner-coverage-${Build.VERSION.SDK_INT}.json").writeText(report.toString())
    }

}
