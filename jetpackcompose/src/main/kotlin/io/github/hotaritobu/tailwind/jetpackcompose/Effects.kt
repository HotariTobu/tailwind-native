package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Bitmap
import androidx.compose.ui.Modifier
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.roundToInt
import kotlin.math.sin

/** Gaussian standard deviation in dp; preserves layout and includes visible overflow. */
public fun Modifier.blur(token: TW.Blur): Modifier = blur(token.points)

public fun Modifier.blur(points: Number): Modifier {
    val sigma = nativeFloat(finiteNumber(points))
    require(sigma >= 0) { "Blur radius must be finite and nonnegative" }
    return elementDeclaration(
        TWResolvedElementRecord.Filter(TWElementFilterDeclaration.Blur(sigma)),
    )
}

private fun Modifier.filterPercent(
    value: Number,
    declaration: (Double) -> TWElementFilterDeclaration,
): Modifier {
    val percent = finiteNumber(value)
    filterAmount(percent)
    return elementDeclaration(TWResolvedElementRecord.Filter(declaration(percent)))
}

internal fun filterAmount(value: Number): Float {
    val number = finiteNumber(value)
    require(number >= 0) { "Filter amount must be nonnegative" }
    return nativeFloat(number / 100)
}

internal fun saturateMatrix(percent: Number): FloatArray {
    val s = filterAmount(percent)
    val r = .213f * (1 - s)
    val g = .715f * (1 - s)
    val b = .072f * (1 - s)
    return floatArrayOf(
        r + s,
        g,
        b,
        0f,
        0f,
        r,
        g + s,
        b,
        0f,
        0f,
        r,
        g,
        b + s,
        0f,
        0f,
        0f,
        0f,
        0f,
        1f,
        0f,
    )
}

internal fun brightnessPercentMatrix(percent: Number): FloatArray {
    val b = filterAmount(percent)
    return floatArrayOf(
        b,
        0f,
        0f,
        0f,
        0f,
        0f,
        b,
        0f,
        0f,
        0f,
        0f,
        0f,
        b,
        0f,
        0f,
        0f,
        0f,
        0f,
        1f,
        0f,
    )
}

internal fun grayscaleMatrix(percent: Number = 100): FloatArray {
    val amount = filterAmount(percent).coerceAtMost(1f)
    val r = .2126f * amount
    val g = .7152f * amount
    val b = .0722f * amount
    val unchanged = 1 - amount
    return floatArrayOf(
        r + unchanged,
        g,
        b,
        0f,
        0f,
        r,
        g + unchanged,
        b,
        0f,
        0f,
        r,
        g,
        b + unchanged,
        0f,
        0f,
        0f,
        0f,
        0f,
        1f,
        0f,
    )
}

public fun Modifier.grayscalePercent(percent: Number = 100): Modifier =
    filterPercent(percent) { TWElementFilterDeclaration.Grayscale(it) }

internal fun sepiaMatrix(percent: Number = 100): FloatArray {
    val amount = filterAmount(percent).coerceAtMost(1f)
    return floatArrayOf(
        1 - .607f * amount,
        .769f * amount,
        .189f * amount,
        0f,
        0f,
        .349f * amount,
        1 - .314f * amount,
        .168f * amount,
        0f,
        0f,
        .272f * amount,
        .534f * amount,
        1 - .869f * amount,
        0f,
        0f,
        0f,
        0f,
        0f,
        1f,
        0f,
    )
}

internal fun contrastPercentMatrix(percent: Number): FloatArray {
    val c = filterAmount(percent)
    val offset = 255 * .5f * (1 - c)
    return floatArrayOf(
        c,
        0f,
        0f,
        0f,
        offset,
        0f,
        c,
        0f,
        0f,
        offset,
        0f,
        0f,
        c,
        0f,
        offset,
        0f,
        0f,
        0f,
        1f,
        0f,
    )
}

internal fun invertMatrix(percent: Number = 100): FloatArray {
    val amount = filterAmount(percent).coerceAtMost(1f)
    val factor = 1 - 2 * amount
    val offset = 255 * amount
    return floatArrayOf(
        factor,
        0f,
        0f,
        0f,
        offset,
        0f,
        factor,
        0f,
        0f,
        offset,
        0f,
        0f,
        factor,
        0f,
        offset,
        0f,
        0f,
        0f,
        1f,
        0f,
    )
}

internal fun hueRotateMatrix(degrees: Number): FloatArray {
    val angle = (finiteNumber(degrees) % 360) * PI / 180
    val c = cos(angle).toFloat()
    val s = sin(angle).toFloat()
    return floatArrayOf(
        .213f + .787f * c - .213f * s,
        .715f - .715f * c - .715f * s,
        .072f - .072f * c + .928f * s,
        0f,
        0f,
        .213f - .213f * c + .143f * s,
        .715f + .285f * c + .140f * s,
        .072f - .072f * c - .283f * s,
        0f,
        0f,
        .213f - .213f * c - .787f * s,
        .715f - .715f * c + .715f * s,
        .072f + .928f * c + .072f * s,
        0f,
        0f,
        0f,
        0f,
        0f,
        1f,
        0f,
    )
}

public fun Modifier.saturate(percent: Number): Modifier =
    filterPercent(percent) { TWElementFilterDeclaration.Saturate(it) }

public fun Modifier.brightnessPercent(percent: Number): Modifier =
    filterPercent(percent) { TWElementFilterDeclaration.Brightness(it) }

