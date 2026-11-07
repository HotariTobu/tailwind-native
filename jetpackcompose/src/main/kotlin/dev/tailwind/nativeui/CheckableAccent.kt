package dev.tailwind.nativeui

import android.graphics.BlendMode
import android.graphics.BlendModeColorFilter
import android.graphics.ColorFilter
import android.graphics.drawable.AnimatedStateListDrawable
import android.graphics.drawable.AnimatedVectorDrawable
import android.graphics.drawable.Drawable
import android.graphics.drawable.VectorDrawable
import android.view.View
import android.view.ViewTreeObserver
import android.widget.CheckBox
import android.widget.CompoundButton
import android.widget.RadioButton
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import java.util.IdentityHashMap
import android.graphics.Color as AndroidColor

/**
 * Colors this stock [CheckBox]'s enabled checked indicator, including its native checked transition.
 * Call on the UI thread, typically from `AndroidView(update = { it.accent(color, active) })`.
 * Transparent colors are composited over the theme Canvas. Contrast is adjusted against that Canvas
 * when needed. Unchecked and disabled indicators, the ripple, and unsupported drawables keep
 * their native paint. An inactive initial declaration releases the previous utility accent.
 */
fun CheckBox.accent(color: Color, active: Boolean = true): TWCheckableAccent =
    declareAccent(color, active)

/** Colors this stock [RadioButton]'s enabled checked indicator with the same Canvas policy. */
fun RadioButton.accent(color: Color, active: Boolean = true): TWCheckableAccent =
    declareAccent(color, active)

/** Releases the previous utility accent and restores filters still owned by it. */
fun CheckBox.accentAuto(active: Boolean = true): TWCheckableAccent =
    TWCheckableAccent(this).accentAuto(active)

/** Releases the previous utility accent and restores filters still owned by it. */
fun RadioButton.accentAuto(active: Boolean = true): TWCheckableAccent =
    TWCheckableAccent(this).accentAuto(active)

private fun CompoundButton.declareAccent(color: Color, active: Boolean): TWCheckableAccent =
    TWCheckableAccent(this).apply {
        if (active) accent(color) else accentAuto()
    }

/** Applies subsequent active declarations to the same original native control. */
class TWCheckableAccent internal constructor(private val view: CompoundButton) {
    fun accent(color: Color, active: Boolean = true): TWCheckableAccent = apply {
        if (active) {
            if (color == Color.Unspecified) view.releaseCheckableAccent()
            else view.applyCheckableAccent(color.toArgb())
        }
    }

    fun accentAuto(active: Boolean = true): TWCheckableAccent = apply {
        if (active) view.releaseCheckableAccent()
    }
}

private fun CompoundButton.releaseCheckableAccent() {
    val lease = getTag(R.id.tw_checkable_accent) as? CheckableAccentLease ?: return
    setTag(R.id.tw_checkable_accent, null)
    lease.stop()
}

private fun CompoundButton.applyCheckableAccent(source: Int) {
    val previous = getTag(R.id.tw_checkable_accent) as? CheckableAccentLease
    if (previous != null) {
        previous.configure(source)
    } else if ((buttonDrawable as? AnimatedStateListDrawable)?.stockCheckedIndicator() != null) {
        val lease = CheckableAccentLease(this, source)
        setTag(R.id.tw_checkable_accent, lease)
        lease.start()
    }
}

private data class OwnedIndicatorFilter(
    val original: ColorFilter?,
    val installed: BlendModeColorFilter,
)

