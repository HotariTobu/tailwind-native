package dev.tailwind.nativeui

import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.Alignment
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import kotlin.math.roundToInt

/** Physical alignment for the standard Image composable's alignment parameter. */
data class ObjectPosition private constructor(val x: Float, val y: Float,
    internal val offsetXPx: Float, internal val offsetYPx: Float) : Alignment {
    constructor(x: Float = .5f, y: Float = .5f) : this(x, y, 0f, 0f)
    internal fun offsetPixels(x: Float, y: Float) = copy(offsetXPx = x, offsetYPx = y)
    init { require(x.isFinite() && y.isFinite() && offsetXPx.isFinite() && offsetYPx.isFinite()) { "Object position must be finite" } }
    override fun align(size: IntSize, space: IntSize, layoutDirection: LayoutDirection): IntOffset =
        IntOffset(((space.width - size.width) * x + offsetXPx).roundToInt(), ((space.height - size.height) * y + offsetYPx).roundToInt())

    companion object {
        val TopLeft = ObjectPosition(0f, 0f)
        val Top = ObjectPosition(.5f, 0f)
        val TopRight = ObjectPosition(1f, 0f)
        val Left = ObjectPosition(0f, .5f)
        val Center = ObjectPosition()
        val Right = ObjectPosition(1f, .5f)
        val BottomLeft = ObjectPosition(0f, 1f)
        val Bottom = ObjectPosition(.5f, 1f)
        val BottomRight = ObjectPosition(1f, 1f)
    }
}

/** Physical fractions plus drawing-point offsets, resolved with the current native density. */
@Composable
fun TW.objectPosition(x: Float = .5f, y: Float = .5f, offsetX: Number = 0, offsetY: Number = 0): ObjectPosition {
    val density = LocalDensity.current.density
    return ObjectPosition(x, y).offsetPixels(nativeFloat(finiteNumber(offsetX) * density),
        nativeFloat(finiteNumber(offsetY) * density))
}
