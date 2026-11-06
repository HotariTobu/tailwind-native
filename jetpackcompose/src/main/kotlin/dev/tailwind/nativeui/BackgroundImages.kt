package dev.tailwind.nativeui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.modifier.modifierLocalConsumer
import android.graphics.BitmapShader
import android.graphics.RectF
import androidx.compose.ui.graphics.nativeCanvas
import kotlin.math.floor
import kotlin.math.ceil
import kotlin.math.roundToInt
import android.graphics.Matrix
import android.graphics.Shader
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.ui.unit.dp
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas

/** Border/padding are explicit native layout insets in dp; native modifiers are not inspected. */
fun Modifier.bgImage(image: ImageBitmap, size: TW.BackgroundSize = TW.BackgroundSize.Auto,
                     position: ObjectPosition = ObjectPosition.TopLeft,
                     repeat: TW.BackgroundRepeat = TW.BackgroundRepeat.Repeat,
                     filterQuality: FilterQuality = FilterQuality.Low,
                     attachment: TW.BackgroundAttachment = TW.BackgroundAttachment.Scroll,
                     origin: BackgroundBox = BackgroundBox.Padding, clip: BackgroundBox = BackgroundBox.Border,
                     border: PaddingValues = PaddingValues(0.dp), padding: PaddingValues = PaddingValues(0.dp)): Modifier {
    val axes = when (repeat) {
        TW.BackgroundRepeat.Repeat -> TW.BackgroundAxisRepeat.Repeat to TW.BackgroundAxisRepeat.Repeat
        TW.BackgroundRepeat.RepeatX -> TW.BackgroundAxisRepeat.Repeat to TW.BackgroundAxisRepeat.NoRepeat
        TW.BackgroundRepeat.RepeatY -> TW.BackgroundAxisRepeat.NoRepeat to TW.BackgroundAxisRepeat.Repeat
        TW.BackgroundRepeat.NoRepeat -> TW.BackgroundAxisRepeat.NoRepeat to TW.BackgroundAxisRepeat.NoRepeat
        TW.BackgroundRepeat.Space -> TW.BackgroundAxisRepeat.Space to TW.BackgroundAxisRepeat.Space
        TW.BackgroundRepeat.Round -> TW.BackgroundAxisRepeat.Round to TW.BackgroundAxisRepeat.Round
    }
    return bgImage(image, size, position, axes.first, axes.second, filterQuality, attachment, origin, clip, border, padding)
}