public fun Modifier.sepia(percent: Number = 100): Modifier =
    filterPercent(percent) { TWElementFilterDeclaration.Sepia(it) }

public fun Modifier.contrastPercent(percent: Number): Modifier =
    filterPercent(percent) { TWElementFilterDeclaration.Contrast(it) }

public fun Modifier.invert(percent: Number = 100): Modifier =
    filterPercent(percent) { TWElementFilterDeclaration.Invert(it) }

public fun Modifier.hueRotate(degrees: Number): Modifier =
    elementDeclaration(
        TWResolvedElementRecord.Filter(
            TWElementFilterDeclaration.Hue(finiteNumber(degrees) % 360),
        ),
    )

// Shared software Gaussian for backdrop and silhouette filters. Premultiplied
// channels prevent translucent edges from acquiring dark halos.
internal fun gaussianBlurPixels(bitmap: Bitmap, sigma: Float) {
    val width = bitmap.width
    val height = bitmap.height
    val radius = ceil(sigma * 4).toInt()
    val kernel =
        FloatArray(radius * 2 + 1) { i ->
            exp(-((i - radius).toDouble() * (i - radius)) / (2 * sigma.toDouble() * sigma))
                .toFloat()
        }
    val total = kernel.sum()
    for (i in kernel.indices) kernel[i] /= total
    val pixels = IntArray(width * height)
    val wide =
        if (bitmap.config == Bitmap.Config.RGBA_F16)
            ByteBuffer.allocateDirect(bitmap.byteCount).order(ByteOrder.nativeOrder()).also {
                bitmap.copyPixelsToBuffer(it)
                it.rewind()
            }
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
        if (sx in 0 until width)
            for (channel in 0..3) horizontal[(y * width + x) * 4 + channel] +=
                source[(y * width + sx) * 4 + channel] * kernel[k]
    }
    val value = FloatArray(4)
    for (y in 0 until height) for (x in 0 until width) {
        value.fill(0f)
        for (k in kernel.indices) {
            val sy = y + k - radius
            if (sy in 0 until height)
                for (channel in 0..3) value[channel] +=
                    horizontal[(sy * width + x) * 4 + channel] * kernel[k]
        }
        if (wide != null) {
            val byteOffset = y * bitmap.rowBytes + x * 8
            for (channel in 0..3) {
                wide.writeHalfComponent(byteOffset + channel * 2, value[channel] / 255)
            }
            continue
        }
        val alpha = value[3].roundToInt().coerceIn(0, 255)
        fun channel(index: Int) =
            if (value[3] == 0f) 0 else (value[index] * 255 / value[3]).roundToInt().coerceIn(0, 255)
        pixels[y * width + x] =
            (alpha shl 24) or (channel(0) shl 16) or (channel(1) shl 8) or channel(2)
    }
    if (wide != null) {
        wide.rewind()
        bitmap.copyPixelsFromBuffer(wide)
    } else bitmap.setPixels(pixels, 0, width, 0, 0, width, height)
}

internal fun ByteBuffer.readHalfComponent(offset: Int): Float = twHalfBitsToFloat(getShort(offset))

internal fun ByteBuffer.writeHalfComponent(offset: Int, value: Float) {
    putShort(offset, twFloatToHalfBits(value))
}

private fun twHalfBitsToFloat(bits: Short): Float {
    val h = bits.toInt() and 0xFFFF
    val sign = (h and 0x8000) shl 16
    val exp = (h ushr 10) and 0x1F
    val mant = h and 0x03FF
    val outBits =
        when (exp) {
            0 ->
                if (mant == 0) {
                    sign
                } else {
                    var m = mant
                    var e = -14
                    while ((m and 0x0400) == 0) {
                        m = m shl 1
                        e--
                    }
                    m = m and 0x03FF
                    sign or ((e + 127) shl 23) or (m shl 13)
                }
            31 -> sign or 0x7F800000 or (mant shl 13)
            else -> sign or ((exp - 15 + 127) shl 23) or (mant shl 13)
        }
    return Float.fromBits(outBits)
}

private fun twFloatToHalfBits(value: Float): Short {
    val f = value.toRawBits()
    val sign = (f ushr 16) and 0x8000
    val exp = (f ushr 23) and 0xFF
    val mant = f and 0x007FFFFF
    val out =
        when {
            exp == 0xFF ->
                if (mant == 0) sign or 0x7C00 else sign or 0x7C00 or (mant ushr 13).coerceAtLeast(1)
            exp > 142 -> sign or 0x7C00
            exp < 113 ->
                if (exp < 102) {
                    sign
                } else {
                    val fullMant = 0x00800000 or mant
                    val shift = 126 - exp
                    val halfMant = fullMant ushr shift
                    val remainder = fullMant and ((1 shl shift) - 1)
                    val halfway = 1 shl (shift - 1)
                    val roundUp =
                        remainder > halfway || (remainder == halfway && (halfMant and 1) != 0)
                    sign or (halfMant + if (roundUp) 1 else 0)
                }
            else -> {
                val halfExp = (exp - 112) shl 10
                val halfMant = mant ushr 13
                val remainder = mant and 0x1FFF
                val roundUp = remainder > 0x1000 || (remainder == 0x1000 && (halfMant and 1) != 0)
                sign or (halfExp + halfMant + if (roundUp) 1 else 0)
            }
        }
    return out.toShort()
}
