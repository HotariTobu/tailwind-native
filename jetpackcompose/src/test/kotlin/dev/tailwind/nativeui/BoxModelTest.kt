package dev.tailwind.nativeui

import org.junit.Assert.assertEquals
import org.junit.Test

class BoxModelTest {
    @Test fun percentagePaddingUsesInlineReferenceAndDefersIntrinsicContribution() {
        assertEquals(20.0, TWBoxPaddingLength.Fraction(0.1).resolve(200.0), 0.0)
        assertEquals(0.0, TWBoxPaddingLength.Fraction(0.1).resolve(null), 0.0)
        assertEquals(16.0, TWBoxPaddingLength.Points(16.0).resolve(200.0), 0.0)
        assertEquals(32.0, TWBoxPaddingLength.Points(16.0).resolve(200.0, 2.0), 0.0)
        assertEquals(20.0, TWBoxPaddingLength.Fraction(0.1).resolve(200.0, 2.0), 0.0)
    }
    @Test fun definiteBorderBoxIncludesPaddingAndBorder() {
        assertEquals(TWBoxAxis(88.0, 96.0, 100.0), TWBoxAxis.resolve(100.0, intrinsicContent=0.0, padding=8.0, border=4.0))
        assertEquals(TWBoxAxis(48.0, 80.0, 80.0), TWBoxAxis.resolve(80.0, intrinsicContent=0.0, padding=32.0, border=0.0))
    }
    @Test fun contentBoxAndPaddingFloor() {
        assertEquals(TWBoxAxis(80.0, 112.0, 116.0), TWBoxAxis.resolve(80.0, intrinsicContent=0.0, padding=32.0, border=4.0, sizing=TWBoxSizing.Content))
        assertEquals(TWBoxAxis(0.0, 32.0, 36.0), TWBoxAxis.resolve(10.0, intrinsicContent=0.0, padding=32.0, border=4.0))
    }
    @Test fun boundsReferToSelectedBoxAndMinimumWins() {
        assertEquals(80.0, TWBoxAxis.resolve(100.0, minimum=80.0, maximum=60.0, intrinsicContent=0.0, padding=32.0, border=4.0).borderBox, 0.0)
        assertEquals(96.0, TWBoxAxis.resolve(100.0, maximum=60.0, intrinsicContent=0.0, padding=32.0, border=4.0, sizing=TWBoxSizing.Content).borderBox, 0.0)
    }
    @Test fun intrinsicKeywordAlwaysIncludesInsets() {
        for (mode in TWBoxSizing.entries) assertEquals(56.0, TWBoxAxis.resolve(null, intrinsicContent=20.0, padding=32.0, border=4.0, sizing=mode, intrinsicKeyword=true).borderBox, 0.0)
    }
}
