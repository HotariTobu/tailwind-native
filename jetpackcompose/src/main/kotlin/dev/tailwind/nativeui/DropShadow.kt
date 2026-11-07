package dev.tailwind.nativeui

import android.graphics.RenderEffect
import android.graphics.BlendMode
import android.graphics.LinearGradient
import android.graphics.Shader
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import kotlin.math.max

/** Shadows the rendered alpha silhouette. Blur is a Gaussian standard deviation in dp. */
fun Modifier.dropShadow(color: Color, blur: Number = 0, x: Number = 0, y: Number = 0): Modifier =
    dropShadow(listOf(TW.DropShadowLayer(color, blur, x, y)))

/** Applies this list sequentially; later entries also shadow earlier results. */
fun Modifier.dropShadow(layers: List<TW.DropShadowLayer>): Modifier {
    val values = layers.map { layer ->
        val sigma = nativeFloat(finiteNumber(layer.blur))
        require(sigma >= 0) { "Drop shadow blur must be nonnegative" }
        TWElementFilterShadow(layer.color, sigma, nativeFloat(finiteNumber(layer.x)), nativeFloat(finiteNumber(layer.y)))
    }
    return elementDeclaration(TWResolvedElementRecord.Filter(TWElementFilterDeclaration.Shadows(values)))
}
fun Modifier.dropShadow(token: TW.DropShadow, color: Color? = null): Modifier =
    if (token == TW.DropShadow.None) dropShadow(emptyList())
    else dropShadow(color ?: Color.Black.copy(alpha = token.opacity), blur = token.blur, y = token.y)

private fun dropShadowNativeRadius(sigma: Float): Float = max(.001f, (sigma - .5f) / .57735f)

internal fun dropShadowRenderEffect(color: Long, sigma: Float, x: Float, y: Float): RenderEffect {
    val original = RenderEffect.createOffsetEffect(0f, 0f)
    val tint = RenderEffect.createShaderEffect(LinearGradient(0f, 0f, 1f, 0f,
        longArrayOf(color, color), null, Shader.TileMode.CLAMP))
    var shadow = RenderEffect.createBlendModeEffect(original, tint, BlendMode.SRC_IN)
    if (sigma > 0) {
        val radius = dropShadowNativeRadius(sigma)
        shadow = RenderEffect.createBlurEffect(radius, radius, shadow, Shader.TileMode.DECAL)
    }
    shadow = RenderEffect.createOffsetEffect(x, y, shadow)
    return RenderEffect.createBlendModeEffect(shadow, original, BlendMode.SRC_OVER)
}
