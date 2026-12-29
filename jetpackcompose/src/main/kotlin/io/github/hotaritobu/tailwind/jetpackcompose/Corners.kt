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

fun TW.roundedShape(
    topLeft: TW.Radius = TW.Radius.None,
    topRight: TW.Radius = TW.Radius.None,
    bottomRight: TW.Radius = TW.Radius.None,
    bottomLeft: TW.Radius = TW.Radius.None,
): Shape = TWRoundedCorners(topLeft, topRight, bottomRight, bottomLeft, logical = false)

fun TW.logicalRoundedShape(
    topStart: TW.Radius = TW.Radius.None,
    topEnd: TW.Radius = TW.Radius.None,
    bottomEnd: TW.Radius = TW.Radius.None,
    bottomStart: TW.Radius = TW.Radius.None,
): Shape = TWRoundedCorners(topStart, topEnd, bottomEnd, bottomStart, logical = true)

internal fun TW.Radius.resolved(size: Size, density: Float): Float =
    minOf(points.toDouble() * density, maxOf(0.0, size.minDimension.toDouble() / 2)).toFloat()

fun Modifier.roundedTL(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.TL))

fun Modifier.roundedTL(points: Number): Modifier = roundedTL(cornerRadius(points))

fun Modifier.roundedTR(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.TR))

fun Modifier.roundedTR(points: Number): Modifier = roundedTR(cornerRadius(points))

fun Modifier.roundedBL(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.BL))

fun Modifier.roundedBL(points: Number): Modifier = roundedBL(cornerRadius(points))

fun Modifier.roundedBR(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.BR))

fun Modifier.roundedBR(points: Number): Modifier = roundedBR(cornerRadius(points))

fun Modifier.roundedSS(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.SS))

fun Modifier.roundedSS(points: Number): Modifier = roundedSS(cornerRadius(points))

fun Modifier.roundedSE(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.SE))

fun Modifier.roundedSE(points: Number): Modifier = roundedSE(cornerRadius(points))

fun Modifier.roundedES(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.ES))

fun Modifier.roundedES(points: Number): Modifier = roundedES(cornerRadius(points))

fun Modifier.roundedEE(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.EE))

fun Modifier.roundedEE(points: Number): Modifier = roundedEE(cornerRadius(points))

fun Modifier.roundedT(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.TL, TWCorner.TR))

fun Modifier.roundedT(points: Number): Modifier = roundedT(cornerRadius(points))

fun Modifier.roundedB(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.BL, TWCorner.BR))

fun Modifier.roundedB(points: Number): Modifier = roundedB(cornerRadius(points))

fun Modifier.roundedL(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.TL, TWCorner.BL))

fun Modifier.roundedL(points: Number): Modifier = roundedL(cornerRadius(points))

fun Modifier.roundedR(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.TR, TWCorner.BR))

fun Modifier.roundedR(points: Number): Modifier = roundedR(cornerRadius(points))

fun Modifier.roundedS(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.SS, TWCorner.ES))

fun Modifier.roundedS(points: Number): Modifier = roundedS(cornerRadius(points))

fun Modifier.roundedE(radius: TW.Radius = TW.Radius.Sm): Modifier =
    roundedDeclaration(radius, setOf(TWCorner.SE, TWCorner.EE))

fun Modifier.roundedE(points: Number): Modifier = roundedE(cornerRadius(points))

private fun cornerRadius(points: Number): TW.Radius {
    val value = finiteNumber(points)
    require(value >= 0) { "Corner radius must be nonnegative" }
    return TW.Radius(value)
}
