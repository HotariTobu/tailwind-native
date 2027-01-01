package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import kotlin.math.ceil
import kotlin.math.floor

/** Geometry only: no selection controller or independently re-laid source fragments. */
internal data class TWParagraphColumnLine(
    val index: Int,
    val start: Int,
    val end: Int,
    val column: Int,
    val nativeTop: Float,
    val nativeBottom: Float,
    val translation: Offset,
)

internal class TWParagraphColumnFlow(
    layout: TextLayoutResult?,
    val width: Int,
    val geometry: TWColumnGeometry,
    val run: TWColumnRun,
    val lines: List<TWParagraphColumnLine>,
    val whitespaceMapping: TWParagraphWhitespaceMapping? = null,
    val physicalBounds: Rect? = null,
    val nativeSource: TWNativeSpannedParagraph? = null,
    val nativeText: TWNativeColumnText? = nativeSource,
) {
    private val composeLayout = layout
    val layout: TextLayoutResult
        get() =
            checkNotNull(composeLayout) {
                "Original Spanned source uses its native geometry packet"
            }

    val displayedText: AnnotatedString
        get() = nativeText?.annotated ?: layout.layoutInput.text

    fun wordBoundary(offset: Int) =
        nativeText?.wordBoundary(offset) ?: layout.getWordBoundary(offset)

    fun lineForOffset(offset: Int): TWParagraphColumnLine =
        lines[nativeText?.lineForOffset(offset) ?: layout.getLineForOffset(offset)]

    fun lineForVerticalPosition(y: Float): Int =
        nativeText?.lineForVerticalPosition(y) ?: layout.getLineForVerticalPosition(y)

    fun paragraphDirection(offset: Int) =
        nativeText?.paragraphDirection(offset) ?: layout.getParagraphDirection(offset)

    fun bidiRunDirection(offset: Int) =
        nativeText?.direction(offset) ?: layout.getBidiRunDirection(offset)

    fun horizontal(offset: Int, primary: Boolean) =
        nativeText?.horizontal(offset, primary) ?: layout.getHorizontalPosition(offset, primary)

    fun characterBounds(offset: Int): Rect =
        (nativeText?.characterBounds(offset) ?: layout.getBoundingBox(offset)).translate(
            lineForOffset(offset).translation,
        )

    fun caret(offset: Int): Rect =
        (nativeText?.caret(offset) ?: layout.getCursorRect(offset)).translate(
            lineForOffset(offset).translation,
        )

    fun offsetAt(position: Offset, line: TWParagraphColumnLine): Int =
        nativeText?.offset(line.index, position.x - line.translation.x)
            ?: layout
                .getOffsetForPosition(position - line.translation)
                .coerceIn(line.start, line.end)

    /** Native selection paths partitioned by line ranges, translated without re-shaping. */
    fun selection(start: Int, end: Int): List<Pair<TWParagraphColumnLine, Path>> {
        require(start in 0..displayedText.length && end in 0..displayedText.length)
        val low = minOf(start, end)
        val high = maxOf(start, end)
        return lines.mapNotNull { line ->
            val from = maxOf(low, line.start)
            val to = minOf(high, line.end)
            if (from >= to) null
            else
                line to
                    (nativeText?.selection(line.index, from, to)
                            ?: layout.getPathForRange(from, to))
                        .apply { translate(line.translation) }
        }
    }
}

