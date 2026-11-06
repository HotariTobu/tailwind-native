package dev.tailwind.nativeui

import org.junit.Assert.assertEquals
import org.junit.Test

class ParagraphFragmentationTest {
    @Test fun balancingRaisesHeightBeforeRelaxingParagraphConstraints() {
        val kept = paragraphFragmentRun(List(5) { 10 }, List(5) { 0 }, 3, TWColumnFill.Balance,
            null, TWParagraphFragmentation(avoidInside = true))
        assertEquals(1, kept.columns)
        assertEquals(50, kept.height)
        val minimum = paragraphFragmentRun(List(5) { 10 }, List(5) { 0 }, 3, TWColumnFill.Balance,
            null, TWParagraphFragmentation())
        assertEquals(listOf(0, 0, 0, 1, 1), minimum.placements.map { it.column })
        assertEquals(30, minimum.height)
    }
    @Test fun keepsWholeParagraphWhenItFitsAnEmptyColumn() {
        val run = paragraphFragmentRun(listOf(10, 10, 10, 10, 10), listOf(0, 0, 1, 1, 1),
            2, TWColumnFill.Auto, 40, TWParagraphFragmentation(avoidInside = true))
        assertEquals(listOf(0, 0, 1, 1, 1), run.placements.map { it.column })
    }
    @Test fun widowsMoveBoundaryBackAndOrphansMoveParagraph() {
        val run = paragraphFragmentRun(List(8) { 10 }, listOf(0, 0, 0, 1, 1, 1, 1, 1),
            2, TWColumnFill.Auto, 40, TWParagraphFragmentation())
        assertEquals(listOf(0, 0, 0, 1, 1, 1, 2, 2), run.placements.map { it.column })
    }
    @Test fun oversizedKeepRelaxesWithoutDroppingLines() {
        val run = paragraphFragmentRun(List(9) { 10 }, List(9) { 0 }, 2, TWColumnFill.Auto, 40,
            TWParagraphFragmentation(avoidInside = true))
        assertEquals(listOf(0, 0, 0, 0, 1, 1, 1, 2, 2), run.placements.map { it.column })
    }
    @Test fun impossibleMinimumStillMakesProgress() {
        val run = paragraphFragmentRun(List(4) { 10 }, List(4) { 0 }, 2, TWColumnFill.Auto, 5,
            TWParagraphFragmentation(widows = 8, orphans = 8))
        assertEquals(listOf(0, 1, 2, 3), run.placements.map { it.column })
    }
}
