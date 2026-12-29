package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Region
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.draw.DrawResult
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.PathOperation
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection

internal data class TWBorderSide(val color: Color, val width: Float, val style: TW.LineStyle) {
    fun pixels(density: Float): Double {
        if (style == TW.LineStyle.None) return 0.0
        val native = width * density
        // Preserve ordinary native Dp rounding; retain an overflowing product in Double.
        return if (native.isFinite()) native.toDouble() else width.toDouble() * density.toDouble()
    }
}

internal data class TWBorderSideDeclaration(val edges: Set<TW.Edge>?, val side: TWBorderSide)

/** Physical order: top, right, bottom, left; logical records retain source order. */
private fun List<TWBorderSideDeclaration>.resolve(direction: LayoutDirection): List<TWBorderSide> =
    resolveElementSides(direction)

private fun Outline.path(): Path =
    Path().also { path ->
        when (this) {
            is Outline.Rectangle -> path.addRect(rect)
            is Outline.Rounded -> path.addRoundRect(roundRect)
            is Outline.Generic -> path.addPath(this.path)
        }
    }

private fun insetOutline(outer: Outline, size: Size, widths: List<Double>, amount: Float): Outline {
    fun inset(width: Double): Double {
        val native = width.toFloat() * amount
        return if (native.isFinite()) native.toDouble() else width * amount.toDouble()
    }
    val t = inset(widths[0])
    val r = inset(widths[1])
    val b = inset(widths[2])
    val l = inset(widths[3])
    val left = minOf(l, size.width.toDouble()).toFloat()
    val top = minOf(t, size.height.toDouble()).toFloat()
    val rect =
        Rect(
            left,
            top,
            maxOf(left, (size.width.toDouble() - r).toFloat()),
            maxOf(top, (size.height.toDouble() - b).toFloat()),
        )
    return when (outer) {
        is Outline.Rectangle -> Outline.Rectangle(rect)
        is Outline.Rounded -> {
            val rounded = outer.roundRect
            fun corner(value: CornerRadius, x: Double, y: Double) =
                CornerRadius(
                    (value.x.toDouble() - x).coerceAtLeast(0.0).toFloat(),
                    (value.y.toDouble() - y).coerceAtLeast(0.0).toFloat(),
                )
            Outline.Rounded(
                RoundRect(
                    rect.left,
                    rect.top,
                    rect.right,
                    rect.bottom,
                    corner(rounded.topLeftCornerRadius, l, t),
                    corner(rounded.topRightCornerRadius, r, t),
                    corner(rounded.bottomRightCornerRadius, r, b),
                    corner(rounded.bottomLeftCornerRadius, l, b),
                ),
            )
        }
        is Outline.Generic ->
            error("Owned radius geometry must remain a native rectangle or rounded rectangle")
    }
}

internal data class TWBorderPaddingShape(
    val outer: Shape,
    val declarations: List<TWBorderSideDeclaration>,
) : Shape {
    override fun createOutline(
        size: Size,
        layoutDirection: LayoutDirection,
        density: Density,
    ): Outline =
        insetOutline(
            outer.createOutline(size, layoutDirection, density),
            size,
            declarations.resolve(layoutDirection).map { it.pixels(density.density) },
            1f,
        )
}

