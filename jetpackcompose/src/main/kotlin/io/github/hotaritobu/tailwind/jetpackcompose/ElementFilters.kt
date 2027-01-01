package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Bitmap
import android.graphics.BlendMode
import android.graphics.BlurMaskFilter
import android.graphics.ColorMatrixColorFilter
import android.graphics.RenderEffect
import android.graphics.RenderNode
import android.graphics.RuntimeShader
import android.graphics.Shader
import android.os.Build
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toColorLong
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max

internal data class TWElementFilterShadow(
    val color: Color,
    val sigma: Float,
    val x: Float,
    val y: Float,
)

internal sealed interface TWElementFilterDeclaration {
    data class Blur(val sigma: Float) : TWElementFilterDeclaration

    data class Brightness(val percent: Double) : TWElementFilterDeclaration

    data class Contrast(val percent: Double) : TWElementFilterDeclaration

    data class Grayscale(val percent: Double) : TWElementFilterDeclaration

    data class Hue(val degrees: Double) : TWElementFilterDeclaration

    data class Invert(val percent: Double) : TWElementFilterDeclaration

    data class Saturate(val percent: Double) : TWElementFilterDeclaration

    data class Sepia(val percent: Double) : TWElementFilterDeclaration

    data class Shadows(val values: List<TWElementFilterShadow>) : TWElementFilterDeclaration
}

internal data class TWElementFilters(
    val sigma: Float = 0f,
    val brightness: Double = 100.0,
    val contrast: Double = 100.0,
    val grayscale: Double = 0.0,
    val hue: Double = 0.0,
    val invert: Double = 0.0,
    val saturate: Double = 100.0,
    val sepia: Double = 0.0,
    val shadows: List<TWElementFilterShadow> = emptyList(),
) {
    fun merged(next: TWElementFilterDeclaration): TWElementFilters =
        when (next) {
            is TWElementFilterDeclaration.Blur -> copy(sigma = next.sigma)
            is TWElementFilterDeclaration.Brightness -> copy(brightness = next.percent)
            is TWElementFilterDeclaration.Contrast -> copy(contrast = next.percent)
            is TWElementFilterDeclaration.Grayscale -> copy(grayscale = next.percent)
            is TWElementFilterDeclaration.Hue -> copy(hue = next.degrees)
            is TWElementFilterDeclaration.Invert -> copy(invert = next.percent)
            is TWElementFilterDeclaration.Saturate -> copy(saturate = next.percent)
            is TWElementFilterDeclaration.Sepia -> copy(sepia = next.percent)
            is TWElementFilterDeclaration.Shadows -> copy(shadows = next.values)
        }

    val isNeutral: Boolean
        get() =
            sigma == 0f &&
                brightness == 100.0 &&
                contrast == 100.0 &&
                grayscale == 0.0 &&
                hue % 360.0 == 0.0 &&
                invert == 0.0 &&
                saturate == 100.0 &&
                sepia == 0.0 &&
                shadows.none { it.color.alpha != 0f }

    // Tailwind's fixed filter-function order. Each matrix remains a separate
    // stage because CSS clamps color-function results between functions.
    fun colorStages(): List<FloatArray> = buildList {
        if (brightness != 100.0) add(brightnessPercentMatrix(brightness))
        if (contrast != 100.0) add(contrastPercentMatrix(contrast))
        if (grayscale != 0.0) add(grayscaleMatrix(grayscale))
        if (hue % 360.0 != 0.0) add(hueRotateMatrix(hue))
        if (invert != 0.0) add(invertMatrix(invert))
        if (saturate != 100.0) add(saturateMatrix(saturate))
        if (sepia != 0.0) add(sepiaMatrix(sepia))
    }
}

/** Paint consumer for the common element scope; owns no modifier/layout node. */
internal fun CacheDrawScope.elementFilterPaint(values: TWElementFilters, paintBounds: Rect) =
    TWElementFilterPaint(values, density, paintBounds)

