package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection

internal fun Density.backgroundRect(
    size: Size,
    box: TW.BackgroundBox,
    border: PaddingValues,
    padding: PaddingValues,
    direction: LayoutDirection,
): Rect {
    val b =
        listOf(
            border.calculateLeftPadding(direction),
            border.calculateTopPadding(),
            border.calculateRightPadding(direction),
            border.calculateBottomPadding(),
        )
    val p =
        listOf(
            padding.calculateLeftPadding(direction),
            padding.calculateTopPadding(),
            padding.calculateRightPadding(direction),
            padding.calculateBottomPadding(),
        )
    require((b + p).all { it.value.isFinite() && it.value >= 0 }) {
        "Background box insets must be finite and nonnegative"
    }
    val insets =
        List(4) { index ->
            (if (box == TW.BackgroundBox.Border) 0f else b[index].toPx()) +
                (if (box == TW.BackgroundBox.Content) p[index].toPx() else 0f)
        }
    val left = minOf(size.width, insets[0])
    val top = minOf(size.height, insets[1])
    return Rect(left, top, maxOf(left, size.width - insets[2]), maxOf(top, size.height - insets[3]))
}

/** Clips background paint only. Insets describe the native layout's border and padding. */
public fun Modifier.bg(
    color: Color,
    clip: TW.BackgroundBox,
    border: PaddingValues? = null,
    padding: PaddingValues? = null,
    clipShape: Shape = RectangleShape,
): Modifier =
    elementDeclaration(
        TWResolvedElementRecord.Decoration(
            TWElementDecorationOperation.BackgroundColor(
                TWElementBackgroundColor(
                    color,
                    TWElementBackgroundBoxes(
                        clip = clip,
                        border = border,
                        padding = padding,
                        clipShape = clipShape,
                    ),
                ),
            ),
        ),
    )

internal fun Density.backgroundClipPath(
    shape: Shape,
    rect: Rect,
    direction: LayoutDirection,
): Path {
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

/** Radius constrains owned paint only; original content is never drawn in this scope. */
internal fun Density.backgroundRadiusClipPath(
    shape: Shape,
    outerSize: Size,
    rect: Rect,
    direction: LayoutDirection,
): Path? {
    if (shape === RectangleShape) return null
    val path = Path()
    when (val outline = shape.createOutline(outerSize, direction, this)) {
        is Outline.Rectangle -> return null
        is Outline.Rounded -> {
            val outer = outline.roundRect
            val left = rect.left
            val top = rect.top
            val right = outerSize.width - rect.right
            val bottom = outerSize.height - rect.bottom
            fun corner(value: androidx.compose.ui.geometry.CornerRadius, x: Float, y: Float) =
                androidx.compose.ui.geometry.CornerRadius(
                    (value.x - x).coerceAtLeast(0f),
                    (value.y - y).coerceAtLeast(0f),
                )
            path.addRoundRect(
                androidx.compose.ui.geometry.RoundRect(
                    rect.left,
                    rect.top,
                    rect.right,
                    rect.bottom,
                    corner(outer.topLeftCornerRadius, left, top),
                    corner(outer.topRightCornerRadius, right, top),
                    corner(outer.bottomRightCornerRadius, right, bottom),
                    corner(outer.bottomLeftCornerRadius, left, bottom),
                ),
            )
        }
        is Outline.Generic -> error("Owned radius must remain a native rounded rectangle")
    }
    return path
}

internal inline fun androidx.compose.ui.graphics.drawscope.DrawScope.withBackgroundRadius(
    path: Path?,
    draw: androidx.compose.ui.graphics.drawscope.DrawScope.() -> Unit,
) {
    if (path == null) draw() else clipPath(path) { draw() }
}
