package dev.tailwind.nativeui

import android.icu.text.BreakIterator
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.createFontFamilyResolver
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.sp
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.util.Locale

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class OverflowWrapTest {
    @Test fun declarationsKeepNativeEmergencyAndIntrinsicPoliciesDistinct() {
        for (policy in TWOverflowWrap.entries) {
            val enabled = TWOverflowWrapDeclaration(policy, true)
            assertEquals(policy != TWOverflowWrap.Normal, enabled.permitsEmergencyBreaks)
            assertEquals(if (policy == TWOverflowWrap.Anywhere) TWTextIntrinsicWrap.Anywhere else TWTextIntrinsicWrap.Normal, enabled.intrinsicWrapping)
            assertEquals(TWTextIntrinsicWrap.NoWrap, TWOverflowWrapDeclaration(policy, false).intrinsicWrapping)
        }
    }

    @Test fun anywhereIntrinsicReadsWholeNativeSourceCaretRanges() {
        val measurer = TextMeasurer(createFontFamilyResolver(RuntimeEnvironment.getApplication()), Density(1f), LayoutDirection.Ltr)
        val style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 20.sp)
        val source = AnnotatedString("abcdefghijk")
        val input = measurer.measure(source, style).layoutInput
        val record = requireNotNull(sourceAnywhereIntrinsicRecord(input))
        assertEquals(11, record.graphemes.size)
        assertTrue(record.minimum > 0)
        assertTrue(requireNotNull(sourceAnywhereMinimumWidth(input)) < requireNotNull(sourceMinimumWidth(input, TWTextIntrinsicWrap.Normal, TWTextIntrinsicHyphens.None)))
        for (text in listOf("a\u0301bc", "👨‍👩‍👧‍👦ab", "العربيةالعربية", "a العربية z")) {
            val rich = AnnotatedString(text)
            val actual = requireNotNull(sourceAnywhereIntrinsicRecord(measurer.measure(rich, style).layoutInput))
            val iterator = BreakIterator.getCharacterInstance(Locale.ROOT).apply { setText(text) }
            val expected = mutableListOf<Pair<Int, Int>>()
            var start = iterator.first()
            var end = iterator.next()
            while (end != BreakIterator.DONE) {
                if (text.substring(start, end) != " ") expected.add(start to end)
                start = end; end = iterator.next()
            }
            assertEquals(expected, actual.graphemes.map { it.start to it.end })
            assertTrue(actual.graphemes.all { it.advance.isFinite() && it.advance >= 0 })
        }
        assertEquals("abcdefghijk", source.text)
    }

    @Test fun fixedWidthNativeEmergencyBreaksKeepUnicodeGraphemesAndSource() {
        val measurer = TextMeasurer(createFontFamilyResolver(RuntimeEnvironment.getApplication()), Density(1f), LayoutDirection.Rtl)
        val style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 20.sp)
        for (text in listOf("العربيةالعربية", "👨‍👩‍👧‍👦a\u0301abcdef", "a\u0301bcdefghijk")) {
            val source = AnnotatedString(text)
            val wide = measurer.measure(source, style, softWrap = false, overflow = TextOverflow.Visible)
            val narrow = measurer.measure(source, style, softWrap = true, overflow = TextOverflow.Visible, constraints = Constraints(maxWidth = 40))
            val iterator = BreakIterator.getCharacterInstance(Locale.ROOT).apply { setText(text) }
            val boundaries = mutableSetOf<Int>()
            var next = iterator.first()
            while (next != BreakIterator.DONE) { boundaries.add(next); next = iterator.next() }
            assertTrue(narrow.lineCount > 1)
            for (line in 0 until narrow.lineCount) {
                assertTrue(boundaries.contains(narrow.getLineStart(line)))
                assertTrue(boundaries.contains(narrow.getLineEnd(line)))
            }
            assertEquals(wide.layoutInput.text, narrow.layoutInput.text)
            assertSame(wide.layoutInput.fontFamilyResolver, narrow.layoutInput.fontFamilyResolver)
            assertEquals(text, source.text)
        }
    }

    @Test fun anywhereIntrinsicUsesTheTrailingEdgeInTheSameNativeParagraph() {
        val measurer = TextMeasurer(createFontFamilyResolver(RuntimeEnvironment.getApplication()), Density(1f), LayoutDirection.Ltr)
        val style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 20.sp)
        val source = AnnotatedString.Builder("WWWWWWWWi").apply {
            addStyle(ParagraphStyle(lineHeight = 28.sp), 8, 9)
        }.toAnnotatedString()
        val native = measurer.measure(source, style, softWrap = false, overflow = TextOverflow.Visible)
        assertEquals(2, native.lineCount)
        assertEquals(8, native.getLineStart(1))
        val nativeInteriorAdvance = native.getHorizontalPosition(2, true) - native.getHorizontalPosition(1, true)
        assertTrue(nativeInteriorAdvance > 0)
        assertEquals(nativeInteriorAdvance, native.getLineRight(0) - native.getHorizontalPosition(7, true), 0f)

        val record = requireNotNull(sourceAnywhereIntrinsicRecord(native.layoutInput))
        assertEquals(nativeInteriorAdvance, record.graphemes.single { it.start == 7 && it.end == 8 }.advance, 0f)
        assertEquals(nativeInteriorAdvance, record.minimum, 0f)
        assertEquals("WWWWWWWWi", source.text)
        assertEquals(listOf(AnnotatedString.Range(ParagraphStyle(lineHeight = 28.sp), 8, 9)), source.paragraphStyles)
    }

    @Test fun anywhereIntrinsicKeepsTheRtlCombiningClusterInItsOwnNativeLine() {
        val measurer = TextMeasurer(createFontFamilyResolver(RuntimeEnvironment.getApplication()), Density(1f), LayoutDirection.Rtl)
        val style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 20.sp)
        val source = AnnotatedString.Builder("ש\u05c1".repeat(4) + "W".repeat(12)).apply {
            addStyle(ParagraphStyle(textDirection = TextDirection.Rtl, textAlign = TextAlign.Right), 0, 8)
            addStyle(ParagraphStyle(textDirection = TextDirection.Ltr, textAlign = TextAlign.Left), 8, length)
        }.toAnnotatedString()
        val native = measurer.measure(source, style, softWrap = false, overflow = TextOverflow.Visible)
        assertEquals(2, native.lineCount)
        assertEquals(8, native.getLineStart(1))
        val leading = native.getHorizontalPosition(6, true)
        val expected = leading - native.getLineLeft(0)
        assertTrue(expected > 0f)
        assertTrue(native.getLineLeft(0) > native.getLineLeft(1))
        val edge = requireNotNull(sourceAnywhereIntrinsicRecord(native.layoutInput)).graphemes.single { it.start == 6 }
        assertEquals(8, edge.end)
        assertEquals(expected, edge.advance, 0f)
    }

    @Test fun anywhereIntrinsicKeepsSplitTerminalClusterWidthsOnTheirNativeLines() {
        val measurer = TextMeasurer(createFontFamilyResolver(RuntimeEnvironment.getApplication()), Density(1f), LayoutDirection.Ltr)
        val style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 20.sp)
        val source = AnnotatedString.Builder("WWWWWWe\u0301").apply {
            addStyle(ParagraphStyle(lineHeight = 28.sp), 7, 8)
        }.toAnnotatedString()
        val native = measurer.measure(source, style, softWrap = false, overflow = TextOverflow.Visible)
        assertEquals(2, native.lineCount)
        assertEquals(7, native.getLineStart(1))
        val leading = native.getHorizontalPosition(6, true)
        val expected = maxOf(native.getLineRight(0) - leading, native.getLineRight(1) - native.getLineLeft(1))
        assertTrue(expected > 0f)
        assertTrue(leading - native.getLineLeft(1) > expected)
        val edge = requireNotNull(sourceAnywhereIntrinsicRecord(native.layoutInput)).graphemes.last()
        assertEquals(6, edge.start)
        assertEquals(source.length, edge.end)
        assertEquals(expected, edge.advance, 0f)
    }
}
