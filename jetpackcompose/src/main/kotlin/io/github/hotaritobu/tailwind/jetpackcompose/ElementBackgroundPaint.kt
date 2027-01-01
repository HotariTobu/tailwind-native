package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection

internal data class TWElementBackgroundBoxes(
    val origin: TW.BackgroundBox = TW.BackgroundBox.Padding,
    val clip: TW.BackgroundBox = TW.BackgroundBox.Border,
    val border: PaddingValues? = null,
    val padding: PaddingValues? = null,
    val clipShape: Shape = RectangleShape,
)

internal data class TWElementBackgroundColor(val color: Color, val boxes: TWElementBackgroundBoxes)

internal sealed interface TWElementGradient {
    data class Linear(val angle: Double) : TWElementGradient

    data class Radial(val center: Offset, val shape: TW.RadialShape) : TWElementGradient

    data class Conic(val center: Offset, val angle: Float) : TWElementGradient
}

internal sealed interface TWElementBackgroundLayer {
    data class Image(
        val image: ImageBitmap,
        val sizing: TW.BackgroundSize,
        val position: TW.ObjectPosition,
        val repeatX: TW.BackgroundAxisRepeat,
        val repeatY: TW.BackgroundAxisRepeat,
        val quality: FilterQuality,
        val attachment: TW.BackgroundAttachment,
        val boxes: TWElementBackgroundBoxes,
    ) : TWElementBackgroundLayer

    data class Gradient(
        val stops: List<Pair<Float, Color>>,
        val kind: TWElementGradient,
        val interpolation: TW.GradientInterpolation,
        val boxes: TWElementBackgroundBoxes,
    ) : TWElementBackgroundLayer
}

/** Native geometry is authoritative unless an individual inset argument was explicit. */
internal fun Density.elementBackgroundRect(
    geometry: TWElementGeometry,
    box: TW.BackgroundBox,
    overrides: TWElementBackgroundBoxes,
    direction: LayoutDirection,
): Rect {
    val outer = geometry.borderBox
    if (box == TW.BackgroundBox.Border) return outer
    fun PaddingValues.values() =
        listOf(
                calculateLeftPadding(direction),
                calculateTopPadding(),
                calculateRightPadding(direction),
                calculateBottomPadding(),
            )
            .map { it.value.toDouble() * density }
    val b =
        overrides.border?.values()
            ?: listOf(
                (geometry.paddingBox.left - outer.left).toDouble(),
                (geometry.paddingBox.top - outer.top).toDouble(),
                (outer.right - geometry.paddingBox.right).toDouble(),
                (outer.bottom - geometry.paddingBox.bottom).toDouble(),
            )
    val p =
        overrides.padding?.values()
            ?: listOf(
                (geometry.contentBox.left - geometry.paddingBox.left).toDouble(),
                (geometry.contentBox.top - geometry.paddingBox.top).toDouble(),
                (geometry.paddingBox.right - geometry.contentBox.right).toDouble(),
                (geometry.paddingBox.bottom - geometry.contentBox.bottom).toDouble(),
            )
    require((b + p).all { it.isFinite() && it >= 0 }) {
        "Background box insets must be finite and nonnegative"
    }
    val insets = List(4) { b[it] + if (box == TW.BackgroundBox.Content) p[it] else 0.0 }
    val left = outer.left + minOf(outer.width.toDouble(), insets[0]).toFloat()
    val top = outer.top + minOf(outer.height.toDouble(), insets[1]).toFloat()
    return Rect(
        left,
        top,
        maxOf(left, outer.right - insets[2].coerceAtMost(outer.width.toDouble()).toFloat()),
        maxOf(top, outer.bottom - insets[3].coerceAtMost(outer.height.toDouble()).toFloat()),
    )
}