private class CheckableAccentLease(
    private val view: CompoundButton,
    private var source: Int,
) : View.OnAttachStateChangeListener, ViewTreeObserver.OnPreDrawListener {
    private val owned = IdentityHashMap<Drawable, OwnedIndicatorFilter>()
    private var observer: ViewTreeObserver? = null
    private var canvas = view.accentCanvas()
    private var filter = BlendModeColorFilter(contrastAccent(source, canvas), BlendMode.SRC_IN)

    fun start() {
        view.addOnAttachStateChangeListener(this)
        if (view.isAttachedToWindow) onViewAttachedToWindow(view)
    }

    fun configure(source: Int) {
        val nextCanvas = view.accentCanvas()
        if (source != this.source || nextCanvas != canvas) {
            this.source = source
            canvas = nextCanvas
            filter = BlendModeColorFilter(contrastAccent(source, canvas), BlendMode.SRC_IN)
        }
        if (view.isAttachedToWindow) synchronize(reapplyOutside = true)
    }

    fun stop() {
        view.removeOnAttachStateChangeListener(this)
        onViewDetachedFromWindow(view)
    }

    override fun onViewAttachedToWindow(v: View) {
        if (observer?.isAlive != true) {
            observer = v.viewTreeObserver.also { it.addOnPreDrawListener(this) }
        }
        configure(source)
    }

    override fun onViewDetachedFromWindow(v: View) {
        observer?.takeIf { it.isAlive }?.removeOnPreDrawListener(this)
        observer = null
        for ((leaf, entry) in owned) restore(leaf, entry)
        owned.clear()
    }

    override fun onPreDraw(): Boolean {
        synchronize(reapplyOutside = false)
        return true
    }

    private fun synchronize(reapplyOutside: Boolean) {
        val root = view.buttonDrawable as? AnimatedStateListDrawable
        val checked = if (view.isEnabled && view.isChecked) root?.stockCheckedIndicator() else null
        val animation = if (checked != null) root?.current as? AnimatedVectorDrawable else null
        val entries = owned.entries.iterator()
        while (entries.hasNext()) {
            val (leaf, entry) = entries.next()
            if (leaf !== checked && leaf !== animation) {
                restore(leaf, entry)
                entries.remove()
            }
        }
        if (checked != null) apply(checked, reapplyOutside)
        if (animation != null) apply(animation, reapplyOutside)
    }

    private fun apply(leaf: Drawable, reapplyOutside: Boolean) {
        val previous = owned[leaf]
        val current = leaf.colorFilter
        if (previous != null) {
            if (current === previous.installed) {
                if (current === filter) return
                owned[leaf] = OwnedIndicatorFilter(previous.original, filter)
                leaf.colorFilter = filter
                return
            }
            if (!reapplyOutside) return
        }
        owned[leaf] = OwnedIndicatorFilter(current, filter)
        leaf.colorFilter = filter
    }

    private fun restore(leaf: Drawable, entry: OwnedIndicatorFilter) {
        if (leaf.colorFilter === entry.installed) leaf.colorFilter = entry.original
    }
}

private val enabledChecked = intArrayOf(android.R.attr.state_enabled, android.R.attr.state_checked)
private val enabledUnchecked = intArrayOf(android.R.attr.state_enabled)
private val checkedSpec = intArrayOf(android.R.attr.state_checked)

private fun AnimatedStateListDrawable.stockCheckedIndicator(): VectorDrawable? {
    val checked = findStateDrawableIndex(enabledChecked)
    val unchecked = findStateDrawableIndex(enabledUnchecked)
    if (checked < 0 || unchecked < 0 || checked == unchecked) return null
    if (!getStateSet(checked).contentEquals(checkedSpec) ||
        getStateSet(unchecked).isNotEmpty() || getStateDrawable(unchecked) !is VectorDrawable
    ) return null
    return getStateDrawable(checked) as? VectorDrawable
}

private fun contrastAccent(source: Int, canvas: Int): Int {
    val accent = if (AndroidColor.alpha(source) == 255) source else compositeAccent(source, canvas)
    val background = AndroidColor.luminance(canvas).toDouble()
    fun contrast(color: Int): Double {
        val foreground = AndroidColor.luminance(color).toDouble()
        return (maxOf(foreground, background) + .05) / (minOf(foreground, background) + .05)
    }

    // WCAG 2.2 non-text contrast for checked indicators against their adjacent theme Canvas.
    val minimum = 3.0
    if (contrast(accent) >= minimum) return accent
    val toward = if (contrast(AndroidColor.BLACK) >= contrast(AndroidColor.WHITE)) 0 else 255
    fun mixed(step: Int): Int {
        fun channel(value: Int) = (value * (255 - step) + toward * step + 127) / 255
        return AndroidColor.rgb(channel(AndroidColor.red(accent)), channel(AndroidColor.green(accent)), channel(AndroidColor.blue(accent)))
    }
    var low = 1
    var high = 255
    while (low < high) {
        val middle = (low + high) / 2
        if (contrast(mixed(middle)) >= minimum) high = middle else low = middle + 1
    }
    return mixed(low)
}
