package dev.tailwind.nativeui

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.createFontFamilyResolver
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

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphColumnFlowTest {
    @Test fun perParagraphMinimaUseOriginalFullSourceFontAndCaretGeometry() {
        val raw = "abcdefghij ".repeat(3).trimEnd() + "\n" + "klmnopqrst ".repeat(5).trimEnd()
        val source = AnnotatedString(raw, listOf(AnnotatedString.Range(SpanStyle(fontWeight = FontWeight.Bold), 0, 3)))
        val measurer = TextMeasurer(createFontFamilyResolver(RuntimeEnvironment.getApplication()), Density(1f), LayoutDirection.Ltr)
        val style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 17.sp, lineHeight = 24.sp)
        val reference = measurer.measure(source, style, constraints = Constraints(minWidth = 120, maxWidth = 120))
        assertEquals(8, reference.lineCount)
        val start = raw.indexOf('k')
        val flow = paragraphColumnFlow(measurer, source, style, 380, count = 3, gap = 10,
            fragmentation = TWParagraphFragmentation(widows = 1, orphans = 1),
            fragmentationRanges = listOf(TWParagraphFragmentationRange(start, start + 1, TWParagraphFragmentation(widows = 3, orphans = 2))))
        assertEquals(listOf(0, 0, 0, 1, 1, 2, 2, 2), flow.lines.map { it.column })
        assertEquals(source, flow.layout.layoutInput.text)
        assertEquals(8, reference.lineCount)
        for (line in flow.lines) for (offset in line.start until line.end) {
            assertEquals(reference.getBoundingBox(offset), flow.layout.getBoundingBox(offset))
            assertEquals(reference.getCursorRect(offset).translate(line.translation), flow.caret(offset))
        }
    }
    @Test fun nativeU2028ReferenceRemainsDistinctFromParagraphRangePolicy() {
        // Preserve the original red fixture: Android's native result is two
        // lines here, unlike AppKit. Range policy must not invent extra rows.
        val source = AnnotatedString("😀a\u2028a\u2028a\nb\u2028b\u2028b\u2028b\u2028b")
        val measurer = TextMeasurer(createFontFamilyResolver(RuntimeEnvironment.getApplication()), Density(1f), LayoutDirection.Ltr)
        val style = TextStyle(fontSize = 17.sp, lineHeight = 24.sp)
        val reference = measurer.measure(source, style, constraints = Constraints(minWidth = 120, maxWidth = 120))
        assertEquals(2, reference.lineCount)
        val flow = paragraphColumnFlow(measurer, source, style, 380, count = 3, gap = 10)
        assertEquals(reference.lineCount, flow.lines.size)
        assertEquals(source, flow.layout.layoutInput.text)
    }
    @Test fun crlfSourceParagraphRangesMatchNativePrecomputedText() {
        val source = "😀a\r\nb\n\n"
        val native = android.text.PrecomputedText.create(source,
            android.text.PrecomputedText.Params.Builder(android.text.TextPaint()).build())
        val ranges = (0 until native.paragraphCount).map { native.getParagraphStart(it) until native.getParagraphEnd(it) }
        assertEquals(ranges, sourceParagraphRanges(source).filterNot { it.isEmpty() })
        assertEquals(source, native.toString())
        assertEquals(source.length until source.length, sourceParagraphRanges(source).last())
    }
    @Test fun terminalEmptyParagraphUsesGlobalPolicyWithoutInventingNativeRows() {
        val global = TWParagraphFragmentation(widows = 4, orphans = 3)
        val override = TWParagraphFragmentation(avoidInside = true, widows = 1, orphans = 1)
        val measurer = TextMeasurer(createFontFamilyResolver(RuntimeEnvironment.getApplication()), Density(1f), LayoutDirection.Ltr)
        val style = TextStyle(fontSize = 17.sp, lineHeight = 24.sp)
        for (ending in listOf("", "\n", "\r\n", "\u2029")) for (stem in listOf("", "one two three four five six seven eight nine")) {
            val source = AnnotatedString(stem + ending)
            val ranges = listOf(TWParagraphFragmentationRange(0, source.length, override),
                TWParagraphFragmentationRange(source.length, source.length, TWParagraphFragmentation(avoidInside = true, widows = 9, orphans = 9)))
            val policies = paragraphFragmentationPolicies(source.text, global, ranges)
            if (ending.isNotEmpty() || source.isEmpty()) assertEquals(global, policies[source.length])
            val reference = measurer.measure(source, style, constraints = Constraints(minWidth = 120, maxWidth = 120))
            for (fill in TWColumnFill.entries) for (height in listOf(null, 48)) {
                val flow = paragraphColumnFlow(measurer, source, style, 250, count = 2, gap = 10,
                    fill = fill, height = height, fragmentation = global, fragmentationRanges = ranges)
                assertEquals(source, flow.layout.layoutInput.text)
                assertEquals(reference.lineCount, flow.lines.size)
                assertEquals(source.text, flow.lines.joinToString("") { source.text.substring(it.start, it.end) })
                flow.lines.forEach { line ->
                    assertEquals(reference.getLineStart(line.index), line.start)
                    assertEquals(reference.getLineEnd(line.index), line.end)
                }
                if (flow.lines.last().start == source.length && (ending.isNotEmpty() || source.isEmpty())) {
                    // This is the sourceStart used by paragraphColumnFlow's
                    // mapping for the native terminal row, never the preceding
                    // overridden paragraph's attribute/policy.
                    val mapping = TWParagraphWhitespaceMapping(source, null)
                    assertEquals(source.length, mapping.sourceOffset(flow.lines.last().start))
                    assertEquals(global, policies[mapping.sourceOffset(flow.lines.last().start)])
                }
            }
        }
    }
    @Test fun widowsUseWholeSourceNativeLineRangesWithoutReshaping() {
        val source = AnnotatedString("Native attributed paragraph typography and selection retain the complete continuous source. ".repeat(5))
        val measurer = TextMeasurer(createFontFamilyResolver(RuntimeEnvironment.getApplication()), Density(1f), LayoutDirection.Ltr)
        val style = TextStyle(fontSize = 17.sp, lineHeight = 24.sp)
        val reference = measurer.measure(source, style, constraints = Constraints(minWidth = 120, maxWidth = 120))
        assertTrue(reference.lineCount > 4)
        val capacity = kotlin.math.ceil(reference.getLineBottom(reference.lineCount - 2).toDouble()).toInt()
        val flow = paragraphColumnFlow(measurer, source, style, 250, count = 2, gap = 10,
            fill = TWColumnFill.Auto, height = capacity)
        assertEquals(2, flow.lines.count { it.column == 1 })
        assertEquals(reference.lineCount - 2, flow.lines.count { it.column == 0 })
        assertEquals(source, flow.layout.layoutInput.text)
        for (line in flow.lines) {
            assertEquals(reference.getLineStart(line.index), line.start)
            assertEquals(reference.getLineEnd(line.index), line.end)
            for (offset in line.start until line.end) {
                assertEquals(reference.getBoundingBox(offset), flow.layout.getBoundingBox(offset))
                assertEquals(reference.getCursorRect(offset).translate(line.translation), flow.caret(offset))
            }
        }
    }

    @Test fun nativeContinuousLayoutRetainsSourceAndGeometryAcrossColumns() {
        val raw = "Latin 👩🏽‍💻 café words 日本語の文章 אבגדה العربية words repeat text. ".repeat(5) + "\nLast paragraph"
        val source = AnnotatedString(raw, listOf(AnnotatedString.Range(SpanStyle(fontWeight = FontWeight.Bold, fontSize = 21.sp), 0, 28)))
        for (scale in listOf(1f, 1.5f)) for (direction in LayoutDirection.entries) {
            val measurer = TextMeasurer(createFontFamilyResolver(RuntimeEnvironment.getApplication()), Density(1f, scale), direction)
            val style = TextStyle(fontSize = 17.sp, lineHeight = 23.3.sp)
            val referenceMeasurer = TextMeasurer(createFontFamilyResolver(RuntimeEnvironment.getApplication()), Density(1f, scale), direction, cacheSize = 0)
            val reference = referenceMeasurer.measure(source, style, constraints = Constraints(minWidth = 120, maxWidth = 120), layoutDirection = direction)
            for (fill in TWColumnFill.entries) {
                val plan = paragraphColumnFlow(measurer, source, style, 380, count = 3, gap = 10,
                    fill = fill, height = if (fill == TWColumnFill.Auto) 150 else null, direction = direction)
                assertNotSame(reference, plan.layout)
                assertEquals(source, plan.layout.layoutInput.text)
                assertEquals(reference.lineCount, plan.lines.size)
                assertTrue(plan.run.columns > 1)
                assertEquals(source.text, plan.lines.joinToString("") { source.text.substring(it.start, it.end) })
                plan.lines.forEach { line ->
                    assertEquals(reference.getLineStart(line.index), line.start)
                    assertEquals(reference.getLineEnd(line.index), line.end)
                    assertEquals(reference.getLineTop(line.index), line.nativeTop, 0f)
                    assertEquals(reference.getLineBottom(line.index), line.nativeBottom, 0f)
                    val expectedX = if (direction == LayoutDirection.Rtl) 260 - line.column * 130 else line.column * 130
                    assertEquals(expectedX.toFloat(), line.translation.x, 0f)
                    for (offset in line.start until line.end) {
                        assertEquals(reference.getBidiRunDirection(offset), plan.layout.getBidiRunDirection(offset))
                        assertEquals(reference.getBoundingBox(offset), plan.layout.getBoundingBox(offset))
                        assertEquals(reference.getCursorRect(offset).translate(plan.lineForOffset(offset).translation), plan.caret(offset))
                        val native = reference.getBoundingBox(offset).center
                        val expected = reference.getOffsetForPosition(native).coerceIn(line.start, line.end)
                        assertEquals(expected, plan.offsetAt(native + line.translation, line))
                    }
                    val nativePoint = Offset(40f, (line.nativeTop + line.nativeBottom) / 2)
                    assertEquals(reference.getOffsetForPosition(nativePoint).coerceIn(line.start, line.end),
                        plan.offsetAt(nativePoint + line.translation, line))
                }
                val selected = plan.selection(2, source.length - 3)
                assertTrue(selected.isNotEmpty())
                selected.forEach { (line, path) ->
                    val native = reference.getPathForRange(maxOf(2, line.start), minOf(source.length - 3, line.end)).getBounds()
                    assertEquals(native.translate(line.translation), path.getBounds())
                }
                val blocks = plan.lines.map { TWColumnBlock(kotlin.math.ceil(it.nativeBottom.toDouble()).toInt() - kotlin.math.ceil(it.nativeTop.toDouble()).toInt()) }
                val paragraphs = plan.lines.map { line -> source.text.take(line.start).count { it == '\n' } }
                assertEquals(paragraphFragmentRun(blocks.map { it.height }, paragraphs, 3, fill,
                    if (fill == TWColumnFill.Auto) 150 else null, TWParagraphFragmentation()).placements, plan.run.placements)
                plan.lines.groupBy { it.column }.values.forEach { column ->
                    assertEquals(0f, column.first().nativeTop + column.first().translation.y, 0f)
                    column.forEach { assertEquals(column.first().translation.y, it.translation.y, 0f) }
                }
            }
        }
    }
}
