package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.AlignmentLine
import androidx.compose.ui.layout.HorizontalAlignmentLine
import androidx.compose.ui.layout.VerticalAlignmentLine
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.roundToInt
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

private val PaintOriginX = VerticalAlignmentLine(::minOf)
private val PaintOriginY = HorizontalAlignmentLine(::minOf)

private fun Modifier.recordPaintOrigin(origin: AtomicReference<IntOffset?>): Modifier = layout { measurable, constraints ->
    val child = measurable.measure(constraints)
    val x = child[PaintOriginX]
    val y = child[PaintOriginY]
    check(x != AlignmentLine.Unspecified && y != AlignmentLine.Unspecified)
    origin.set(IntOffset(x, y))
    layout(child.width, child.height) { child.place(0, 0) }
}

private fun Modifier.markPaintOrigin(): Modifier = layout { measurable, constraints ->
    val child = measurable.measure(constraints)
    layout(child.width, child.height, mapOf(PaintOriginX to 0, PaintOriginY to 0)) { child.place(0, 0) }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeDrawOrderCoordinatesTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun identityLayerBetweenBorderSidesPreservesTheSharedCorner() {
        val split = mutableStateOf(false)
        val uniform = mutableStateOf(false)
        val style = mutableStateOf(TW.LineStyle.Solid)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(80.dp, 64.dp).background(Color.White).testTag("native-draw-order")) {
                    val boundary = if (split.value) Modifier.graphicsLayer { } else Modifier
                    val red = Color.Red.copy(alpha = .5f)
                    val left = if (uniform.value) red else Color.Blue.copy(alpha = .5f)
                    val otherSides = if (uniform.value) Modifier.borderR(red, 6f, style.value).borderB(red, 6f, style.value)
                        else Modifier
                    Box(Modifier.size(40.dp).roundedTL(10)
                        .borderT(red, 6f, style.value)
                        .then(boundary)
                        .borderL(left, 6f, style.value).then(otherSides))
                }
            }
        }
        for (isUniform in listOf(false, true)) {
            for (line in listOf(TW.LineStyle.Solid, TW.LineStyle.Dashed, TW.LineStyle.Dotted, TW.LineStyle.Double)) {
                compose.runOnIdle { uniform.value = isUniform; style.value = line; split.value = false }
                val reference = pixels()
                assertTrue(reference.any { android.graphics.Color.red(it) == 255 && android.graphics.Color.blue(it) in 1..254 })
                if (!isUniform) {
                    assertTrue(reference.any { android.graphics.Color.blue(it) == 255 && android.graphics.Color.red(it) in 1..254 })
                }
                compose.runOnIdle { split.value = true }
                assertArrayEquals("Shared contour for $line border, uniform=$isUniform", reference, pixels())
            }
        }
    }

    private fun pixels(): IntArray {
        val bounds = compose.onNodeWithTag("native-draw-order").fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                IntArray(80 * 64).also {
                    bitmap.getPixels(it, 0, 80, bounds.left.roundToInt(), bounds.top.roundToInt(), 80, 64)
                }
            } finally {
                bitmap.recycle()
            }
        }
    }

    @Test fun authoredPaintCanRecoverNativeLayoutOffsetWithoutUndoingNativeLayer() {
        val probe = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val translation = mutableStateOf(11f)
        val scale = mutableStateOf(0.5f)
        val measuredOrigin = AtomicReference<IntOffset?>(null)
        compose.setContent {
            CompositionLocalProvider(
                LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr,
            ) {
                Box(Modifier.size(80.dp, 64.dp).background(Color.White).testTag("native-draw-order")) {
                    val native = Modifier.padding(start = 7.dp, top = 3.dp, end = 2.dp, bottom = 6.dp)
                        .graphicsLayer {
                            translationX = translation.value
                            translationY = 5f
                            scaleX = scale.value
                            transformOrigin = TransformOrigin(0f, 0f)
                            alpha = 0.5f
                            compositingStrategy = CompositingStrategy.ModulateAlpha
                        }
                    val size = Modifier.size(40.dp, 30.dp)
                    val drawing = if (probe.value) {
                        size.recordPaintOrigin(measuredOrigin).then(native).markPaintOrigin().drawBehind {
                            val origin = checkNotNull(measuredOrigin.get())
                            drawRect(Color.Red, Offset(-origin.x.toFloat(), -origin.y.toFloat()), Size(40f, 30f))
                        }
                    } else {
                        val left = if (rtl.value) 2f else 7f
                        size.then(native).drawBehind {
                            drawRect(Color.Red, Offset(-left, -3f), Size(40f, 30f))
                        }
                    }
                    Box(drawing)
                }
            }
        }
        for ((rightToLeft, offset, factor) in listOf(Triple(false, 11f, .5f), Triple(true, 17f, .75f), Triple(false, 19f, 1f))) {
            compose.runOnIdle {
                probe.value = false
                rtl.value = rightToLeft
                translation.value = offset
                scale.value = factor
            }
            val reference = pixels()
            assertTrue(reference.any {
                android.graphics.Color.red(it) == 255 && android.graphics.Color.green(it) in 1..254
            })
            assertTrue(reference.any { it == android.graphics.Color.WHITE })
            compose.runOnIdle { probe.value = true }
            val actual = pixels()
            assertEquals(IntOffset(if (rightToLeft) 2 else 7, 3), measuredOrigin.get())
            assertArrayEquals("RTL=$rightToLeft translation=$offset scale=$factor", reference, actual)
        }
    }

    private enum class PaintCase { Replacement, ColorAndImage, AdjacentBorder, ClippedBorder }

    @Test fun latestBackgroundKeepsItsNativeLayer() = comparePaintInterval(PaintCase.Replacement)

    @Test fun independentColorAndImageWritersKeepTheirNativeLayers() = comparePaintInterval(PaintCase.ColorAndImage)

    @Test fun adjacentOwnedPaintKeepsCanonicalOrder() = comparePaintInterval(PaintCase.AdjacentBorder)

    @Test fun nativeLayerClipAppliesToTheLaterOwnedBorder() = comparePaintInterval(PaintCase.ClippedBorder)

    private fun comparePaintInterval(case: PaintCase) {
        val utility = mutableStateOf(false)
        val nativeAlpha = Modifier.graphicsLayer {
            alpha = 0.5f
            clip = case == PaintCase.ClippedBorder
            compositingStrategy = CompositingStrategy.ModulateAlpha
        }
        val blueImage = if (case == PaintCase.ColorAndImage) {
            Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888).apply {
                setPixel(0, 0, android.graphics.Color.BLUE)
            }.asImageBitmap()
        } else null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(80.dp, 64.dp).background(Color.White).testTag("native-draw-order")) {
                    val size = Modifier.size(40.dp)
                    val paint = when (case) {
                        PaintCase.Replacement -> if (utility.value) {
                            size.bg(Color.Red).then(nativeAlpha).bg(Color.Blue)
                        } else {
                            size.then(nativeAlpha).background(Color.Blue)
                        }
                        PaintCase.ColorAndImage -> if (utility.value) {
                            size.bg(Color.Red).then(nativeAlpha).bgImage(checkNotNull(blueImage),
                                size = TW.BackgroundSize.Fraction(1f, 1f), repeat = TW.BackgroundRepeat.NoRepeat,
                                filterQuality = FilterQuality.None)
                        } else {
                            size.background(Color.Red).then(nativeAlpha).background(Color.Blue)
                        }
                        PaintCase.AdjacentBorder -> if (utility.value) {
                            size.borderT(Color.Blue, width = 4f).then(Modifier.bg(Color.Red))
                        } else {
                            size.background(Color.Red).drawBehind { drawRect(Color.Blue, size = Size(40f, 4f)) }
                        }
                        PaintCase.ClippedBorder -> if (utility.value) {
                            size.bg(Color.Red).then(nativeAlpha).borderT(Color.Blue, width = 4f)
                        } else {
                            size.background(Color.Red).padding(top = 4.dp).then(nativeAlpha).drawBehind {
                                drawRect(Color.Blue, Offset(0f, -4f), Size(40f, 4f))
                            }
                        }
                    }
                    Box(paint)
                }
            }
        }
        val reference = pixels()
        val top = reference[2 * 80 + 20]
        val middle = reference[20 * 80 + 20]
        println("NATIVE_DRAW_ORDER_REFERENCE $case top=${top.toUInt().toString(16)} middle=${middle.toUInt().toString(16)}")
        when (case) {
            PaintCase.Replacement -> {
                assertEquals(255, android.graphics.Color.blue(middle))
                assertTrue(android.graphics.Color.red(middle) in 1..254)
            }
            PaintCase.ColorAndImage -> {
                assertTrue(android.graphics.Color.red(middle) in 1..254)
                assertTrue(android.graphics.Color.blue(middle) in 1..254)
                assertEquals(0, android.graphics.Color.green(middle))
            }
            PaintCase.AdjacentBorder -> {
                assertEquals(android.graphics.Color.RED, middle)
                assertEquals(android.graphics.Color.BLUE, top)
            }
            PaintCase.ClippedBorder -> {
                assertEquals(android.graphics.Color.RED, middle)
                assertEquals(android.graphics.Color.RED, top)
            }
        }
        assertEquals(android.graphics.Color.WHITE, reference[50 * 80 + 50])
        compose.runOnIdle { utility.value = true }
        assertArrayEquals("native paint interval $case", reference, pixels())
    }
}
