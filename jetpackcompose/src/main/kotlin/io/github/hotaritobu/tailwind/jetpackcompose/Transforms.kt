package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.TransformOrigin
import kotlin.math.*

public fun Modifier.rotateX(
    degrees: Number,
    perspective: Number? = null,
    origin: TransformOrigin = TransformOrigin.Center,
    backface: TW.Backface = TW.Backface.Visible,
): Modifier = rotate3D(x = degrees, perspective = perspective, origin = origin, backface = backface)

public fun Modifier.rotateY(
    degrees: Number,
    perspective: Number? = null,
    origin: TransformOrigin = TransformOrigin.Center,
    backface: TW.Backface = TW.Backface.Visible,
): Modifier = rotate3D(y = degrees, perspective = perspective, origin = origin, backface = backface)

public fun Modifier.rotateZ(
    degrees: Number,
    origin: TransformOrigin = TransformOrigin.Center,
): Modifier = appendTransform(TWTransformOperation(z = finiteNumber(degrees), origin = origin))

/** Translates this element's retained Z axis in signed spacing units. */
public fun Modifier.translateZ(
    value: Number,
    perspective: Number? = null,
    origin: TransformOrigin = TransformOrigin.Center,
): Modifier =
    appendTransform(
        TWTransformOperation(
            depth = TW.signedSpacing(value).value.toDouble(),
            distance = perspective?.let(::finiteNumber),
            origin = origin,
        ),
    )

public fun Modifier.skewX(
    degrees: Number,
    origin: TransformOrigin = TransformOrigin.Center,
): Modifier = skew(finiteNumber(degrees), horizontal = true, origin)

public fun Modifier.skewY(
    degrees: Number,
    origin: TransformOrigin = TransformOrigin.Center,
): Modifier = skew(finiteNumber(degrees), horizontal = false, origin)

// SVD expresses the shear as native layer transforms. Native inverse transforms
// then apply to pointer input and semantics as well as drawing.
private fun Modifier.skew(degrees: Double, horizontal: Boolean, origin: TransformOrigin): Modifier {
    val t = tan((degrees % 180) * PI / 180)
    if (t == 0.0) return this
    val u = 0.5 * atan2(2 * t, if (horizontal) t * t else -t * t)
    val stretch = sqrt((t * t + 2 + abs(t) * sqrt(t * t + 4)) / 2)
    val v =
        if (horizontal) atan2(t * cos(u) + sin(u), cos(u)) else atan2(sin(u), cos(u) + t * sin(u))
    return rotate(u * 180 / PI, origin)
        .scaleX(stretch * 100, origin)
        .scaleY(100 / stretch, origin)
        .rotate(-v * 180 / PI, origin)
}

/** Composes physical X, Y and Z rotations in CSS transform order, using degrees. */
public fun Modifier.rotate3D(
    x: Number = 0,
    y: Number = 0,
    z: Number = 0,
    perspective: Number? = null,
    origin: TransformOrigin = TransformOrigin.Center,
    backface: TW.Backface = TW.Backface.Visible,
): Modifier {
    return appendTransform(
        TWTransformOperation(
            x = finiteNumber(x),
            y = finiteNumber(y),
            z = finiteNumber(z),
            distance = perspective?.let(::finiteNumber),
            origin = origin,
            backface = backface,
        ),
    )
}
