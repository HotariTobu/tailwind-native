package dev.tailwind.nativeui

import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection

private data class TWRoundedCorners(val topLeft: TW.Radius, val topRight: TW.Radius,
    val bottomRight: TW.Radius, val bottomLeft: TW.Radius, val logical: Boolean) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
        val corners = if (logical && layoutDirection == LayoutDirection.Rtl)
            listOf(topRight, topLeft, bottomLeft, bottomRight)
        else listOf(topLeft, topRight, bottomRight, bottomLeft)
        // A full corner uses the infinite-radius limit of the common scale.
        val hasFull = corners.contains(TW.Radius.Full)
        val radii = corners.map {
            if (hasFull) { if (it == TW.Radius.Full) size.maxDimension.toDouble() else 0.0 }
            else it.points.toDouble() * density.density
        }
        val edges = listOf(size.width, size.height, size.width, size.height)
        var factor = 1.0
        for (index in 0..3) {
            val sum = radii[index] + radii[(index + 1) % 4]
            if (sum > 0) factor = minOf(factor, edges[index] / sum)
        }
        val r = radii.map { (it * factor).toFloat() }
        return Outline.Rounded(RoundRect(0f, 0f, size.width, size.height,
            topLeftCornerRadius = CornerRadius(r[0]), topRightCornerRadius = CornerRadius(r[1]),
            bottomRightCornerRadius = CornerRadius(r[2]), bottomLeftCornerRadius = CornerRadius(r[3])))
    }
}

fun TW.roundedShape(topLeft: TW.Radius = TW.Radius.None, topRight: TW.Radius = TW.Radius.None,
                    bottomRight: TW.Radius = TW.Radius.None, bottomLeft: TW.Radius = TW.Radius.None): Shape =
    TWRoundedCorners(topLeft, topRight, bottomRight, bottomLeft, logical = false)

fun TW.logicalRoundedShape(topStart: TW.Radius = TW.Radius.None, topEnd: TW.Radius = TW.Radius.None,
                           bottomEnd: TW.Radius = TW.Radius.None, bottomStart: TW.Radius = TW.Radius.None): Shape =
    TWRoundedCorners(topStart, topEnd, bottomEnd, bottomStart, logical = true)

internal fun TW.Radius.resolved(size: Size, density: Float): Float =
    minOf(points.toDouble() * density, maxOf(0.0, size.minDimension.toDouble() / 2)).toFloat()
