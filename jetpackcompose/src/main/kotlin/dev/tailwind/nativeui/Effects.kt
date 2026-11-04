package dev.tailwind.nativeui

import android.annotation.SuppressLint
import android.graphics.Bitmap
import android.graphics.RenderNode
import android.graphics.RenderEffect
import android.graphics.Shader
import android.util.Half
import java.nio.ByteBuffer
import java.nio.ByteOrder
import androidx.compose.ui.graphics.Canvas
import kotlin.math.max
import kotlin.math.min
import kotlin.math.floor
import kotlin.math.ceil
import kotlin.math.exp
import kotlin.math.roundToInt
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.PI

/** Gaussian standard deviation in dp; preserves layout and includes visible overflow. */
fun Modifier.blur(token: TW.Blur) = blur(token.points)
fun Modifier.blur(points: Number): Modifier {
    val sigma = nativeFloat(finiteNumber(points))
    require(sigma >= 0) { "Blur radius must be finite and nonnegative" }
    if (sigma == 0f) return this
    return Modifier.drawWithCache {
        val blurPixels = sigma * density
        val padding = ceil(blurPixels * 4).toInt()
        var cachedBounds: android.graphics.Rect? = null
        var bitmap: Bitmap? = null
        var node: RenderNode? = null
        onDrawWithContent {
            val original = drawContext.canvas
            val clip = original.nativeCanvas.clipBounds
            val bounds = android.graphics.Rect(floor(min(0f, clip.left.toFloat())).toInt() - padding,
                floor(min(0f, clip.top.toFloat())).toInt() - padding,
                ceil(max(size.width, clip.right.toFloat())).toInt() + padding,
                ceil(max(size.height, clip.bottom.toFloat())).toInt() + padding)
            if (original.nativeCanvas.isHardwareAccelerated && blurPixels >= .5f) {
                val layer = node ?: RenderNode("TailwindNative.blur").apply {
                    setRenderEffect(RenderEffect.createBlurEffect(max(.001f, (blurPixels - .5f) / .57735f),
                        max(.001f, (blurPixels - .5f) / .57735f), Shader.TileMode.DECAL))
                    node = this
                }
                layer.setPosition(bounds.left, bounds.top, bounds.right, bounds.bottom)
                val recording = Canvas(layer.beginRecording(bounds.width(), bounds.height()))
                recording.translate(-bounds.left.toFloat(), -bounds.top.toFloat())
                try { drawContext.canvas = recording; drawContent() }
                finally { drawContext.canvas = original; layer.endRecording() }
                original.nativeCanvas.drawRenderNode(layer)
            } else {
                if (cachedBounds != bounds) {
                    bitmap = Bitmap.createBitmap(bounds.width(), bounds.height(), Bitmap.Config.RGBA_F16, true,
                        android.graphics.ColorSpace.get(android.graphics.ColorSpace.Named.EXTENDED_SRGB))
                        .apply { density = Bitmap.DENSITY_NONE }
                    cachedBounds = bounds
                }
                val image = requireNotNull(bitmap)
                image.eraseColor(android.graphics.Color.TRANSPARENT)
                val recording = Canvas(android.graphics.Canvas(image))
                recording.translate(-bounds.left.toFloat(), -bounds.top.toFloat())
                try { drawContext.canvas = recording; drawContent() }
                finally { drawContext.canvas = original }
                gaussianBlurPixels(image, blurPixels)
                original.nativeCanvas.drawBitmap(image, bounds.left.toFloat(), bounds.top.toFloat(), null)
            }
        }
    }.then(this)
}

private fun Modifier.colorMatrix(values: FloatArray): Modifier = Modifier.drawWithCache {
    val paint = Paint().apply { colorFilter = ColorFilter.colorMatrix(ColorMatrix(values)) }.asFrameworkPaint()
    onDrawWithContent {
        drawIntoCanvas { canvas ->
            val checkpoint = canvas.nativeCanvas.saveLayer(null, paint)
            try { drawContent() } finally { canvas.nativeCanvas.restoreToCount(checkpoint) }
        }
    }
}.then(this)

