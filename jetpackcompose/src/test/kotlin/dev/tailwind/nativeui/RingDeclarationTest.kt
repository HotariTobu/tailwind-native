package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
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
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class RingDeclarationTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun defaultRingContoursFollowFinalLogicalCornersAndThePaddingEdge() {
        val direction = mutableIntStateOf(0)
        val bordered = mutableIntStateOf(0)
        val radiusFirst = mutableIntStateOf(0)
        val squareOverride = mutableIntStateOf(0)
        compose.setContent {
            val layoutDirection = if (direction.intValue == 0) LayoutDirection.Ltr else LayoutDirection.Rtl
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides layoutDirection) {
                val corner = Modifier.roundedSS(24).roundedBR(9)
                val rings = if (squareOverride.intValue == 0) {
                    Modifier.ring(Color.Red, width = 6f).ring(Color.Blue, width = 6f, inset = true)
                } else {
                    Modifier.ring(Color.Red, width = 6f, radius = TW.Radius.None)
                        .ring(Color.Blue, width = 6f, inset = true, radius = TW.Radius.None)
                }
                val decoration = if (radiusFirst.intValue == 0) rings.then(corner) else corner.then(rings)
                Box(Modifier.size(104.dp, 88.dp).background(Color.White).testTag("ringContour"),
                    contentAlignment = AbsoluteAlignment.TopLeft) {
                    Box(Modifier.absoluteOffset(16.dp, 16.dp).size(72.dp, 56.dp).then(decoration)
                        .variant(bordered.intValue == 1) {
                            borderT(Color.Black, 3f).borderR(Color.Black, 8f)
                                .borderB(Color.Black, 7f).borderL(Color.Black, 5f)
                        }.variant(bordered.intValue == 2) {
                            borderT(Color.Black, 28f).borderB(Color.Black, 28f)
                        }.bg(Color.Green))
                }
            }
        }
        fun expect(vararg samples: Triple<Int, Int, Int>) {
            val bitmap = pixels("ringContour", 104, 88)
            for ((x, y, color) in samples) {
                assertEquals("relative ($x,$y)", color, bitmap[(y + 16) * 104 + x + 16])
            }
        }
        val white = android.graphics.Color.WHITE
        val red = android.graphics.Color.RED
        val green = android.graphics.Color.GREEN
        val blue = android.graphics.Color.BLUE
        val black = android.graphics.Color.BLACK
        // Interior samples from the independent Chromium box-shadow fixture.
        for (first in listOf(0, 1)) {
            compose.runOnIdle { direction.intValue = 0; bordered.intValue = 0; radiusFirst.intValue = first }
            expect(Triple(-3, -3, white), Triple(-4, 20, red), Triple(10, 10, blue), Triple(8, 17, green))
            compose.runOnIdle { direction.intValue = 1 }
            expect(Triple(-3, -3, red), Triple(-4, 20, red), Triple(10, 10, green), Triple(68, 5, red))
            compose.runOnIdle { direction.intValue = 0; bordered.intValue = 1 }
            expect(Triple(30, 1, black), Triple(30, 4, blue), Triple(30, 7, blue), Triple(30, 10, green),
                Triple(1, 32, black), Triple(5, 32, blue), Triple(8, 32, blue), Triple(12, 32, green))
        }
        compose.runOnIdle { bordered.intValue = 0; squareOverride.intValue = 1 }
        expect(Triple(-3, -3, red), Triple(30, 1, blue), Triple(30, 10, green))
        compose.runOnIdle { bordered.intValue = 2; squareOverride.intValue = 0 }
        expect(Triple(-4, 20, red), Triple(30, 1, black), Triple(30, 27, black), Triple(30, 28, black))
    }

    @Test fun outerAndInsetRingsReplaceAndClearIndependently() {
        val phase = mutableIntStateOf(0)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                TWTheme(colors = mapOf("ring" to Color.Green)) {
                    Row {
                        Box(Modifier.size(72.dp, 56.dp).background(Color.White).testTag("ringReference")
                            .drawBehind {
                                drawBand(Color.Blue, 9f, 9f, 54f, 38f, 1f)
                                when (phase.intValue) {
                                    1 -> drawBand(Color.Green, 14f, 14f, 44f, 28f, 2f)
                                    2 -> Unit
                                    else -> drawBand(Color.Red, 12f, 12f, 48f, 32f, 4f)
                                }
                                when (phase.intValue) {
                                    3 -> drawBand(Color.Magenta, 16f, 16f, 40f, 24f, 2f)
                                    4 -> Unit
                                    else -> drawBand(Color.Yellow, 16f, 16f, 40f, 24f, 4f)
                                }
                                drawRect(Color.Cyan, Offset(26f, 26f), Size(3f, 3f))
                            })
                        Box(Modifier.size(72.dp, 56.dp).background(Color.White).testTag("ringCandidate")) {
                            val declarations = Modifier.ring(Color.Red, width = 4f)
                                .outline(Color.Blue, width = 1f, offset = 6f)
                                .ring(Color.Yellow, width = 4f, inset = true)
                                .drawBehind { drawRect(Color.Cyan, Offset(10f, 10f), Size(3f, 3f)) }
                                .variant(phase.intValue == 1) {
                                    ring(TW.ThemeColor("ring", Color.Black), width = 2f)
                                }
                                .variant(phase.intValue == 2) { ring(Color.Red, width = 0f) }
                                .variant(phase.intValue == 3) { ring(Color.Magenta, width = 2f, inset = true) }
                                .variant(phase.intValue == 4) { ring(Color.Yellow, width = 0f, inset = true) }
                            Box(Modifier.offset(16.dp, 16.dp).size(40.dp, 24.dp).then(declarations))
                        }
                    }
                }
            }
        }
        for (index in listOf(0, 1, 2, 3, 4, 0)) {
            compose.runOnIdle { phase.intValue = index }
            val reference = pixels("ringReference")
            assertEquals(android.graphics.Color.BLUE, reference[28 * 72 + 9])
            assertEquals(android.graphics.Color.CYAN, reference[27 * 72 + 27])
            assertEquals(if (index == 1) android.graphics.Color.GREEN else if (index == 2)
                android.graphics.Color.WHITE else android.graphics.Color.RED, reference[28 * 72 + 15])
            assertEquals(if (index == 3) android.graphics.Color.MAGENTA else if (index == 4)
                android.graphics.Color.WHITE else android.graphics.Color.YELLOW, reference[28 * 72 + 17])
            assertArrayEquals("phase=$index", reference, pixels("ringCandidate"))
        }
    }

    private fun DrawScope.drawBand(color: Color, x: Float, y: Float, width: Float, height: Float, stroke: Float) {
        drawRect(color, Offset(x, y), Size(width, stroke))
        drawRect(color, Offset(x, y + height - stroke), Size(width, stroke))
        drawRect(color, Offset(x, y + stroke), Size(stroke, height - 2 * stroke))
        drawRect(color, Offset(x + width - stroke, y + stroke), Size(stroke, height - 2 * stroke))
    }

    private fun pixels(tag: String, width: Int = 72, height: Int = 56): IntArray {
        val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                IntArray(width * height).also {
                    bitmap.getPixels(it, 0, width, bounds.left.toInt(), bounds.top.toInt(), width, height)
                }
            } finally { bitmap.recycle() }
        }
    }
}
