package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Picture
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.painter.Painter
import kotlin.math.PI
import kotlin.math.ceil

private val TW.MaskComposite.blendMode: BlendMode
    get() =
        when (this) {
            TW.MaskComposite.Add -> BlendMode.SrcOver
            TW.MaskComposite.Subtract -> BlendMode.SrcOut
            TW.MaskComposite.Intersect -> BlendMode.SrcIn
            TW.MaskComposite.Exclude -> BlendMode.Xor
        }

internal class TWElementMaskLayer(
    val mode: TW.MaskMode,
    val composite: TW.MaskComposite,
    val prepare: CacheDrawScope.(Size) -> DrawScope.() -> Unit,
)

/** Layers are listed from top to bottom, like CSS mask-image. */
public fun Modifier.maskLayers(layers: List<TW.MaskLayer>): Modifier =
    elementDeclaration(
        TWResolvedElementRecord.Mask(
            layers.map { layer -> TWElementMaskLayer(layer.mode, layer.composite) { layer.draw } },
        ),
    )

/** Removes the mask image from this element. A native mask modifier remains independent. */
public fun Modifier.maskNone(): Modifier = maskLayers(emptyList())

private fun Modifier.maskDeclaration(
    mode: TW.MaskMode,
    prepare: CacheDrawScope.(Size) -> DrawScope.() -> Unit,
): Modifier =
    elementDeclaration(
        TWResolvedElementRecord.Mask(
            listOf(TWElementMaskLayer(mode, TW.MaskComposite.Add, prepare)),
        ),
    )

public fun Modifier.mask(drawMask: DrawScope.() -> Unit): Modifier =
    mask(TW.MaskMode.Alpha, drawMask)

public fun Modifier.mask(mode: TW.MaskMode, drawMask: DrawScope.() -> Unit): Modifier =
    maskDeclaration(mode) { drawMask }

public fun Modifier.mask(brush: Brush, mode: TW.MaskMode = TW.MaskMode.Alpha): Modifier =
    mask(mode) { drawRect(brush) }

public fun Modifier.maskImage(painter: Painter, mode: TW.MaskMode = TW.MaskMode.Alpha): Modifier =
    maskLayers(listOf(TW.MaskLayer(painter, mode = mode)))

public fun Modifier.mask(shape: Shape): Modifier = maskShape(shape)

public fun Modifier.maskShape(shape: Shape): Modifier =
    maskDeclaration(TW.MaskMode.Alpha) { box ->
        val outline = shape.createOutline(box, layoutDirection, this)
        val draw: DrawScope.() -> Unit = { drawOutline(outline, Color.White) }
        draw
    }

public fun Modifier.maskLinear(
    stops: List<Pair<Float, Color>>,
    degrees: Number = 180,
    interpolation: TW.GradientInterpolation = TW.GradientInterpolation.Oklab,
    mode: TW.MaskMode = TW.MaskMode.Alpha,
): Modifier {
    val colors = checkedStops(stops)
    val angle = (finiteNumber(degrees) % 360) * PI / 180
    return maskDeclaration(mode) { box -> linearGradientDraw(colors, angle, interpolation, box) }
}

public fun Modifier.maskRadial(
    stops: List<Pair<Float, Color>>,
    center: Offset = Offset(.5f, .5f),
    shape: TW.RadialShape = TW.RadialShape.Ellipse,
    interpolation: TW.GradientInterpolation = TW.GradientInterpolation.Oklab,
    mode: TW.MaskMode = TW.MaskMode.Alpha,
): Modifier {
    val colors = checkedStops(stops)
    require(center.x.isFinite() && center.y.isFinite()) { "Gradient center must be finite" }
    return maskDeclaration(mode) { box ->
        radialGradientDraw(colors, center, shape, interpolation, box)
    }
}

