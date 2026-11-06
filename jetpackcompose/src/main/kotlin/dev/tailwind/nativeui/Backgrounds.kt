package dev.tailwind.nativeui

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.ui.unit.dp
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import kotlin.math.*

internal fun checkedStops(stops: List<Pair<Float, Color>>): Array<Pair<Float, Color>> {
    require(stops.size >= 2) { "A gradient needs at least two stops" }
    var previous = Float.NEGATIVE_INFINITY
    return stops.map { (location, color) ->
        require(location.isFinite()) { "Invalid gradient stop location" }
        previous = max(previous, location)
        previous to color
    }.toTypedArray()
}

private fun Modifier.gradientBackground(origin: BackgroundBox, clip: BackgroundBox, border: PaddingValues,
    padding: PaddingValues, clipShape: Shape, prepare: CacheDrawScope.(Size) -> (DrawScope.() -> Unit)) = radiusAwareBackground { radius -> Modifier.drawWithCache {
    val positioning = backgroundRect(size, origin, border, padding, layoutDirection)
    val painting = backgroundRect(size, clip, border, padding, layoutDirection)
    val path = backgroundClipPath(clipShape, painting, layoutDirection)
    val radiusPath = backgroundRadiusClipPath(radius, size, painting, layoutDirection)
    val prepared = if (positioning.width > 0 && positioning.height > 0) prepare(positioning.size) else null
    val xs = if (prepared != null) backgroundTilePositions(positioning.width, positioning.width, 0f,
        TW.BackgroundAxisRepeat.Repeat, paintStart = painting.left - positioning.left, paintEnd = painting.right - positioning.left) else emptyList()
    val ys = if (prepared != null) backgroundTilePositions(positioning.height, positioning.height, 0f,
        TW.BackgroundAxisRepeat.Repeat, paintStart = painting.top - positioning.top, paintEnd = painting.bottom - positioning.top) else emptyList()
    onDrawBehind {
        if (prepared != null) withBackgroundRadius(radiusPath) { clipPath(path) {
            for (y in ys) for (x in xs) translate(positioning.left + x, positioning.top + y) { prepared() }
        } }
    }
} }

fun Modifier.bgLinear(stops: List<Pair<Float, Color>>, degrees: Number = 180, interpolation: TW.GradientInterpolation = TW.GradientInterpolation.Oklab,
                     origin: BackgroundBox = BackgroundBox.Padding, clip: BackgroundBox = BackgroundBox.Border,
                     border: PaddingValues = PaddingValues(0.dp), padding: PaddingValues = PaddingValues(0.dp), clipShape: Shape = RectangleShape): Modifier {
    val colors = checkedStops(stops)
    val angle = (finiteNumber(degrees) % 360) * PI / 180
    return gradientBackground(origin, clip, border, padding, clipShape) { box -> linearGradientDraw(colors, angle, interpolation, box) }
}

internal fun CacheDrawScope.linearGradientDraw(colors: Array<Pair<Float, Color>>, angle: Double, interpolation: TW.GradientInterpolation, box: Size = size): DrawScope.() -> Unit {
    val length = abs(box.width * sin(angle)) + abs(box.height * cos(angle))
    val delta = Offset((sin(angle) * length / 2).toFloat(), (-cos(angle) * length / 2).toFloat())
    val pivot = Offset(box.width / 2, box.height / 2)
    val lower = min(0f, colors.first().first)
    val upper = max(1f, colors.last().first)
    val span = upper.toDouble() - lower
    val normalized = colors.map { ((it.first.toDouble() - lower) / span).toFloat() to it.second }.toTypedArray()
    val brush = Brush.linearGradient(*gradientStops(normalized, interpolation),
        start = pivot + delta * (2 * lower - 1), end = pivot + delta * (2 * upper - 1))
    return { drawRect(brush, size = box) }
}

fun Modifier.bgRadial(stops: List<Pair<Float, Color>>, center: Offset = Offset(.5f, .5f),
                      shape: TW.RadialShape = TW.RadialShape.Ellipse, interpolation: TW.GradientInterpolation = TW.GradientInterpolation.Oklab,
                     origin: BackgroundBox = BackgroundBox.Padding, clip: BackgroundBox = BackgroundBox.Border,
                     border: PaddingValues = PaddingValues(0.dp), padding: PaddingValues = PaddingValues(0.dp), clipShape: Shape = RectangleShape): Modifier {
    val colors = checkedStops(stops)
    require(center.x.isFinite() && center.y.isFinite()) { "Gradient center must be finite" }
    return gradientBackground(origin, clip, border, padding, clipShape) { box -> radialGradientDraw(colors, center, shape, interpolation, box) }
}

