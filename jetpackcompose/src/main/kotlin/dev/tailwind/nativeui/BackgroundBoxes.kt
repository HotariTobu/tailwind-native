package dev.tailwind.nativeui

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.unit.dp
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection

/** The native layout's background positioning or painting box. */
enum class BackgroundBox { Border, Padding, Content }

internal fun Density.backgroundRect(size: Size, box: BackgroundBox, border: PaddingValues,
                                    padding: PaddingValues, direction: LayoutDirection): Rect {
    val b = listOf(border.calculateLeftPadding(direction), border.calculateTopPadding(),
        border.calculateRightPadding(direction), border.calculateBottomPadding())
    val p = listOf(padding.calculateLeftPadding(direction), padding.calculateTopPadding(),
        padding.calculateRightPadding(direction), padding.calculateBottomPadding())
    require((b + p).all { it.value.isFinite() && it.value >= 0 }) {
        "Background box insets must be finite and nonnegative"
    }
    val insets = List(4) { index ->
        (if (box == BackgroundBox.Border) 0f else b[index].toPx()) +
            (if (box == BackgroundBox.Content) p[index].toPx() else 0f)
    }
    val left = minOf(size.width, insets[0]); val top = minOf(size.height, insets[1])
    return Rect(left, top, maxOf(left, size.width - insets[2]), maxOf(top, size.height - insets[3]))
}

/** Clips background paint only. Insets describe the native layout's border and padding. */
fun Modifier.bg(color: Color, clip: BackgroundBox, border: PaddingValues = PaddingValues(0.dp),
                padding: PaddingValues = PaddingValues(0.dp), clipShape: Shape = RectangleShape): Modifier = drawWithCache {
    val rect = backgroundRect(size, clip, border, padding, layoutDirection)
    val path = backgroundClipPath(clipShape, rect, layoutDirection)
    onDrawBehind { clipPath(path) { drawRect(color, rect.topLeft, rect.size) } }
}

internal fun Density.backgroundClipPath(shape: Shape, rect: Rect, direction: LayoutDirection): Path {
    val path = Path()
    when (val outline = shape.createOutline(rect.size, direction, this)) {
        is Outline.Rectangle -> path.addRect(outline.rect)
        is Outline.Rounded -> path.addRoundRect(outline.roundRect)
        is Outline.Generic -> {
            path.addPath(outline.path)
            path.fillType = outline.path.fillType
        }
    }
    path.translate(rect.topLeft)
    return path
}
