package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp

public fun Modifier.p(value: Number): Modifier =
    paddingDeclaration(
        start = TW.spacing(value),
        top = TW.spacing(value),
        end = TW.spacing(value),
        bottom = TW.spacing(value),
    )

public fun Modifier.px(value: Number): Modifier =
    paddingDeclaration(start = TW.spacing(value), end = TW.spacing(value))

public fun Modifier.py(value: Number): Modifier =
    paddingDeclaration(top = TW.spacing(value), bottom = TW.spacing(value))

public fun Modifier.pbs(value: Number): Modifier = pt(value)

public fun Modifier.pbe(value: Number): Modifier = pb(value)

public fun Modifier.pt(value: Number): Modifier = paddingDeclaration(top = TW.spacing(value))

public fun Modifier.pb(value: Number): Modifier = paddingDeclaration(bottom = TW.spacing(value))

public fun Modifier.ps(value: Number): Modifier = paddingDeclaration(start = TW.spacing(value))

public fun Modifier.pe(value: Number): Modifier = paddingDeclaration(end = TW.spacing(value))

public fun Modifier.w(value: Number): Modifier = sizing(TWSizing(width = TW.spacing(value)))

public fun Modifier.h(value: Number): Modifier = sizing(TWSizing(height = TW.spacing(value)))

public fun Modifier.size(value: Number): Modifier =
    sizing(TWSizing(width = TW.spacing(value), height = TW.spacing(value)))

/** Fraction of the bounded parent width; intrinsic when the axis is unbounded. */
public fun Modifier.wFraction(fraction: Float): Modifier =
    fractionalSize(fraction, horizontal = true)

/** Fraction of the bounded parent height; intrinsic when the axis is unbounded. */
public fun Modifier.hFraction(fraction: Float): Modifier =
    fractionalSize(fraction, horizontal = false)

public fun Modifier.wFull(): Modifier = wFraction(1f)

public fun Modifier.hFull(): Modifier = hFraction(1f)

public fun Modifier.minW(value: Number): Modifier = sizing(TWSizing(minWidth = TW.spacing(value)))

public fun Modifier.maxW(value: Number): Modifier = sizing(TWSizing(maxWidth = TW.spacing(value)))

public fun Modifier.minH(value: Number): Modifier = sizing(TWSizing(minHeight = TW.spacing(value)))

public fun Modifier.maxH(value: Number): Modifier = sizing(TWSizing(maxHeight = TW.spacing(value)))

public fun Modifier.bg(color: Color): Modifier = backgroundDeclaration(color)

public fun Modifier.rounded(radius: TW.Radius = TW.Radius.Sm): Modifier = roundedDeclaration(radius)

public fun Modifier.rounded(points: Number): Modifier {
    val value = finiteNumber(points)
    require(value >= 0) { "Corner radius must be nonnegative" }
    return rounded(TW.Radius(value))
}

public fun Modifier.border(
    color: Color,
    width: Float = 1f,
    radius: TW.Radius? = null,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier {
    require(width.isFinite() && width >= 0) { "Border width must be finite and nonnegative" }
    return borderDeclaration(color, width, radius, style)
}

public fun Modifier.opacityPercent(value: Number): Modifier {
    val percent = finiteNumber(value)
    return opacityDeclaration((percent.coerceIn(0.0, 100.0) / 100).toFloat())
}

public fun Modifier.overflowHidden(): Modifier = overflowDeclaration()

public fun Modifier.rotate(
    value: Number,
    origin: TransformOrigin = TransformOrigin.Center,
): Modifier {
    val degrees = (finiteNumber(value) % 360).toFloat()
    return graphicsLayer {
        rotationZ = degrees
        transformOrigin = origin
    }
}

public fun Modifier.scale(
    value: Number,
    origin: TransformOrigin = TransformOrigin.Center,
): Modifier {
    val factor = nativeFloat(finiteNumber(value) / 100)
    return graphicsLayer {
        scaleX = factor
        scaleY = factor
        transformOrigin = origin
    }
}

public fun Modifier.scaleX(
    value: Number,
    origin: TransformOrigin = TransformOrigin.Center,
): Modifier {
    val factor = nativeFloat(finiteNumber(value) / 100)
    return graphicsLayer {
        scaleX = factor
        transformOrigin = origin
    }
}

public fun Modifier.scaleY(
    value: Number,
    origin: TransformOrigin = TransformOrigin.Center,
): Modifier {
    val factor = nativeFloat(finiteNumber(value) / 100)
    return graphicsLayer {
        scaleY = factor
        transformOrigin = origin
    }
}

public fun Modifier.translateX(value: Number): Modifier {
    val offset = TW.signedSpacing(value)
    return graphicsLayer { translationX = offset.toPx() }
}

public fun Modifier.translateY(value: Number): Modifier {
    val offset = TW.signedSpacing(value)
    return graphicsLayer { translationY = offset.toPx() }
}

public fun Modifier.aspect(ratio: Float): Modifier {
    require(ratio.isFinite() && ratio > 0) { "Aspect ratio must be finite and positive" }
    return aspectRatio(ratio)
}

public inline fun Modifier.variant(
    condition: Boolean,
    transform: Modifier.() -> Modifier,
): Modifier = if (condition) transform() else this

public fun Modifier.maxW(token: TW.Container): Modifier =
    sizing(TWSizing(maxWidth = token.points.dp))

public fun Modifier.pl(value: Number): Modifier = paddingDeclaration(left = TW.spacing(value))

public fun Modifier.pr(value: Number): Modifier = paddingDeclaration(right = TW.spacing(value))
