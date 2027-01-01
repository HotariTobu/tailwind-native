package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** A fraction of the native Compose window, independent of the parent constraints. */
@Composable
public fun Modifier.wViewport(fraction: Float = 1f): Modifier {
    require(fraction.isFinite() && fraction >= 0) {
        "Viewport fraction must be finite and nonnegative"
    }
    val context = remember { TWFractionContext() }
    val width = LocalWindowInfo.current.containerSize.width
    return sizing(TWSizing(widthFraction = TWFraction(fraction, context, width)))
}

/** A fraction of the native Compose window, independent of the parent constraints. */
@Composable
public fun Modifier.hViewport(fraction: Float = 1f): Modifier {
    require(fraction.isFinite() && fraction >= 0) {
        "Viewport fraction must be finite and nonnegative"
    }
    val context = remember { TWFractionContext() }
    val height = LocalWindowInfo.current.containerSize.height
    return sizing(TWSizing(heightFraction = TWFraction(fraction, context, height)))
}

@Composable public fun Modifier.wScreen(): Modifier = wViewport()

@Composable public fun Modifier.hScreen(): Modifier = hViewport()

@Composable
private fun viewportBound(fraction: Float, horizontal: Boolean): Dp {
    require(fraction.isFinite() && fraction >= 0) {
        "Viewport fraction must be finite and nonnegative"
    }
    val size = LocalWindowInfo.current.containerSize
    val pixels = if (horizontal) size.width else size.height
    return nativeFloat(pixels.toDouble() * fraction / LocalDensity.current.density).dp
}

@Composable
public fun Modifier.minWViewport(fraction: Float = 1f): Modifier =
    sizing(TWSizing(minWidth = viewportBound(fraction, true)))

@Composable
public fun Modifier.maxWViewport(fraction: Float = 1f): Modifier =
    sizing(TWSizing(maxWidth = viewportBound(fraction, true)))

@Composable
public fun Modifier.minHViewport(fraction: Float = 1f): Modifier =
    sizing(TWSizing(minHeight = viewportBound(fraction, false)))

@Composable
public fun Modifier.maxHViewport(fraction: Float = 1f): Modifier =
    sizing(TWSizing(maxHeight = viewportBound(fraction, false)))

@Composable public fun Modifier.minWScreen(): Modifier = minWViewport()

@Composable public fun Modifier.maxWScreen(): Modifier = maxWViewport()

@Composable public fun Modifier.minHScreen(): Modifier = minHViewport()

@Composable public fun Modifier.maxHScreen(): Modifier = maxHViewport()
