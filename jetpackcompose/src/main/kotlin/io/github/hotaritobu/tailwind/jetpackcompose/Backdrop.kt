package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Bitmap
import android.graphics.RenderEffect
import android.graphics.RenderNode
import android.graphics.Shader
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.nativePaint
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.GlobalPositionAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.invalidateDraw
import kotlin.math.ceil
import kotlin.math.max

/** A separately drawn backdrop source. Receivers must not be descendants of this source. */
@Stable
public class TWBackdrop internal constructor(internal val layer: GraphicsLayer) {
    internal var geometry by mutableStateOf<BackdropGeometry?>(null)
}

internal data class BackdropGeometry(val coordinates: LayoutCoordinates, val transform: List<Float>)

private fun LayoutCoordinates.backdropGeometry(): BackdropGeometry {
    val matrix = Matrix()
    transformToScreen(matrix)
    return BackdropGeometry(this, matrix.values.toList())
}

@Composable
public fun TW.rememberBackdrop(): TWBackdrop {
    val layer = rememberGraphicsLayer()
    return remember(layer) { TWBackdrop(layer) }
}

/** Records standard Compose content once and displays that same native layer normally. */
public fun Modifier.backdropSource(source: TWBackdrop): Modifier = onGloballyPositioned {
    source.geometry = it.backdropGeometry()
}
    .drawWithContent {
        source.layer.record { this@drawWithContent.drawContent() }
        drawLayer(source.layer)
    }

private data class BackdropColorEffect(val order: Int, val matrix: List<Float>)

private data class BackdropElement(
    val source: TWBackdrop,
    val effects: List<BackdropColorEffect>,
    val blur: Float = 0f,
) : ModifierNodeElement<BackdropNode>() {
    override fun create() = BackdropNode(source, effects, blur)

    override fun update(node: BackdropNode) {
        node.source = source
        node.setEffects(effects, blur)
    }

    override fun androidx.compose.ui.platform.InspectorInfo.inspectableProperties() {
        name = "backdrop"
        properties["effects"] = effects
        properties["blur"] = blur
    }
}

private class BackdropNode(
    var source: TWBackdrop,
    effects: List<BackdropColorEffect>,
    private var blur: Float,
) : Modifier.Node(), DrawModifierNode, GlobalPositionAwareModifierNode {
    private var geometry: BackdropGeometry? = null
    private var currentEffects: List<BackdropColorEffect> = effects
    private var paints = paints(effects)
    private val transformMatrix = Matrix()
    private var bitmap: Bitmap? = null
    private var softwareAndroidCanvas: android.graphics.Canvas? = null
    private var softwareComposeCanvas: Canvas? = null
    private var renderNode: RenderNode? = null
    private var lastBlurSigma: Float = Float.NaN

    fun setEffects(effects: List<BackdropColorEffect>, blur: Float) {
        if (currentEffects != effects) {
            currentEffects = effects
            paints = paints(effects)
        }
        this.blur = blur
    }

    override fun onDetach() {
        bitmap?.recycle()
        bitmap = null
        softwareAndroidCanvas = null
        softwareComposeCanvas = null
        renderNode?.discardDisplayList()
        renderNode = null
        lastBlurSigma = Float.NaN
        geometry = null
    }

    override fun onGloballyPositioned(coordinates: LayoutCoordinates) {
        geometry = coordinates.backdropGeometry()
        invalidateDraw()
    }

    override fun ContentDrawScope.draw() {
        val sourceGeometry = source.geometry
        val receiverGeometry = geometry
        if (
            sourceGeometry != null &&
                receiverGeometry != null &&
                sourceGeometry.coordinates.isAttached &&
                receiverGeometry.coordinates.isAttached
        )
            clipRect {
                drawIntoCanvas { canvas ->
                    val checkpoint = canvas.nativeCanvas.save()
                    try {
                        // The outermost layer is the last CSS filter. Every intermediate
                        // result is rasterized and clamped before the next filter runs.
                        for (paint in paints) {
                            canvas.nativeCanvas.saveLayer(0f, 0f, size.width, size.height, paint)
                        }
                        transformMatrix.reset()
                        receiverGeometry.coordinates.transformFrom(
                            sourceGeometry.coordinates,
                            transformMatrix,
                        )
                        if (blur == 0f)
                            withTransform({ transform(transformMatrix) }) {
                                drawLayer(source.layer)
                            }
                        else this@draw.drawBlurredBackdrop(transformMatrix, blur * density)
                    } finally {
                        canvas.nativeCanvas.restoreToCount(checkpoint)
                    }
                }
            }
        drawContent()
    }

    private fun ContentDrawScope.drawBlurredBackdrop(matrix: Matrix, sigma: Float) {
        val padding = ceil(sigma * 4).toInt()
        val width = size.width.toInt() + padding * 2
        val height = size.height.toInt() + padding * 2
        if (width <= 0 || height <= 0) return
        val original = drawContext.canvas
        // Android maps positive native radii to sigma >= 0.5. Preserve smaller
        // requested values instead of rounding them up to that native minimum.
        if (original.nativeCanvas.isHardwareAccelerated && sigma >= .5f) {
            val node =
                renderNode
                    ?: RenderNode("io.github.hotaritobu.tailwind.jetpackcompose.backdropBlur")
                        .also {
                            renderNode = it
                            lastBlurSigma = Float.NaN
                        }
            node.setPosition(-padding, -padding, width - padding, height - padding)
            if (lastBlurSigma != sigma) {
                val radius = max(.001f, (sigma - .5f) / .57735f)
                node.setRenderEffect(
                    RenderEffect.createBlurEffect(radius, radius, Shader.TileMode.DECAL),
                )
                lastBlurSigma = sigma
            }
            val recording = Canvas(node.beginRecording(width, height))
            recording.translate(padding.toFloat(), padding.toFloat())
            try {
                drawContext.canvas = recording
                withTransform({ transform(matrix) }) { drawLayer(source.layer) }
            } finally {
                drawContext.canvas = original
                node.endRecording()
            }
            original.nativeCanvas.drawRenderNode(node)
        } else {
            if (bitmap?.width != width || bitmap?.height != height) {
                bitmap?.recycle()
                val created =
                    Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).apply {
                        density = Bitmap.DENSITY_NONE
                    }
                bitmap = created
                val androidCanvas = android.graphics.Canvas(created)
                softwareAndroidCanvas = androidCanvas
                softwareComposeCanvas = Canvas(androidCanvas)
            }
            val image = requireNotNull(bitmap)
            val androidCanvas = requireNotNull(softwareAndroidCanvas)
            val recording = requireNotNull(softwareComposeCanvas)
            image.eraseColor(android.graphics.Color.TRANSPARENT)
            val saveCount = androidCanvas.save()
            recording.translate(padding.toFloat(), padding.toFloat())
            try {
                drawContext.canvas = recording
                withTransform({ transform(matrix) }) { drawLayer(source.layer) }
            } finally {
                androidCanvas.restoreToCount(saveCount)
                drawContext.canvas = original
            }
            gaussianBlurPixels(image, sigma)
            original.nativeCanvas.drawBitmap(image, -padding.toFloat(), -padding.toFloat(), null)
        }
    }

    private fun paints(effects: List<BackdropColorEffect>) =
        effects
            .sortedByDescending { it.order }
            .map {
                Paint()
                    .apply {
                        colorFilter = ColorFilter.colorMatrix(ColorMatrix(it.matrix.toFloatArray()))
                    }
                    .nativePaint
            }
}