internal fun CacheDrawScope.elementBackgroundPainter(
    layer: TWElementBackgroundLayer?,
    color: TWElementBackgroundColor?,
    radius: Shape,
    geometry: TWElementGeometry,
    coordinates: LayoutCoordinates?,
    coordinateOrigin: Offset,
    viewport: TWViewportBounds? = null,
    windowSize: IntSize? = null,
): DrawScope.() -> Unit {
    val colorBox = color?.let {
        elementBackgroundRect(geometry, it.boxes.clip, it.boxes, layoutDirection)
    }
    // Ordinary full-box color paint retains the native primitive used by Foundation
    // background. A mask is needed only for an actual inner/custom clipping area.
    val colorOutline =
        color
            ?.takeIf {
                it.boxes.clip == TW.BackgroundBox.Border && it.boxes.clipShape === RectangleShape
            }
            ?.let { radius.createOutline(geometry.borderBox.size, layoutDirection, this) }
    val colorClip = colorBox?.let { backgroundClipPath(color.boxes.clipShape, it, layoutDirection) }
    val colorRadius = colorBox?.let {
        backgroundRadiusClipPath(radius, geometry.borderBox.size, it, layoutDirection)
    }
    val image =
        when (layer) {
            null -> null
            is TWElementBackgroundLayer.Image ->
                elementBackgroundImagePainter(
                    layer,
                    radius,
                    geometry,
                    coordinates,
                    coordinateOrigin,
                    viewport,
                    windowSize,
                )
            is TWElementBackgroundLayer.Gradient -> {
                val positioning =
                    elementBackgroundRect(
                        geometry,
                        layer.boxes.origin,
                        layer.boxes,
                        layoutDirection,
                    )
                val painting =
                    elementBackgroundRect(geometry, layer.boxes.clip, layer.boxes, layoutDirection)
                val clip = backgroundClipPath(layer.boxes.clipShape, painting, layoutDirection)
                val radiusClip =
                    backgroundRadiusClipPath(
                        radius,
                        geometry.borderBox.size,
                        painting,
                        layoutDirection,
                    )
                val prepared =
                    if (positioning.width > 0 && positioning.height > 0)
                        when (val kind = layer.kind) {
                            is TWElementGradient.Linear ->
                                linearGradientDraw(
                                    layer.stops.toTypedArray(),
                                    kind.angle,
                                    layer.interpolation,
                                    positioning.size,
                                )
                            is TWElementGradient.Radial ->
                                radialGradientDraw(
                                    layer.stops.toTypedArray(),
                                    kind.center,
                                    kind.shape,
                                    layer.interpolation,
                                    positioning.size,
                                )
                            is TWElementGradient.Conic ->
                                conicGradientDraw(
                                    layer.stops.toTypedArray(),
                                    kind.center,
                                    kind.angle,
                                    layer.interpolation,
                                    positioning.size,
                                )
                        }
                    else null
                val xs =
                    if (prepared != null)
                        backgroundTilePositions(
                            positioning.width,
                            positioning.width,
                            0f,
                            TW.BackgroundAxisRepeat.Repeat,
                            paintStart = painting.left - positioning.left,
                            paintEnd = painting.right - positioning.left,
                        )
                    else emptyList()
                val ys =
                    if (prepared != null)
                        backgroundTilePositions(
                            positioning.height,
                            positioning.height,
                            0f,
                            TW.BackgroundAxisRepeat.Repeat,
                            paintStart = painting.top - positioning.top,
                            paintEnd = painting.bottom - positioning.top,
                        )
                    else emptyList()
                val draw: DrawScope.() -> Unit = {
                    if (prepared != null)
                        withBackgroundRadius(radiusClip) {
                            clipPath(clip) {
                                for (y in ys) for (x in xs) translate(
                                    positioning.left + x,
                                    positioning.top + y,
                                ) {
                                    prepared()
                                }
                            }
                        }
                }
                draw
            }
        }
    return {
        if (color != null && colorOutline != null) drawOutline(colorOutline, color.color)
        else if (color != null && colorBox != null && colorClip != null)
            withBackgroundRadius(colorRadius) {
                clipPath(colorClip) { drawRect(color.color, colorBox.topLeft, colorBox.size) }
            }
        image?.invoke(this)
    }
}
