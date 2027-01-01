package io.github.hotaritobu.tailwind.jetpackcompose

import android.text.TextDirectionHeuristics
import android.text.TextPaint
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import kotlin.math.ceil
import kotlin.math.floor

/**
 * Flows an original native styled source through the selectable read-only column owner. The
 * source's actual spans, glyph fonts, links, and attachment draw owners stay native.
 */
@Composable
public fun TW.Columns(
    source: CharSequence,
    nativePaint: TextPaint,
    modifier: Modifier = Modifier,
    count: Int? = null,
    columnWidth: Dp? = null,
    columnGap: Dp? = null,
    fill: TW.ColumnFill = TW.ColumnFill.Balance,
) {
    require(count == null || count > 0)
    require(columnWidth == null || (columnWidth.value.isFinite() && columnWidth.value >= 0))
    require(columnGap == null || (columnGap.value.isFinite() && columnGap.value >= 0))
    val density = LocalDensity.current
    val direction = LocalLayoutDirection.current
    BoxWithConstraints(modifier) {
        val gap =
            with(density) {
                columnGap?.roundToPx() ?: ceil(nativePaint.textSize.toDouble()).toInt()
            }
        val preferred = with(density) { columnWidth?.roundToPx() }
        val natural =
            if (constraints.hasBoundedWidth) constraints.maxWidth
            else {
                val single =
                    preferred
                        ?: ceil(android.text.Layout.getDesiredWidth(source, nativePaint).toDouble())
                            .toInt()
                (single.toLong() * (count ?: 1) + gap.toLong() * ((count ?: 1) - 1))
                    .coerceAtMost((Constraints.Infinity - 1).toLong())
                    .toInt()
            }
        val flow =
            nativeSpannedColumnFlow(
                source,
                nativePaint,
                constraints.constrainWidth(natural),
                count,
                preferred,
                gap,
                fill,
                if (constraints.hasBoundedHeight) constraints.maxHeight else null,
                direction,
            )
        val physical = flow.physicalBounds!!
        val surfaceModifier = Modifier.layout { measurable, limits ->
            val placeable =
                measurable.measure(
                    Constraints.fixed(physical.width.toInt(), physical.height.toInt()),
                )
            layout(limits.constrainWidth(flow.width), limits.constrainHeight(flow.run.height)) {
                placeable.place(physical.left.toInt(), physical.top.toInt())
            }
        }
        ParagraphColumnSurface(flow = flow, modifier = surfaceModifier)
    }
}

internal fun nativeSpannedColumnFlow(
    source: CharSequence,
    nativePaint: TextPaint,
    width: Int,
    count: Int? = null,
    preferredWidth: Int? = null,
    gap: Int = 0,
    fill: TW.ColumnFill = TW.ColumnFill.Balance,
    height: Int? = null,
    direction: LayoutDirection = LayoutDirection.Ltr,
): TWParagraphColumnFlow {
    val geometry = columnGeometry(width, count, preferredWidth, gap)
    val native =
        TWNativeSpannedParagraph(
            source,
            nativePaint,
            geometry.width,
            if (direction == LayoutDirection.Rtl) TextDirectionHeuristics.FIRSTSTRONG_RTL
            else TextDirectionHeuristics.FIRSTSTRONG_LTR,
        )
    val blocks =
        (0 until native.lineCount).map {
            TWColumnBlock((native.bottom(it) - native.top(it)).toInt())
        }
    val run = columnRun(blocks, geometry.count, fill, height)
    val origins = mutableMapOf<Int, Float>()
    val lines =
        run.placements.mapIndexed { index, placement ->
            val x = placement.column * (geometry.width + gap)
            val physicalX = if (direction == LayoutDirection.Rtl) width - geometry.width - x else x
            val top = native.top(index)
            TWParagraphColumnLine(
                index,
                native.start(index),
                native.end(index),
                placement.column,
                top,
                native.bottom(index),
                Offset(physicalX.toFloat(), -origins.getOrPut(placement.column) { top }),
            )
        }
    val nativeHeight =
        lines.maxOfOrNull { ceil((it.nativeBottom + it.translation.y).toDouble()).toInt() } ?: 0
    val union =
        lines.fold(Rect(0f, 0f, width.toFloat(), nativeHeight.toFloat())) { bounds, line ->
            unionSpannedBounds(
                bounds,
                native.physicalBounds(line.index).translate(line.translation),
            )
        }
    val physical = Rect(floor(union.left), floor(union.top), ceil(union.right), ceil(union.bottom))
    val origin = Offset(-physical.left, -physical.top)
    return TWParagraphColumnFlow(
        null,
        width,
        geometry,
        run.copy(height = nativeHeight),
        lines.map { it.copy(translation = it.translation + origin) },
        physicalBounds = physical,
        nativeSource = native,
    )
}