private fun Modifier.backdropColor(source: TWBackdrop, order: Int, matrix: FloatArray): Modifier {
    val effect = BackdropColorEffect(order, matrix.toList())
    val previous =
        foldIn<BackdropElement?>(null) { found, element ->
            if (element is BackdropElement && element.source === source) element else found
        }
    if (previous == null) return then(BackdropElement(source, listOf(effect)))
    val replacement =
        BackdropElement(
            source,
            previous.effects.filter { it.order != order } + effect,
            previous.blur,
        )
    return foldIn<Modifier>(Modifier) { result, element ->
        result.then(if (element === previous) replacement else element)
    }
}

/**
 * Backdrop color filters share the Tailwind filter order and leave foreground content unchanged.
 */
public fun Modifier.backdropBrightnessPercent(source: TWBackdrop, percent: Number): Modifier =
    backdropColor(source, 1, brightnessPercentMatrix(percent))

public fun Modifier.backdropContrastPercent(source: TWBackdrop, percent: Number): Modifier =
    backdropColor(source, 2, contrastPercentMatrix(percent))

public fun Modifier.backdropGrayscalePercent(source: TWBackdrop, percent: Number = 100): Modifier =
    backdropColor(source, 3, grayscaleMatrix(percent))

public fun Modifier.backdropHueRotate(source: TWBackdrop, degrees: Number): Modifier =
    backdropColor(source, 4, hueRotateMatrix(degrees))

public fun Modifier.backdropInvert(source: TWBackdrop, percent: Number = 100): Modifier =
    backdropColor(source, 5, invertMatrix(percent))

public fun Modifier.backdropSaturate(source: TWBackdrop, percent: Number): Modifier =
    backdropColor(source, 7, saturateMatrix(percent))

public fun Modifier.backdropSepia(source: TWBackdrop, percent: Number = 100): Modifier =
    backdropColor(source, 8, sepiaMatrix(percent))

public fun Modifier.backdropOpacity(source: TWBackdrop, percent: Number): Modifier {
    val amount = filterAmount(percent).coerceAtMost(1f)
    return backdropColor(
        source,
        6,
        floatArrayOf(
            1f,
            0f,
            0f,
            0f,
            0f,
            0f,
            1f,
            0f,
            0f,
            0f,
            0f,
            0f,
            1f,
            0f,
            0f,
            0f,
            0f,
            0f,
            amount,
            0f,
        ),
    )
}

/** Gaussian standard deviation in dp, sampled beyond the receiver before clipping. */
public fun Modifier.backdropBlur(source: TWBackdrop, points: Number): Modifier {
    val sigma = nativeFloat(finiteNumber(points))
    require(sigma >= 0) { "Blur radius must be nonnegative" }
    val previous =
        foldIn<BackdropElement?>(null) { found, element ->
            if (element is BackdropElement && element.source === source) element else found
        }
    if (previous == null) return then(BackdropElement(source, emptyList(), sigma))
    return foldIn<Modifier>(Modifier) { result, element ->
        result.then(if (element === previous) previous.copy(blur = sigma) else element)
    }
}

public fun Modifier.backdropBlur(source: TWBackdrop, token: TW.Blur): Modifier =
    backdropBlur(source, token.points)
