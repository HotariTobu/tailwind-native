package dev.tailwind.nativeui

import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BlendMode
import android.graphics.BlendModeColorFilter
import android.graphics.Canvas
import android.graphics.ColorFilter
import android.graphics.Paint
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.graphics.drawable.ScaleDrawable
import android.graphics.drawable.StateListDrawable
import android.view.View
import android.widget.SeekBar
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import android.graphics.Color as AndroidColor

/**
 * Colors the enabled primary track of the original stock Material [SeekBar].
 *
 * Call on the UI thread, typically from `AndroidView(update = { it.accent(color, active) })`.
 * The inactive declaration releases this view's previous accent. An unsupported drawable
 * keeps its native paint. Thumb, disabled track, and ripple keep their native colors.
 */
fun SeekBar.accent(color: Color, active: Boolean = true): TWSeekBarAccent =
    TWSeekBarAccent(this).apply {
        if (active) accent(color) else accentAuto()
    }

/** Releases this view's accent and restores the previous track filter if still owned. */
fun SeekBar.accentAuto(active: Boolean = true): TWSeekBarAccent =
    TWSeekBarAccent(this).apply { accentAuto(active) }

/** Applies subsequent active declarations to the same native view. */
class TWSeekBarAccent internal constructor(private val view: SeekBar) {
    fun accent(color: Color, active: Boolean = true): TWSeekBarAccent = apply {
        if (active) {
            if (color == Color.Unspecified) view.releaseAccent()
            else view.applyAccent(color.toArgb())
        }
    }

    fun accentAuto(active: Boolean = true): TWSeekBarAccent = apply {
        if (active) view.releaseAccent()
    }
}

private class SeekBarAccentLease(
    val track: GradientDrawable,
    val original: ColorFilter?,
    val installed: BlendModeColorFilter,
    val source: Int,
    val canvas: Int,
)

private fun SeekBar.releaseAccent() {
    val lease = getTag(R.id.tw_seek_bar_accent) as? SeekBarAccentLease ?: return
    setTag(R.id.tw_seek_bar_accent, null)
    if (lease.track.colorFilter === lease.installed) lease.track.colorFilter = lease.original
}

private fun SeekBar.applyAccent(source: Int) {
    val track = enabledPrimaryTrack()
    val lease = getTag(R.id.tw_seek_bar_accent) as? SeekBarAccentLease
    if (lease?.track !== track) releaseAccent()
    if (track == null) return

    val canvas = if (AndroidColor.alpha(source) == 255) AndroidColor.BLACK else accentCanvas()
    val owned = lease?.takeIf { it.track === track && track.colorFilter === it.installed }
    if (owned?.source == source && owned.canvas == canvas) return

    val original = if (owned != null) owned.original else track.colorFilter
    val opaqueAccent = if (AndroidColor.alpha(source) == 255) source else compositeAccent(source, canvas)
    val filter = BlendModeColorFilter(opaqueAccent, BlendMode.SRC_IN)
    track.colorFilter = filter
    setTag(R.id.tw_seek_bar_accent, SeekBarAccentLease(track, original, filter, source, canvas))
}

private fun SeekBar.enabledPrimaryTrack(): GradientDrawable? {
    val layers = progressDrawable as? LayerDrawable ?: return null
    val scale = layers.findDrawableByLayerId(android.R.id.progress) as? ScaleDrawable ?: return null
    val selector = scale.drawable as? StateListDrawable ?: return null
    val enabled = selector.findStateDrawableIndex(intArrayOf(android.R.attr.state_enabled))
    val disabled = selector.findStateDrawableIndex(intArrayOf(-android.R.attr.state_enabled))
    if (enabled < 0 || disabled < 0 || enabled == disabled) return null
    return selector.getStateDrawable(enabled) as? GradientDrawable
}

internal fun View.accentCanvas(): Int {
    val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
    val fallback = if (night == Configuration.UI_MODE_NIGHT_YES) AndroidColor.BLACK else AndroidColor.WHITE
    val attributes = context.obtainStyledAttributes(intArrayOf(android.R.attr.colorBackground))
    return try {
        attributes.getColor(0, fallback).takeIf { AndroidColor.alpha(it) == 255 } ?: fallback
    } finally {
        attributes.recycle()
    }
}

internal fun compositeAccent(source: Int, canvas: Int): Int {
    // Match Android's own software Canvas source-over quantization on each SDK.
    val pixel = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)
    return try {
        Canvas(pixel).apply {
            drawColor(canvas)
            drawRect(0f, 0f, 1f, 1f, Paint().apply { color = source })
        }
        pixel.getPixel(0, 0)
    } finally {
        pixel.recycle()
    }
}