/** Clip the border ring into corner transition regions; zero-width neighbors own no corner area. */
private fun sideRegion(
    index: Int,
    widths: List<Double>,
    size: Size,
    includeInterior: Boolean = false,
): Path {
    val left = minOf(widths[3], size.width.toDouble()).toFloat()
    val top = minOf(widths[0], size.height.toDouble()).toFloat()
    val right = maxOf(left, (size.width.toDouble() - widths[1]).toFloat())
    val bottom = maxOf(top, (size.height.toDouble() - widths[2]).toFloat())
    val points =
        when (index) {
            0 -> listOf(Offset.Zero, Offset(size.width, 0f), Offset(right, top), Offset(left, top))
            1 ->
                listOf(
                    Offset(size.width, 0f),
                    Offset(size.width, size.height),
                    Offset(right, bottom),
                    Offset(right, top),
                )
            2 ->
                listOf(
                    Offset(size.width, size.height),
                    Offset(0f, size.height),
                    Offset(left, bottom),
                    Offset(right, bottom),
                )
            else ->
                listOf(
                    Offset(0f, size.height),
                    Offset.Zero,
                    Offset(left, top),
                    Offset(left, bottom),
                )
        }
    return Path().apply {
        moveTo(points[0].x, points[0].y)
        lineTo(points[1].x, points[1].y)
        lineTo(points[2].x, points[2].y)
        if (includeInterior) lineTo(size.width / 2, size.height / 2)
        lineTo(points[3].x, points[3].y)
        close()
    }
}

// Partition the shared stroke once by pixel, including pixels exactly on a
// corner diagonal.
private fun excludedBorderOwnership(widths: List<Double>, size: Size, selected: Set<Int>): Path {
    val remaining =
        Region(0, 0, kotlin.math.ceil(size.width).toInt(), kotlin.math.ceil(size.height).toInt())
    val owned = Region()
    val visible = widths.indices.filter { widths[it] > 0 }
    for (side in visible) {
        val region =
            if (side == visible.last()) Region(remaining)
            else
                Region().apply {
                    setPath(
                        sideRegion(side, widths, size, includeInterior = true).asAndroidPath(),
                        remaining,
                    )
                }
        if (side !in selected) owned.op(region, Region.Op.UNION)
        remaining.op(region, Region.Op.DIFFERENCE)
    }
    return owned.boundaryPath.asComposePath()
}

// Trim the complete stroke after native rasterization so the side boundary
// cannot alter the stroke's antialiasing or attenuate a translucent corner.
private inline fun DrawScope.drawOwnedBorder(excluded: Path, draw: () -> Unit) {
    val canvas = drawContext.canvas.nativeCanvas
    val layer = canvas.saveLayer(0f, 0f, size.width, size.height, null)
    try {
        draw()
        drawPath(excluded, Color.Black, blendMode = BlendMode.DstOut)
    } finally {
        canvas.restoreToCount(layer)
    }
}

internal fun Modifier.borderSideStroke(
    declarations: List<TWBorderSideDeclaration>,
    shape: Shape,
): Modifier = drawWithCache { sideBorderDrawResult(declarations, shape) }

internal fun CacheDrawScope.sideBorderDrawResult(
    declarations: List<TWBorderSideDeclaration>,
    shape: Shape,
): DrawResult {
    val painter = sideBorderPainter(declarations, shape, size)
    return onDrawWithContent {
        drawContent()
        painter(this)
    }
}

