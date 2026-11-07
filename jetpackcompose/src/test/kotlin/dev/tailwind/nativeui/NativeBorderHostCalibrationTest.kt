package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Rect as NativeRect
import android.os.Build
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import java.io.File
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Diagnostic only: no product oracle is changed by this public-native host comparison. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[31,37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeBorderHostCalibrationTest {
    @get:Rule val compose=createAndroidComposeRule<ComponentActivity>()
    private val foreground=mutableListOf<JSONObject>()
    private fun DrawScope.context():JSONObject {
        val canvas=drawContext.canvas.nativeCanvas
        val matrix=Matrix();canvas.getMatrix(matrix)
        val values=FloatArray(9);matrix.getValues(values)
        val clip=NativeRect();canvas.getClipBounds(clip)
        return JSONObject(mapOf("size" to listOf(size.width,size.height),
            "matrix" to values.toList(),"clip" to listOf(clip.left,clip.top,clip.right,clip.bottom),
            "hardware" to canvas.isHardwareAccelerated))
    }
    private fun DrawScope.nativeReference(box:Size) {
        val l=2f;val r=6f
        val center=Path().apply { moveTo(l/2,box.height);lineTo(box.width-r/2,box.height);lineTo(l/2,box.height) }
        val regions=listOf(
            Path().apply { moveTo(0f,0f);lineTo(box.width,0f);lineTo(box.width-r,box.height);lineTo(l,box.height);close() },
            Path().apply { moveTo(box.width,0f);lineTo(box.width,box.height);lineTo(box.width-r,box.height);close() },
            Path().apply { moveTo(0f,box.height);lineTo(0f,0f);lineTo(l,box.height);close() })
        clipPath(regions[0]) { drawRect(Color.Red,size=box) }
        clipPath(regions[1]) { drawPath(center,Color.Blue,style=Stroke(6f,cap=StrokeCap.Round,
            pathEffect=PathEffect.dashPathEffect(floatArrayOf(0f,12f)))) }
        clipPath(regions[2]) { drawPath(center,Color.Magenta,style=Stroke(2f,
            pathEffect=PathEffect.dashPathEffect(floatArrayOf(6f,6f)))) }
    }
    @Test fun nativeOuterAndEmptyContentPaintHostsExposeTheirOwnClipCoverage() {
        val mode=mutableStateOf(0)
        var outer:LayoutCoordinates?=null;var inner:LayoutCoordinates?=null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val native=Modifier.drawWithContent {
                    drawContent()
                    val parent=requireNotNull(outer);val child=requireNotNull(inner)
                    val shift=child.localPositionOf(parent,Offset.Zero)
                    val original=drawContext.size
                    drawContext.size=Size(parent.size.width.toFloat(),parent.size.height.toFloat())
                    try { translate(shift.x,shift.y) { nativeReference(drawContext.size) } }
                    finally { drawContext.size=original }
                }
                val paint=when(mode.value) {
                    0 -> Modifier
                    1 -> native
                    2 -> Modifier.padding(PaddingValues(start=2.dp,top=40.dp,end=6.dp,bottom=8.dp)).then(native)
                    else -> Modifier.borderT(Color.Red,Float.MAX_VALUE,TW.LineStyle.Solid)
                        .borderR(Color.Blue,6f,TW.LineStyle.Dotted).borderB(Color.Yellow,8f,TW.LineStyle.Double)
                        .borderL(Color.Magenta,2f,TW.LineStyle.Dashed)
                }
                Box(Modifier.size(40.dp).testTag("host").background(Color.Green)
                    .onGloballyPositioned { outer=it }.then(paint).onGloballyPositioned { inner=it }
                    .drawWithContent { foreground.add(context());drawContent() })
            }
        }
        fun capture():Pair<IntArray,List<JSONObject>> {
            val bounds=compose.onNodeWithTag("host").fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val view=compose.activity.window.decorView
                val bitmap=Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
                foreground.clear()
                try { view.draw(Canvas(bitmap));IntArray(1600).also {
                    bitmap.getPixels(it,0,40,bounds.left.toInt(),bounds.top.toInt(),40,40)
                } to foreground.toList() } finally { bitmap.recycle() }
            }
        }
        val plain=capture().first
        val captures=(1..3).map { value -> compose.runOnIdle { mode.value=value };capture() }
        fun differences(a:IntArray,b:IntArray):JSONObject {
            val changed=a.indices.filter { a[it]!=b[it] }
            return JSONObject(mapOf("count" to changed.size,"samples" to JSONArray(changed.take(20).map {
                JSONObject(mapOf("x" to it%40,"y" to it/40,"first" to (a[it].toLong() and 0xffffffffL),
                    "second" to (b[it].toLong() and 0xffffffffL)))
            })))
        }
        val report=JSONObject(mapOf("sdk" to Build.VERSION.SDK_INT,
            "nativeOuterVsNativeEmptyContent" to differences(captures[0].first,captures[1].first),
            "nativeOuterVsProduct" to differences(captures[0].first,captures[2].first),
            "nativeEmptyContentVsProduct" to differences(captures[1].first,captures[2].first),
            "nativeOuterForeground" to captures[0].second,"nativeEmptyContentForeground" to captures[1].second,
            "productForeground" to captures[2].second))
        File("/tmp/tw-native-border-host-calibration-${Build.VERSION.SDK_INT}.json").writeText(report.toString(2))
        println(report.toString())
        for((index,capture) in captures.withIndex()) {
            val (pixels,context)=capture
            assertFalse("Independent paint must actually render mode=${index+1}",pixels.contentEquals(plain))
            assertEquals(android.graphics.Color.RED,pixels[20*40+20])
            assertEquals("Original foreground executes once mode=${index+1}",1,context.size)
        }
    }
}
