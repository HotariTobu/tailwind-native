package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection

private data class TWRoundedCorners(
    val topLeft: TW.Radius,
    val topRight: TW.Radius,
    val bottomRight: TW.Radius,
    val bottomLeft: TW.Radius,
    val logical: Boolean,
) : Shape {
    override fun createOutline(
        size: Size,
        layoutDirection: LayoutDirection,
        density: Density,
    ): Outline {
        val corners =
            if (logical && layoutDirection == LayoutDirection.Rtl)
                listOf(topRight, topLeft, bottomLeft, bottomRight)
            else listOf(topLeft, topRight, bottomRight, bottomLeft)
        // A full corner uses the infinite-radius limit of the common scale.
        val hasFull = corners.contains(TW.Radius.Full)
        val radii = corners.map {
            if (hasFull) {
                if (it == TW.Radius.Full) size.maxDimension.toDouble() else 0.0
            } else it.points.toDouble() * density.density
        }
        val edges = listOf(size.width, size.height, size.width, size.height)
        var factor = 1.0
        for (index in 0..3) {
            val sum = radii[index] + radii[(index + 1) % 4]
            if (sum > 0) factor = minOf(factor, edges[index] / sum)
        }
        val r = radii.map { (it * factor).toFloat() }
        return Outline.Rounded(
            RoundRect(
                0f,
                0f,
                size.width,
                size.height,
                topLeftCornerRadius = CornerRadius(r[0]),
                topRightCornerRadius = CornerRadius(r[1]),
                bottomRightCornerRadius = CornerRadius(r[2]),
                bottomLeftCornerRadius = CornerRadius(r[3]),
            ),
        )
    }
}

public fun TW.roundedShape(
    topLeft: TW.Radius = TW.Radius.None,
    topRight: TW.Radius = TW.Radius.None,
    bottomRight: TW.Radius = TW.Radius.None,
    bottomLeft: TW.Radius = TW.Radius.None,
): Shape = TWRoundedCorners(topLeft, topRight, bottomRight, bottomLeft, logical = false)

public fun TW.logicalRoundedShape(
    topStart: TW.Radius = TW.Radius.None,
    topEnd: TW.Radius = TW.Radius.None,
    bottomEnd: TW.Radius = TW.Radius.None,
    bottomStart: TW.Radius = TW.Radius.None,
): Shape = TWRoundedCorners(topStart, topEnd, bottomEnd, bottomStart, logical = true)

internal fun TW.Radius.resolved(size: Size, density: Float): Float =
    minOf(points.toDouble() * density, maxOf(0.0, size.minDimension.toDouble() / 2)).toFloat()

public fun Modifier.roundedTL(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.TL))

public fun Modifier.roundedTL(points: Number): Modifier = roundedTL(cornerRadius(points))

public fun Modifier.roundedTR(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.TR))

public fun Modifier.roundedTR(points: Number): Modifier = roundedTR(cornerRadius(points))

public fun Modifier.roundedBL(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.BL))

public fun Modifier.roundedBL(points: Number): Modifier = roundedBL(cornerRadius(points))

public fun Modifier.roundedBR(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.BR))

public fun Modifier.roundedBR(points: Number): Modifier = roundedBR(cornerRadius(points))

public fun Modifier.roundedSS(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.SS))

public fun Modifier.roundedSS(points: Number): Modifier = roundedSS(cornerRadius(points))

public fun Modifier.roundedSE(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.SE))

public fun Modifier.roundedSE(points: Number): Modifier = roundedSE(cornerRadius(points))

public fun Modifier.roundedES(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.ES))

public fun Modifier.roundedES(points: Number): Modifier = roundedES(cornerRadius(points))

public fun Modifier.roundedEE(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.EE))

public fun Modifier.roundedEE(points: Number): Modifier = roundedEE(cornerRadius(points))

public fun Modifier.roundedT(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.TL, TWCorner.TR))

public fun Modifier.roundedT(points: Number): Modifier = roundedT(cornerRadius(points))

public fun Modifier.roundedB(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.BL, TWCorner.BR))

public fun Modifier.roundedB(points: Number): Modifier = roundedB(cornerRadius(points))

public fun Modifier.roundedL(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.TL, TWCorner.BL))

public fun Modifier.roundedL(points: Number): Modifier = roundedL(cornerRadius(points))

public fun Modifier.roundedR(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.TR, TWCorner.BR))

public fun Modifier.roundedR(points: Number): Modifier = roundedR(cornerRadius(points))

public fun Modifier.roundedS(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.SS, TWCorner.ES))

public fun Modifier.roundedS(points: Number): Modifier = roundedS(cornerRadius(points))

public fun Modifier.roundedE(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.SE, TWCorner.EE))

public fun Modifier.roundedE(points: Number): Modifier = roundedE(cornerRadius(points))

private fun cornerRadius(points: Number): TW.Radius {
    val value = finiteNumber(points)
    require(value >= 0) { "Corner radius must be nonnegative" }
    return TW.Radius(value)
}