internal fun filterAmount(value: Number): Float {
    val number = finiteNumber(value)
    require(number >= 0) { "Filter amount must be nonnegative" }
    return nativeFloat(number / 100)
}

internal fun saturateMatrix(percent: Number): FloatArray {
    val s = filterAmount(percent)
    val r = .213f * (1 - s); val g = .715f * (1 - s); val b = .072f * (1 - s)
    return floatArrayOf(
        r+s, g, b, 0f, 0f,
        r, g+s, b, 0f, 0f,
        r, g, b+s, 0f, 0f,
        0f, 0f, 0f, 1f, 0f)
}

internal fun brightnessPercentMatrix(percent: Number): FloatArray {
    val b = filterAmount(percent)
    return floatArrayOf(
        b, 0f, 0f, 0f, 0f,
        0f, b, 0f, 0f, 0f,
        0f, 0f, b, 0f, 0f,
        0f, 0f, 0f, 1f, 0f)
}

internal fun grayscaleMatrix(percent: Number = 100): FloatArray {
    val amount = filterAmount(percent).coerceAtMost(1f)
    val r = .2126f * amount; val g = .7152f * amount; val b = .0722f * amount
    val unchanged = 1 - amount
    return floatArrayOf(
        r + unchanged, g, b, 0f, 0f,
        r, g + unchanged, b, 0f, 0f,
        r, g, b + unchanged, 0f, 0f,
        0f, 0f, 0f, 1f, 0f)
}

fun Modifier.grayscalePercent(percent: Number = 100): Modifier = colorMatrix(grayscaleMatrix(percent))

internal fun sepiaMatrix(percent: Number = 100): FloatArray {
    val amount = filterAmount(percent).coerceAtMost(1f)
    return floatArrayOf(
        1 - .607f * amount, .769f * amount, .189f * amount, 0f, 0f,
        .349f * amount, 1 - .314f * amount, .168f * amount, 0f, 0f,
        .272f * amount, .534f * amount, 1 - .869f * amount, 0f, 0f,
        0f, 0f, 0f, 1f, 0f)
}

internal fun contrastPercentMatrix(percent: Number): FloatArray {
    val c = filterAmount(percent)
    val offset = 255 * .5f * (1 - c)
    return floatArrayOf(
        c, 0f, 0f, 0f, offset,
        0f, c, 0f, 0f, offset,
        0f, 0f, c, 0f, offset,
        0f, 0f, 0f, 1f, 0f)
}

internal fun invertMatrix(percent: Number = 100): FloatArray {
    val amount = filterAmount(percent).coerceAtMost(1f)
    val factor = 1 - 2 * amount
    val offset = 255 * amount
    return floatArrayOf(
        factor, 0f, 0f, 0f, offset,
        0f, factor, 0f, 0f, offset,
        0f, 0f, factor, 0f, offset,
        0f, 0f, 0f, 1f, 0f)
}

internal fun hueRotateMatrix(degrees: Number): FloatArray {
    val angle = (finiteNumber(degrees) % 360) * PI / 180
    val c = cos(angle).toFloat(); val s = sin(angle).toFloat()
    return floatArrayOf(
        .213f+.787f*c-.213f*s, .715f-.715f*c-.715f*s, .072f-.072f*c+.928f*s, 0f, 0f,
        .213f-.213f*c+.143f*s, .715f+.285f*c+.140f*s, .072f-.072f*c-.283f*s, 0f, 0f,
        .213f-.213f*c-.787f*s, .715f-.715f*c+.715f*s, .072f+.928f*c+.072f*s, 0f, 0f,
        0f, 0f, 0f, 1f, 0f)
}

