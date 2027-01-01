package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke

internal data class TWElementShapeFill(val brush: Brush, val shape: Shape, val rule: PathFillType?)

internal data class TWElementShapeStroke(val brush: Brush, val shape: Shape, val width: Double)

public fun Modifier.fill(color: Color, shape: Shape = RectangleShape): Modifier =
    fill(SolidColor(color), shape)

public fun Modifier.fill(brush: Brush, shape: Shape = RectangleShape): Modifier =
    shapeFill(brush, shape, null)

public fun Modifier.fill(color: Color, shape: Shape = RectangleShape, evenOdd: Boolean): Modifier =
    fill(SolidColor(color), shape, evenOdd)

public fun Modifier.fill(brush: Brush, shape: Shape = RectangleShape, evenOdd: Boolean): Modifier =
    shapeFill(brush, shape, if (evenOdd) PathFillType.EvenOdd else PathFillType.NonZero)

private fun Modifier.shapeFill(brush: Brush, shape: Shape, rule: PathFillType?): Modifier =
    elementDeclaration(TWResolvedElementRecord.ShapeFill(TWElementShapeFill(brush, shape, rule)))

/** Stroke widths are logical drawing units, independent of the spacing scale. */
public fun Modifier.stroke(
    color: Color,
    width: Number = 1,
    shape: Shape = RectangleShape,
): Modifier = stroke(SolidColor(color), width, shape)

public fun Modifier.stroke(
    brush: Brush,
    width: Number = 1,
    shape: Shape = RectangleShape,
): Modifier {
    val value = finiteNumber(width)
    require(value >= 0) { "Stroke width must be nonnegative" }
    return elementDeclaration(
        TWResolvedElementRecord.ShapeStroke(TWElementShapeStroke(brush, shape, value)),
    )
}

// Keep generic paths as paths: native region shortcuts can discard holes and inner contours.
private fun copyOutline(original: Outline, rule: PathFillType? = null): Outline {
    if (original !is Outline.Generic) return original
    val path =
        Path().apply {
            addPath(original.path)
            fillType = rule ?: original.path.fillType
        }
    return Outline.Generic(path)
}

internal data class TWElementShapePaint(
    val fill: DrawScope.() -> Unit,
    val stroke: DrawScope.() -> Unit,
)

internal fun CacheDrawScope.elementShapePaint(
    fill: TWElementShapeFill?,
    stroke: TWElementShapeStroke?,
    box: Size,
): TWElementShapePaint {
    val fillOutline = fill?.let {
        copyOutline(it.shape.createOutline(box, layoutDirection, this), it.rule)
    }
    val pixelWidth = stroke?.let { nativeFloat(it.width * density) } ?: 0f
    val paintedStroke = stroke?.takeIf { pixelWidth > 0f }
    val strokeOutline = paintedStroke?.let {
        copyOutline(it.shape.createOutline(box, layoutDirection, this))
    }
    val strokeStyle = Stroke(width = pixelWidth, miter = 4f)
    return TWElementShapePaint(
        fill = { if (fillOutline != null) drawOutline(fillOutline, fill.brush) },
        stroke = {
            if (strokeOutline != null)
                drawOutline(strokeOutline, paintedStroke.brush, style = strokeStyle)
        },
    )
}
