package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.BlurMaskFilter
import android.graphics.Paint
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipPath
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max

private fun Outline.shadowPath(spread: Float): Path = Path().apply {
    when (val outline = this@shadowPath) {
        is Outline.Rectangle -> addRect(outline.rect.inflate(spread))
        is Outline.Rounded -> {
            val r = outline.roundRect
            fun corner(value: CornerRadius) = CornerRadius(
                shadowCornerRadius(value.x, spread), shadowCornerRadius(value.y, spread))
            addRoundRect(RoundRect(r.left-spread, r.top-spread, r.right+spread, r.bottom+spread,
                corner(r.topLeftCornerRadius), corner(r.topRightCornerRadius),
                corner(r.bottomRightCornerRadius), corner(r.bottomLeftCornerRadius)))
        }
        is Outline.Generic -> error("Owned corners must resolve to native round-rectangle geometry")
    }
}

internal data class TWElementBoxShadowPaint(val paint: DrawScope.() -> Unit, val paintBounds: Rect?)

/** Paint-only mask pass. It neither records nor replays the original native foreground. */
internal fun CacheDrawScope.elementBoxShadowPainter(parameters: TWElementBoxShadowParameters?,
    shape: Shape, paintSize: Size, inset: Boolean): TWElementBoxShadowPaint {
    if (parameters == null || parameters.layers.isEmpty() || paintSize.width <= 0 || paintSize.height <= 0)
        return TWElementBoxShadowPaint({},null)
    val effectiveShape = parameters.radiusOverride?.let { TW.roundedShape(it,it,it,it) } ?: shape
    val outline = effectiveShape.createOutline(paintSize, layoutDirection, this)
    val clip = outline.shadowPath(0f)
    val masks = parameters.layers.asReversed().mapNotNull { layer ->
        val spread = layer.spread*density
        val sigma = layer.blur*density/2
        val offset = Offset(layer.x*density, layer.y*density)
        val padding = ceil(sigma*4 + abs(spread) + (if (inset) max(abs(offset.x),abs(offset.y)) else 0f) + 1).toInt()
        if (!inset && (paintSize.width+spread*2 <= 0 || paintSize.height+spread*2 <= 0)) return@mapNotNull null
        val bitmap = Bitmap.createBitmap(ceil(paintSize.width).toInt()+padding*2,
            ceil(paintSize.height).toInt()+padding*2, Bitmap.Config.ARGB_8888)
        val path = android.graphics.Path()
        if (inset) {
            path.fillType = android.graphics.Path.FillType.EVEN_ODD
            path.addRect(0f,0f,bitmap.width.toFloat(),bitmap.height.toFloat(),android.graphics.Path.Direction.CW)
            if (paintSize.width-spread*2 > 0 && paintSize.height-spread*2 > 0) {
                val hole = android.graphics.Path(outline.shadowPath(-spread).asAndroidPath())
                hole.offset(padding+offset.x,padding+offset.y)
                path.addPath(hole)
            }
        } else {
            path.set(outline.shadowPath(spread).asAndroidPath())
            path.offset(padding.toFloat(),padding.toFloat())
        }
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = android.graphics.Color.BLACK
            if (sigma > 0) maskFilter = BlurMaskFilter(max(.001f,(sigma-.5f)/.57735f),BlurMaskFilter.Blur.NORMAL)
        }
        android.graphics.Canvas(bitmap).drawPath(path,paint)
        Triple(bitmap.asImageBitmap(), if (inset) Offset(-padding.toFloat(),-padding.toFloat())
            else offset-Offset(padding.toFloat(),padding.toFloat()),layer.opacity)
    }
    // Derive conservative output bounds from the actual cached masks, rather than
    // independently repeating their density/blur/spread allocation arithmetic.
    val bounds=if(inset && masks.isNotEmpty()) Rect(Offset.Zero,paintSize) else masks.fold(null as Rect?) { previous,mask ->
        val image=mask.first
        val rect=Rect(mask.second,Size(image.width.toFloat(),image.height.toFloat()))
        if(previous==null) rect else Rect(minOf(previous.left,rect.left),minOf(previous.top,rect.top),
            maxOf(previous.right,rect.right),maxOf(previous.bottom,rect.bottom))
    }
    val paint: DrawScope.() -> Unit = {
        clipPath(clip, if (inset) ClipOp.Intersect else ClipOp.Difference) {
            for ((mask,offset,opacity) in masks) drawImage(mask,offset,alpha=opacity,
                colorFilter=ColorFilter.tint(parameters.color))
        }
    }
    return TWElementBoxShadowPaint(paint,bounds)
}
