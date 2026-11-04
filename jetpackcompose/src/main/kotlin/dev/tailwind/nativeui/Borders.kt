package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.LayoutDirection

fun Modifier.borderEdges(edges: Set<TW.Edge>, color: Color, width: Float = 1f,
                         style: TW.LineStyle = TW.LineStyle.Solid): Modifier {
    require(width.isFinite() && width >= 0) { "Border width must be finite and nonnegative" }
    return drawWithCache {
        val w = (width * density).coerceAtMost(size.width)
        val h = (width * density).coerceAtMost(size.height)
        val left = TW.Edge.Left in edges || (if (layoutDirection == LayoutDirection.Ltr) TW.Edge.Start else TW.Edge.End) in edges
        val right = TW.Edge.Right in edges || (if (layoutDirection == LayoutDirection.Ltr) TW.Edge.End else TW.Edge.Start) in edges
        val path = android.graphics.Path()
        fun band(rect: Rect, horizontal: Boolean) {
            path.op(borderBand(rect, horizontal, style), android.graphics.Path.Op.UNION)
        }
        if (TW.Edge.Top in edges) band(Rect(0f, 0f, size.width, h), true)
        if (TW.Edge.Bottom in edges) band(Rect(0f, size.height - h, size.width, size.height), true)
        if (left) band(Rect(0f, 0f, w, size.height), false)
        if (right) band(Rect(size.width - w, 0f, size.width, size.height), false)
        val outline = path.asComposePath()
        onDrawWithContent {
            drawContent()
            clipRect { drawPath(outline, color) }
        }
    }
}

fun Modifier.borderBS(color: Color, width: Float = 1f, style: TW.LineStyle = TW.LineStyle.Solid) = borderT(color, width, style)
fun Modifier.borderBE(color: Color, width: Float = 1f, style: TW.LineStyle = TW.LineStyle.Solid) = borderB(color, width, style)
fun Modifier.borderT(color: Color, width: Float = 1f, style: TW.LineStyle = TW.LineStyle.Solid) =
    borderEdges(setOf(TW.Edge.Top), color, width, style)
fun Modifier.borderB(color: Color, width: Float = 1f, style: TW.LineStyle = TW.LineStyle.Solid) =
    borderEdges(setOf(TW.Edge.Bottom), color, width, style)
fun Modifier.borderL(color: Color, width: Float = 1f, style: TW.LineStyle = TW.LineStyle.Solid) =
    borderEdges(setOf(TW.Edge.Left), color, width, style)
fun Modifier.borderR(color: Color, width: Float = 1f, style: TW.LineStyle = TW.LineStyle.Solid) =
    borderEdges(setOf(TW.Edge.Right), color, width, style)
fun Modifier.borderS(color: Color, width: Float = 1f, style: TW.LineStyle = TW.LineStyle.Solid) =
    borderEdges(setOf(TW.Edge.Start), color, width, style)
fun Modifier.borderE(color: Color, width: Float = 1f, style: TW.LineStyle = TW.LineStyle.Solid) =
    borderEdges(setOf(TW.Edge.End), color, width, style)
fun Modifier.borderX(color: Color, width: Float = 1f, style: TW.LineStyle = TW.LineStyle.Solid) =
    borderEdges(setOf(TW.Edge.Left, TW.Edge.Right), color, width, style)
fun Modifier.borderY(color: Color, width: Float = 1f, style: TW.LineStyle = TW.LineStyle.Solid) =
    borderEdges(setOf(TW.Edge.Top, TW.Edge.Bottom), color, width, style)

private fun borderBand(rect: Rect, horizontal: Boolean, style: TW.LineStyle): android.graphics.Path {
    val path = android.graphics.Path()
    val thickness = if (horizontal) rect.height else rect.width
    if (thickness <= 0 || rect.width <= 0 || rect.height <= 0 || style == TW.LineStyle.None) return path
    fun rectangle(left: Float, top: Float, right: Float, bottom: Float) {
        path.addRect(left, top, right, bottom, android.graphics.Path.Direction.CW)
    }
    when (style) {
        TW.LineStyle.None -> Unit
        TW.LineStyle.Solid -> rectangle(rect.left, rect.top, rect.right, rect.bottom)
        TW.LineStyle.Double -> if (horizontal) {
            rectangle(rect.left, rect.top, rect.right, rect.top + thickness / 3)
            rectangle(rect.left, rect.bottom - thickness / 3, rect.right, rect.bottom)
        } else {
            rectangle(rect.left, rect.top, rect.left + thickness / 3, rect.bottom)
            rectangle(rect.right - thickness / 3, rect.top, rect.right, rect.bottom)
        }
        TW.LineStyle.Dashed, TW.LineStyle.Dotted -> {
            val line = android.graphics.Path().apply {
                if (horizontal) { moveTo(rect.left, rect.center.y); lineTo(rect.right, rect.center.y) }
                else { moveTo(rect.center.x, rect.top); lineTo(rect.center.x, rect.bottom) }
            }
            val paint = android.graphics.Paint().apply {
                this.style = android.graphics.Paint.Style.STROKE
                strokeWidth = thickness
                strokeCap = if (style == TW.LineStyle.Dotted) android.graphics.Paint.Cap.ROUND else android.graphics.Paint.Cap.BUTT
                pathEffect = android.graphics.DashPathEffect(
                    if (style == TW.LineStyle.Dashed) floatArrayOf(thickness * 3, thickness * 3)
                    else floatArrayOf(0f, thickness * 2), 0f)
            }
            paint.getFillPath(line, path)
        }
    }
    return path
}

