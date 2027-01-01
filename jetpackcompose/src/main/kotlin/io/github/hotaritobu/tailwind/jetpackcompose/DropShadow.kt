package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.BlendMode
import android.graphics.ColorMatrixColorFilter
import android.graphics.LinearGradient
import android.graphics.RenderEffect
import android.graphics.Shader
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import kotlin.math.ceil
import kotlin.math.exp
import kotlin.math.max

/** Shadows the rendered alpha silhouette. Blur is a Gaussian standard deviation in dp. */
public fun Modifier.dropShadow(
    color: Color,
    blur: Number = 0,
    x: Number = 0,
    y: Number = 0,
): Modifier = dropShadow(listOf(TW.DropShadowLayer(color, blur, x, y)))

/** Applies this list sequentially; later entries also shadow earlier results. */
public fun Modifier.dropShadow(layers: List<TW.DropShadowLayer>): Modifier {
    val values = layers.map { layer ->
        val sigma = nativeFloat(finiteNumber(layer.blur))
        require(sigma >= 0) { "Drop shadow blur must be nonnegative" }
        TWElementFilterShadow(
            layer.color,
            sigma,
            nativeFloat(finiteNumber(layer.x)),
            nativeFloat(finiteNumber(layer.y)),
        )
    }
    return elementDeclaration(
        TWResolvedElementRecord.Filter(TWElementFilterDeclaration.Shadows(values)),
    )
}

public fun Modifier.dropShadow(token: TW.DropShadow, color: Color? = null): Modifier =
    if (token == TW.DropShadow.None) dropShadow(emptyList())
    else
        dropShadow(color ?: Color.Black.copy(alpha = token.opacity), blur = token.blur, y = token.y)

private fun dropShadowNativeRadius(sigma: Float): Float = max(.001f, (sigma - .5f) / .57735f)

internal fun dropShadowRenderEffect(color: Long, sigma: Float, x: Float, y: Float): RenderEffect {
    val original = RenderEffect.createOffsetEffect(0f, 0f)
    val tint =
        RenderEffect.createShaderEffect(
            LinearGradient(
                0f,
                0f,
                1f,
                0f,
                longArrayOf(color, color),
                null,
                Shader.TileMode.CLAMP,
            ),
        )
    val silhouette =
        if (sigma > 0f && sigma < 1f) {
            val alpha = sampledShadowAlpha(original, sigma)
            RenderEffect.createBlendModeEffect(alpha, tint, BlendMode.SRC_IN)
        } else {
            val tinted = RenderEffect.createBlendModeEffect(original, tint, BlendMode.SRC_IN)
            if (sigma == 0f) tinted
            else {
                val radius = dropShadowNativeRadius(sigma)
                RenderEffect.createBlurEffect(radius, radius, tinted, Shader.TileMode.DECAL)
            }
        }
    val offset = RenderEffect.createOffsetEffect(x, y, silhouette)
    return RenderEffect.createBlendModeEffect(offset, original, BlendMode.SRC_OVER)
}

private fun sampledShadowAlpha(source: RenderEffect, sigma: Float): RenderEffect {
    // The native radius blur can discard a subpixel footprint on older renderers.
    // Sum normalized alpha taps before tinting to keep RGB out of saturating PLUS.
    val radius = ceil(4 * sigma).toInt()
    val variance = 2 * sigma.toDouble() * sigma
    val offsets = -radius..radius
    val weights = offsets.map { offset -> exp(-offset.toDouble() * offset / variance) }
    val total = weights.sum()
    val taps =
        offsets.zip(weights).mapNotNull { (offset, weight) ->
            val scale = (weight / total).toFloat()
            if (scale == 0f) null
            else
                offset.toFloat() to
                    ColorMatrixColorFilter(FloatArray(20).apply { this[18] = scale })
        }

    fun axis(input: RenderEffect, horizontal: Boolean): RenderEffect {
        return taps
            .map { (offset, filter) ->
                val weighted = RenderEffect.createColorFilterEffect(filter, input)
                if (offset == 0f) weighted
                else
                    RenderEffect.createOffsetEffect(
                        if (horizontal) offset else 0f,
                        if (horizontal) 0f else offset,
                        weighted,
                    )
            }
            .reduce { sum, tap -> RenderEffect.createBlendModeEffect(sum, tap, BlendMode.PLUS) }
    }
    return axis(axis(source, horizontal = true), horizontal = false)
}
