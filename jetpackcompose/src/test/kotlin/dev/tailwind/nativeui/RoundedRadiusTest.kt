package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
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

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class RoundedRadiusTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private data class Case(val token: TW.Radius? = null, val points: Double = 0.0,
        val width: Int = 40, val height: Int = 20, val density: Float = 1f,
        val fontScale: Float = 1f, val rtl: Boolean = false)

    private fun pixels(): IntArray {
        val bounds = compose.onNodeWithTag("canvas").fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                val width = bounds.width.roundToInt()
                val height = bounds.height.roundToInt()
                IntArray(width * height).also {
                    bitmap.getPixels(it, 0, width, bounds.left.roundToInt(), bounds.top.roundToInt(), width, height)
                }
            } finally { bitmap.recycle() }
        }
    }

    @Test fun shadowSpreadUsesTheResolvedCornerRadius() {
        val radius = mutableStateOf(TW.Radius(10))
        val inset = mutableStateOf(false)
        val spread = mutableStateOf(0f)
        compose.setContent {
            val layers = listOf(TW.ShadowLayer(0f, 0f, 0f, spread.value, 1f))
            val shadow = if (inset.value) Modifier.insetShadow(layers, radius = radius.value)
                else Modifier.shadow(layers, radius = radius.value)
            Box(Modifier.size(100.dp, 80.dp).background(Color.White).testTag("canvas"),
                contentAlignment = androidx.compose.ui.Alignment.Center) {
                Box(Modifier.size(40.dp, 20.dp).then(shadow))
            }
        }
        for (inside in listOf(false, true)) for (amount in listOf(-4f, 4f, 20f)) {
            compose.runOnIdle { inset.value = inside; spread.value = amount; radius.value = TW.Radius(10) }
            val expected = pixels()
            compose.runOnIdle { radius.value = TW.Radius(1000) }
            assertArrayEquals("inset=$inside spread=$amount", expected, pixels())
        }
    }

    @Test fun standardAndCustomRadiiMatchNativeCircularCorners() {
        val sample = mutableStateOf(Case())
        val reference = mutableStateOf(false)
        compose.setContent {
            val current = sample.value
            CompositionLocalProvider(LocalDensity provides Density(current.density, current.fontScale),
                LocalLayoutDirection provides if (current.rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val clipping = if (reference.value) {
                    val shape = if (current.token == TW.Radius.Full) RoundedCornerShape(percent = 50)
                        else RoundedCornerShape(current.points.toFloat().dp)
                    Modifier.clip(shape)
                } else (current.token?.let { Modifier.rounded(it) } ?: Modifier.rounded(current.points)).overflowHidden()
                Box(Modifier.size(current.width.dp, current.height.dp).background(Color.White).testTag("canvas")) {
                    Box(Modifier.fillMaxSize().then(clipping).background(Color.Black))
                }
            }
        }
        val cases = mutableListOf<Case>()
        TW.Radius.presets.forEach { cases += Case(token = it, points = it.points.toDouble()) }
        listOf(0.0, 3.5, 12.0, 30.0).forEach { cases += Case(points = it) }
        for (density in listOf(1f, 2f)) for (fontScale in listOf(1f, 2f)) for (rtl in listOf(false, true)) {
            cases += Case(token = TW.Radius.Full, height = 40, density = density, fontScale = fontScale, rtl = rtl)
            cases += Case(points = 12.0, height = 40, density = density, fontScale = fontScale, rtl = rtl)
        }
        for (density in listOf(1f, 2f)) {
            cases += Case(token = TW.Radius.Full, width = 100, height = 60, density = density)
            cases += Case(token = TW.Radius.Xxl, points = TW.Radius.Xxl.points.toDouble(), width = 100, height = 60, density = density)
            cases += Case(points = 3.5, width = 100, height = 60, density = density)
        }
        for (current in cases) {
            compose.runOnIdle { sample.value = current; reference.value = false }
            val actual = pixels()
            compose.runOnIdle { reference.value = true }
            assertArrayEquals(current.toString(), pixels(), actual)
        }
    }

    @Test fun cornerOverflowUsesOneScaleFactorForAllFourCorners() {
        data class CornerCase(val width: Int, val height: Int, val corners: List<TW.Radius>, val expected: List<Float>)
        val cases = listOf(
            CornerCase(40, 10, listOf(TW.Radius.Xxxl, TW.Radius.Md, TW.Radius.None, TW.Radius.None), listOf(10f, 2.5f, 0f, 0f)),
            CornerCase(20, 100, listOf(TW.Radius.Xxl, TW.Radius.None, TW.Radius.None, TW.Radius.Xxl), listOf(16f, 0f, 0f, 16f)),
            CornerCase(40, 20, listOf(TW.Radius.X4l, TW.Radius.Lg, TW.Radius.Md, TW.Radius.Sm), listOf(160f/9, 40f/9, 10f/3, 20f/9)),
            CornerCase(40, 20, listOf(TW.Radius.Full, TW.Radius.Xxl, TW.Radius.Lg, TW.Radius.Sm), listOf(20f, 0f, 0f, 0f)),
            CornerCase(20, 100, listOf(TW.Radius.Full, TW.Radius.None, TW.Radius.Xl, TW.Radius.Full), listOf(20f, 0f, 0f, 20f)),
            CornerCase(100, 20, List(4) { TW.Radius.Full }, List(4) { 10f }),
            CornerCase(40, 20, listOf(TW.Radius(3.5), TW.Radius.Lg, TW.Radius(27.5), TW.Radius.Sm),
                listOf(140f/71, 320f/71, 1100f/71, 160f/71))
        )
        val sample = mutableStateOf(cases.first())
        val scale = mutableStateOf(1f)
        val rtl = mutableStateOf(false)
        val logical = mutableStateOf(false)
        val reference = mutableStateOf(false)
        compose.setContent {
            val current = sample.value
            CompositionLocalProvider(LocalDensity provides Density(scale.value),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val shape = if (reference.value) {
                    val radii = current.expected.let {
                        if (logical.value && rtl.value) listOf(it[1], it[0], it[3], it[2]) else it
                    }
                    object : androidx.compose.ui.graphics.Shape {
                        override fun createOutline(size: androidx.compose.ui.geometry.Size, layoutDirection: LayoutDirection,
                            density: androidx.compose.ui.unit.Density): androidx.compose.ui.graphics.Outline {
                            val r = radii.map { with(density) { it.dp.toPx() } }
                            return androidx.compose.ui.graphics.Outline.Rounded(androidx.compose.ui.geometry.RoundRect(
                                0f, 0f, size.width, size.height,
                                topLeftCornerRadius = androidx.compose.ui.geometry.CornerRadius(r[0]),
                                topRightCornerRadius = androidx.compose.ui.geometry.CornerRadius(r[1]),
                                bottomRightCornerRadius = androidx.compose.ui.geometry.CornerRadius(r[2]),
                                bottomLeftCornerRadius = androidx.compose.ui.geometry.CornerRadius(r[3])))
                        }
                    }
                } else current.corners.let {
                    if (logical.value) TW.logicalRoundedShape(it[0], it[1], it[2], it[3])
                    else TW.roundedShape(it[0], it[1], it[2], it[3])
                }
                Box(Modifier.size(current.width.dp, current.height.dp).background(Color.White).testTag("canvas")) {
                    Box(Modifier.fillMaxSize().clip(shape).background(Color.Black))
                }
            }
        }
        for (current in cases) for (density in listOf(1f, 2f)) for (rightToLeft in listOf(false, true))
            for (isLogical in listOf(false, true)) {
                compose.runOnIdle {
                    sample.value = current; scale.value = density; rtl.value = rightToLeft
                    logical.value = isLogical; reference.value = false
                }
                val actual = pixels()
                compose.runOnIdle { reference.value = true }
                assertArrayEquals("$current density=$density rtl=$rightToLeft logical=$isLogical", pixels(), actual)
            }
    }

    @Test fun cornerRadiusChangesKeepNativeInputFocusSelectionAndEditing() {
        val radius = mutableStateOf(0.0)
        val kind = mutableStateOf(0)
        val rtl = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            val first = if (radius.value >= 80) TW.Radius.Full else TW.Radius(radius.value)
            val clipping = when (kind.value) {
                0 -> Modifier.rounded(radius.value)
                1 -> Modifier.clip(TW.roundedShape(first, TW.Radius.Md, TW.Radius.Lg, TW.Radius.Sm))
                else -> Modifier.clip(TW.logicalRoundedShape(first, TW.Radius.Md, TW.Radius.Lg, TW.Radius.Sm))
            }
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                input = rememberTextFieldState("Kept")
                BasicTextField(input, Modifier.size(100.dp, 40.dp).then(clipping).testTag("input"))
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        for (mode in 0..2) for (rightToLeft in listOf(false, true)) for (value in listOf(3.5, 12.0, 80.0, 0.0)) {
            compose.runOnIdle { kind.value = mode; rtl.value = rightToLeft; radius.value = value }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
}
