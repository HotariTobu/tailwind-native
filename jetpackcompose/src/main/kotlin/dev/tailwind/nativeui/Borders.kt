package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection

fun Modifier.borderEdges(edges: Set<TW.Edge>, color: Color, width: Float = 1f,
                         style: TW.LineStyle = TW.LineStyle.Solid): Modifier {
    require(width.isFinite() && width >= 0) { "Border width must be finite and nonnegative" }
    return if (edges.isEmpty()) this else borderDeclaration(color, width, null, style, edges)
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

fun Modifier.outline(color: Color, width: Float = 1f, offset: Float = 0f,
                     radius: TW.Radius = TW.Radius.None, style: TW.LineStyle = TW.LineStyle.Solid): Modifier {
    require(width.isFinite() && width >= 0 && offset.isFinite()) { "Invalid outline width or offset" }
    return elementDeclaration(TWResolvedElementRecord.Decoration(
        TWElementDecorationOperation.Outline(color, width, offset, radius, style)))
}

internal data class TWElementStrokePaint(val bounds: Rect, val paint: DrawScope.() -> Unit)

internal fun Density.elementOutlinePainter(outline: TWElementDecorationOperation.Outline,
    box: Size): TWElementStrokePaint? {
    val stroke = outline.width * density
    val style = outline.style
    if (stroke <= 0f || style == TW.LineStyle.None) return null
    val corner = outline.radius.resolved(box, density)
    val offsetX = (outline.offset * density).coerceAtLeast(-box.width / 2)
    val offsetY = (outline.offset * density).coerceAtLeast(-box.height / 2)
    val cap = if (style == TW.LineStyle.Dotted) StrokeCap.Round else StrokeCap.Butt
    val effect = when (style) {
        TW.LineStyle.Dashed -> PathEffect.dashPathEffect(floatArrayOf(stroke * 3, stroke * 3))
        TW.LineStyle.Dotted -> PathEffect.dashPathEffect(floatArrayOf(0f, stroke * 2))
        else -> null
    }
    val outerX = offsetX + stroke
    val outerY = offsetY + stroke
    return TWElementStrokePaint(Rect(-outerX, -outerY, box.width + outerX, box.height + outerY)) {
        fun line(expansion: Float, lineWidth: Float) {
            val x = offsetX + expansion
            val y = offsetY + expansion
            val outer = Size(box.width + x * 2, box.height + y * 2)
            if (outer.width > 0 && outer.height > 0) {
                drawRoundRect(outline.color, Offset(-x, -y), outer,
                    CornerRadius(if (corner == 0f) 0f else (corner + x).coerceAtLeast(0f),
                        if (corner == 0f) 0f else (corner + y).coerceAtLeast(0f)),
                    style = Stroke(lineWidth, cap = cap, pathEffect = effect))
            }
        }
        if (style == TW.LineStyle.Double) {
            line(stroke / 6, stroke / 3)
            line(stroke * 5 / 6, stroke / 3)
        } else line(stroke / 2, stroke)
    }
}

fun Modifier.ring(color: Color, width: Float = 1f, inset: Boolean = false,
                  radius: TW.Radius = TW.Radius.None): Modifier {
    require(width.isFinite() && width >= 0) { "Ring width must be finite and nonnegative" }
    return elementDeclaration(TWResolvedElementRecord.Decoration(
        TWElementDecorationOperation.Ring(color, width, inset, radius)))
}

internal fun Density.elementRingPainter(ring: TWElementDecorationOperation.Ring,
    box: Size): TWElementStrokePaint? {
    val stroke = ring.width * density
    if (stroke <= 0f) return null
    val corner = ring.radius.resolved(box, density)
    val outerInset = if (ring.inset) 0f else -stroke
    val innerInset = if (ring.inset) stroke else 0f
    val path = android.graphics.Path()
    fun contour(amount: Float, direction: android.graphics.Path.Direction) {
        if (box.width - 2 * amount > 0 && box.height - 2 * amount > 0) {
            val r = if (corner == 0f) 0f else (corner - amount).coerceAtLeast(0f)
            path.addRoundRect(amount, amount, box.width - amount, box.height - amount, r, r, direction)
        }
    }
    contour(outerInset, android.graphics.Path.Direction.CW)
    contour(innerInset, android.graphics.Path.Direction.CCW)
    val band = path.asComposePath()
    val bounds = Rect(outerInset, outerInset, box.width - outerInset, box.height - outerInset)
    return TWElementStrokePaint(bounds) { drawPath(band, ring.color) }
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
