package dev.tailwind.nativeui.material3

import androidx.compose.material3.CheckboxColors
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ProgressIndicatorDefaults
import androidx.compose.material3.RadioButtonColors
import androidx.compose.material3.SliderColors
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.isSpecified
import androidx.compose.ui.graphics.luminance

/**
 * Colors the enabled thumb and active track of the original Material 3 Slider.
 * Pass the returned palette to the Slider's `colors` parameter.
 * [canvas] is the opaque Canvas used to resolve translucent accents.
 * Inactive or unspecified accents return this palette unchanged.
 */
@Composable
fun SliderColors.accent(
    color: Color,
    active: Boolean = true,
    canvas: Color = MaterialTheme.colorScheme.background,
): SliderColors {
    if (!active || !color.isSpecified) return this
    val accent = color.overCanvas(canvas)
    return copy(thumbColor = accent, activeTrackColor = accent)
}

/**
 * Colors the original Material 3 Checkbox's checked box and border.
 * Pass the Checkbox's [enabled] value so its disabled checkmark keeps the original palette.
 * The enabled checkmark color changes only when necessary for contrast.
 */
@Composable
fun CheckboxColors.accent(
    color: Color,
    enabled: Boolean,
    active: Boolean = true,
    canvas: Color = MaterialTheme.colorScheme.background,
): CheckboxColors {
    // Material3 1.4 shares the selected mark slot between enabled and disabled.
    if (!active || !enabled || !color.isSpecified) return this
    val box = color.overCanvas(canvas).contrastingWith(canvas)
    val originalMark = checkedCheckmarkColor
    val mark = if (originalMark.compositeOver(box).contrastWith(box) >= MinimumIndicatorContrast) {
        originalMark
    } else {
        box.higherContrastNeutral()
    }
    return copy(checkedCheckmarkColor = mark, checkedBoxColor = box, checkedBorderColor = box)
}

/** Colors the original Material 3 RadioButton's enabled selected indicator. */
@Composable
fun RadioButtonColors.accent(
    color: Color,
    active: Boolean = true,
    canvas: Color = MaterialTheme.colorScheme.background,
): RadioButtonColors {
    if (!active || !color.isSpecified) return this
    return copy(selectedColor = color.overCanvas(canvas).contrastingWith(canvas))
}

/**
 * Resolves the `color` argument of the original Material 3 LinearProgressIndicator.
 * Inactive or unspecified accents return [original], including any caller-provided color.
 */
@Composable
fun linearProgressAccent(
    color: Color,
    active: Boolean = true,
    original: Color = ProgressIndicatorDefaults.linearColor,
    canvas: Color = MaterialTheme.colorScheme.background,
): Color = if (active && color.isSpecified) color.overCanvas(canvas) else original

/**
 * Resolves the `color` argument of the original Material 3 CircularProgressIndicator.
 * Inactive or unspecified accents return [original], including any caller-provided color.
 * [canvas] is the opaque background used to resolve translucent accents.
 */
@Composable
fun circularProgressAccent(
    color: Color,
    active: Boolean = true,
    original: Color = ProgressIndicatorDefaults.circularColor,
    canvas: Color = MaterialTheme.colorScheme.background,
): Color = if (active && color.isSpecified) color.overCanvas(canvas) else original

private const val MinimumIndicatorContrast = 3.0

private fun Color.overCanvas(canvas: Color): Color {
    require(canvas.isSpecified && canvas.alpha == 1f) { "The Material Canvas must be an opaque color" }
    return if (alpha == 1f) this else compositeOver(canvas)
}

private fun Color.contrastWith(background: Color): Double {
    val foregroundLight = luminance().toDouble()
    val backgroundLight = background.luminance().toDouble()
    return (maxOf(foregroundLight, backgroundLight) + .05) / (minOf(foregroundLight, backgroundLight) + .05)
}

private fun Color.higherContrastNeutral() =
    if (Color.Black.contrastWith(this) >= Color.White.contrastWith(this)) Color.Black else Color.White

private fun Color.contrastingWith(canvas: Color): Color {
    if (contrastWith(canvas) >= MinimumIndicatorContrast) return this
    val target = canvas.higherContrastNeutral()
    fun mixed(step: Int) = target.copy(alpha = step / 255f).compositeOver(this)
    var low = 1
    var high = 255
    while (low < high) {
        val middle = (low + high) / 2
        if (mixed(middle).contrastWith(canvas) >= MinimumIndicatorContrast) high = middle else low = middle + 1
    }
    return mixed(low)
}
