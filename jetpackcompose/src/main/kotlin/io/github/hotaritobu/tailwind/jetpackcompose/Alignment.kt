package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Alignment
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection

/** Preserve the requested native alignment unless the item exceeds the available axis. */
public fun Alignment.safe(horizontal: Boolean = true, vertical: Boolean = true): Alignment =
    SafeAlignment(this, horizontal, vertical)

private data class SafeAlignment(
    val alignment: Alignment,
    val horizontal: Boolean,
    val vertical: Boolean,
) : Alignment {
    override fun align(size: IntSize, space: IntSize, layoutDirection: LayoutDirection): IntOffset {
        val offset = alignment.align(size, space, layoutDirection)
        return IntOffset(
            if (horizontal && size.width > space.width) {
                if (layoutDirection == LayoutDirection.Rtl) space.width - size.width else 0
            } else offset.x,
            if (vertical && size.height > space.height) 0 else offset.y,
        )
    }
}