/** Cached geometry only; the common owner draws the original foreground separately. */
internal fun CacheDrawScope.sideBorderPainter(
    declarations: List<TWBorderSideDeclaration>,
    shape: Shape,
    paintSize: Size,
    activeSides: Set<Int>? = null,
): DrawScope.() -> Unit {
    if (activeSides?.isEmpty() == true) return {}
    val size = paintSize
    val sides = declarations.resolve(layoutDirection)
    val widths = sides.map { it.pixels(density) }
    val outer = shape.createOutline(size, layoutDirection, this)
    val uniform = sides.first()
    val width = widths.first().toFloat()
    if (
        outer is Outline.Rounded &&
            width > 0f &&
            width * 2 < minOf(size.width, size.height) &&
            sides.all { it == uniform } &&
            uniform.style in listOf(TW.LineStyle.Dashed, TW.LineStyle.Dotted, TW.LineStyle.Double)
    ) {
        val dotted = uniform.style == TW.LineStyle.Dotted
        val effect =
            when (uniform.style) {
                TW.LineStyle.Dashed -> PathEffect.dashPathEffect(floatArrayOf(width * 3, width * 3))
                TW.LineStyle.Dotted -> PathEffect.dashPathEffect(floatArrayOf(0f, width * 2))
                else -> null
            }
        val clip = outer.path()
        val region =
            activeSides
                ?.takeIf { it.size < sides.size }
                ?.let { selected ->
                    excludedBorderOwnership(widths, size, selected)
                }
        val bands =
            if (uniform.style == TW.LineStyle.Double) {
                listOf(
                    insetOutline(outer, size, widths, 1f / 6) to Stroke(width / 3),
                    insetOutline(outer, size, widths, 5f / 6) to Stroke(width / 3),
                )
            } else {
                val cap = if (dotted) StrokeCap.Round else StrokeCap.Butt
                listOf(
                    insetOutline(outer, size, widths, .5f) to
                        Stroke(width, cap = cap, pathEffect = effect),
                )
            }
        return {
            // Full rounded strokes already describe the band. A second inner clip changes native
            // edge coverage.
            fun drawBands() {
                clipPath(clip) {
                    for ((outline, stroke) in bands) drawOutline(
                        outline,
                        uniform.color,
                        style = stroke,
                    )
                }
            }
            if (region == null) drawBands() else drawOwnedBorder(region) { drawBands() }
        }
    }
    fun ring(start: Float, end: Float) =
        Path().apply {
            fillType = PathFillType.EvenOdd
            addPath(insetOutline(outer, size, widths, start).path())
            val inner = insetOutline(outer, size, widths, end)
            val bounds = inner.bounds
            if (bounds.width > 0f && bounds.height > 0f) addPath(inner.path())
        }
    val fullRing = ring(0f, 1f)
    val doubleRing =
        Path().apply {
            fillType = PathFillType.EvenOdd
            addPath(ring(0f, 1f / 3))
            addPath(ring(2f / 3, 1f))
        }
    val centerOutline = insetOutline(outer, size, widths, .5f)
    val centerBounds = centerOutline.bounds
    val collapsed = centerBounds.width == 0f || centerBounds.height == 0f
    // A collapsed rectangular contour still has a forward/reverse traversal. Express it as
    // one open polyline instead of a zero-area closed polygon culled by some native backends.
    val center =
        if (collapsed)
            Path().apply {
                moveTo(centerBounds.left, centerBounds.top)
                lineTo(centerBounds.right, centerBounds.bottom)
                lineTo(centerBounds.left, centerBounds.top)
            }
        else centerOutline.path()
    val contourLength =
        2 * kotlin.math.hypot(centerBounds.width.toDouble(), centerBounds.height.toDouble())
    val firstDot = centerBounds.topLeft
    val farthestSquared =
        listOf(
                Offset.Zero,
                Offset(size.width, 0f),
                Offset(0f, size.height),
                Offset(size.width, size.height),
            )
            .maxOf {
                val x = it.x.toDouble() - firstDot.x
                val y = it.y.toDouble() - firstDot.y
                x * x + y * y
            }
    fun sameStroke(i: Int, j: Int): Boolean {
        val side = sides[i]
        return sides[j].color == side.color &&
            sides[j].style == side.style &&
            (side.style == TW.LineStyle.Solid ||
                side.style == TW.LineStyle.Double ||
                widths[j] == widths[i])
    }
    val firstVisible = widths.indexOfFirst { it > 0 }
    val oneStroke =
        activeSides != null &&
            firstVisible >= 0 &&
            widths.indices.all { widths[it] == 0.0 || sameStroke(firstVisible, it) }
    val regions = (0..3).map { if (widths[it] > 0.0) sideRegion(it, widths, size) else null }
    val painted = mutableSetOf<Int>()
    val groups = mutableListOf<Triple<Path?, TWBorderSide, Double>>()
    for (i in 0..3) {
        if (i in painted || activeSides != null && i !in activeSides) continue
        var region = regions[i] ?: continue
        val side = sides[i]
        val width = widths[i]
        val members = mutableSetOf(i)
        painted.add(i)
        for (j in i + 1..3) if (
            (activeSides == null || j in activeSides) && regions[j] != null && sameStroke(i, j)
        ) {
            region = Path.combine(PathOperation.Union, region, regions[j]!!)
            painted.add(j)
            members.add(j)
        }
        val clip =
            if (members.size == regions.count { it != null }) null
            else if (oneStroke) excludedBorderOwnership(widths, size, members) else region
        groups.add(Triple(clip, side, width))
    }
    return {
        for ((region, side, width) in groups) {
            fun paint() {
                when (side.style) {
                    TW.LineStyle.None -> Unit
                    TW.LineStyle.Solid -> drawPath(fullRing, side.color)
                    TW.LineStyle.Double -> drawPath(doubleRing, side.color)
                    TW.LineStyle.Dashed,
                    TW.LineStyle.Dotted ->
                        clipPath(fullRing) {
                            val dotted = side.style == TW.LineStyle.Dotted
                            val radius = width / 2
                            when {
                                collapsed &&
                                    dotted &&
                                    width * 2 > contourLength &&
                                    radius * radius >= farthestSquared -> {
                                    // Exactly one dot; its circle contains every corner of this
                                    // convex viewport.
                                    drawRect(side.color)
                                }
                                collapsed && !dotted && width * 3 >= contourLength -> {
                                    // The entire forward/reverse line is in the first on-run. Its
                                    // butt stroke
                                    // intersects the viewport in this bounded rectangle, with no
                                    // phase change.
                                    if (centerBounds.width > 0f) {
                                        val top =
                                            maxOf(0.0, centerBounds.top.toDouble() - radius)
                                                .toFloat()
                                        val bottom =
                                            minOf(
                                                    size.height.toDouble(),
                                                    centerBounds.top.toDouble() + radius,
                                                )
                                                .toFloat()
                                        if (bottom > top)
                                            drawRect(
                                                side.color,
                                                Offset(centerBounds.left, top),
                                                Size(centerBounds.width, bottom - top),
                                            )
                                    } else if (centerBounds.height > 0f) {
                                        val left =
                                            maxOf(0.0, centerBounds.left.toDouble() - radius)
                                                .toFloat()
                                        val right =
                                            minOf(
                                                    size.width.toDouble(),
                                                    centerBounds.left.toDouble() + radius,
                                                )
                                                .toFloat()
                                        if (right > left)
                                            drawRect(
                                                side.color,
                                                Offset(left, centerBounds.top),
                                                Size(right - left, centerBounds.height),
                                            )
                                    }
                                }
                                collapsed && dotted && contourLength == 0.0 ->
                                    drawCircle(side.color, radius.toFloat(), firstDot)
                                else -> {
                                    // Noncollapsed geometry, or a visible repeated run, bounds
                                    // these native
                                    // values by the finite viewport/contour length, not by an
                                    // arbitrary cap.
                                    val nativeWidth = width.toFloat()
                                    val period = if (dotted) nativeWidth * 2 else nativeWidth * 3
                                    check(nativeWidth.isFinite() && period.isFinite())
                                    drawPath(
                                        center,
                                        side.color,
                                        style =
                                            Stroke(
                                                nativeWidth,
                                                cap =
                                                    if (dotted) StrokeCap.Round else StrokeCap.Butt,
                                                pathEffect =
                                                    PathEffect.dashPathEffect(
                                                        if (dotted) floatArrayOf(0f, period)
                                                        else floatArrayOf(period, period),
                                                    ),
                                            ),
                                    )
                                }
                            }
                        }
                }
            }
            when {
                region == null -> paint()
                oneStroke -> drawOwnedBorder(region) { paint() }
                else -> clipPath(region) { paint() }
            }
        }
    }
}