fun Modifier.outline(color: Color, width: Float = 1f, offset: Float = 0f,
                     radius: TW.Radius = TW.Radius.None, style: TW.LineStyle = TW.LineStyle.Solid): Modifier {
    require(width.isFinite() && width >= 0 && offset.isFinite()) { "Invalid outline width or offset" }
    return drawWithCache {
        val stroke = width * density
        val corner = radius.resolved(size, density)
        val offsetX = (offset * density).coerceAtLeast(-size.width / 2)
        val offsetY = (offset * density).coerceAtLeast(-size.height / 2)
        val cap = if (style == TW.LineStyle.Dotted) StrokeCap.Round else StrokeCap.Butt
        val effect = when {
            stroke == 0f -> null
            style == TW.LineStyle.Dashed -> PathEffect.dashPathEffect(floatArrayOf(stroke * 3, stroke * 3))
            style == TW.LineStyle.Dotted -> PathEffect.dashPathEffect(floatArrayOf(0f, stroke * 2))
            else -> null
        }
        onDrawWithContent {
            drawContent()
            fun line(expansion: Float, lineWidth: Float) {
                val x = offsetX + expansion
                val y = offsetY + expansion
                val outer = Size(size.width + x * 2, size.height + y * 2)
                if (outer.width > 0 && outer.height > 0) {
                    drawRoundRect(color, Offset(-x, -y), outer,
                        CornerRadius(if (corner == 0f) 0f else (corner + x).coerceAtLeast(0f),
                            if (corner == 0f) 0f else (corner + y).coerceAtLeast(0f)),
                        style = Stroke(lineWidth, cap = cap, pathEffect = effect))
                }
            }
            if (stroke > 0 && style != TW.LineStyle.None) {
                if (style == TW.LineStyle.Double) {
                    line(stroke / 6, stroke / 3)
                    line(stroke * 5 / 6, stroke / 3)
                } else line(stroke / 2, stroke)
            }
        }
    }
}

fun Modifier.ring(color: Color, width: Float = 1f, inset: Boolean = false,
                  radius: TW.Radius = TW.Radius.None): Modifier {
    require(width.isFinite() && width >= 0) { "Ring width must be finite and nonnegative" }
    return drawWithCache {
        val stroke = width * density
        val corner = radius.resolved(size, density)
        val outerInset = if (inset) 0f else -stroke
        val innerInset = if (inset) stroke else 0f
        val path = android.graphics.Path()
        fun contour(amount: Float, direction: android.graphics.Path.Direction) {
            if (size.width - 2 * amount > 0 && size.height - 2 * amount > 0) {
                val r = if (corner == 0f) 0f else (corner - amount).coerceAtLeast(0f)
                path.addRoundRect(amount, amount, size.width - amount, size.height - amount, r, r, direction)
            }
        }
        if (stroke > 0) {
            contour(outerInset, android.graphics.Path.Direction.CW)
            contour(innerInset, android.graphics.Path.Direction.CCW)
        }
        val band = path.asComposePath()
        onDrawWithContent {
            drawContent()
            if (stroke > 0) drawPath(band, color)
        }
    }
}

internal fun dividerEdges(horizontal: Boolean, index: Int, count: Int, reverse: Boolean): Set<TW.Edge> {
    if (TW.matchesChild(TW.ChildCondition.Last, index, count)) return emptySet()
    return setOf(if (horizontal) (if (reverse) TW.Edge.Start else TW.Edge.End)
                 else (if (reverse) TW.Edge.Top else TW.Edge.Bottom))
}

/** Apply to each collection child using its source index; the last child has no divider. */
fun Modifier.divideX(color: Color, index: Int, count: Int, width: Float = 1f,
                     reverse: Boolean = false, style: TW.LineStyle = TW.LineStyle.Solid): Modifier =
    borderEdges(dividerEdges(true, index, count, reverse), color, width, style)

fun Modifier.divideY(color: Color, index: Int, count: Int, width: Float = 1f,
                     reverse: Boolean = false, style: TW.LineStyle = TW.LineStyle.Solid): Modifier =
    borderEdges(dividerEdges(false, index, count, reverse), color, width, style)
