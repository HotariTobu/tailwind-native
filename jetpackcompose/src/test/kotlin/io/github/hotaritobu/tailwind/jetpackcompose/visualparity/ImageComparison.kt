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

internal class DecodedPng(
    val width: Int,
    val height: Int,
    val pixels: IntArray,
) {
    val byteSize: Long
        get() = pixels.size.toLong() * 4L
}

internal class DecodedPngCache(
    private val maxBytes: Long = 24L * 1024L * 1024L,
    private val maxEntryBytes: Long = 4L * 1024L * 1024L,
) {
    private val entries = LinkedHashMap<String, DecodedPng>(128, 0.75f, true)
    private var currentBytes = 0L

    fun getCached(key: String): DecodedPng? = entries[key]

    fun getOrDecode(key: String, file: File): DecodedPng? {
        entries[key]?.let {
            return it
        }
        val boundsOpts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.absolutePath, boundsOpts)
        val estBytes = boundsOpts.outWidth.toLong() * boundsOpts.outHeight.toLong() * 4L
        if (estBytes <= 0L || estBytes > maxEntryBytes) return null
        val bitmap = loadPngBitmap(file)
        val decoded =
            try {
                val w = bitmap.width
                val h = bitmap.height
                val pixels = IntArray(w * h)
                bitmap.getPixels(pixels, 0, w, 0, 0, w, h)
                DecodedPng(w, h, pixels)
            } finally {
                bitmap.recycle()
            }
        val size = decoded.byteSize
        if (size <= maxEntryBytes && size <= maxBytes) {
            entries[key] = decoded
            currentBytes += size
            val iter = entries.entries.iterator()
            while (currentBytes > maxBytes && iter.hasNext()) {
                val oldest = iter.next()
                currentBytes -= oldest.value.byteSize
                iter.remove()
            }
        }
        return decoded
    }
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
    val clampedRects = rects.mapNotNull { r ->
        if (r.size != 4) return@mapNotNull null
        val x0 = r[0].coerceIn(0, bw)
        val y0 = r[1].coerceIn(0, bh)
        val x1 = r[2].coerceIn(x0, bw)
        val y1 = r[3].coerceIn(y0, bh)
        if (x1 > x0 && y1 > y0) intArrayOf(x0, y0, x1, y1) else null
    }
    if (clampedRects.isEmpty()) return false to "empty stroke band"

    fun inBand(x: Int, y: Int): Boolean {
        for (r in clampedRects) {
            if (x >= r[0] && x < r[2] && y >= r[1] && y < r[3]) return true
        }
        return false
    }

    // Dynamically determine the two representative colors (stroke & gap) from the browser band.
    val firstRect = clampedRects[0]
    val seedPixel = bPixels[firstRect[1] * bw + firstRect[0]]
    var ref2 = seedPixel
    var maxDistFromSeed = -1.0
    for (r in clampedRects) {
        for (y in r[1] until r[3]) {
            val row = y * bw
            for (x in r[0] until r[2]) {
                val bp = bPixels[row + x]
                val d = pixelDistance(bp, seedPixel)
                if (d > maxDistFromSeed) {
                    maxDistFromSeed = d
                    ref2 = bp
                }
            }
        }
    }
    var ref1 = ref2
    var contrast = -1.0
    for (r in clampedRects) {
        for (y in r[1] until r[3]) {
            val row = y * bw
            for (x in r[0] until r[2]) {
                val bp = bPixels[row + x]
                val d = pixelDistance(bp, ref2)
                if (d > contrast) {
                    contrast = d
                    ref1 = bp
                }
            }
        }
    }
    if (contrast < 0.05) return false to "empty stroke band (contrast=${"%.3f".format(contrast)})"

    val colorTolerance = contrast * 0.45
    var outsideDiffs = 0
    var bandTotal = 0
    var nPop1 = 0
    var nPop2 = 0

    for (y in 0 until bh) {
        val row = y * bw
        for (x in 0 until bw) {
            val idx = row + x
            val bp = bPixels[idx]
            val np = nPixels[idx]
            if (!inBand(x, y)) {
                val ba = (bp ushr 24) and 0xFF
                val na = (np ushr 24) and 0xFF
                if (ba != 0 || na != 0) {
                    val br = (bp ushr 16) and 0xFF
                    val bg = (bp ushr 8) and 0xFF
                    val bb = bp and 0xFF
                    val nr = (np ushr 16) and 0xFF
                    val ng = (np ushr 8) and 0xFF
                    val nb = np and 0xFF
                    if (
                        abs(ba - na) > 3 || abs(br - nr) > 3 || abs(bg - ng) > 3 || abs(bb - nb) > 3
                    ) {
                        outsideDiffs++
                    }
                }
            } else {
                bandTotal++
                val d1 = pixelDistance(np, ref1)
                val d2 = pixelDistance(np, ref2)
                if (d1 < d2 && d1 <= colorTolerance) {
                    nPop1++
                } else if (d2 < d1 && d2 <= colorTolerance) {
                    nPop2++
                }
            }
        }
    }

    if (outsideDiffs > 0) return false to "outside stroke band diff=$outsideDiffs"
    if (bandTotal == 0) return false to "empty stroke band"
    val pop1Ratio = nPop1.toDouble() / bandTotal
    val pop2Ratio = nPop2.toDouble() / bandTotal
    if (pop1Ratio < 0.12 || pop2Ratio < 0.12) {
        return false to
            "not dashed/dotted (pop1=${"%.2f".format(pop1Ratio)}, pop2=${"%.2f".format(pop2Ratio)})"
    }

    fun isOn(x: Int, y: Int): Boolean {
        val np = nPixels[y * bw + x]
        return pixelDistance(np, ref2) < pixelDistance(np, ref1)
    }

    for ((rectIdx, rect) in clampedRects.withIndex()) {
        val x0 = rect[0]
        val y0 = rect[1]
        val x1 = rect[2]
        val y1 = rect[3]
        var transitions = 0
        if ((x1 - x0) >= (y1 - y0)) {
            val my = ((y0 + y1) / 2).coerceIn(y0, y1 - 1)
            var prevOn = isOn(x0, my)
            for (x in (x0 + 1) until x1) {
                val on = isOn(x, my)
                if (on != prevOn) {
                    transitions++
                    prevOn = on
                }
            }
        } else {
            val mx = ((x0 + x1) / 2).coerceIn(x0, x1 - 1)
            var prevOn = isOn(mx, y0)
            for (y in (y0 + 1) until y1) {
                val on = isOn(mx, y)
                if (on != prevOn) {
                    transitions++
                    prevOn = on
                }
            }
        }
        if (transitions < 2) {
            return false to "insufficient dash transitions ($transitions) on rect $rectIdx"
        }
    }
    return true to "ok"
}

