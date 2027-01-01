package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Typeface
import android.graphics.fonts.Font as NativeFont
import android.graphics.fonts.FontFamily as NativeFontFamily
import android.graphics.fonts.FontVariationAxis
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Pass the result to the standard Font constructor's variationSettings parameter. */
public fun FontVariation.Settings.fontStretch(
    percent: Number,
    active: Boolean = true,
): FontVariation.Settings {
    val width = nativeFloat(finiteNumber(percent))
    require(width > 0) { "Font stretch must be positive" }
    if (!active) return this
    return FontVariation.Settings(
        *(settings.filterNot { it.axisName == "wdth" } + FontVariation.width(width)).toTypedArray(),
    )
}

public fun FontVariation.Settings.fontStretch(
    stretch: TW.FontStretch,
    active: Boolean = true,
): FontVariation.Settings = fontStretch(stretch.percent, active)

private data class FontWidthRange(
    val minimum: Float,
    val maximum: Float,
    val coordinateScale: Float,
    val variable: Boolean,
)

/** Reads the public native font's SFNT data, including fonts in a TrueType collection. */
private fun NativeFont.table(tag: Int): ByteBuffer? {
    val data = buffer.duplicate().order(ByteOrder.BIG_ENDIAN)
    if (data.limit() < 12) return null
    val offset =
        if (data.getInt(0) == 0x74746366) {
            val entry = 12L + ttcIndex.toLong() * 4
            if (entry < 0 || entry + 4 > data.limit()) return null
            data.getInt(entry.toInt())
        } else 0
    if (offset < 0 || offset.toLong() + 12 > data.limit()) return null
    val count = data.getShort(offset + 4).toInt() and 0xffff
    if (offset.toLong() + 12 + count.toLong() * 16 > data.limit()) return null
    for (index in 0 until count) {
        val record = offset + 12 + index * 16
        if (data.getInt(record) != tag) continue
        val start = data.getInt(record + 8)
        val length = data.getInt(record + 12)
        if (start < 0 || length < 0 || start.toLong() + length > data.limit()) return null
        data.position(start)
        data.limit(start + length)
        return data.slice().order(ByteOrder.BIG_ENDIAN)
    }
    return null
}

private fun NativeFont.widthRange(): FontWidthRange {
    val variations = table(0x66766172)
    if (variations != null && variations.limit() >= 16) {
        val start = variations.getShort(4).toInt() and 0xffff
        val count = variations.getShort(8).toInt() and 0xffff
        val size = variations.getShort(10).toInt() and 0xffff
        if (size >= 20 && start.toLong() + count.toLong() * size <= variations.limit()) {
            for (index in 0 until count) {
                val record = start + index * size
                if (variations.getInt(record) != 0x77647468) continue
                val minimum = variations.getInt(record + 4) / 65536f
                val normal = variations.getInt(record + 8) / 65536f
                val maximum = variations.getInt(record + 12) / 65536f
                val scale = if (normal == 1f) 100f else 1f
                if (maximum > 0 && maximum >= minimum)
                    return FontWidthRange(minimum * scale, maximum * scale, scale, true)
            }
        }
    }
    val os2 = table(0x4f532f32)
    val widthClass = if (os2 != null && os2.limit() >= 8) os2.getShort(6).toInt() and 0xffff else 0
    val width = TW.FontStretch.entries.getOrNull(widthClass - 1)?.percent ?: 100f
    return FontWidthRange(width, width, 1f, false)
}

/** Copies an explicit native font, retaining its source, other axes, weight and slant. */
private fun NativeFont.withWidth(width: Float): NativeFont {
    val range = widthRange()
    if (!range.variable) return this
    val value = width.coerceIn(range.minimum, range.maximum) / range.coordinateScale
    val retained = axes.orEmpty().filterNot { it.tag == "wdth" }
    return NativeFont.Builder(this)
        .setFontVariationSettings((retained + FontVariationAxis("wdth", value)).toTypedArray())
        .build()
}

/**
 * Selects real width faces before native style/weight matching. Alternative faces carry explicit
 * percentage descriptors, as in CSS font-face; their internal family may differ. The native source
 * family retains its own width metadata and variable-axis ranges.
 */
private fun NativeFontFamily.withWidth(
    width: Float,
    alternatives: Map<Number, List<NativeFont>>,
): NativeFontFamily {
    val original = (0 until size).map(::getFont)
    val candidates =
        original.map { font ->
            val range = font.widthRange()
            font to width.coerceIn(range.minimum, range.maximum)
        } +
            alternatives.flatMap { (descriptor, fonts) ->
                val declaredWidth = nativeFloat(finiteNumber(descriptor))
                require(declaredWidth > 0) { "Alternative font widths must be positive" }
                fonts.map { it to declaredWidth }
            }
    fun rank(value: Float): Pair<Int, Float> {
        val preferred = if (width <= 100f) value <= width else value >= width
        return (if (preferred) 0 else 1) to kotlin.math.abs(value - width)
    }
    val best =
        candidates.minWith(compareBy({ rank(it.second).first }, { rank(it.second).second })).second
    val selected =
        candidates
            .filter { it.second == best }
            .map { it.first.withWidth(it.second) }
            .distinctBy { it.style.weight to it.style.slant }
    if (selected == original) return this
    val family = NativeFontFamily.Builder(selected.first())
    selected.drop(1).forEach { family.addFont(it) }
    return family.build()
}

/**
 * Selects width faces for a Compose text style. Alternative faces carry explicit width percentages,
 * as in CSS font-face.
 */
public fun TW.fontStretch(
    family: NativeFontFamily,
    percent: Number,
    active: Boolean = true,
    alternatives: Map<Number, List<NativeFont>> = emptyMap(),
): FontFamily {
    val width = nativeFloat(finiteNumber(percent))
    require(width > 0) { "Font stretch must be positive" }
    val selected = if (active) family.withWidth(width, alternatives) else family
    return FontFamily(
        Typeface.CustomFallbackBuilder(selected).setStyle(family.getFont(0).style).build(),
    )
}

public fun TW.fontStretch(
    family: NativeFontFamily,
    stretch: TW.FontStretch,
    active: Boolean = true,
    alternatives: Map<Number, List<NativeFont>> = emptyMap(),
): FontFamily = fontStretch(family, stretch.percent, active, alternatives)
