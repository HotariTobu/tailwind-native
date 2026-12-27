package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.Alignment
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import kotlin.math.roundToInt

/** Physical fractions plus drawing-point offsets, resolved with the current native density. */
@Composable
fun TW.objectPosition(x: Float = .5f, y: Float = .5f, offsetX: Number = 0, offsetY: Number = 0): TW.ObjectPosition {
    val density = LocalDensity.current.density
    return TW.ObjectPosition(x, y).offsetPixels(nativeFloat(finiteNumber(offsetX) * density),
        nativeFloat(finiteNumber(offsetY) * density))
}