/** Border/padding are explicit native layout insets in dp; native modifiers are not inspected. */
fun Modifier.bgImage(image: ImageBitmap, size: TW.BackgroundSize = TW.BackgroundSize.Auto,
                     position: ObjectPosition = ObjectPosition.TopLeft,
                     repeatX: TW.BackgroundAxisRepeat, repeatY: TW.BackgroundAxisRepeat,
                     filterQuality: FilterQuality = FilterQuality.Low,
                     attachment: TW.BackgroundAttachment = TW.BackgroundAttachment.Scroll,
                     origin: BackgroundBox = BackgroundBox.Padding, clip: BackgroundBox = BackgroundBox.Border,
                     border: PaddingValues = PaddingValues(0.dp), padding: PaddingValues = PaddingValues(0.dp)): Modifier = composed {
    var viewport by remember { mutableStateOf<TWViewportBounds?>(null) }
    var viewportRect by remember { mutableStateOf<Rect?>(null) }
    modifierLocalConsumer { viewport = LocalTWViewportBounds.current }
        .onGloballyPositioned { own ->
            val region = viewport?.coordinates?.takeIf { it.isAttached }
            viewportRect = if (attachment == TW.BackgroundAttachment.Fixed && region != null)
                Rect(own.localPositionOf(region, Offset.Zero), Size(region.size.width.toFloat(), region.size.height.toFloat())) else null
        }.radiusAwareBackground { radius -> Modifier.drawWithCache {
    val paintBox = backgroundRect(this.size, clip, border, padding, layoutDirection)
    val originBox = backgroundRect(this.size, origin, border, padding, layoutDirection)
    val radiusPath = backgroundRadiusClipPath(radius, this.size, paintBox, layoutDirection)
    val reference = if (attachment == TW.BackgroundAttachment.Fixed) viewportRect ?: Rect(Offset.Zero, this.size) else originBox
    val box = reference.size
    val natural = Size(image.width.toFloat(), image.height.toFloat())
    fun intrinsicSize(width: Float?, height: Float?) =
        Size(width ?: height?.let { it * natural.width / natural.height } ?: natural.width,
            height ?: width?.let { it * natural.height / natural.width } ?: natural.height)
    fun resolve(value: TW.BackgroundDimension, relative: Float): Float? = when (value) {
        TW.BackgroundDimension.Auto -> null
        is TW.BackgroundDimension.Points -> value.value * density
        is TW.BackgroundDimension.Fraction -> value.value * relative
    }
    var tile = when (size) {
        TW.BackgroundSize.Auto -> natural
        TW.BackgroundSize.Contain -> { val scale = minOf(box.width / natural.width, box.height / natural.height); natural * scale }
        TW.BackgroundSize.Cover -> { val scale = maxOf(box.width / natural.width, box.height / natural.height); natural * scale }
        is TW.BackgroundSize.Dimensions -> intrinsicSize(resolve(size.width, box.width), resolve(size.height, box.height))
        is TW.BackgroundSize.Points -> {
            val width = size.width?.times(density)
            val height = size.height?.times(density)
            intrinsicSize(width, height)
        }
        is TW.BackgroundSize.Fraction -> intrinsicSize(size.width?.times(box.width), size.height?.times(box.height))
    }
    val initial = tile
    if (tile.width > 0 && tile.height > 0 && box.width > 0 && box.height > 0) {
        if (repeatX == TW.BackgroundAxisRepeat.Round)
            tile = Size(box.width / (box.width / tile.width).roundToInt().coerceAtLeast(1), tile.height)
        if (repeatY == TW.BackgroundAxisRepeat.Round)
            tile = Size(tile.width, box.height / (box.height / tile.height).roundToInt().coerceAtLeast(1))
        val automatic = when (size) {
            TW.BackgroundSize.Auto -> true to true
            is TW.BackgroundSize.Points -> (size.width == null) to (size.height == null)
            is TW.BackgroundSize.Fraction -> (size.width == null) to (size.height == null)
            is TW.BackgroundSize.Dimensions -> (size.width == TW.BackgroundDimension.Auto) to (size.height == TW.BackgroundDimension.Auto)
            else -> false to false
        }
        if (repeatX == TW.BackgroundAxisRepeat.Round && repeatY != TW.BackgroundAxisRepeat.Round && automatic.second)
            tile = Size(tile.width, tile.height * tile.width / initial.width)
        if (repeatY == TW.BackgroundAxisRepeat.Round && repeatX != TW.BackgroundAxisRepeat.Round && automatic.first)
            tile = Size(tile.width * tile.height / initial.height, tile.height)
    }
    val spaced = repeatX == TW.BackgroundAxisRepeat.Space || repeatY == TW.BackgroundAxisRepeat.Space
    val xs = if (spaced && tile.width > 0) backgroundTilePositions(box.width, tile.width, position.x, repeatX, position.offsetXPx, paintBox.left - reference.left, paintBox.right - reference.left).map { it + reference.left } else emptyList()
    val ys = if (spaced && tile.height > 0) backgroundTilePositions(box.height, tile.height, position.y, repeatY, position.offsetYPx, paintBox.top - reference.top, paintBox.bottom - reference.top).map { it + reference.top } else emptyList()
    val x = reference.left + (box.width - tile.width) * position.x + position.offsetXPx
    val y = reference.top + (box.height - tile.height) * position.y + position.offsetYPx
    val repeatsX = repeatX == TW.BackgroundAxisRepeat.Repeat || repeatX == TW.BackgroundAxisRepeat.Round
    val repeatsY = repeatY == TW.BackgroundAxisRepeat.Repeat || repeatY == TW.BackgroundAxisRepeat.Round
    val left = if (repeatsX) 0f else maxOf(0f, x)
    val top = if (repeatsY) 0f else maxOf(0f, y)
    val right = if (repeatsX) this.size.width else minOf(this.size.width, x + tile.width)
    val bottom = if (repeatsY) this.size.height else minOf(this.size.height, y + tile.height)
    val paint = if (tile.width > 0 && tile.height > 0) Paint().apply {
        if (!spaced) shader = BitmapShader(image.asAndroidBitmap(),
            if (repeatsX) Shader.TileMode.REPEAT else Shader.TileMode.CLAMP,
            if (repeatsY) Shader.TileMode.REPEAT else Shader.TileMode.CLAMP).apply {
            setLocalMatrix(Matrix().apply { setScale(tile.width / natural.width, tile.height / natural.height); postTranslate(x, y) })
        }
        this.filterQuality = filterQuality
    } else null
    onDrawBehind {
        withBackgroundRadius(radiusPath) { clipRect(paintBox.left, paintBox.top, paintBox.right, paintBox.bottom) {
            if (paint != null && spaced) clipRect {
                drawIntoCanvas { canvas ->
                    val bitmapPaint = paint.asFrameworkPaint()
                    for (top in ys) for (left in xs) {
                        canvas.nativeCanvas.drawBitmap(image.asAndroidBitmap(), null,
                            RectF(left, top, left + tile.width, top + tile.height), bitmapPaint)
                    }
                }
            } else if (paint != null && right > left && bottom > top) clipRect(left, top, right, bottom) {
                drawIntoCanvas { it.drawRect(androidx.compose.ui.geometry.Rect(0f, 0f, this.size.width, this.size.height), paint) }
            }
        } }
    }
} }

}

internal fun backgroundTilePositions(length: Float, tile: Float, position: Float, repetition: TW.BackgroundAxisRepeat, offset: Float = 0f, paintStart: Float = 0f, paintEnd: Float = length): List<Float> {
    val origin = (length - tile) * position + offset
    if (repetition == TW.BackgroundAxisRepeat.NoRepeat) return listOf(origin)
    if (repetition == TW.BackgroundAxisRepeat.Space) {
        val count = floor(length / tile).toInt()
        if (count <= 1) return listOf(origin)
        return List(count) { it * (length - tile) / (count - 1) }
    }
    val start = origin + floor((paintStart - origin) / tile) * tile
    return List(ceil((paintEnd - start) / tile).toInt().coerceAtLeast(0)) { start + it * tile }
}
