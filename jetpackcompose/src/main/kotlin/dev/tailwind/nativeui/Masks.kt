package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.painter.Painter
import kotlin.math.PI

class MaskLayer(val composite: TW.MaskComposite = TW.MaskComposite.Add, val mode: TW.MaskMode = TW.MaskMode.Alpha, internal val draw: DrawScope.() -> Unit) {
    constructor(shape: Shape, composite: TW.MaskComposite = TW.MaskComposite.Add) : this(composite, TW.MaskMode.Alpha, {
        drawOutline(shape.createOutline(size, layoutDirection, this), Color.White)
    })
    constructor(painter: Painter, composite: TW.MaskComposite = TW.MaskComposite.Add, mode: TW.MaskMode = TW.MaskMode.Alpha) : this(composite, mode, {
        with(painter) { draw(size) }
    })
    constructor(brush: Brush, composite: TW.MaskComposite = TW.MaskComposite.Add, mode: TW.MaskMode = TW.MaskMode.Alpha) : this(composite, mode, { drawRect(brush) })
}

private val TW.MaskComposite.blendMode: BlendMode get() = when (this) {
    TW.MaskComposite.Add -> BlendMode.SrcOver
    TW.MaskComposite.Subtract -> BlendMode.SrcOut
    TW.MaskComposite.Intersect -> BlendMode.SrcIn
    TW.MaskComposite.Exclude -> BlendMode.Xor
}

/** Layers are listed from top to bottom, like CSS mask-image. */
fun Modifier.maskLayers(layers: List<MaskLayer>): Modifier = maskWithCache {
    val prepared = layers.asReversed().mapIndexed { index, layer ->
        maskSource(layer.mode, layer.draw) to Paint().apply {
            blendMode = if (index == 0) BlendMode.SrcOver else layer.composite.blendMode
        }
    }
    val bounds = Rect(Offset.Zero, size)
    val draw: DrawScope.() -> Unit = {
        if (prepared.isEmpty()) drawRect(Color.White)
        drawIntoCanvas { canvas ->
            for ((source, paint) in prepared) {
                canvas.saveLayer(bounds, paint)
                try { source() } finally { canvas.restore() }
            }
        }
    }
    draw
}

private fun CacheDrawScope.maskSource(mode: TW.MaskMode, source: DrawScope.() -> Unit): DrawScope.() -> Unit {
    if (mode == TW.MaskMode.Alpha) return source
    val bounds = Rect(Offset.Zero, size)
    val luminance = Paint().apply { colorFilter = ColorFilter.colorMatrix(ColorMatrix(floatArrayOf(
        0f, 0f, 0f, 0f, 0f,
        0f, 0f, 0f, 0f, 0f,
        0f, 0f, 0f, 0f, 0f,
        .2125f, .7154f, .0721f, 0f, 0f))) }
    val alpha = Paint().apply { blendMode = BlendMode.DstIn }
    return {
        drawIntoCanvas { canvas ->
            canvas.saveLayer(bounds, luminance)
            try { source() } finally { canvas.restore() }
            // Color matrices replace alpha; retain the source's original opacity.
            canvas.saveLayer(bounds, alpha)
            try { source() } finally { canvas.restore() }
        }
    }
}

private fun Modifier.maskWithCache(mode: TW.MaskMode = TW.MaskMode.Alpha,
    prepare: CacheDrawScope.() -> (DrawScope.() -> Unit)): Modifier = drawWithCache {
    val drawMask = maskSource(mode, prepare())
    val contentPaint = Paint()
    val maskPaint = Paint().apply { blendMode = BlendMode.DstIn }
    onDrawWithContent {
        drawIntoCanvas { canvas ->
            val bounds = Rect(Offset.Zero, size)
            canvas.saveLayer(bounds, contentPaint)
            try {
                drawContent()
                // A separate mask layer clears pixels outside a shape or image as well.
                canvas.saveLayer(bounds, maskPaint)
                try { drawMask() } finally { canvas.restore() }
            } finally { canvas.restore() }
        }
    }
}

fun Modifier.mask(drawMask: DrawScope.() -> Unit): Modifier = maskWithCache { drawMask }
fun Modifier.mask(mode: TW.MaskMode, drawMask: DrawScope.() -> Unit): Modifier = maskWithCache(mode) { drawMask }
fun Modifier.mask(brush: Brush, mode: TW.MaskMode = TW.MaskMode.Alpha): Modifier = mask(mode) { drawRect(brush) }
fun Modifier.maskImage(painter: Painter, mode: TW.MaskMode = TW.MaskMode.Alpha): Modifier =
    maskLayers(listOf(MaskLayer(painter, mode = mode)))
fun Modifier.mask(shape: Shape): Modifier = maskWithCache {
    val outline = shape.createOutline(size, layoutDirection, this)
    val draw: DrawScope.() -> Unit = { drawOutline(outline, Color.White) }
    draw
}

fun Modifier.maskLinear(stops: List<Pair<Float, Color>>, degrees: Number = 180, interpolation: TW.GradientInterpolation = TW.GradientInterpolation.Oklab, mode: TW.MaskMode = TW.MaskMode.Alpha): Modifier {
    val colors = checkedStops(stops)
    val angle = (finiteNumber(degrees) % 360) * PI / 180
    return maskWithCache(mode) { linearGradientDraw(colors, angle, interpolation) }
}

fun Modifier.maskRadial(stops: List<Pair<Float, Color>>, center: Offset = Offset(.5f, .5f),
                        shape: TW.RadialShape = TW.RadialShape.Ellipse, interpolation: TW.GradientInterpolation = TW.GradientInterpolation.Oklab, mode: TW.MaskMode = TW.MaskMode.Alpha): Modifier {
    val colors = checkedStops(stops)
    require(center.x.isFinite() && center.y.isFinite()) { "Gradient center must be finite" }
    return maskWithCache(mode) { radialGradientDraw(colors, center, shape, interpolation) }
}

fun Modifier.maskConic(stops: List<Pair<Float, Color>>, center: Offset = Offset(.5f, .5f),
                       degrees: Number = 0, interpolation: TW.GradientInterpolation = TW.GradientInterpolation.Oklab, mode: TW.MaskMode = TW.MaskMode.Alpha): Modifier {
    val colors = checkedStops(stops)
    val angle = (finiteNumber(degrees) % 360).toFloat() - 90
    require(center.x.isFinite() && center.y.isFinite()) { "Gradient center must be finite" }
    return maskWithCache(mode) { conicGradientDraw(colors, center, angle, interpolation) }
}