internal fun comparePixels(
    bw: Int,
    bh: Int,
    bPixels: IntArray,
    nw: Int,
    nh: Int,
    nPixels: IntArray,
    maxAeRatio: Double,
    uaDashBandRects: List<IntArray>?,
): ImageComparisonResult {
    if (bw != nw || bh != nh) {
        return ImageComparisonResult.Fail(
            "dimension mismatch: browser=${bw}x${bh}, native=${nw}x${nh}",
        )
    }
    val total = bw * bh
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

internal fun compareBitmapsStreaming(
    browser: Bitmap,
    native: Bitmap,
    maxAeRatio: Double,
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
    val stripRows = 64
    val bStrip = IntArray(bw * stripRows)
    val nStrip = IntArray(nw * stripRows)
    var diffPixels = 0
    var errorSum = 0.0
    var y = 0
    while (y < bh) {
        val rows = minOf(stripRows, bh - y)
        browser.getPixels(bStrip, 0, bw, 0, y, bw, rows)
        native.getPixels(nStrip, 0, nw, 0, y, nw, rows)
        val count = bw * rows
        for (i in 0 until count) {
            val d = pixelDistance(bStrip[i], nStrip[i])
            if (d > 0.01) {
                diffPixels++
                errorSum += d
            }
        }
        y += rows
    }
    if (diffPixels == 0) return ImageComparisonResult.Pass
    val total = bw.toLong() * bh.toLong()
    val ratio = errorSum / total.coerceAtLeast(1L)
    if (maxAeRatio > 0.0 && ratio <= maxAeRatio) return ImageComparisonResult.Pass
    return ImageComparisonResult.Fail(
        "AE=${"%.3f".format(errorSum)} (${"%.6f".format(ratio)}, px=$diffPixels), maxAeRatio=$maxAeRatio",
    )
}

internal fun writeDiffBitmapFromBitmaps(browser: Bitmap, native: Bitmap, outFile: File) {
    val bw = browser.width
    val bh = browser.height
    val nw = native.width
    val nh = native.height
    val w = maxOf(bw, nw)
    val h = maxOf(bh, nh)
    val bRow = IntArray(bw)
    val nRow = IntArray(nw)
    val outRow = IntArray(w)
    val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    try {
        for (y in 0 until h) {
            val inBY = y < bh
            val inNY = y < nh
            if (inBY) browser.getPixels(bRow, 0, bw, 0, y, bw, 1)
            if (inNY) native.getPixels(nRow, 0, nw, 0, y, nw, 1)
            for (x in 0 until w) {
                outRow[x] =
                    if (inBY && inNY && x < bw && x < nw) {
                        val bp = bRow[x]
                        val np = nRow[x]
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
            bmp.setPixels(outRow, 0, w, 0, y, w, 1)
        }
        FileOutputStream(outFile).use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    } finally {
        bmp.recycle()
    }
}

internal fun writeDiffBitmap(
    bw: Int,
    bh: Int,
    bPixels: IntArray,
    nw: Int,
    nh: Int,
    nPixels: IntArray,
    outFile: File,
) {
    val w = maxOf(bw, nw)
    val h = maxOf(bh, nh)
    val out = IntArray(w * h)
    for (y in 0 until h) {
        val outRow = y * w
        val inBY = y < bh
        val inNY = y < nh
        val bRow = y * bw
        val nRow = y * nw
        for (x in 0 until w) {
            out[outRow + x] =
                if (inBY && inNY && x < bw && x < nw) {
                    val bp = bPixels[bRow + x]
                    val np = nPixels[nRow + x]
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
