package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.roundToInt

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TransformCameraPlaneTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun cameraPlaneClippingMatchesIndependentBrowserPixels() {
        val mode = mutableStateOf("front")
        compose.setContent {
            val origin = TransformOrigin(0f, 0f)
            val transform = when (mode.value) {
                "front" -> Modifier.translateZ(50, perspective = 300, origin = origin)
                "behind" -> Modifier.translateZ(100, perspective = 300, origin = origin)
                else -> Modifier.translateZ(2.5, origin = origin).rotateY(-60, perspective = 40, origin = origin)
            }
            Box(Modifier.size(320.dp, 240.dp).bg(Color.White).clipToBounds().testTag("camera-scene"), contentAlignment = AbsoluteAlignment.TopLeft) {
                Box(Modifier.absoluteOffset(80.dp, 80.dp).size(80.dp, 60.dp).then(transform).bg(Color.Red))
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        for (name in listOf("front", "behind", "straddle")) {
            compose.runOnIdle { mode.value = name }
            val oracle = javaClass.classLoader!!.getResourceAsStream("transform-chain/near-$name.png").use { BitmapFactory.decodeStream(it) }!!
            val bounds = compose.onNodeWithTag("camera-scene").fetchSemanticsNode().boundsInWindow
            var compared = 0; var red = 0; var mismatches = 0
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    for (y in 2 until 238) for (x in 2 until 318) {
                        val expected = oracle.getPixel(x, y)
                        if (expected != android.graphics.Color.RED && expected != android.graphics.Color.WHITE) continue
                        if (!(-2..2).all { dy -> (-2..2).all { dx -> oracle.getPixel(x + dx, y + dy) == expected } }) continue
                        compared++
                        if (expected == android.graphics.Color.RED) red++
                        if (bitmap.getPixel((bounds.left + x * density).roundToInt(), (bounds.top + y * density).roundToInt()) != expected) mismatches++
                    }
                } finally { bitmap.recycle(); oracle.recycle() }
            }
            assertTrue(compared > 60_000)
            assertTrue(if (name == "behind") red == 0 else red > 10_000)
            assertEquals("Independent browser camera-plane clipping: $name", 0, mismatches)
        }
    }
}
