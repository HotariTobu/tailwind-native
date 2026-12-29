package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.File
import java.io.FileOutputStream
import kotlin.math.abs
import kotlin.math.sqrt

internal sealed interface ImageComparisonResult {
    data object Pass : ImageComparisonResult

    data class Fail(val reason: String) : ImageComparisonResult
}

internal fun loadPngBitmap(file: File): Bitmap {
    val opts =
        BitmapFactory.Options().apply {
            inScaled = false
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
    return requireNotNull(BitmapFactory.decodeFile(file.absolutePath, opts)) {
        "Failed to decode PNG: ${file.absolutePath}"
    }
}

private fun pixelDistance(bPixel: Int, nPixel: Int): Double {
    val ba = (bPixel ushr 24) and 0xFF
    val na = (nPixel ushr 24) and 0xFF
    if (ba == 0 && na == 0) return 0.0
    val br = (bPixel ushr 16) and 0xFF
    val bg = (bPixel ushr 8) and 0xFF
    val bb = bPixel and 0xFF
    val nr = (nPixel ushr 16) and 0xFF
    val ng = (nPixel ushr 8) and 0xFF
    val nb = nPixel and 0xFF
    val dr = (br * ba - nr * na) / (255.0 * 255.0)
    val dg = (bg * ba - ng * na) / (255.0 * 255.0)
    val db = (bb * ba - nb * na) / (255.0 * 255.0)
    if (ba == 255 && na == 255) {
        return sqrt((dr * dr + dg * dg + db * db) / 3.0)
    }
    val da = (ba - na) / 255.0
    return sqrt((dr * dr + dg * dg + db * db + da * da) / 4.0)
}

private fun pixelsMatch(bPixel: Int, nPixel: Int): Boolean = pixelDistance(bPixel, nPixel) <= 0.01

private fun verifyUaDash(
    bw: Int,
    bh: Int,
    bPixels: IntArray,
    nw: Int,
    nh: Int,
    nPixels: IntArray,
    rects: List<IntArray>,
): Pair<Boolean, String> {
    if (bw != nw || bh != nh) {
        return false to "dimension mismatch ${bw}x${bh} vs ${nw}x${nh}"
    }
    fun inBand(x: Int, y: Int): Boolean {
        for (r in rects) {
            if (r.size == 4 && x >= r[0] && x < r[2] && y >= r[1] && y < r[3]) return true
        }
        return false
    }

    var outsideDiffs = 0
    var bandTotal = 0
    var bDark = 0
    var nStroke = 0
    var nGap = 0

    for (y in 0 until bh) {
        for (x in 0 until bw) {
            val idx = y * bw + x
            val bp = bPixels[idx]
            val np = nPixels[idx]
            val br = (bp ushr 16) and 0xFF
            val bg = (bp ushr 8) and 0xFF
            val bb = bp and 0xFF
            val nr = (np ushr 16) and 0xFF
            val ng = (np ushr 8) and 0xFF
            val nb = np and 0xFF
            if (!inBand(x, y)) {
                if (abs(br - nr) > 3 || abs(bg - ng) > 3 || abs(bb - nb) > 3) {
                    outsideDiffs++
                }
            } else {
                bandTotal++
                val bSum = br + bg + bb
                val nSum = nr + ng + nb
                if (bSum < 360) bDark++
                if (nSum < 360) nStroke++ else if (nSum > 540) nGap++
            }
        }
    }

    if (outsideDiffs > 0) return false to "outside stroke band diff=$outsideDiffs"
    if (bandTotal == 0 || bDark == 0) return false to "empty stroke band"
    val strokeRatio = nStroke.toDouble() / bandTotal
    val gapRatio = nGap.toDouble() / bandTotal
    if (strokeRatio < 0.12 || gapRatio < 0.12) {
        return false to
            "not dashed/dotted (stroke=${"%.2f".format(strokeRatio)}, gap=${"%.2f".format(gapRatio)})"
    }

    val first = rects[0]
    val (x0, y0, x1, y1) = listOf(first[0], first[1], first[2], first[3])
    var transitions = 0
    fun isOn(x: Int, y: Int): Boolean {
        val np = nPixels[y * bw + x]
        val nr = (np ushr 16) and 0xFF
        val ng = (np ushr 8) and 0xFF
        val nb = np and 0xFF
        return (nr + ng + nb) < 450
    }
    if ((x1 - x0) >= (y1 - y0)) {
        val my = (y0 + y1) / 2
        var prevOn = isOn(x0, my)
        for (x in (x0 + 1) until x1) {
            val on = isOn(x, my)
            if (on != prevOn) {
                transitions++
                prevOn = on
            }
        }
    } else {
        val mx = (x0 + x1) / 2
        var prevOn = isOn(mx, y0)
        for (y in (y0 + 1) until y1) {
            val on = isOn(mx, y)
            if (on != prevOn) {
                transitions++
                prevOn = on
            }
        }
    }
    if (transitions < 2) return false to "insufficient dash transitions ($transitions)"
    return true to "ok"
}

internal fun compareBitmaps(
    browser: Bitmap,
    native: Bitmap,
    maxAeRatio: Double,
    uaDashBandRects: List<IntArray>?,
): ImageComparisonResult {
    val bw = browser.width
    val bh = browser.height
    val nw = native.width
    val nh = native.height
    if (bw != nw || bh != nh) {
        return ImageComparisonResult.Fail(
            "dimension mismatch: browser=${bw}x${bh}, native=${nw}x${nh}",
        )
    }
    val total = bw * bh
    val bPixels = IntArray(total)
    val nPixels = IntArray(total)
    browser.getPixels(bPixels, 0, bw, 0, 0, bw, bh)
    native.getPixels(nPixels, 0, nw, 0, 0, nw, nh)

    var diffPixels = 0
    var errorSum = 0.0
    for (i in 0 until total) {
        val d = pixelDistance(bPixels[i], nPixels[i])
        if (d > 0.01) {
            diffPixels++
            errorSum += d
        }
    }
    if (diffPixels == 0) return ImageComparisonResult.Pass
    val ratio = errorSum / total.coerceAtLeast(1)
    if (maxAeRatio > 0.0 && ratio <= maxAeRatio) return ImageComparisonResult.Pass
    if (!uaDashBandRects.isNullOrEmpty()) {
        val (ok, reason) = verifyUaDash(bw, bh, bPixels, nw, nh, nPixels, uaDashBandRects)
        if (ok) return ImageComparisonResult.Pass
        return ImageComparisonResult.Fail(
            "AE=${"%.3f".format(errorSum)} (${"%.6f".format(ratio)}, px=$diffPixels), uaDash=$reason",
        )
    }
    return ImageComparisonResult.Fail(
        "AE=${"%.3f".format(errorSum)} (${"%.6f".format(ratio)}, px=$diffPixels), maxAeRatio=$maxAeRatio",
    )
}

internal fun writeDiffBitmap(browser: Bitmap, native: Bitmap, outFile: File) {
    val w = maxOf(browser.width, native.width)
    val h = maxOf(browser.height, native.height)
    val out = IntArray(w * h)
    for (y in 0 until h) {
        for (x in 0 until w) {
            val inB = x < browser.width && y < browser.height
            val inN = x < native.width && y < native.height
            out[y * w + x] =
                if (inB && inN) {
                    val bp = browser.getPixel(x, y)
                    val np = native.getPixel(x, y)
                    if (pixelsMatch(bp, np)) {
                        val r = ((bp ushr 16) and 0xFF) / 3 + 170
                        val g = ((bp ushr 8) and 0xFF) / 3 + 170
                        val b = (bp and 0xFF) / 3 + 170
                        (0xFF shl 24) or (r shl 16) or (g shl 8) or b
                    } else {
                        0xFFFF0000.toInt()
                    }
                } else {
                    0xFFFF0000.toInt()
                }
        }
    }
    val bmp = Bitmap.createBitmap(out, w, h, Bitmap.Config.ARGB_8888)
    try {
        FileOutputStream(outFile).use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    } finally {
        bmp.recycle()
    }
}
