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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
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
}
