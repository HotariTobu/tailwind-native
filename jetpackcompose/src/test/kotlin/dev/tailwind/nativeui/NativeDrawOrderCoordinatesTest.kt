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
import androidx.compose.ui.graphics.TransformOrigin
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
}