internal class TWElementFilterPaint(
    private val values: TWElementFilters,
    private val density: Float,
    private val paintBounds: Rect,
) {
    private val matrices = values.colorStages()
    private val activeShadows = values.shadows.filter { it.color.alpha != 0f }
    private val effect by lazy { hardwareEffect() }
    private val hardwareEligible = values.sigma == 0f || values.sigma * density >= .5f
    internal val padding =
        ceil(
                values.sigma * density * 4 +
                    activeShadows.sumOf {
                        (it.sigma * density * 4 + max(abs(it.x), abs(it.y)) * density + 1)
                            .toDouble()
                    },
            )
            .toInt()
    private var node: RenderNode? = null
    private var bitmap: Bitmap? = null
    private var cachedBounds: android.graphics.Rect? = null

    fun release() {
        bitmap?.recycle()
        bitmap = null
        cachedBounds = null
        node?.discardDisplayList()
        node = null
    }

    fun draw(scope: DrawScope, source: () -> Unit) {
        if (values.isNeutral) {
            source()
            return
        }
        val original = scope.drawContext.canvas
        val clip = original.nativeCanvas.clipBounds
        val inflated =
            android.graphics.Rect(
                floor(paintBounds.left).toInt() - padding,
                floor(paintBounds.top).toInt() - padding,
                ceil(paintBounds.right).toInt() + padding,
                ceil(paintBounds.bottom).toInt() + padding,
            )
        val bounds =
            if (!clip.isEmpty) {
                val clipPadded =
                    android.graphics.Rect(
                        clip.left - padding,
                        clip.top - padding,
                        clip.right + padding,
                        clip.bottom + padding,
                    )
                if (!inflated.intersect(clipPadded)) return
                inflated
            } else {
                inflated
            }
        if (bounds.width() <= 0 || bounds.height() <= 0) return
        if (original.nativeCanvas.isHardwareAccelerated && hardwareEligible) {
            val layer =
                node
                    ?: RenderNode("io.github.hotaritobu.tailwind.jetpackcompose.elementFilters")
                        .apply {
                            setClipToBounds(false)
                            setRenderEffect(effect)
                            node = this
                        }
            layer.setPosition(bounds.left, bounds.top, bounds.right, bounds.bottom)
            val recording = Canvas(layer.beginRecording(bounds.width(), bounds.height()))
            recording.nativeCanvas.density = original.nativeCanvas.density
            recording.translate(-bounds.left.toFloat(), -bounds.top.toFloat())
            try {
                scope.drawContext.canvas = recording
                source()
            } finally {
                scope.drawContext.canvas = original
                layer.endRecording()
            }
            original.nativeCanvas.drawRenderNode(layer)
        } else {
            if (cachedBounds != bounds) {
                bitmap?.recycle()
                bitmap = filterBitmap(bounds.width(), bounds.height())
                cachedBounds = bounds
            }
            val input = requireNotNull(bitmap)
            input.eraseColor(android.graphics.Color.TRANSPARENT)
            val recording = Canvas(android.graphics.Canvas(input))
            recording.nativeCanvas.density = original.nativeCanvas.density
            recording.translate(-bounds.left.toFloat(), -bounds.top.toFloat())
            try {
                scope.drawContext.canvas = recording
                source()
            } finally {
                scope.drawContext.canvas = original
            }
            val output = softwareImage(input)
            try {
                original.nativeCanvas.drawBitmap(
                    output,
                    bounds.left.toFloat(),
                    bounds.top.toFloat(),
                    null,
                )
            } finally {
                if (output !== input) output.recycle()
            }
        }
    }

    private fun hardwareEffect(): RenderEffect? {
        var result: RenderEffect? = null
        fun append(next: RenderEffect) {
            result = result?.let { RenderEffect.createChainEffect(next, it) } ?: next
        }
        if (values.sigma > 0)
            append(
                RenderEffect.createBlurEffect(
                    filterRadius(values.sigma * density),
                    filterRadius(values.sigma * density),
                    Shader.TileMode.DECAL,
                ),
            )
        for (matrix in matrices) {
            append(RenderEffect.createColorFilterEffect(ColorMatrixColorFilter(matrix)))
            if (Build.VERSION.SDK_INT >= 33) {
                val clamp =
                    RuntimeShader(
                        """
                        uniform shader originalStage;
                        half4 main(float2 position) {
                            half4 value = originalStage.eval(position);
                            return half4(clamp(value.rgb, half3(0.0), half3(value.a)), value.a);
                        }
                        """
                            .trimIndent(),
                    )
                append(RenderEffect.createRuntimeShaderEffect(clamp, "originalStage"))
            }
        }
        for (shadow in activeShadows) append(
            dropShadowRenderEffect(
                shadow.color.convert(ColorSpaces.ExtendedSrgb).toColorLong(),
                shadow.sigma * density,
                shadow.x * density,
                shadow.y * density,
            ),
        )
        return result
    }

    private fun softwareImage(source: Bitmap): Bitmap {
        var current = source
        fun replace(next: Bitmap) {
            if (current !== source) current.recycle()
            current = next
        }
        if (values.sigma > 0) gaussianBlurPixels(current, values.sigma * density)
        for (matrix in matrices) {
            val next = filterBitmap(source.width, source.height)
            android.graphics
                .Canvas(next)
                .drawBitmap(
                    current,
                    0f,
                    0f,
                    android.graphics.Paint().apply {
                        colorFilter = ColorMatrixColorFilter(matrix)
                    },
                )
            clampColorStage(next)
            replace(next)
        }
        for (shadow in activeShadows) {
            val sigma = shadow.sigma * density
            val color = shadow.color.convert(ColorSpaces.ExtendedSrgb).toColorLong()
            val next = filterBitmap(source.width, source.height)
            val canvas = android.graphics.Canvas(next)
            if (sigma > 0 && sigma < 2f) {
                // Filter Effects allows a box approximation from two pixels.
                // Below that, sample the requested Gaussian in F16 SourceAlpha.
                val mask = filterBitmap(source.width, source.height)
                try {
                    val maskCanvas = android.graphics.Canvas(mask)
                    maskCanvas.drawBitmap(
                        current,
                        0f,
                        0f,
                        android.graphics.Paint().apply {
                            colorFilter =
                                ColorMatrixColorFilter(FloatArray(20).also { it[18] = 1f })
                        },
                    )
                    gaussianBlurPixels(mask, sigma)
                    maskCanvas.drawColor(color, BlendMode.SRC_IN)
                    canvas.drawBitmap(mask, shadow.x * density, shadow.y * density, null)
                } finally {
                    mask.recycle()
                }
            } else {
                val alphaPaint =
                    android.graphics.Paint().apply {
                        if (sigma > 0)
                            maskFilter =
                                BlurMaskFilter(filterRadius(sigma), BlurMaskFilter.Blur.NORMAL)
                    }
                val offsets = IntArray(2)
                val alpha =
                    current.extractAlpha(alphaPaint, offsets).apply {
                        this.density = Bitmap.DENSITY_NONE
                    }
                try {
                    canvas.drawBitmap(
                        alpha,
                        shadow.x * density + offsets[0],
                        shadow.y * density + offsets[1],
                        android.graphics.Paint().apply { setColor(color) },
                    )
                } finally {
                    alpha.recycle()
                }
            }
            canvas.drawBitmap(current, 0f, 0f, null)
            replace(next)
        }
        return current
    }
}

private fun filterRadius(sigma: Float): Float = max(.001f, (sigma - .5f) / .57735f)

private fun filterBitmap(width: Int, height: Int) =
    Bitmap.createBitmap(
            width,
            height,
            Bitmap.Config.RGBA_F16,
            true,
            android.graphics.ColorSpace.get(android.graphics.ColorSpace.Named.EXTENDED_SRGB),
        )
        .apply { density = Bitmap.DENSITY_NONE }

private fun clampColorStage(bitmap: Bitmap) {
    // F16 buffers are premultiplied. Clamp unpremultiplied RGB to [0,1]
    // without quantizing extended source colors before the active function.
    val data = ByteBuffer.allocateDirect(bitmap.byteCount).order(ByteOrder.nativeOrder())
    bitmap.copyPixelsToBuffer(data)
    for (y in 0 until bitmap.height) for (x in 0 until bitmap.width) {
        val offset = y * bitmap.rowBytes + x * 8
        val alpha = data.readHalfComponent(offset + 6)
        for (channel in 0..2) {
            val index = offset + channel * 2
            data.writeHalfComponent(index, data.readHalfComponent(index).coerceIn(0f, alpha))
        }
    }
    data.rewind()
    bitmap.copyPixelsFromBuffer(data)
}
