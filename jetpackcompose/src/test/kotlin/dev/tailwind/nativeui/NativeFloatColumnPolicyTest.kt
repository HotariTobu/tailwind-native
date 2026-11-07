package dev.tailwind.nativeui

import android.graphics.Typeface
import android.text.SpannedString
import android.text.StaticLayout
import android.text.TextPaint
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeFloatColumnPolicyTest {
    private val source = SpannedString("aa bb cc dd ee ff gg hh ii jj")
    private val paint = TextPaint().apply { textSize = 16f; typeface = Typeface.MONOSPACE }
    private val width = 120

    private fun native(vararg left: Int): StaticLayout =
        StaticLayout.Builder.obtain(source, 0, source.length, TextPaint().apply { set(paint) }, width)
            .setIncludePad(false).setUseLineSpacingFromFallbacks(true)
            .setIndents(left.takeIf { it.isNotEmpty() }, null).build()

    private fun assertNativeRows(actual: TWNativeFloatColumnProjection, expected: StaticLayout) {
        assertSame(source, actual.packet.source)
        assertEquals(expected.lineCount, actual.rows.size)
        assertEquals(source.toString(), actual.rows.joinToString("") { source.subSequence(it.native.start, it.native.end).toString() })
        actual.rows.forEach { row ->
            val line = row.native.index
            assertEquals(expected.getLineStart(line), row.native.start)
            assertEquals(expected.getLineEnd(line), row.native.end)
            assertEquals(expected.getLineBaseline(line), row.native.baseline)
            assertEquals(expected.getPrimaryHorizontal(row.native.start) + row.x, actual.caret(row.native.start).left, 0f)
        }
    }

    @Test fun widowPolicyReflowsTheActualWiderNativeContinuation() {
        val wide = native()
        val cap = wide.height
        val bands = listOf(TWNativeFloatColumnBand(0, 0, cap, left = width / 2))
        val raw = nativeFloatColumnProjection(source, paint, width, 250, 10, cap, bands)
            as TWNativeFloatProjectionResult.Ready
        assertEquals(3, wide.lineCount)
        assertEquals(listOf(0, 0, 0, 1), raw.projection.rows.map { it.column })
        assertNativeRows(raw.projection, native(60, 60, 60, 0))
        val corrected = nativeFloatColumnProjection(source, paint, width, 250, 10, cap, bands,
            fragmentation = TWParagraphFragmentation(), strict = true) as TWNativeFloatProjectionResult.Ready
        assertEquals(listOf(0, 0, 1, 1), corrected.projection.rows.map { it.column })
        assertNativeRows(corrected.projection, native(60, 60, 0))
    }

    @Test fun sourceRangeKeepMovesOneWholeNativeParagraphToTheNextColumn() {
        val wide = native()
        val bands = listOf(TWNativeFloatColumnBand(0, 0, wide.height, left = width / 2))
        val kept = nativeFloatColumnProjection(source, paint, width, 250, 10, wide.height, bands,
            fragmentation = TWParagraphFragmentation(),
            fragmentationRanges = listOf(TWParagraphFragmentationRange(7, 8, TWParagraphFragmentation(avoidInside = true))),
            strict = true) as TWNativeFloatProjectionResult.Ready
        assertEquals(listOf(1, 1, 1), kept.projection.rows.map { it.column })
        assertNativeRows(kept.projection, wide)
    }

    @Test fun strictBalanceRejectsIllegalMinimaWhileImposedHeightMakesProgress() {
        val wide = native()
        val cap = wide.getLineBottom(0)
        val policy = TWParagraphFragmentation()
        assertEquals(TWNativeFloatProjectionResult.IllegalBreak,
            nativeFloatColumnProjection(source, paint, width, 250, 10, cap, emptyList(), fragmentation = policy, strict = true))
        val imposed = nativeFloatColumnProjection(source, paint, width, 250, 10, cap, emptyList(), fragmentation = policy)
            as TWNativeFloatProjectionResult.Ready
        assertEquals(listOf(0, 1, 2), imposed.projection.rows.map { it.column })
        assertNativeRows(imposed.projection, wide)
    }
}
