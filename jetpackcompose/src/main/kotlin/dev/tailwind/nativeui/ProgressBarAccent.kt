package dev.tailwind.nativeui

import android.graphics.BlendMode
import android.graphics.BlendModeColorFilter
import android.graphics.ColorFilter
import android.graphics.drawable.Animatable
import android.graphics.drawable.AnimatedVectorDrawable
import android.graphics.drawable.Drawable
import android.graphics.drawable.DrawableContainer
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.graphics.drawable.ScaleDrawable
import android.graphics.drawable.VectorDrawable
import android.widget.ProgressBar
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import android.graphics.Color as AndroidColor

/**
 * Colors the original stock horizontal [ProgressBar]'s primary and secondary determinate tracks.
 * Call on the UI thread, typically from `AndroidView(update = { it.accent(color, active) })`.
 * The inactive declaration releases this view's previous accent. Indeterminate and unsupported
 * drawables retain their native paint.
 */
fun ProgressBar.accent(color: Color, active: Boolean = true): TWProgressBarAccent =
    TWProgressBarAccent(this).apply {
        if (active) accent(color) else accentAuto()
    }

/**
 * Also colors the exact [indeterminateDrawable] supplied by the caller, while this view still owns it.
 * Pass the original animated vector from a horizontal progress bar or the animated child of a stock
 * circular progress bar's indeterminate drawable. A supported circular selector keeps choosing
 * between its original animated and static children; both receive the accent.
 * Later declarations on the returned handle retain this selection. Replacing the drawable requires
 * a new explicit declaration.
 */
fun ProgressBar.accent(color: Color, indeterminateDrawable: AnimatedVectorDrawable, active: Boolean = true): TWProgressBarAccent =
    TWProgressBarAccent(this, indeterminateDrawable).apply {
        if (active) accent(color) else accentAuto()
    }

/** Releases this view's accent, restoring each previous filter that is still owned. */
fun ProgressBar.accentAuto(active: Boolean = true): TWProgressBarAccent =
    TWProgressBarAccent(this).apply { accentAuto(active) }

/** Applies subsequent active declarations to the same native view. */
class TWProgressBarAccent internal constructor(
    private val view: ProgressBar,
    private val indeterminateDrawable: AnimatedVectorDrawable?,
) {
    internal constructor(view: ProgressBar) : this(view, null)

    fun accent(color: Color, active: Boolean = true): TWProgressBarAccent = apply {
        if (active) {
            if (color == Color.Unspecified) view.releaseProgressAccent()
            else view.applyProgressAccent(color.toArgb(), indeterminateDrawable)
        }
    }

    fun accentAuto(active: Boolean = true): TWProgressBarAccent = apply {
        if (active) view.releaseProgressAccent()
    }
}

private class ProgressTrackFilter(val track: Drawable, val original: ColorFilter?)

private class ProgressAccentLease(
    val tracks: List<ProgressTrackFilter>,
    val installed: BlendModeColorFilter,
    val source: Int,
    val canvas: Int,
) {
    fun restore(entry: ProgressTrackFilter) {
        if (entry.track.colorFilter === installed) entry.track.colorFilter = entry.original
    }
}

private fun ProgressBar.releaseProgressAccent() {
    val lease = getTag(R.id.tw_progress_bar_accent) as? ProgressAccentLease ?: return
    setTag(R.id.tw_progress_bar_accent, null)
    lease.tracks.forEach(lease::restore)
}

private fun ProgressBar.applyProgressAccent(source: Int, supplied: AnimatedVectorDrawable?) {
    val tracks = determinateAccentTracks() + indeterminateAccentTracks(supplied)
    if (tracks.isEmpty()) {
        releaseProgressAccent()
        return
    }
    val previous = getTag(R.id.tw_progress_bar_accent) as? ProgressAccentLease
    previous?.let { lease ->
        for (entry in lease.tracks) if (tracks.none { it === entry.track }) lease.restore(entry)
    }

    val opaque = AndroidColor.alpha(source) == 255
    val canvas = if (opaque) AndroidColor.BLACK else accentCanvas()
    val filter = previous?.takeIf { it.source == source && it.canvas == canvas }?.installed
        ?: BlendModeColorFilter(if (opaque) source else compositeAccent(source, canvas), BlendMode.SRC_IN)
    val owned = tracks.map { track ->
        val entry = previous?.takeIf { track.colorFilter === it.installed }?.tracks?.firstOrNull { it.track === track }
            ?: ProgressTrackFilter(track, track.colorFilter)
        if (track.colorFilter !== filter) track.colorFilter = filter
        entry
    }
    setTag(R.id.tw_progress_bar_accent, ProgressAccentLease(owned, filter, source, canvas))
}

private fun ProgressBar.indeterminateAccentTracks(supplied: AnimatedVectorDrawable?): List<Drawable> {
    if (supplied == null) return emptyList()
    val root = indeterminateDrawable ?: return emptyList()
    if (root.callback !== this) return emptyList()
    if (root === supplied) return listOf(supplied)
    if (!isIndeterminate || progressDrawable != null || root !is DrawableContainer ||
        root !is Animatable || supplied.callback !== root
    ) return emptyList()

    // The stock circular indicator keeps a separate static vector for reduced motion.
    val state = root.constantState as? DrawableContainer.DrawableContainerState ?: return emptyList()
    if (state.childCount != 2) return emptyList()
    val first = state.getChild(0)
    val second = state.getChild(1)
    val still = when {
        first === supplied -> second
        second === supplied -> first
        else -> return emptyList()
    }
    return if (still is VectorDrawable && still.callback === root) listOf(supplied, still) else emptyList()
}

private fun ProgressBar.determinateAccentTracks(): List<GradientDrawable> {
    val layers = progressDrawable as? LayerDrawable ?: return emptyList()
    if (layers.findDrawableByLayerId(android.R.id.background) !is GradientDrawable) return emptyList()
    fun track(id: Int) = (layers.findDrawableByLayerId(id) as? ScaleDrawable)?.drawable as? GradientDrawable
    val primary = track(android.R.id.progress) ?: return emptyList()
    val secondary = track(android.R.id.secondaryProgress) ?: return emptyList()
    if (primary === secondary) return emptyList()
    return listOf(primary, secondary)
}
