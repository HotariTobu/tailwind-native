package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Build
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Canvas as ComposeCanvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import java.io.File
import kotlin.math.abs
import kotlin.math.roundToInt
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Calibration of two unmodified public native paint routes, with no utility code. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeRadiusPaintCalibrationTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private fun path(outline: Outline) = Path().apply {
        when (outline) {
            is Outline.Rectangle -> addRect(outline.rect)
            is Outline.Rounded -> addRoundRect(outline.roundRect)
            is Outline.Generic -> addPath(outline.path)
        }
    }
    private fun pixels(): IntArray {
        val bounds = compose.onNodeWithTag("calibration").fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                IntArray(80 * 80).also { bitmap.getPixels(it, 0, 80, bounds.left.roundToInt(), bounds.top.roundToInt(), 80, 80) }
            } finally { bitmap.recycle() }
        }
    }
    private fun transparentPixels(color: Color, clipped: Boolean): IntArray {
        val bitmap = Bitmap.createBitmap(40, 40, Bitmap.Config.ARGB_8888)
        return try {
            CanvasDrawScope().draw(Density(1f), LayoutDirection.Ltr, ComposeCanvas(bitmap.asImageBitmap()), Size(40f, 40f)) {
                val outline = CircleShape.createOutline(size, layoutDirection, this)
                if (clipped) clipPath(path(outline)) { drawRect(color) } else drawOutline(outline, color)
            }
            IntArray(40 * 40).also { bitmap.getPixels(it, 0, 40, 0, 0, 40, 40) }
        } finally { bitmap.recycle() }
    }
    private fun differences(first: IntArray, second: IntArray, width: Int, offset: Int): JSONObject {
        var count = 0; var interior = 0; var exterior = 0; var maxChannel = 0; var alphaPixels = 0; var maxAlpha = 0
        val samples = JSONArray()
        for (i in first.indices) if (first[i] != second[i]) {
            count++
            val x = i % width - offset; val y = i / width - offset
            fun nearest(low: Int) = when { 20 < low -> (low - 20).toDouble(); 20 > low + 1 -> (20 - low - 1).toDouble(); else -> 0.0 }
            fun farthest(low: Int) = maxOf(abs(low - 20), abs(low + 1 - 20)).toDouble()
            val minimum = nearest(x).let { it * it } + nearest(y).let { it * it }
            val maximum = farthest(x).let { it * it } + farthest(y).let { it * it }
            if (maximum < 400.0) interior++ else if (minimum > 400.0) exterior++
            val deltas = listOf(24, 16, 8, 0).map { shift -> abs((first[i] ushr shift and 255) - (second[i] ushr shift and 255)) }
            maxChannel = maxOf(maxChannel, deltas.max())
            if (deltas[0] != 0) alphaPixels++
            maxAlpha = maxOf(maxAlpha, deltas[0])
            if (samples.length() < 12) samples.put(JSONObject(mapOf("x" to x, "y" to y, "fill" to (first[i].toLong() and 0xffffffffL), "clip" to (second[i].toLong() and 0xffffffffL))))
        }
        // Normative interiors/exteriors must match exactly; curve-edge data is retained, not corrected.
        assertEquals("Native shape interiors", 0, interior)
        assertEquals("Native shape exteriors and child/layer order", 0, exterior)
        return JSONObject(mapOf("strictArrayMatch" to (count == 0), "differentPixels" to count,
            "interiorDifferences" to interior, "exteriorDifferences" to exterior,
            "maxChannelDelta" to maxChannel, "alphaPixels" to alphaPixels, "maxAlphaDelta" to maxAlpha,
            "samples" to samples))
    }
    @Test fun nativeFillAndNativePathClipExposeTheirOwnEdgeQuantization() {
        val clipped = mutableStateOf(false)
        val ink = mutableStateOf(Color.Green)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val color = ink.value
                val paint = if (clipped.value) Modifier.drawWithCache {
                    val outline = CircleShape.createOutline(size, layoutDirection, this)
                    val nativePath = path(outline)
                    onDrawBehind { clipPath(nativePath) { drawRect(color) } }
                } else Modifier.background(color, CircleShape)
                Box(Modifier.size(80.dp).background(Color.White).testTag("calibration")) {
                    Box(Modifier.offset(20.dp, 20.dp).size(40.dp).then(paint)) {
                        Box(Modifier.offset((-5).dp, (-5).dp).size(10.dp).background(Color.Red))
                        Box(Modifier.offset(16.dp, 16.dp).size(8.dp).background(Color.Blue))
                    }
                }
            }
        }
        val report = JSONArray()
        for (alpha in listOf(1f, .5f)) {
            compose.runOnIdle { ink.value = Color.Green.copy(alpha = alpha); clipped.value = false }
            val fill = pixels()
            compose.runOnIdle { clipped.value = true }
            val clip = pixels()
            assertEquals(android.graphics.Color.RED, fill[17 * 80 + 17])
            assertEquals(android.graphics.Color.BLUE, fill[40 * 80 + 40])
            assertEquals(fill[30 * 80 + 40], clip[30 * 80 + 40])
            val ui = differences(fill, clip, 80, 20)
            val transparent = differences(transparentPixels(Color.Green.copy(alpha = alpha), false), transparentPixels(Color.Green.copy(alpha = alpha), true), 40, 0)
            report.put(JSONObject(mapOf("alpha" to alpha, "nativeUi" to ui, "nativeTransparentBitmap" to transparent)))
        }
        val output = JSONObject(mapOf("sdk" to Build.VERSION.SDK_INT, "shape" to "public CircleShape 40x40, same native outline/path", "cases" to report))
        File("/tmp/tw-native-radius-paint-calibration-${Build.VERSION.SDK_INT}.json").writeText(output.toString(2))
        println(output.toString())
    }
}
