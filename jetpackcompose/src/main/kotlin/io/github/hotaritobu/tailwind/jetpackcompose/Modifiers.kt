package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp

fun Modifier.p(value: Number) =
    paddingDeclaration(
        start = TW.spacing(value),
        top = TW.spacing(value),
        end = TW.spacing(value),
        bottom = TW.spacing(value),
    )

fun Modifier.px(value: Number) =
    paddingDeclaration(start = TW.spacing(value), end = TW.spacing(value))

fun Modifier.py(value: Number) =
    paddingDeclaration(top = TW.spacing(value), bottom = TW.spacing(value))

fun Modifier.pbs(value: Number) = pt(value)

fun Modifier.pbe(value: Number) = pb(value)

fun Modifier.pt(value: Number) = paddingDeclaration(top = TW.spacing(value))

fun Modifier.pb(value: Number) = paddingDeclaration(bottom = TW.spacing(value))

fun Modifier.ps(value: Number) = paddingDeclaration(start = TW.spacing(value))

fun Modifier.pe(value: Number) = paddingDeclaration(end = TW.spacing(value))

fun Modifier.w(value: Number) = sizing(TWSizing(width = TW.spacing(value)))

fun Modifier.h(value: Number) = sizing(TWSizing(height = TW.spacing(value)))

fun Modifier.size(value: Number) =
    sizing(TWSizing(width = TW.spacing(value), height = TW.spacing(value)))

/** Fraction of the bounded parent width; intrinsic when the axis is unbounded. */
fun Modifier.wFraction(fraction: Float): Modifier = fractionalSize(fraction, horizontal = true)

/** Fraction of the bounded parent height; intrinsic when the axis is unbounded. */
fun Modifier.hFraction(fraction: Float): Modifier = fractionalSize(fraction, horizontal = false)

fun Modifier.wFull() = wFraction(1f)

fun Modifier.hFull() = hFraction(1f)

fun Modifier.minW(value: Number) = sizing(TWSizing(minWidth = TW.spacing(value)))

fun Modifier.maxW(value: Number) = sizing(TWSizing(maxWidth = TW.spacing(value)))

fun Modifier.minH(value: Number) = sizing(TWSizing(minHeight = TW.spacing(value)))

fun Modifier.maxH(value: Number) = sizing(TWSizing(maxHeight = TW.spacing(value)))

fun Modifier.bg(color: Color) = backgroundDeclaration(color)

fun Modifier.rounded(radius: TW.Radius = TW.Radius.Sm) = roundedDeclaration(radius)

fun Modifier.rounded(points: Number): Modifier {
    val value = finiteNumber(points)
    require(value >= 0) { "Corner radius must be nonnegative" }
    return rounded(TW.Radius(value))
}

fun Modifier.border(
    color: Color,
    width: Float = 1f,
    radius: TW.Radius? = null,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier {
    require(width.isFinite() && width >= 0) { "Border width must be finite and nonnegative" }
    return borderDeclaration(color, width, radius, style)
}

fun Modifier.opacityPercent(value: Number): Modifier {
    val percent = finiteNumber(value)
    return opacityDeclaration((percent.coerceIn(0.0, 100.0) / 100).toFloat())
}

fun Modifier.overflowHidden() = overflowDeclaration()

fun Modifier.rotate(value: Number, origin: TransformOrigin = TransformOrigin.Center): Modifier {
    val degrees = (finiteNumber(value) % 360).toFloat()
    return graphicsLayer {
        rotationZ = degrees
        transformOrigin = origin
    }
}

fun Modifier.scale(value: Number, origin: TransformOrigin = TransformOrigin.Center): Modifier {
    val factor = nativeFloat(finiteNumber(value) / 100)
    return graphicsLayer {
        scaleX = factor
        scaleY = factor
        transformOrigin = origin
    }
}

fun Modifier.scaleX(value: Number, origin: TransformOrigin = TransformOrigin.Center): Modifier {
    val factor = nativeFloat(finiteNumber(value) / 100)
    return graphicsLayer {
        scaleX = factor
        transformOrigin = origin
    }
}

fun Modifier.scaleY(value: Number, origin: TransformOrigin = TransformOrigin.Center): Modifier {
    val factor = nativeFloat(finiteNumber(value) / 100)
    return graphicsLayer {
        scaleY = factor
        transformOrigin = origin
    }
}

fun Modifier.translateX(value: Number): Modifier {
    val offset = TW.signedSpacing(value)
    return graphicsLayer { translationX = offset.toPx() }
}

fun Modifier.translateY(value: Number): Modifier {
    val offset = TW.signedSpacing(value)
    return graphicsLayer { translationY = offset.toPx() }
}

fun Modifier.aspect(ratio: Float): Modifier {
    require(ratio.isFinite() && ratio > 0) { "Aspect ratio must be finite and positive" }
    return aspectRatio(ratio)
}

inline fun Modifier.variant(condition: Boolean, transform: Modifier.() -> Modifier): Modifier =
    if (condition) transform() else this

fun Modifier.maxW(token: TW.Container) = sizing(TWSizing(maxWidth = token.points.dp))

fun Modifier.pl(value: Number) = paddingDeclaration(left = TW.spacing(value))

fun Modifier.pr(value: Number) = paddingDeclaration(right = TW.spacing(value))
