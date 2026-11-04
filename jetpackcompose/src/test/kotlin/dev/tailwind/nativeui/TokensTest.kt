package dev.tailwind.nativeui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class TokensTest {
    @Test fun childConditionsUseCSSOrdinalsAndComposeWithoutOverflow() {
        fun selected(condition: TW.ChildCondition, count: Int = 6) =
            (0 until count).filter { TW.matchesChild(condition, it, count) }.map { it + 1 }
        assertEquals(listOf(1), selected(TW.ChildCondition.First))
        assertEquals(listOf(6), selected(TW.ChildCondition.Last))
        assertEquals(emptyList<Int>(), selected(TW.ChildCondition.Only))
        assertEquals(listOf(1), selected(TW.ChildCondition.Only, 1))
        assertEquals(listOf(1, 3, 5), selected(TW.ChildCondition.Odd))
        assertEquals(listOf(2, 4, 6), selected(TW.ChildCondition.Even))
        assertEquals(listOf(2, 5), selected(TW.ChildCondition.Nth(3, -1)))
        assertEquals(listOf(1, 2, 3), selected(TW.ChildCondition.Nth(-1, 3)))
        assertEquals(listOf(4), selected(TW.ChildCondition.Nth(0, 4)))
        assertEquals(listOf(2, 4, 6), selected(TW.ChildCondition.NthLast(2, 1)))
        assertEquals(listOf(3, 5), selected(TW.ChildCondition.All(listOf(TW.ChildCondition.Odd, TW.ChildCondition.Not(TW.ChildCondition.First)))))
        assertEquals(listOf(1, 6), selected(TW.ChildCondition.Any(listOf(TW.ChildCondition.First, TW.ChildCondition.Last))))
        assertEquals(true, TW.matchesChild(TW.ChildCondition.Nth(Int.MAX_VALUE, Int.MIN_VALUE), Int.MAX_VALUE - 2, Int.MAX_VALUE))
        assertEquals(true, TW.matchesChild(TW.ChildCondition.Nth(Int.MIN_VALUE, Int.MAX_VALUE), Int.MAX_VALUE - 1, Int.MAX_VALUE))
    }

    @Test fun spacingUsesFourPointsPerUnit() {
        assertEquals(0f, TW.spacing(0).value, 0f)
        assertEquals(2f, TW.spacing(0.5).value, 0f)
        assertEquals(16f, TW.spacing(4).value, 0f)
        assertEquals(384f, TW.spacing(96).value, 0f)
    }
    @Test fun invalidSpacingIsRejected() {
        for (value in listOf(-1.0, Double.NaN, Double.POSITIVE_INFINITY, Double.MAX_VALUE, Float.MAX_VALUE.toDouble(), -Double.MIN_VALUE)) {
            assertThrows(IllegalArgumentException::class.java) { TW.spacing(value) }
        }
    }
    @Test fun breakpointBoundariesAreInclusive() {
        assertEquals(false, Breakpoint.Md.matches(767f))
        assertEquals(true, Breakpoint.Md.matches(768f))
    }
    @Test fun invalidOpacityIsRejected() {
        for (value in listOf(Double.NEGATIVE_INFINITY, Double.POSITIVE_INFINITY, Double.NaN)) {
            assertThrows(IllegalArgumentException::class.java) {
                androidx.compose.ui.Modifier.opacityPercent(value)
            }
        }
    }
    @Test fun zeroBorderDoesNotAddHairline() {
        val modifier = androidx.compose.ui.Modifier
        assertEquals(modifier, modifier.border(Palette.black, width = 0f))
    }
    @Test fun numericScalesMatchReference() {
        assertEquals(listOf(0f, 2f, 4f, 6f, 8f, 12f, 16f, 24f, 32f, Float.POSITIVE_INFINITY), TW.Radius.presets.map { it.points })
        assertEquals(listOf(16, 20, 24, 28, 28, 32, 36, 40, 48, 60, 72, 96, 128), TW.TextSize.entries.map { it.lineHeight })
        assertEquals((100..900 step 100).toList(), TW.Weight.entries.map { it.points })
        assertEquals(0.025f, TW.Tracking.Wide.em, 0f)
        assertEquals(320, TW.Container.Xs.points)
    }
    @Test fun shadowLayersMatchReference() {
        assertEquals(listOf(TW.ShadowLayer(0f, 4f, 6f, -1f, 0.1f),
            TW.ShadowLayer(0f, 2f, 4f, -2f, 0.1f)), TW.Shadow.Md.layers)
        assertEquals(emptyList<TW.ShadowLayer>(), TW.Shadow.None.layers)
        assertThrows(IllegalArgumentException::class.java) {
            TW.ShadowLayer(0f, 0f, -1f, 0f, 0.1f)
        }
    }
    @Test fun signedSpacingPreservesNegativeValues() {
        assertEquals(4.0, TW.spacingUnit, 0.0)
        assertEquals(-16f, TW.signedSpacing(-4).value, 0f)
    }
    @Test fun invalidGraphicsInputsAreRejected() {
        val modifier = androidx.compose.ui.Modifier
        val invalidOperations = listOf<() -> Unit>(
            { modifier.rotate(Double.NaN) },
            { modifier.scale(Double.POSITIVE_INFINITY) },
            { modifier.aspect(0f) },
            { modifier.aspect(Float.POSITIVE_INFINITY) },
            { modifier.translateX(Double.MAX_VALUE) },
            { modifier.opacityPercent(Double.POSITIVE_INFINITY) },
            { androidx.compose.ui.text.TextStyle.Default.tracking(Float.NaN) }
        )
        invalidOperations.forEach { operation ->
            assertThrows(IllegalArgumentException::class.java) { operation() }
        }
    }
    @Test fun shadowCornerSpreadMatchesSpecificationExamples() {
        assertEquals(27.5f, shadowCornerRadius(10f, 20f), 0f)
        assertEquals(0f, shadowCornerRadius(0f, 5f), 0f)
        assertEquals(8f, shadowCornerRadius(10f, -2f), 0f)
    }
    @Test fun defaultTokensMatchTailwind() {
        assertEquals(4f, TW.Radius.Sm.points)
        assertEquals(8f, TW.Radius.Lg.points)
        assertEquals(16, TW.TextSize.Base.points)
        assertEquals(30, TW.TextSize.Xxxl.points)
    }
    @Test fun paletteRetainsOKLCHPrecisionAndOutOfSRGBComponents() {
        for ((color, expected) in listOf(
            Palette.blue500 to listOf(.02434084024f, .21224019436f, 1.05273246872f),
            Palette.green500 to listOf(-.03129547928f, .58228517702f, .08121351067f),
            Palette.mauve500 to listOf(.19145037337f, .14103503545f, .19840166924f))) {
            val linear = color.convert(androidx.compose.ui.graphics.colorspace.ColorSpaces.LinearExtendedSrgb)
            assertEquals(expected[0], linear.red, .002f)
            assertEquals(expected[1], linear.green, .002f)
            assertEquals(expected[2], linear.blue, .002f)
        }
        org.junit.Assert.assertTrue(Palette.blue500.blue > 1f)
        org.junit.Assert.assertTrue(Palette.green500.red < 0f)
    }

    @Test fun gradientInterpolationRetainsWideGamutBeforeSamplingTheOutput() {
        val linear = androidx.compose.ui.graphics.colorspace.ColorSpaces.LinearExtendedSrgb
        val first = Palette.green500
        val last = Palette.blue500
        val a = first.convert(linear); val b = last.convert(linear)
        val middle = gradientStops(arrayOf(0f to first, 1f to last), TW.GradientInterpolation.LinearRgb)[32].second.convert(linear)
        assertEquals((a.red + b.red) / 2, middle.red, .002f)
        assertEquals((a.green + b.green) / 2, middle.green, .002f)
        assertEquals((a.blue + b.blue) / 2, middle.blue, .002f)
        org.junit.Assert.assertTrue(middle.red < 0f)
        val encoded = gradientStops(arrayOf(0f to first, 1f to last), TW.GradientInterpolation.Srgb)[32].second
            .convert(androidx.compose.ui.graphics.colorspace.ColorSpaces.ExtendedSrgb)
        assertEquals((first.red + last.red) / 2, encoded.red, .002f)
        val lab = androidx.compose.ui.graphics.colorspace.ColorSpaces.Oklab
        val plainBlue = androidx.compose.ui.graphics.Color.Blue
        val inLab = gradientStops(arrayOf(0f to first, 1f to plainBlue), TW.GradientInterpolation.Oklab)[32].second.convert(lab)
        val labFirst = first.convert(lab); val labLast = plainBlue.convert(lab)
        assertEquals((labFirst.red + labLast.red) / 2, inLab.red, .002f)
        assertEquals((labFirst.green + labLast.green) / 2, inLab.green, .002f)
        assertEquals((labFirst.blue + labLast.blue) / 2, inLab.blue, .002f)
        val clipped = gradientStops(arrayOf(-.5f to first, 1.5f to androidx.compose.ui.graphics.Color.White),
            TW.GradientInterpolation.LinearRgb, clipToUnit = true).first().second.convert(linear)
        assertEquals(a.red * .75f + .25f, clipped.red, .002f)
        val translucent = gradientStops(arrayOf(-.5f to first.copy(alpha = .5f), 1.5f to androidx.compose.ui.graphics.Color.White),
            TW.GradientInterpolation.LinearRgb, clipToUnit = true).first().second
        assertEquals(a.red * .6f + .4f, translucent.convert(linear).red, .002f)
        assertEquals(.625f, translucent.alpha, .002f)
    }

}