internal fun CacheDrawScope.radialGradientDraw(colors: Array<Pair<Float, Color>>, center: Offset,
                                               shape: TW.RadialShape, interpolation: TW.GradientInterpolation, box: Size = size): DrawScope.() -> Unit {
    val pivot = Offset(box.width * center.x, box.height * center.y)
    val x = max(abs(pivot.x), abs(box.width - pivot.x))
    val y = max(abs(pivot.y), abs(box.height - pivot.y))
    val circle = hypot(x, y)
    val rx = if (shape == TW.RadialShape.Circle) circle else x * sqrt(2f)
    val ry = if (shape == TW.RadialShape.Circle) circle else y * sqrt(2f)
    val r = max(rx, ry)
    val brush = Brush.radialGradient(*gradientStops(colors, interpolation, clipToUnit = true), center = pivot, radius = r.coerceAtLeast(.0001f))
    return {
        if (r > 0) clipRect(0f, 0f, box.width, box.height) {
            scale(rx / r, ry / r, pivot) {
                drawRect(brush, topLeft = pivot - Offset(r, r), size = Size(r * 2, r * 2))
            }
        }
    }
}

fun Modifier.bgConic(stops: List<Pair<Float, Color>>, center: Offset = Offset(.5f, .5f),
                     degrees: Number = 0, interpolation: TW.GradientInterpolation = TW.GradientInterpolation.Oklab,
                     origin: BackgroundBox = BackgroundBox.Padding, clip: BackgroundBox = BackgroundBox.Border,
                     border: PaddingValues = PaddingValues(0.dp), padding: PaddingValues = PaddingValues(0.dp), clipShape: Shape = RectangleShape): Modifier {
    val colors = checkedStops(stops)
    val angle = (finiteNumber(degrees) % 360).toFloat() - 90
    require(center.x.isFinite() && center.y.isFinite()) { "Gradient center must be finite" }
    return gradientBackground(origin, clip, border, padding, clipShape) { box -> conicGradientDraw(colors, center, angle, interpolation, box) }
}

internal fun CacheDrawScope.conicGradientDraw(colors: Array<Pair<Float, Color>>, center: Offset,
                                              angle: Float, interpolation: TW.GradientInterpolation, box: Size = size): DrawScope.() -> Unit {
    val pivot = Offset(box.width * center.x, box.height * center.y)
    val r = hypot(max(abs(pivot.x), abs(box.width - pivot.x)), max(abs(pivot.y), abs(box.height - pivot.y)))
    val brush = Brush.sweepGradient(*gradientStops(colors, interpolation, clipToUnit = true), center = pivot)
    return {
        clipRect(0f, 0f, box.width, box.height) { rotate(angle, pivot) { drawRect(brush, pivot - Offset(r, r), Size(r * 2, r * 2)) } }
    }
}

internal fun gradientStops(source: Array<Pair<Float, Color>>, interpolation: TW.GradientInterpolation, clipToUnit: Boolean = false): Array<Pair<Float, Color>> {
    fun mixed(first: Color, last: Color, t: Float): Color {
        val alpha = first.alpha * (1 - t) + last.alpha * t
        val weighted = if (alpha > 0) last.alpha * t / alpha else t
        val space = when (interpolation) {
            TW.GradientInterpolation.Oklab -> ColorSpaces.Oklab
            TW.GradientInterpolation.Srgb -> ColorSpaces.ExtendedSrgb
            TW.GradientInterpolation.LinearRgb -> ColorSpaces.LinearExtendedSrgb
        }
        val start = first.convert(space); val end = last.convert(space)
        return Color(red = start.red + (end.red - start.red) * weighted,
            green = start.green + (end.green - start.green) * weighted,
            blue = start.blue + (end.blue - start.blue) * weighted, alpha = alpha,
            colorSpace = space).convert(ColorSpaces.ExtendedSrgb)
    }
    val stops = if (clipToUnit) {
        fun boundary(location: Float): Pair<Float, Color> {
            if (location <= source.first().first) return location to source.first().second
            val right = source.indexOfFirst { it.first > location }
            if (right < 0) return location to source.last().second
            val first = source[right - 1]; val last = source[right]
            return location to mixed(first.second, last.second, (location - first.first) / (last.first - first.first))
        }
        (listOf(boundary(0f)) + source.filter { it.first in 0f..1f } + boundary(1f)).toTypedArray()
    } else source
    val result = mutableListOf(stops.first().first to stops.first().second.convert(ColorSpaces.ExtendedSrgb))
    for (index in 1 until stops.size) {
        val first = stops[index - 1]
        val last = stops[index]
        if (first.first == last.first) { result.add(last.first to last.second.convert(ColorSpaces.ExtendedSrgb)); continue }
        for (step in 1..64) {
            val t = step / 64f
            val color = mixed(first.second, last.second, t)
            result.add(first.first + (last.first - first.first) * t to color)
        }
    }
    return result.toTypedArray()
}
