@file:OptIn(androidx.compose.foundation.layout.ExperimentalGridApi::class)

package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.GridConfigurationScope
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp

fun TW.gap(value: Number): Arrangement.HorizontalOrVertical = Arrangement.spacedBy(spacing(value))

fun GridConfigurationScope.gridCols(count: Int) {
    require(count > 0) { "Grid columns must be positive" }
    repeat(count) { column(minmax(0.dp, 1.fr)) }
}

fun GridConfigurationScope.gridRows(count: Int) {
    require(count > 0) { "Grid rows must be positive" }
    repeat(count) { row(minmax(0.dp, 1.fr)) }
}

fun GridConfigurationScope.gap(value: Number) {
    gap(TW.spacing(value))
}

fun GridConfigurationScope.gapX(value: Number) {
    columnGap(TW.spacing(value))
}

fun GridConfigurationScope.gapY(value: Number) {
    rowGap(TW.spacing(value))
}

/**
 * Signed spacing units; keeps the original layout slot. Logical edges override their physical
 * counterparts.
 */
fun Modifier.relativeInset(
    top: Number? = null,
    right: Number? = null,
    bottom: Number? = null,
    left: Number? = null,
    start: Number? = null,
    end: Number? = null,
): Modifier {
    val t = top?.let(TW::signedSpacing)
    val r = right?.let(TW::signedSpacing)
    val b = bottom?.let(TW::signedSpacing)
    val l = left?.let(TW::signedSpacing)
    val s = start?.let(TW::signedSpacing)
    val e = end?.let(TW::signedSpacing)
    return composed {
        val ltr = LocalLayoutDirection.current == LayoutDirection.Ltr
        val leading = (if (ltr) s else e) ?: l
        val trailing = (if (ltr) e else s) ?: r
        val x =
            if (ltr) leading ?: trailing?.let { -it } ?: 0.dp
            else trailing?.let { -it } ?: leading ?: 0.dp
        absoluteOffset(x = x, y = t ?: b?.let { -it } ?: 0.dp)
    }
}