fun Modifier.saturate(percent: Number) = colorMatrix(saturateMatrix(percent))
fun Modifier.brightnessPercent(percent: Number) = colorMatrix(brightnessPercentMatrix(percent))
fun Modifier.sepia(percent: Number = 100) = colorMatrix(sepiaMatrix(percent))
fun Modifier.contrastPercent(percent: Number) = colorMatrix(contrastPercentMatrix(percent))
fun Modifier.invert(percent: Number = 100) = colorMatrix(invertMatrix(percent))
fun Modifier.hueRotate(degrees: Number) = colorMatrix(hueRotateMatrix(degrees))

// Shared software Gaussian for backdrop and silhouette filters. Premultiplied
// channels prevent translucent edges from acquiring dark halos.
internal fun gaussianBlurPixels(bitmap: Bitmap, sigma: Float) {
    val width = bitmap.width; val height = bitmap.height
    val radius = ceil(sigma * 4).toInt()
    val kernel = FloatArray(radius * 2 + 1) { i -> exp(-((i - radius).toDouble() * (i - radius)) / (2 * sigma.toDouble() * sigma)).toFloat() }
    val total = kernel.sum()
    for (i in kernel.indices) kernel[i] /= total
    val pixels = IntArray(width * height)
    val wide = if (bitmap.config == Bitmap.Config.RGBA_F16)
        ByteBuffer.allocateDirect(bitmap.byteCount).order(ByteOrder.nativeOrder()).also { bitmap.copyPixelsToBuffer(it); it.rewind() }
        else null
    if (wide == null) bitmap.getPixels(pixels, 0, width, 0, 0, width, height)
    val source = FloatArray(pixels.size * 4)
    val horizontal = FloatArray(source.size)
    for (i in pixels.indices) {
        if (wide != null) {
            val byteOffset = (i / width) * bitmap.rowBytes + (i % width) * 8
            for (channel in 0..3) {
                source[i * 4 + channel] = wide.readHalfComponent(byteOffset + channel * 2) * 255
            }
            continue
        }
        val alpha = (pixels[i] ushr 24) / 255f
        source[i * 4] = (pixels[i] shr 16 and 255) * alpha
        source[i * 4 + 1] = (pixels[i] shr 8 and 255) * alpha
        source[i * 4 + 2] = (pixels[i] and 255) * alpha
        source[i * 4 + 3] = alpha * 255
    }
    for (y in 0 until height) for (x in 0 until width) for (k in kernel.indices) {
        val sx = x + k - radius
        if (sx in 0 until width) for (channel in 0..3)
            horizontal[(y * width + x) * 4 + channel] += source[(y * width + sx) * 4 + channel] * kernel[k]
    }
    val value = FloatArray(4)
    for (y in 0 until height) for (x in 0 until width) {
        value.fill(0f)
        for (k in kernel.indices) {
            val sy = y + k - radius
            if (sy in 0 until height) for (channel in 0..3)
                value[channel] += horizontal[(sy * width + x) * 4 + channel] * kernel[k]
        }
        if (wide != null) {
            val byteOffset = y * bitmap.rowBytes + x * 8
            for (channel in 0..3) {
                wide.writeHalfComponent(byteOffset + channel * 2, value[channel] / 255)
            }
            continue
        }
        val alpha = value[3].roundToInt().coerceIn(0, 255)
        fun channel(index: Int) = if (value[3] == 0f) 0 else (value[index] * 255 / value[3]).roundToInt().coerceIn(0, 255)
        pixels[y * width + x] = (alpha shl 24) or (channel(0) shl 16) or (channel(1) shl 8) or channel(2)
    }
    if (wide != null) { wide.rewind(); bitmap.copyPixelsFromBuffer(wide) }
    else bitmap.setPixels(pixels, 0, width, 0, 0, width, height)
}

// These are serialized RGBA_F16 bit patterns, not numeric Short conversions.
// HalfFloat lint mistakes ByteBuffer serialization for numeric widening.
@SuppressLint("HalfFloat")
private fun ByteBuffer.readHalfComponent(offset: Int): Float = Half.toFloat(getShort(offset))

@SuppressLint("HalfFloat")
private fun ByteBuffer.writeHalfComponent(offset: Int, value: Float) {
    putShort(offset, Half.toHalf(value))
}