public fun Modifier.maskConic(
    stops: List<Pair<Float, Color>>,
    center: Offset = Offset(.5f, .5f),
    degrees: Number = 0,
    interpolation: TW.GradientInterpolation = TW.GradientInterpolation.Oklab,
    mode: TW.MaskMode = TW.MaskMode.Alpha,
): Modifier {
    val colors = checkedStops(stops)
    val angle = (finiteNumber(degrees) % 360).toFloat() - 90
    require(center.x.isFinite() && center.y.isFinite()) { "Gradient center must be finite" }
    return maskDeclaration(mode) { box ->
        conicGradientDraw(colors, center, angle, interpolation, box)
    }
}

internal fun CacheDrawScope.elementMaskPaint(
    layers: List<TWElementMaskLayer>,
    borderBox: Rect,
): (DrawScope.(source: () -> Unit) -> Unit)? {
    if (layers.isEmpty()) return null
    val box = borderBox.size
    val local = Rect(Offset.Zero, box)
    val prepared =
        if (box.width > 0f && box.height > 0f)
            layers.asReversed().mapIndexed { index, layer ->
                val draw = layer.prepare(this, box)
                val composite =
                    Paint().apply {
                        blendMode = if (index == 0) BlendMode.SrcOver else layer.composite.blendMode
                    }
                val source =
                    if (layer.mode == TW.MaskMode.Alpha) draw else luminanceMaskSource(draw, local)
                source to composite
            }
        else emptyList()
    val contentPaint = android.graphics.Paint()
    val maskPaint = android.graphics.Paint().apply { blendMode = android.graphics.BlendMode.DST_IN }
    val layerBounds =
        android.graphics.RectF(borderBox.left, borderBox.top, borderBox.right, borderBox.bottom)
    return { source ->
        val canvas = drawContext.canvas
        val native = canvas.nativeCanvas
        // Bound both offscreen groups to the mask box so pixels outside are clipped/cleared
        // without allocating a full-viewport layer.
        val contentLayer = native.saveLayer(layerBounds, contentPaint)
        try {
            source()
            val maskLayer = native.saveLayer(layerBounds, maskPaint)
            try {
                translate(borderBox.left, borderBox.top) {
                    val originalSize = drawContext.size
                    drawContext.size = box
                    try {
                        clipRect(0f, 0f, box.width, box.height) {
                            for ((draw, paint) in prepared) {
                                canvas.saveLayer(local, paint)
                                try {
                                    draw()
                                } finally {
                                    canvas.restore()
                                }
                            }
                        }
                    } finally {
                        drawContext.size = originalSize
                    }
                }
            } finally {
                native.restoreToCount(maskLayer)
            }
        } finally {
            native.restoreToCount(contentLayer)
        }
    }
}

private fun luminanceMaskSource(source: DrawScope.() -> Unit, bounds: Rect): DrawScope.() -> Unit {
    val luminance =
        Paint().apply {
            colorFilter =
                ColorFilter.colorMatrix(
                    ColorMatrix(
                        floatArrayOf(
                            0f,
                            0f,
                            0f,
                            0f,
                            0f,
                            0f,
                            0f,
                            0f,
                            0f,
                            0f,
                            0f,
                            0f,
                            0f,
                            0f,
                            0f,
                            .2125f,
                            .7154f,
                            .0721f,
                            0f,
                            0f,
                        ),
                    ),
                )
        }
    val alpha = Paint().apply { blendMode = BlendMode.DstIn }
    val picture = Picture()
    val drawScope = CanvasDrawScope()
    return {
        // Record the mask source once. The native replay supplies RGB and original alpha
        // separately.
        val recording = picture.beginRecording(ceil(size.width).toInt(), ceil(size.height).toInt())
        try {
            drawScope.draw(this, layoutDirection, Canvas(recording), size, source)
        } finally {
            picture.endRecording()
        }
        val canvas = drawContext.canvas
        canvas.saveLayer(bounds, luminance)
        try {
            canvas.nativeCanvas.drawPicture(picture)
        } finally {
            canvas.restore()
        }
        canvas.saveLayer(bounds, alpha)
        try {
            canvas.nativeCanvas.drawPicture(picture)
        } finally {
            canvas.restore()
        }
    }
}
