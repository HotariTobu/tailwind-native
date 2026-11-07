package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import android.os.Build
import java.io.File
import org.json.JSONObject
import org.json.JSONArray
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** W3C CSS Backgrounds3 §4.3: radius shapes decoration, not default child overflow. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class RadiusPaintScopeTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private fun pixels(): IntArray {
        val bounds = compose.onNodeWithTag("scope").fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                IntArray(80 * 80).also { bitmap.getPixels(it, 0, 80, bounds.left.roundToInt(), bounds.top.roundToInt(), 80, 80) }
            } finally { bitmap.recycle() }
        }
    }
    private fun compare(kind: Int) {
        val actual = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val radius = if (kind == 4) Modifier.rounded(TW.Radius.Full).rounded(TW.Radius.None)
                    else Modifier.rounded(TW.Radius.Full)
                val utility = when (kind) {
                    1 -> radius.overflowHidden().bg(Color.Green)
                    2 -> Modifier.clip(RectangleShape).then(radius).bg(Color.Green)
                    3 -> Modifier.clip(RoundedCornerShape(4.dp)).then(radius).bg(Color.Green)
                    else -> radius.bg(Color.Green)
                }
                val native = when (kind) {
                    1 -> Modifier.background(Color.Green, CircleShape).clip(CircleShape)
                    2 -> Modifier.clip(RectangleShape).background(Color.Green, CircleShape)
                    3 -> Modifier.clip(RoundedCornerShape(4.dp)).background(Color.Green, CircleShape)
                    4 -> Modifier.background(Color.Green)
                    else -> Modifier.background(Color.Green, CircleShape)
                }
                Box(Modifier.size(80.dp).background(Color.White).testTag("scope")) {
                    Box(Modifier.offset(20.dp, 20.dp).size(40.dp).then(if (actual.value) utility else native)) {
                        // An owned child background must keep its own square corners.
                        Box(Modifier.offset((-5).dp, (-5).dp).size(20.dp).then(if (actual.value) Modifier.bg(Color.Red) else Modifier.background(Color.Red)))
                    }
                }
            }
        }
        val reference = pixels()
        assertEquals(if (kind == 0 || kind == 4) android.graphics.Color.RED else android.graphics.Color.WHITE, reference[25 * 80 + 17])
        assertEquals(if (kind == 1) android.graphics.Color.WHITE else android.graphics.Color.RED, reference[24 * 80 + 24])
        assertEquals(if (kind == 4) android.graphics.Color.GREEN else android.graphics.Color.WHITE, reference[21 * 80 + 59])
        compose.runOnIdle { actual.value = true }
        assertArrayEquals("Native decoration/overflow reference kind=$kind", reference, pixels())
    }
    @Test fun visibleOverflowKeepsChildPaintOutsideTheRoundedDecoration() = compare(0)
    @Test fun explicitHiddenOverflowUsesTheNativeCurvedClip() = compare(1)
    @Test fun callerNativeRectangleClipDoesNotBecomeARadiusClip() = compare(2)
    @Test fun callerNativeSmallRadiusClipKeepsItsOwnCurve() = compare(3)
    @Test fun noneResetRestoresSquareDecorationWithoutClippingVisibleChildren() = compare(4)
    private fun compareOwnedPainter(kind: Int) {
        val actual = mutableStateOf(false)
        val pathReference = mutableStateOf(false)
        val plainColor = mutableStateOf(false)
        val image = Bitmap.createBitmap(40, 40, Bitmap.Config.ARGB_8888).apply { eraseColor(android.graphics.Color.GREEN) }.asImageBitmap()
        val stops = listOf(0f to Color.Green, 1f to Color.Green)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val paint = when (kind) {
                    0 -> Modifier.bgLinear(stops, interpolation = TW.GradientInterpolation.Srgb)
                    1 -> Modifier.bgRadial(stops, interpolation = TW.GradientInterpolation.Srgb)
                    2 -> Modifier.bgConic(stops, interpolation = TW.GradientInterpolation.Srgb)
                    3 -> Modifier.bgImage(image)
                    else -> if (plainColor.value) Modifier.bg(Color.Green) else Modifier.bg(Color.Green, clip = BackgroundBox.Border)
                }
                Box(Modifier.size(80.dp).background(Color.White).testTag("scope")) {
                    Box(Modifier.offset(20.dp, 20.dp).size(40.dp).then(
                        if (actual.value) Modifier.rounded(TW.Radius.Full).then(paint)
                        else if (pathReference.value) Modifier.drawWithCache {
                            val nativeOutline = CircleShape.createOutline(size, layoutDirection, this)
                            val nativePath = Path().apply {
                                when (nativeOutline) {
                                    is Outline.Rectangle -> addRect(nativeOutline.rect)
                                    is Outline.Rounded -> addRoundRect(nativeOutline.roundRect)
                                    is Outline.Generic -> addPath(nativeOutline.path)
                                }
                            }
                            onDrawBehind { clipPath(nativePath) { drawRect(Color.Green) } }
                        } else Modifier.background(Color.Green, CircleShape)))
                }
            }
        }
        val fillReference = pixels()
        assertEquals(android.graphics.Color.WHITE, fillReference[20 * 80 + 20])
        assertEquals(android.graphics.Color.GREEN, fillReference[40 * 80 + 40])
        compose.runOnIdle { pathReference.value = true }
        val pathMaskReference = pixels()
        assertEquals(android.graphics.Color.WHITE, pathMaskReference[20 * 80 + 20])
        assertEquals(android.graphics.Color.GREEN, pathMaskReference[40 * 80 + 40])
        compose.runOnIdle { actual.value = true }
        val product = pixels()
        fun differences(reference: IntArray): JSONArray = JSONArray().apply {
            for (i in reference.indices) if (reference[i] != product[i]) put(JSONObject(mapOf(
                "x" to (i % 80 - 20), "y" to (i / 80 - 20),
                "reference" to (reference[i].toLong() and 0xffffffffL), "product" to (product[i].toLong() and 0xffffffffL))))
        }
        val report = JSONObject(mapOf("sdk" to Build.VERSION.SDK_INT, "painter" to kind,
            "directNativeFillDifferences" to differences(fillReference), "nativePathMaskDifferences" to differences(pathMaskReference)))
        File("/tmp/tw-radius-owned-painter-${Build.VERSION.SDK_INT}-$kind.json").writeText(report.toString(2))
        if (kind == 4) {
            // Same full-border contour and color need no image/gradient mask. Both APIs
            // retain the independent native fill, not its distinct clip-mask quantization.
            assertArrayEquals("Explicit full-border color matches independent native fill", fillReference, product)
            compose.runOnIdle { plainColor.value = true }
            assertArrayEquals("Plain and explicit color APIs paint the same contour", product, pixels())
        } else assertArrayEquals("Owned painter kind=$kind equals the independent native path-mask primitive", pathMaskReference, product)
    }
    @Test fun linearPaintUsesItsOwnRadiusCurve() = compareOwnedPainter(0)
    @Test fun radialPaintUsesItsOwnRadiusCurve() = compareOwnedPainter(1)
    @Test fun conicPaintUsesItsOwnRadiusCurve() = compareOwnedPainter(2)
    @Test fun imagePaintUsesItsOwnRadiusCurve() = compareOwnedPainter(3)
    @Test fun explicitBackgroundBoxPaintUsesItsOwnRadiusCurve() = compareOwnedPainter(4)

}
