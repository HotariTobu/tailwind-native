package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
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

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class RingDeclarationTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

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

    private fun pixels(tag: String): IntArray {
        val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                IntArray(72 * 56).also { bitmap.getPixels(it, 0, 72, bounds.left.toInt(), bounds.top.toInt(), 72, 56) }
            } finally { bitmap.recycle() }
        }
    }
}
