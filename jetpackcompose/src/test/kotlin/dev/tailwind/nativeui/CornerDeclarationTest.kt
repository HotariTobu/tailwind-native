package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.border as nativeBorder
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import org.junit.Assert.assertArrayEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class CornerDeclarationTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private data class Case(val name: String, val modifier: Modifier.() -> Modifier,
        val ltr: List<Float>, val rtl: List<Float> = ltr)
    /** Explicit physical expected radii, independent of the declaration resolver. */
    private data class ExpectedCorners(val radii: List<Float>) : Shape {
        override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
            val r = radii.map { CornerRadius(it * density.density) }
            return Outline.Rounded(RoundRect(0f, 0f, size.width, size.height, r[0], r[1], r[2], r[3]))
        }
    }
    private fun pixels(tag: String = "corners"): IntArray {
        val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                val width = bounds.width.roundToInt(); val height = bounds.height.roundToInt()
                IntArray(width * height).also { bitmap.getPixels(it, 0, width, bounds.left.roundToInt(), bounds.top.roundToInt(), width, height) }
            } finally { bitmap.recycle() }
        }
    }
    @Test fun allPhysicalLogicalAndAxisDeclarationsMatchIndependentNativeCorners() {
        val cases = listOf(
            Case("all then TL", { rounded(8).roundedTL(2) }, listOf(2f, 8f, 8f, 8f)),
            Case("TL then all", { roundedTL(8).rounded(2) }, List(4) { 2f }),
            Case("top reset", { rounded(8).roundedT(TW.Radius.None) }, listOf(0f, 0f, 8f, 8f)),
            Case("start then TR", { roundedS(8).roundedTR(2) }, listOf(8f, 2f, 0f, 8f), listOf(0f, 2f, 8f, 0f)),
            Case("TL then SS", { roundedTL(8).roundedSS(2) }, listOf(2f, 0f, 0f, 0f), listOf(8f, 2f, 0f, 0f)),
            Case("SS then TL", { roundedSS(8).roundedTL(2) }, listOf(2f, 0f, 0f, 0f), listOf(2f, 8f, 0f, 0f)),
            Case("start/end", { roundedS(8).roundedE(2) }, listOf(8f, 2f, 2f, 8f), listOf(2f, 8f, 8f, 2f)),
            Case("bottom logical", { roundedEE(8).roundedES(2) }, listOf(0f, 0f, 8f, 2f), listOf(0f, 0f, 2f, 8f)),
            Case("physical axes", { roundedT(8).roundedB(2).roundedL(4) }, listOf(4f, 8f, 2f, 4f)),
            Case("right then BR reset", { roundedR(8).roundedBR(TW.Radius.None) }, listOf(0f, 8f, 0f, 0f)),
            Case("full then one reset", { rounded(TW.Radius.Full).roundedTL(TW.Radius.None) }, listOf(0f, 20f, 20f, 20f)),
            Case("full logical then finite physical", { roundedSS(TW.Radius.Full).roundedTL(4) }, listOf(4f, 0f, 0f, 0f), listOf(0f, 40f, 0f, 0f)),
            Case("full then none", { roundedTL(TW.Radius.Full).rounded(TW.Radius.None) }, List(4) { 0f }),
            Case("inactive full", { rounded(4).variant(false) { rounded(TW.Radius.Full) } }, List(4) { 4f }),
            Case("top end token", { roundedSE(TW.Radius.Md) }, listOf(0f, 6f, 0f, 0f), listOf(6f, 0f, 0f, 0f)),
            Case("bottom left points", { roundedBL(1.5) }, listOf(0f, 0f, 0f, 1.5f)),
            Case("default token", { roundedTL() }, listOf(4f, 0f, 0f, 0f)),
            Case("common overflow scale", { roundedTL(48).roundedTR(8) }, listOf(240f / 7, 40f / 7, 0f, 0f))
        )
        val sample = mutableStateOf(cases.first())
        val rtl = mutableStateOf(false)
        val scale = mutableStateOf(1f)
        val actual = mutableStateOf(false)
        compose.setContent {
            val selected = sample.value
            CompositionLocalProvider(LocalDensity provides Density(scale.value),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val decoration = if (actual.value) selected.modifier(Modifier).bg(Color.Green)
                    else Modifier.background(Color.Green, ExpectedCorners(if (rtl.value) selected.rtl else selected.ltr))
                Box(Modifier.size(80.dp).background(Color.White).testTag("corners")) {
                    Box(Modifier.offset(20.dp, 20.dp).size(40.dp).then(decoration)) {
                        Box(Modifier.offset(16.dp, 16.dp).size(8.dp).then(if (actual.value) Modifier.bg(Color.Blue) else Modifier.background(Color.Blue)))
                    }
                }
            }
        }
        for (test in cases) for (direction in listOf(false, true)) for (density in listOf(1f, 2f)) {
            compose.runOnIdle { sample.value = test; rtl.value = direction; scale.value = density; actual.value = false }
            val reference = pixels()
            compose.runOnIdle { actual.value = true }
            assertArrayEquals("${test.name} rtl=$direction density=$density", reference, pixels())
        }
    }

    @Test fun laterOnlyLogicalCornerUpdatesAndRemovalFollowTheCurrentNativeDirection() {
        val mode = mutableStateOf(0)
        val active = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val radius = mutableStateOf(0)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val decoration = if (mode.value == 0) Modifier.background(Color.Green, ExpectedCorners(List(4) { 8f }))
                    else if (mode.value == 1) Modifier.background(Color.Green, ExpectedCorners(if (rtl.value) listOf(8f, radius.value.toFloat(), radius.value.toFloat(), 8f)
                        else listOf(radius.value.toFloat(), 8f, 8f, radius.value.toFloat())))
                    else Modifier.rounded(8).composed { if (active.value) Modifier.roundedS(radius.value) else Modifier }.bg(Color.Green)
                Box(Modifier.size(80.dp).background(Color.White).testTag("corners")) {
                    Box(Modifier.offset(20.dp, 20.dp).size(40.dp).then(decoration))
                }
            }
        }
        for (direction in listOf(false, true, false)) for (value in listOf(0, 2)) {
            compose.runOnIdle { rtl.value = direction; radius.value = value; mode.value = 0 }
            val base = pixels()
            compose.runOnIdle { mode.value = 1 }
            val changed = pixels()
            compose.runOnIdle { active.value = false; mode.value = 2 }
            for (enabled in listOf(false, true, false, true)) {
                compose.runOnIdle { active.value = enabled }
                assertArrayEquals("logical reset rtl=$direction value=$value enabled=$enabled", if (enabled) changed else base, pixels())
            }
        }
    }
    @Test fun fullBorderNativeRendererConsumesAllCornersAndDoesNotResetThemImplicitly() {
        val actual = mutableStateOf(false)
        val style = mutableStateOf(TW.LineStyle.Solid)
        val reverse = mutableStateOf(false)
        val scale = mutableStateOf(1f)
        val shape = ExpectedCorners(listOf(12f, 0f, 8f, 0f))
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(scale.value)) {
                val referenceBorder = when (style.value) {
                    TW.LineStyle.Solid -> Modifier.nativeBorder(6.dp, Color.Red, shape)
                    TW.LineStyle.None -> Modifier
                    else -> Modifier.drawWithCache {
                        val outer = (shape.createOutline(size, layoutDirection, this) as Outline.Rounded).roundRect
                        val clip = Path().apply { addRoundRect(outer) }
                        fun contour(inset: Float, tl: Float, br: Float): Outline = Outline.Rounded(RoundRect(
                            inset * density, inset * density, (40 - inset) * density, (40 - inset) * density,
                            CornerRadius(tl * density), CornerRadius.Zero, CornerRadius(br * density), CornerRadius.Zero))
                        val single = contour(3f, 9f, 5f)
                        val outerDouble = contour(1f, 11f, 7f)
                        val innerDouble = contour(5f, 7f, 3f)
                        val effect = when (style.value) {
                            TW.LineStyle.Dashed -> PathEffect.dashPathEffect(floatArrayOf(18 * density, 18 * density))
                            TW.LineStyle.Dotted -> PathEffect.dashPathEffect(floatArrayOf(0f, 12 * density))
                            else -> null
                        }
                        val cap = if (style.value == TW.LineStyle.Dotted) StrokeCap.Round else StrokeCap.Butt
                        val double = style.value == TW.LineStyle.Double
                        onDrawWithContent {
                            drawContent()
                            clipPath(clip) {
                                if (double) {
                                    drawOutline(outerDouble, Color.Red, style = Stroke(2 * density))
                                    drawOutline(innerDouble, Color.Red, style = Stroke(2 * density))
                                } else drawOutline(single, Color.Red, style = Stroke(6 * density, cap = cap, pathEffect = effect))
                            }
                        }
                    }
                }
                val utility = if (reverse.value) Modifier.roundedTL(12).roundedBR(8).border(Color.Red, 6f, style = style.value)
                    else Modifier.border(Color.Red, 6f, style = style.value).roundedTL(12).roundedBR(8)
                val decoration = if (actual.value) utility.bg(Color.Green)
                    else Modifier.background(Color.Green, shape).then(referenceBorder)
                Box(Modifier.size(80.dp).background(Color.White).testTag("corners")) {
                    Box(Modifier.offset(20.dp, 20.dp).size(40.dp).then(decoration))
                }
            }
        }
        for (line in TW.LineStyle.entries) for (order in listOf(false, true)) for (density in listOf(1f, 2f)) {
            compose.runOnIdle { style.value = line; reverse.value = order; scale.value = density; actual.value = false }
            val reference = pixels()
            compose.runOnIdle { actual.value = true }
            assertArrayEquals("border $line reverse=$order density=$density", reference, pixels())
        }
    }

    @Test fun reusedModifierTemplatesKeepDifferentNativeOwnersAndDirectionsIndependent() {
        val template = Modifier.roundedSS(8).roundedEE(4).bg(Color.Green)
        val reset = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column(Modifier.background(Color.White)) {
                    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                        Box(Modifier.size(40.dp).then(template).composed { if (reset.value) Modifier.roundedSS(TW.Radius.None) else Modifier }.testTag("reuseLtr"))
                    }
                    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                        Box(Modifier.size(40.dp).then(template).testTag("reuseRtl"))
                    }
                    Box(Modifier.size(40.dp).background(Color.Green, ExpectedCorners(listOf(if (reset.value) 0f else 8f, 0f, 4f, 0f))).testTag("referenceLtr"))
                    Box(Modifier.size(40.dp).background(Color.Green, ExpectedCorners(listOf(0f, 8f, 0f, 4f))).testTag("referenceRtl"))
                }
            }
        }
        for (value in listOf(false, true, false, true)) {
            compose.runOnIdle { reset.value = value }
            assertArrayEquals("reused LTR reset=$value", pixels("referenceLtr"), pixels("reuseLtr"))
            assertArrayEquals("unrelated RTL owner unchanged", pixels("referenceRtl"), pixels("reuseRtl"))
        }
    }

}
