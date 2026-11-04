package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.click
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.*

private fun rotatedPoint(point: Offset, angles: Triple<Double, Double, Double>, distance: Double?, origin: Offset): Offset {
    val x = angles.first * PI / 180; val y = angles.second * PI / 180; val z = angles.third * PI / 180
    val px = (point.x - origin.x).toDouble(); val py = (point.y - origin.y).toDouble()
    val zx = cos(z) * px - sin(z) * py; val zy = sin(z) * px + cos(z) * py
    val yx = cos(y) * zx; val yz = -sin(y) * zx
    val xy = cos(x) * zy - sin(x) * yz; val xz = sin(x) * zy + cos(x) * yz
    val w = distance?.let { 1 - xz / it } ?: 1.0
    return Offset(origin.x + (yx / w).toFloat(), origin.y + (xy / w).toFloat())
}
private fun polygonSample(point: Offset, corners: List<Offset>): Boolean? {
    var positive = false; var negative = false
    for (index in corners.indices) {
        val a = corners[index]; val b = corners[(index + 1) % corners.size]
        val dx = b.x - a.x; val dy = b.y - a.y
        val cross = dx * (point.y - a.y) - dy * (point.x - a.x)
        if (abs(cross) / hypot(dx, dy).coerceAtLeast(.00001f) < 1.5f) return null
        positive = positive || cross > 0; negative = negative || cross < 0
    }
    return !(positive && negative)
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class Rotation3DTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun combinedRotationMatchesProjectedNativePixelsAndHitTesting() {
        val angles = mutableStateOf(Triple(35.0, 25.0, 20.0))
        val distance = mutableStateOf<Double?>(100.0)
        val origin = mutableStateOf(TransformOrigin.Center)
        val rtl = mutableStateOf(false)
        var clicks = 0
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.size(120.dp, 110.dp).bg(Color.White).testTag("scene"), contentAlignment = AbsoluteAlignment.TopLeft) {
                    Box(Modifier.absoluteOffset(40.dp, 40.dp).size(40.dp, 30.dp)
                        .rotate3D(angles.value.first, angles.value.second, angles.value.third, distance.value, origin.value)
                        .clickable { clicks++ }.bg(Color.Red))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        val samples = listOf(Triple(35.0, 25.0, 20.0), Triple(-35.0, 25.0, -20.0), Triple(180.0, 0.0, 20.0),
            Triple(0.0, 0.0, 30.0), Triple(180.0, 180.0, 0.0), Triple(0.0, 60.0, 0.0))
        for (rotation in samples) for (camera in listOf(null, 100.0)) for (pivot in listOf(TransformOrigin.Center, TransformOrigin(.25f, .75f))) {
            val localPivot = Offset(40 * pivot.pivotFractionX, 30 * pivot.pivotFractionY)
            val corners = listOf(Offset.Zero, Offset(40f, 0f), Offset(40f, 30f), Offset(0f, 30f)).map {
                rotatedPoint(it, rotation, camera, localPivot) + Offset(40f, 40f)
            }
            for (direction in listOf(false, true)) {
                compose.runOnIdle { angles.value = rotation; distance.value = camera; origin.value = pivot; rtl.value = direction }
                val bounds = compose.onNodeWithTag("scene").fetchSemanticsNode().boundsInWindow
                val mismatches = compose.runOnIdle {
                    val view = compose.activity.window.decorView
                    val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                    try {
                        view.draw(Canvas(bitmap))
                        var count = 0
                        for (y in 2 until 110 step 4) for (x in 2 until 120 step 4) {
                            val inside = polygonSample(Offset(x + .5f / density, y + .5f / density), corners) ?: continue
                            val pixel = bitmap.getPixel((bounds.left + x * density).roundToInt(), (bounds.top + y * density).roundToInt())
                            if ((pixel == android.graphics.Color.RED) != inside) count++
                        }
                        count
                    } finally { bitmap.recycle() }
                }
                assertEquals("$rotation, camera $camera, origin $pivot, RTL $direction", 0, mismatches)
                val tap = rotatedPoint(Offset(5f, 5f), rotation, camera, localPivot) + Offset(40f, 40f)
                val before = clicks
                compose.onNodeWithTag("scene").performTouchInput { click(tap * density) }
                compose.runOnIdle { assertEquals(before + 1, clicks) }
            }
        }
    }

    @Test fun combinedRotationPreservesNativeInputFocusAndSelection() {
        val enabled = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            BasicTextField(input, Modifier.size(160.dp, 60.dp)
                .rotate3D(x = if (enabled.value) 25 else -20, y = if (enabled.value) 20 else -15,
                    z = if (enabled.value) 10 else -10, perspective = if (enabled.value) 600 else null,
                    origin = if (enabled.value) TransformOrigin.Center else TransformOrigin(0f, 0f)).testTag("input"))
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (value in listOf(true, false, true)) {
            compose.runOnIdle { enabled.value = value }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun backfaceVisibilityCullsPixelsAndNativeHitTesting() {
        val x = mutableStateOf(0.0); val y = mutableStateOf(0.0)
        val mode = mutableStateOf(TW.Backface.Hidden)
        val kind = mutableStateOf(0); val rtl = mutableStateOf(false)
        var childClicks = 0; var parentClicks = 0
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.size(120.dp, 110.dp).bg(Color.White).clickable { parentClicks++ }.testTag("scene"), contentAlignment = AbsoluteAlignment.TopLeft) {
                    val transform = when (kind.value) {
                        1 -> Modifier.rotateX(x.value, perspective = 100, backface = mode.value)
                        2 -> Modifier.rotateY(y.value, perspective = 100, backface = mode.value)
                        else -> Modifier.rotate3D(x.value, y.value, 20, perspective = 100, backface = mode.value)
                    }
                    Box(Modifier.absoluteOffset(40.dp, 40.dp).size(40.dp, 30.dp).then(transform).clickable { childClicks++ }.bg(Color.Red))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        for (rotationKind in 0..2) for (direction in listOf(false, true)) {
            for ((ax, ay) in listOf(0.0 to 0.0, 60.0 to 0.0, 120.0 to 0.0, 0.0 to 120.0, 120.0 to 120.0, 180.0 to 180.0, -120.0 to 0.0)) {
                for (visibility in TW.Backface.entries) {
                    compose.runOnIdle { kind.value = rotationKind; rtl.value = direction; x.value = ax; y.value = ay; mode.value = visibility }
                    val nx = if (rotationKind == 2) 0.0 else ax
                    val ny = if (rotationKind == 1) 0.0 else ay
                    val visible = visibility == TW.Backface.Visible || cos(nx * PI / 180) * cos(ny * PI / 180) >= 0
                    val bounds = compose.onNodeWithTag("scene").fetchSemanticsNode().boundsInWindow
                    val pixel = compose.runOnIdle {
                        val view = compose.activity.window.decorView
                        val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                        try {
                            view.draw(Canvas(bitmap))
                            bitmap.getPixel((bounds.left + 60 * density).roundToInt(), (bounds.top + 55 * density).roundToInt())
                        } finally { bitmap.recycle() }
                    }
                    assertEquals(if (visible) android.graphics.Color.RED else android.graphics.Color.WHITE, pixel)
                    val childBefore = childClicks; val parentBefore = parentClicks
                    compose.onNodeWithTag("scene").performTouchInput { click(Offset(60 * density, 55 * density)) }
                    compose.runOnIdle {
                        assertEquals(childBefore + if (visible) 1 else 0, childClicks)
                        assertEquals(parentBefore + if (visible) 0 else 1, parentClicks)
                    }
                }
            }
        }
    }

    @Test fun hiddenBackfacesPreserveNativeInputFocusAndSelection() {
        val hidden = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            BasicTextField(input, Modifier.size(160.dp, 60.dp)
                .rotate3D(x = if (hidden.value) 120 else 0, z = 20, perspective = 600, backface = TW.Backface.Hidden).testTag("input"))
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (value in listOf(true, false, true)) {
            compose.runOnIdle { hidden.value = value }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.runOnIdle { hidden.value = false }
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("KXXt")
    }
}
