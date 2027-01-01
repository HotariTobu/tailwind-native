package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.shadow.InnerShadowPainter
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.graphics.toColorLong
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import kotlin.math.ceil
import kotlin.math.max

/** Paints behind content; apply a native background before this modifier. */
public fun Modifier.insetShadow(
    token: TW.InsetShadow,
    color: Color = Color.Black,
    radius: TW.Radius? = null,
): Modifier = insetShadow(token.layers, color, radius)

public fun Modifier.insetShadow(
    layers: List<TW.ShadowLayer>,
    color: Color = Color.Black,
    radius: TW.Radius? = null,
): Modifier =
    elementDeclaration(
        TWResolvedElementRecord.Decoration(
            TWElementDecorationOperation.InsetShadow(
                TWElementBoxShadowParameters(layers, color, radius),
            ),
        ),
    )

internal fun Modifier.insetBoxShadowPaint(parameters: TWBoxShadowParameters): Modifier =
    drawWithCache {
        val layers = parameters.layers
        val color = parameters.color
        val radius = parameters.radius
        val shape =
            if (radius == TW.Radius.Full) RoundedCornerShape(50)
            else RoundedCornerShape(radius.points.dp)
        val brush =
            if (color.colorSpace == ColorSpaces.Srgb) null
            else {
                val wide = color.convert(ColorSpaces.ExtendedSrgb)
                Brush.linearGradient(listOf(wide, wide))
            }
        val drawings =
            layers.asReversed().map { layer ->
                // The native painter contracts corner radii even for negative spread.
                // CSS expands the hole and adjusts small corners proportionally instead.
                if (layer.spread < 0 && radius != TW.Radius.None) {
                    insetCornerMask(layer, color, radius)
                } else {
                    val sigma = layer.blur * density / 2
                    val nativeRadius =
                        if (sigma > 0) max(.001f, (sigma - .5f) / .57735f) / density else 0f
                    val shadow =
                        if (brush == null)
                            Shadow(
                                radius = nativeRadius.dp,
                                color = color,
                                spread = layer.spread.dp,
                                offset = DpOffset(layer.x.dp, layer.y.dp),
                                alpha = layer.opacity,
                            )
                        else
                            Shadow(
                                radius = nativeRadius.dp,
                                brush = brush,
                                spread = layer.spread.dp,
                                offset = DpOffset(layer.x.dp, layer.y.dp),
                                alpha = layer.opacity,
                            )
                    val painter = InnerShadowPainter(shape, shadow)
                    val draw: DrawScope.() -> Unit = { with(painter) { draw(size) } }
                    draw
                }
            }
        onDrawBehind { drawings.forEach { it() } }
    }

private fun CacheDrawScope.insetCornerMask(
    layer: TW.ShadowLayer,
    color: Color,
    radius: TW.Radius,
): DrawScope.() -> Unit {
    if (size.width <= 0 || size.height <= 0) return {}
    val sigma = layer.blur * density / 2
    val padding = ceil(sigma * 4 + 1).toInt()
    val bitmap =
        android.graphics.Bitmap.createBitmap(
            ceil(size.width).toInt() + padding * 2,
            ceil(size.height).toInt() + padding * 2,
            android.graphics.Bitmap.Config.ARGB_8888,
        )
    val spread = layer.spread * density
    val corner = radius.resolved(size, density)
    val hole =
        android.graphics.RectF(
            padding + spread + layer.x * density,
            padding + spread + layer.y * density,
            padding + size.width - spread + layer.x * density,
            padding + size.height - spread + layer.y * density,
        )
    val holeCorner =
        if (radius == TW.Radius.Full) kotlin.math.min(hole.width(), hole.height()) / 2
        else shadowCornerRadius(corner, -spread)
    val mask =
        android.graphics.Path().apply {
            fillType = android.graphics.Path.FillType.EVEN_ODD
            addRect(
                0f,
                0f,
                bitmap.width.toFloat(),
                bitmap.height.toFloat(),
                android.graphics.Path.Direction.CW,
            )
            addRoundRect(hole, holeCorner, holeCorner, android.graphics.Path.Direction.CW)
        }
    val paint =
        android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
            this.color = android.graphics.Color.BLACK
            if (sigma > 0)
                maskFilter =
                    android.graphics.BlurMaskFilter(
                        max(.001f, (sigma - .5f) / .57735f),
                        android.graphics.BlurMaskFilter.Blur.NORMAL,
                    )
        }
    android.graphics.Canvas(bitmap).drawPath(mask, paint)
    val alpha = bitmap.extractAlpha()
    alpha.density = android.graphics.Bitmap.DENSITY_NONE
    bitmap.recycle()
    val tint =
        android.graphics
            .Paint(
                android.graphics.Paint.ANTI_ALIAS_FLAG or android.graphics.Paint.FILTER_BITMAP_FLAG,
            )
            .apply {
                setColor(
                    color
                        .copy(alpha = color.alpha * layer.opacity)
                        .convert(ColorSpaces.ExtendedSrgb)
                        .toColorLong(),
                )
            }
    val outline =
        Path().apply { addRoundRect(RoundRect(Rect(Offset.Zero, size), CornerRadius(corner))) }
    return {
        clipPath(outline) {
            drawIntoCanvas { canvas ->
                canvas.nativeCanvas.drawBitmap(alpha, -padding.toFloat(), -padding.toFloat(), tint)
            }
        }
    }
}
