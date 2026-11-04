package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.BlurMaskFilter
import android.graphics.Paint
import android.graphics.RenderNode
import android.graphics.RenderEffect
import android.graphics.BlendMode
import android.graphics.LinearGradient
import android.graphics.Shader
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toColorLong
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.floor

/** Shadows the rendered alpha silhouette. Blur is a Gaussian standard deviation in dp. */
fun Modifier.dropShadow(color: Color, blur: Number = 0, x: Number = 0, y: Number = 0): Modifier {
    val sigma = nativeFloat(finiteNumber(blur))
    val dx = nativeFloat(finiteNumber(x)); val dy = nativeFloat(finiteNumber(y))
    require(sigma >= 0) { "Drop shadow blur must be nonnegative" }
    return Modifier.drawWithCache {
        if (color.alpha == 0f || size.width <= 0 || size.height <= 0) onDrawWithContent { drawContent() }
        else {
            val blurPixels = sigma * density
            val padding = ceil(blurPixels * 4 + max(abs(dx), abs(dy)) * density + 1).toInt()
            var cachedBounds: android.graphics.Rect? = null
            var cachedBitmap: Bitmap? = null
            var cachedNode: RenderNode? = null
            val alphaPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                // Android's legacy mask radius maps to sigma as radius * 0.57735 + 0.5.
                if (blurPixels >= .5f) maskFilter = BlurMaskFilter(dropShadowNativeRadius(blurPixels), BlurMaskFilter.Blur.NORMAL)
            }
            val packedColor = color.convert(ColorSpaces.ExtendedSrgb).toColorLong()
            val shadowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { setColor(packedColor) }
            onDrawWithContent {
                val original = drawContext.canvas
                val clip = original.nativeCanvas.clipBounds
                // Include visible overflow and the reach of this filter, including earlier shadows.
                val bounds = android.graphics.Rect(floor(min(0f, clip.left.toFloat())).toInt() - padding,
                    floor(min(0f, clip.top.toFloat())).toInt() - padding,
                    ceil(max(size.width, clip.right.toFloat())).toInt() + padding,
                    ceil(max(size.height, clip.bottom.toFloat())).toInt() + padding)
                if (original.nativeCanvas.isHardwareAccelerated && (blurPixels == 0f || blurPixels >= .5f)) {
                    val node = cachedNode ?: RenderNode("TailwindNative.dropShadow").apply {
                        setClipToBounds(false)
                        setRenderEffect(dropShadowRenderEffect(packedColor, blurPixels, dx * density, dy * density))
                        cachedNode = this
                    }
                    node.setPosition(bounds.left, bounds.top, bounds.right, bounds.bottom)
                    val recording = Canvas(node.beginRecording(bounds.width(), bounds.height()))
                    recording.translate(-bounds.left.toFloat(), -bounds.top.toFloat())
                    try {
                        drawContext.canvas = recording
                        drawContent()
                    } finally {
                        drawContext.canvas = original
                        node.endRecording()
                    }
                    original.nativeCanvas.drawRenderNode(node)
                } else {
                    if (cachedBounds != bounds) {
                        cachedBitmap = Bitmap.createBitmap(bounds.width(), bounds.height(), Bitmap.Config.RGBA_F16, true,
                            android.graphics.ColorSpace.get(android.graphics.ColorSpace.Named.EXTENDED_SRGB)).apply { density = Bitmap.DENSITY_NONE }
                        cachedBounds = bounds
                    }
                    val bitmap = requireNotNull(cachedBitmap)
                    bitmap.eraseColor(android.graphics.Color.TRANSPARENT)
                    val recording = Canvas(android.graphics.Canvas(bitmap).apply { density = original.nativeCanvas.density })
                    recording.save()
                    recording.translate(-bounds.left.toFloat(), -bounds.top.toFloat())
                    try {
                        drawContext.canvas = recording
                        drawContent()
                    } finally {
                        drawContext.canvas = original
                        recording.restore()
                    }
                    val offsets = IntArray(2)
                    val alpha = bitmap.extractAlpha(alphaPaint, offsets).apply { density = Bitmap.DENSITY_NONE }
                    // Positive native radii have a sigma floor of 0.5. Apply the
                    // smaller requested Gaussian only to the shadow silhouette.
                    if (blurPixels > 0f && blurPixels < .5f) gaussianBlurPixels(alpha, blurPixels)
                    drawIntoCanvas { canvas ->
                        canvas.nativeCanvas.drawBitmap(alpha, dx * density + bounds.left + offsets[0],
                            dy * density + bounds.top + offsets[1], shadowPaint)
                        canvas.nativeCanvas.drawBitmap(bitmap, bounds.left.toFloat(), bounds.top.toFloat(), null)
                    }
                }
            }
        }
    }.then(this)
}

fun Modifier.dropShadow(token: TW.DropShadow, color: Color? = null): Modifier =
    dropShadow(if (token == TW.DropShadow.None) Color.Transparent else color ?: Color.Black.copy(alpha = token.opacity),
        blur = token.blur, y = token.y)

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
