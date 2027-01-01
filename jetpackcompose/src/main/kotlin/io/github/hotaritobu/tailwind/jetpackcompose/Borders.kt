package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Path
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Density

public fun Modifier.borderEdges(
    edges: Set<TW.Edge>,
    color: Color,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier {
    require(width.isFinite() && width >= 0) { "Border width must be finite and nonnegative" }
    return if (edges.isEmpty()) this else borderDeclaration(color, width, null, style, edges)
}

public fun Modifier.borderBS(
    color: Color,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderT(color, width, style)

public fun Modifier.borderBE(
    color: Color,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderB(color, width, style)

public fun Modifier.borderT(
    color: Color,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Top), color, width, style)

public fun Modifier.borderB(
    color: Color,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Bottom), color, width, style)

public fun Modifier.borderL(
    color: Color,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Left), color, width, style)

public fun Modifier.borderR(
    color: Color,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Right), color, width, style)

public fun Modifier.borderS(
    color: Color,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Start), color, width, style)

public fun Modifier.borderE(
    color: Color,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.End), color, width, style)

public fun Modifier.borderX(
    color: Color,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Left, TW.Edge.Right), color, width, style)

public fun Modifier.borderY(
    color: Color,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Top, TW.Edge.Bottom), color, width, style)

public fun Modifier.outline(
    color: Color,
    width: Float = 1f,
    offset: Float = 0f,
    radius: TW.Radius? = null,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier {
    require(width.isFinite() && width >= 0 && offset.isFinite()) {
        "Invalid outline width or offset"
    }
    return elementDeclaration(
        TWResolvedElementRecord.Decoration(
            TWElementDecorationOperation.Outline(color, width, offset, radius, style),
        ),
    )
}

internal data class TWElementStrokePaint(val bounds: Rect, val paint: DrawScope.() -> Unit)

internal fun Density.elementOutlinePainter(
    outline: TWElementDecorationOperation.Outline,
    contour: Outline,
    box: Size,
): TWElementStrokePaint? {
    val stroke = outline.width * density
    val style = outline.style
    if (stroke <= 0f || style == TW.LineStyle.None) return null
    val offsetX = (outline.offset * density).coerceAtLeast(-box.width / 2)
    val offsetY = (outline.offset * density).coerceAtLeast(-box.height / 2)
    val outerX = offsetX + stroke
    val outerY = offsetY + stroke
    val bounds = Rect(-outerX, -outerY, box.width + outerX, box.height + outerY)
    if (contour is Outline.Generic) {
        if (style == TW.LineStyle.None) return null
        val cap = if (style == TW.LineStyle.Dotted) StrokeCap.Round else StrokeCap.Butt
        val effect =
            when (style) {
                TW.LineStyle.Dashed ->
                    PathEffect.dashPathEffect(floatArrayOf(stroke * 3, stroke * 3))
                TW.LineStyle.Dotted -> PathEffect.dashPathEffect(floatArrayOf(0f, stroke * 2))
                else -> null
            }
        val strokeStyle = Stroke(stroke, cap = cap, pathEffect = effect)
        return TWElementStrokePaint(bounds) {
            drawPath(contour.path, outline.color, style = strokeStyle)
        }
    }
    val corners =
        when (contour) {
            is Outline.Rectangle ->
                listOf(CornerRadius.Zero, CornerRadius.Zero, CornerRadius.Zero, CornerRadius.Zero)
            is Outline.Rounded -> {
                val r = contour.roundRect
                listOf(
                    r.topLeftCornerRadius,
                    r.topRightCornerRadius,
                    r.bottomRightCornerRadius,
                    r.bottomLeftCornerRadius,
                )
            }
            is Outline.Generic -> error("Unreachable")
        }
    fun addContour(path: Path, inset: Float, direction: Path.Direction) {
        val x = offsetX + stroke - inset
        val y = offsetY + stroke - inset
        val width = box.width + x * 2
        val height = box.height + y * 2
        if (width <= 0f || height <= 0f) return
        val radii = FloatArray(8)
        for (i in 0..3) {
            val c = corners[i]
            radii[i * 2] = if (c.x == 0f) 0f else (c.x + x).coerceAtLeast(0f)
            radii[i * 2 + 1] = if (c.y == 0f) 0f else (c.y + y).coerceAtLeast(0f)
        }
        path.addRoundRect(-x, -y, box.width + x, box.height + y, radii, direction)
    }
    return when (style) {
        TW.LineStyle.None -> null
        TW.LineStyle.Solid -> {
            val band =
                Path()
                    .apply {
                        addContour(this, 0f, Path.Direction.CW)
                        addContour(this, stroke, Path.Direction.CCW)
                    }
                    .asComposePath()
            TWElementStrokePaint(bounds) { drawPath(band, outline.color) }
        }
        TW.LineStyle.Double -> {
            val band =
                Path()
                    .apply {
                        addContour(this, 0f, Path.Direction.CW)
                        addContour(this, stroke / 3f, Path.Direction.CCW)
                        addContour(this, stroke * 2f / 3f, Path.Direction.CW)
                        addContour(this, stroke, Path.Direction.CCW)
                    }
                    .asComposePath()
            TWElementStrokePaint(bounds) { drawPath(band, outline.color) }
        }
        TW.LineStyle.Dashed,
        TW.LineStyle.Dotted -> {
            val cap = if (style == TW.LineStyle.Dotted) StrokeCap.Round else StrokeCap.Butt
            val effect =
                if (style == TW.LineStyle.Dashed)
                    PathEffect.dashPathEffect(floatArrayOf(stroke * 3, stroke * 3))
                else PathEffect.dashPathEffect(floatArrayOf(0f, stroke * 2))
            val midline =
                Path()
                    .apply {
                        addContour(this, stroke / 2f, Path.Direction.CW)
                    }
                    .asComposePath()
            val strokeStyle = Stroke(stroke, cap = cap, pathEffect = effect)
            TWElementStrokePaint(bounds) { drawPath(midline, outline.color, style = strokeStyle) }
        }
    }
}

public fun Modifier.ring(
    color: Color,
    width: Float = 1f,
    inset: Boolean = false,
    radius: TW.Radius? = null,
): Modifier {
    require(width.isFinite() && width >= 0) { "Ring width must be finite and nonnegative" }
    return elementDeclaration(
        TWResolvedElementRecord.Decoration(
            TWElementDecorationOperation.Ring(color, width, inset, radius),
        ),
    )
}

internal fun Density.elementRingPainter(
    ring: TWElementDecorationOperation.Ring,
    contour: Outline,
    box: Size,
): TWElementStrokePaint? {
    val stroke = ring.width * density
    if (stroke <= 0f || (ring.inset && (box.width <= 0f || box.height <= 0f))) return null
    val outset = if (ring.inset) 0f else stroke
    val bounds = Rect(Offset.Zero, box).inflate(outset)
    if (contour is Outline.Generic) {
        val strokeStyle = Stroke(stroke)
        return TWElementStrokePaint(bounds) {
            drawPath(contour.path, ring.color, style = strokeStyle)
        }
    }
    val band =
        Path()
            .apply {
                fun addContour(spread: Float, direction: Path.Direction) {
                    if (box.width + 2 * spread <= 0 || box.height + 2 * spread <= 0) return
                    when (contour) {
                        is Outline.Rectangle -> {
                            val r = contour.rect.inflate(spread)
                            addRect(r.left, r.top, r.right, r.bottom, direction)
                        }
                        is Outline.Rounded -> {
                            val r = contour.roundRect
                            fun adjusted(radius: CornerRadius): CornerRadius {
                                // CSS Borders 4 adjusts small corners by their coverage of the
                                // edge.
                                val coverage =
                                    if (box.width > 0f && box.height > 0f)
                                        2 * minOf(radius.x / box.width, radius.y / box.height)
                                    else 0f
                                fun axis(value: Float): Float {
                                    if (spread <= 0f) return (value + spread).coerceAtLeast(0f)
                                    if (value > spread || coverage > 1f) return value + spread
                                    val ratio = 1 - value / spread
                                    return value +
                                        spread *
                                            (1 -
                                                ratio *
                                                    ratio *
                                                    ratio *
                                                    (1 - coverage * coverage * coverage))
                                }
                                return CornerRadius(axis(radius.x), axis(radius.y))
                            }
                            val tl = adjusted(r.topLeftCornerRadius)
                            val tr = adjusted(r.topRightCornerRadius)
                            val br = adjusted(r.bottomRightCornerRadius)
                            val bl = adjusted(r.bottomLeftCornerRadius)
                            addRoundRect(
                                r.left - spread,
                                r.top - spread,
                                r.right + spread,
                                r.bottom + spread,
                                floatArrayOf(tl.x, tl.y, tr.x, tr.y, br.x, br.y, bl.x, bl.y),
                                direction,
                            )
                        }
                        is Outline.Generic -> error("Unreachable")
                    }
                }
                addContour(outset, Path.Direction.CW)
                addContour(if (ring.inset) -stroke else 0f, Path.Direction.CCW)
            }
            .asComposePath()
    return TWElementStrokePaint(bounds) { drawPath(band, ring.color) }
}

internal fun dividerEdges(
    horizontal: Boolean,
    index: Int,
    count: Int,
    reverse: Boolean,
): Set<TW.Edge> {
    if (TW.matchesChild(TW.ChildCondition.Last, index, count)) return emptySet()
    return setOf(
        if (horizontal) (if (reverse) TW.Edge.Start else TW.Edge.End)
        else (if (reverse) TW.Edge.Top else TW.Edge.Bottom),
    )
}

/** Apply to each collection child using its source index; the last child has no divider. */
public fun Modifier.divideX(
    color: Color,
    index: Int,
    count: Int,
    width: Float = 1f,
    reverse: Boolean = false,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(dividerEdges(true, index, count, reverse), color, width, style)

public fun Modifier.divideY(
    color: Color,
    index: Int,
    count: Int,
    width: Float = 1f,
    reverse: Boolean = false,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(dividerEdges(false, index, count, reverse), color, width, style)
