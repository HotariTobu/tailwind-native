package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * Padding declarations share one box at their first position on this native layout. Native padding
 * and other modifiers retain their original positions and behavior.
 */
internal fun Modifier.paddingDeclaration(
    left: Dp? = null,
    top: Dp? = null,
    right: Dp? = null,
    bottom: Dp? = null,
    start: Dp? = null,
    end: Dp? = null,
): Modifier {
    require(
        listOfNotNull(left, top, right, bottom, start, end).all {
            it.value.isFinite() && it >= 0.dp
        },
    ) {
        "Padding must be finite and nonnegative"
    }
    return elementDeclaration(
        TWResolvedElementRecord.Padding(TWElementPadding(left, top, right, bottom, start, end)),
    )
}