internal fun paragraphColumnFlow(
    measurer: TextMeasurer,
    text: AnnotatedString,
    style: TextStyle,
    width: Int,
    count: Int? = null,
    preferredWidth: Int? = null,
    gap: Int = 0,
    fill: TW.ColumnFill = TW.ColumnFill.Balance,
    height: Int? = null,
    direction: LayoutDirection = LayoutDirection.Ltr,
    whitespace: TW.ParagraphWhitespace? = null,
    fragmentation: TW.ParagraphFragmentation = TW.ParagraphFragmentation(),
    fragmentationRanges: List<TW.ParagraphFragmentationRange> = emptyList(),
    tabSize: TW.TabSize? = null,
    density: Density = Density(1f),
): TWParagraphColumnFlow {
    require(width >= 0 && gap >= 0 && (count == null || count > 0))
    require(preferredWidth == null || preferredWidth >= 0)
    val geometry = columnGeometry(width, count, preferredWidth, gap)
    val display = paragraphWhitespaceText(text, whitespace)
    val mapping = TWParagraphWhitespaceMapping(text, whitespace)
    val placeholders =
        paragraphTabPlaceholders(measurer, display, style, direction, density, whitespace, tabSize)
    val layout =
        measurer.measure(
            display,
            style,
            softWrap = whitespace == null || whitespace.wraps,
            overflow =
                if (whitespace == null) androidx.compose.ui.text.style.TextOverflow.Clip
                else androidx.compose.ui.text.style.TextOverflow.Visible,
            constraints = Constraints(minWidth = geometry.width, maxWidth = geometry.width),
            layoutDirection = direction,
            placeholders = placeholders,
        )
    val blocks =
        (0 until layout.lineCount).map { line ->
            TWColumnBlock(
                ceil(layout.getLineBottom(line).toDouble()).toInt() -
                    ceil(layout.getLineTop(line).toDouble()).toInt(),
            )
        }
    var paragraph = 0
    var scanned = 0
    val paragraphIds =
        (0 until layout.lineCount).map { line ->
            while (scanned < layout.getLineStart(line)) {
                val character = display.text[scanned]
                if (
                    character == '\r' ||
                        character == '\u2029' ||
                        (character == '\n' && (scanned == 0 || display.text[scanned - 1] != '\r'))
                )
                    paragraph++
                scanned++
            }
            paragraph
        }
    val sourcePolicies =
        paragraphFragmentationPolicies(text.text, fragmentation, fragmentationRanges)
    val sourceParagraphs = sourceParagraphRanges(text.text)
    val nativeParagraphs = sourceParagraphRanges(display.text)
    var sourceParagraphIndex = 0
    val policies =
        paragraphIds.distinct().associateWith { id ->
            val sourceOffset = mapping.sourceOffset(nativeParagraphs[id].first)
            while (
                sourceParagraphIndex + 1 < sourceParagraphs.size &&
                    sourceParagraphs[sourceParagraphIndex + 1].first <= sourceOffset
            ) sourceParagraphIndex++
            val sourceStart = sourceParagraphs[sourceParagraphIndex].first
            sourcePolicies.getValue(sourceStart)
        }
    val run =
        paragraphFragmentRun(
            blocks.map { it.height },
            paragraphIds,
            geometry.count,
            fill,
            height,
            fragmentation,
            policies,
        )
    val origins = mutableMapOf<Int, Float>()
    val lines =
        run.placements.mapIndexed { index, placement ->
            val x = placement.column * (geometry.width + gap)
            val physicalX = if (direction == LayoutDirection.Rtl) width - geometry.width - x else x
            val top = layout.getLineTop(index)
            TWParagraphColumnLine(
                index,
                layout.getLineStart(index),
                layout.getLineEnd(index),
                placement.column,
                top,
                layout.getLineBottom(index),
                Offset(physicalX.toFloat(), -origins.getOrPut(placement.column) { top }),
            )
        }
    val nativeHeight =
        lines.maxOfOrNull { ceil((it.nativeBottom + it.translation.y).toDouble()).toInt() } ?: 0
    if (whitespace == null)
        return TWParagraphColumnFlow(
            layout,
            width,
            geometry,
            run.copy(height = nativeHeight),
            lines,
            mapping,
        )
    var left = 0f
    var top = 0f
    var right = width.toFloat()
    var bottom = nativeHeight.toFloat()
    for (line in lines) for (index in line.start until line.end) {
        val bounds = layout.getBoundingBox(index).translate(line.translation)
        left = minOf(left, bounds.left)
        top = minOf(top, bounds.top)
        right = maxOf(right, bounds.right)
        bottom = maxOf(bottom, bounds.bottom)
    }
    val physical = Rect(floor(left), floor(top), ceil(right), ceil(bottom))
    val origin = Offset(-physical.left, -physical.top)
    return TWParagraphColumnFlow(
        layout,
        width,
        geometry,
        run.copy(height = nativeHeight),
        lines.map { it.copy(translation = it.translation + origin) },
        mapping,
        physical,
    )
}
