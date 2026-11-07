package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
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
class OutlineDeclarationTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun latestOutlineReplacesAndClearsPaintAcrossNativeDrawing() {
        val phase = mutableStateOf(0)
        val reference = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                TWTheme(colors = mapOf("outline" to Color.Green)) {
                    Box(Modifier.size(64.dp, 48.dp).background(Color.White).testTag("outlineCanvas")) {
                        if (reference.value) {
                            Box(Modifier.size(64.dp, 48.dp).drawBehind {
                                val (color, gap, width) = when (phase.value) {
                                    1 -> Triple(Color.Green, 4f, 2f)
                                    2 -> Triple(Color.Transparent, 0f, 0f)
                                    else -> Triple(Color.Red, 0f, 4f)
                                }
                                val outside = gap + width
                                val outerWidth = 40f + 2 * outside
                                val left = 12f - outside
                                val top = 12f - outside
                                val bottom = 36f + gap
                                val sidesHeight = 24f + 2 * gap
                                if (width > 0f) {
                                    drawRect(color, Offset(left, top), Size(outerWidth, width))
                                    drawRect(color, Offset(left, bottom), Size(outerWidth, width))
                                    drawRect(color, Offset(left, 12f - gap), Size(width, sidesHeight))
                                    drawRect(color, Offset(52f + gap, 12f - gap), Size(width, sidesHeight))
                                }
                                drawRect(Color.Blue, Offset(14f, 14f), Size(3f, 3f))
                            })
                        } else {
                            val declarations = Modifier.outline(Color.Red, width = 4f)
                                .drawBehind { drawRect(Color.Blue, Offset(2f, 2f), Size(3f, 3f)) }
                                .variant(phase.value == 1) {
                                    outline(TW.ThemeColor("outline", Color.Magenta), width = 2f, offset = 4f)
                                }
                                .variant(phase.value == 2) { outline(Color.Red, width = 4f, style = TW.LineStyle.None) }
                            Box(Modifier.offset(12.dp, 12.dp).size(40.dp, 24.dp).then(declarations))
                        }
                    }
                }
            }
        }
        for (index in listOf(0, 1, 2, 0)) {
            compose.runOnIdle { phase.value = index; reference.value = true }
            val expected = pixels()
            assertEquals(android.graphics.Color.BLUE, expected[15 * 64 + 15])
            assertEquals(if (index == 1) android.graphics.Color.GREEN else android.graphics.Color.WHITE,
                expected[24 * 64 + 7])
            assertEquals(if (index == 0) android.graphics.Color.RED else android.graphics.Color.WHITE,
                expected[24 * 64 + 10])
            compose.runOnIdle { reference.value = false }
            assertArrayEquals("phase=$index", expected, pixels())
        }
    }

    private fun pixels(): IntArray {
        val bounds = compose.onNodeWithTag("outlineCanvas").fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                IntArray(64 * 48).also { bitmap.getPixels(it, 0, 64, bounds.left.toInt(), bounds.top.toInt(), 64, 48) }
            } finally { bitmap.recycle() }
        }
    }
}
