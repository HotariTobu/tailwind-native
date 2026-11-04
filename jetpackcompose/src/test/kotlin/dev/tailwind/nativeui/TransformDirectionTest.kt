package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertArrayEquals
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
class TransformDirectionTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun physicalTransformsKeepTheirDirectionAndOriginInRTL() {
        val rtl = mutableStateOf(false)
        val kind = mutableStateOf(0)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val origin = TransformOrigin(0f, 0f)
                val transform = when (kind.value) {
                    0 -> Modifier.rotate(30, origin)
                    1 -> Modifier.scaleX(50, origin)
                    2 -> Modifier.skewX(30, origin)
                    3 -> Modifier.skewY(30, origin)
                    4 -> Modifier.rotateX(45, perspective = 100, origin)
                    else -> Modifier.rotateY(45, perspective = 100, origin)
                }
                Box(Modifier.size(120.dp).bg(Color.White).testTag("scene"), contentAlignment = AbsoluteAlignment.TopLeft) {
                    Box(Modifier.absoluteOffset(40.dp, 40.dp).size(40.dp, 30.dp).then(transform).bg(Color.Red))
                }
            }
        }
        fun pixels(): IntArray {
            val bounds = compose.onNodeWithTag("scene").fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    IntArray(30 * 30) { index ->
                        bitmap.getPixel(bounds.left.roundToInt() + 2 + (index % 30) * 4,
                            bounds.top.roundToInt() + 2 + (index / 30) * 4)
                    }
                } finally { bitmap.recycle() }
            }
        }
        for (index in 0..5) {
            compose.runOnIdle { kind.value = index; rtl.value = false }
            val ltr = pixels()
            compose.runOnIdle { rtl.value = true }
            assertArrayEquals("Transform $index changed physical direction", ltr, pixels())
        }
    }
}
