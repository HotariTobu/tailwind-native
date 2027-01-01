package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.Image as ComposeImage
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.DefaultAlpha
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity

/** Physical fractions plus drawing-point offsets, resolved with the current native density. */
@Composable
public fun TW.objectPosition(
    x: Float = .5f,
    y: Float = .5f,
    offsetX: Number = 0,
    offsetY: Number = 0,
): TW.ObjectPosition {
    val density = LocalDensity.current.density
    return TW.ObjectPosition(x, y)
        .offsetPixels(
            nativeFloat(finiteNumber(offsetX) * density),
            nativeFloat(finiteNumber(offsetY) * density),
        )
}

/**
 * Replaced image element that clips its content to any Tailwind rounded corners (including
 * border-inset and RTL logical corners) without requiring `overflowHidden()`.
 */
@Composable
public fun TW.Image(
    painter: Painter,
    contentDescription: String?,
    modifier: Modifier = Modifier,
    alignment: Alignment = Alignment.Center,
    contentScale: ContentScale = ContentScale.Fit,
    alpha: Float = DefaultAlpha,
    colorFilter: ColorFilter? = null,
) {
    ComposeImage(
        painter = painter,
        contentDescription = contentDescription,
        modifier = modifier.replacedContentDeclaration(),
        alignment = alignment,
        contentScale = contentScale,
        alpha = alpha,
        colorFilter = colorFilter,
    )
}

/**
 * Replaced bitmap image element that clips its content to any Tailwind rounded corners (including
 * border-inset and RTL logical corners) without requiring `overflowHidden()`.
 */
@Composable
public fun TW.Image(
    bitmap: ImageBitmap,
    contentDescription: String?,
    modifier: Modifier = Modifier,
    alignment: Alignment = Alignment.Center,
    contentScale: ContentScale = ContentScale.Fit,
    alpha: Float = DefaultAlpha,
    colorFilter: ColorFilter? = null,
    filterQuality: FilterQuality = DrawScope.DefaultFilterQuality,
) {
    ComposeImage(
        bitmap = bitmap,
        contentDescription = contentDescription,
        modifier = modifier.replacedContentDeclaration(),
        alignment = alignment,
        contentScale = contentScale,
        alpha = alpha,
        colorFilter = colorFilter,
        filterQuality = filterQuality,
    )
}

/**
 * Replaced vector image element that clips its content to any Tailwind rounded corners (including
 * border-inset and RTL logical corners) without requiring `overflowHidden()`.
 */
@Composable
public fun TW.Image(
    imageVector: ImageVector,
    contentDescription: String?,
    modifier: Modifier = Modifier,
    alignment: Alignment = Alignment.Center,
    contentScale: ContentScale = ContentScale.Fit,
    alpha: Float = DefaultAlpha,
    colorFilter: ColorFilter? = null,
) {
    ComposeImage(
        imageVector = imageVector,
        contentDescription = contentDescription,
        modifier = modifier.replacedContentDeclaration(),
        alignment = alignment,
        contentScale = contentScale,
        alpha = alpha,
        colorFilter = colorFilter,
    )
}
