package dev.tailwind.nativeui

import org.junit.Assert.*
import org.junit.Test

class ParagraphFragmentationRangeTest {
    @Test fun utf16IntersectionIncludesSeparatorsAndEmptyRangesDoNothing() {
        val text = "😀a\r\nb\u2028c\u2029\n"
        val global = TWParagraphFragmentation()
        val keep = TWParagraphFragmentation(avoidInside = true)
        val minimum = TWParagraphFragmentation(widows = 3, orphans = 1)
        assertEquals(listOf(0 until 5, 5 until 9, 9 until 10, 10 until 10), sourceParagraphRanges(text))
        val policies = paragraphFragmentationPolicies(text, global, listOf(
            TWParagraphFragmentationRange(1, 2, keep), // Inside the emoji's UTF-16 pair.
            TWParagraphFragmentationRange(4, 5, minimum), // LF of CRLF overrides the first paragraph.
            TWParagraphFragmentationRange(8, 9, keep), // U+2029 belongs to the paragraph it terminates.
            TWParagraphFragmentationRange(9, 10, minimum),
            TWParagraphFragmentationRange(10, 10, keep)))
        assertEquals(mapOf(0 to minimum, 5 to keep, 9 to minimum, 10 to global), policies)
        assertEquals(mapOf(0 to keep, 5 to global, 9 to global, 10 to global),
            paragraphFragmentationPolicies(text, global, listOf(TWParagraphFragmentationRange(1, 2, keep))))
    }

    @Test fun mixedParagraphPoliciesPreserveGlobalFallbackAndStrictBalancing() {
        val global = TWParagraphFragmentation(widows = 1, orphans = 1)
        val run = paragraphFragmentRun(List(8) { 10 }, listOf(0, 0, 0, 1, 1, 1, 1, 1),
            3, TWColumnFill.Balance, null, global, mapOf(1 to TWParagraphFragmentation(widows = 3, orphans = 2)))
        assertEquals(listOf(0, 0, 0, 1, 1, 2, 2, 2), run.placements.map { it.column })
        val kept = paragraphFragmentRun(List(10) { 10 }, List(5) { 0 } + List(5) { 1 },
            3, TWColumnFill.Balance, null, global, mapOf(0 to TWParagraphFragmentation(avoidInside = true)))
        assertEquals(50, kept.height)
        assertEquals(2, kept.columns)
    }

    @Test(expected = IllegalArgumentException::class) fun outOfBoundsRangeIsRejected() {
        paragraphFragmentationPolicies("x", TWParagraphFragmentation(),
            listOf(TWParagraphFragmentationRange(0, 2, TWParagraphFragmentation())))
    }
    @Test(expected = IllegalArgumentException::class) fun negativeRangeIsRejected() {
        TWParagraphFragmentationRange(-1, 1, TWParagraphFragmentation())
    }
    @Test(expected = IllegalArgumentException::class) fun reversedRangeIsRejected() {
        TWParagraphFragmentationRange(2, 1, TWParagraphFragmentation())
    }
}
