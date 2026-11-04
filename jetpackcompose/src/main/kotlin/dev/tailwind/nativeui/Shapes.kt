package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke

fun Modifier.fill(color: Color, shape: Shape = RectangleShape): Modifier = shapeFill(SolidColor(color), shape, null)
fun Modifier.fill(brush: Brush, shape: Shape = RectangleShape): Modifier = shapeFill(brush, shape, null)

fun Modifier.fill(color: Color, shape: Shape = RectangleShape, evenOdd: Boolean): Modifier =
    fill(SolidColor(color), shape, evenOdd)

fun Modifier.fill(brush: Brush, shape: Shape = RectangleShape, evenOdd: Boolean): Modifier =
    shapeFill(brush, shape, if (evenOdd) PathFillType.EvenOdd else PathFillType.NonZero)

private fun Modifier.shapeFill(brush: Brush, shape: Shape, rule: PathFillType?): Modifier = drawWithCache {
    val outline = copyOutline(shape.createOutline(size, layoutDirection, this), rule)
    onDrawBehind { drawOutline(outline, brush) }
}

// Keep generic paths as paths: native region shortcuts can discard holes and inner contours.
private fun copyOutline(original: Outline, rule: PathFillType? = null): Outline {
    if (original !is Outline.Generic) return original
    val path = Path().apply {
        addPath(original.path)
        fillType = rule ?: original.path.fillType
    }
    return Outline.Generic(path)
}

/** Stroke widths are logical drawing units, independent of the spacing scale. */
fun Modifier.stroke(color: Color, width: Number = 1, shape: Shape = RectangleShape): Modifier =
    stroke(SolidColor(color), width, shape)

fun Modifier.stroke(brush: Brush, width: Number = 1, shape: Shape = RectangleShape): Modifier {
    val value = finiteNumber(width)
    require(value >= 0) { "Stroke width must be nonnegative" }
    return drawWithCache {
        val outline = copyOutline(shape.createOutline(size, layoutDirection, this))
        val stroke = Stroke(width = nativeFloat(value * density), miter = 4f)
        onDrawWithContent {
            drawContent()
            if (value > 0) drawOutline(outline, brush, style = stroke)
        }
    }
}
