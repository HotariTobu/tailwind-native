package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.layout
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import kotlin.math.*

fun Modifier.rotateX(degrees: Number, perspective: Number? = null,
                     origin: TransformOrigin = TransformOrigin.Center, backface: TW.Backface = TW.Backface.Visible): Modifier =
    tilt(degrees, perspective, horizontal = true, origin, backface)

fun Modifier.rotateY(degrees: Number, perspective: Number? = null,
                     origin: TransformOrigin = TransformOrigin.Center, backface: TW.Backface = TW.Backface.Visible): Modifier =
    tilt(degrees, perspective, horizontal = false, origin, backface)

fun Modifier.rotateZ(degrees: Number, origin: TransformOrigin = TransformOrigin.Center) = rotate(degrees, origin)

private fun Modifier.tilt(degrees: Number, perspective: Number?, horizontal: Boolean,
                          origin: TransformOrigin, backface: TW.Backface): Modifier {
    val angle = finiteNumber(degrees) % 360
    require(origin.pivotFractionX.isFinite() && origin.pivotFractionY.isFinite()) { "Transform origin must be finite" }
    val hidden = backface == TW.Backface.Hidden && cos(angle * PI / 180) < 0
    val plane = layout { measurable, constraints ->
        val child = measurable.measure(constraints)
        layout(child.width, child.height) { if (!hidden) child.place(0, 0) }
    }
    if (perspective == null) {
        val scale = cos(angle * PI / 180) * 100
        return if (horizontal) plane.scaleY(scale, origin) else plane.scaleX(scale, origin)
    }
    val distance = finiteNumber(perspective)
    require(distance > 0) { "Perspective distance must be positive" }
    return plane.graphicsLayer {
        transformOrigin = origin
        // Android's native camera projects 72 screen pixels per camera-distance unit.
        cameraDistance = nativeFloat(distance * density / 72)
        require(cameraDistance > 0) { "Perspective distance is below the native numeric range" }
        if (horizontal) rotationX = angle.toFloat() else rotationY = angle.toFloat()
    }
}

fun Modifier.skewX(degrees: Number, origin: TransformOrigin = TransformOrigin.Center): Modifier =
    skew(finiteNumber(degrees), horizontal = true, origin)

fun Modifier.skewY(degrees: Number, origin: TransformOrigin = TransformOrigin.Center): Modifier =
    skew(finiteNumber(degrees), horizontal = false, origin)

// SVD expresses the shear as native layer transforms. Native inverse transforms
// then apply to pointer input and semantics as well as drawing.
private fun Modifier.skew(degrees: Double, horizontal: Boolean, origin: TransformOrigin): Modifier {
    val t = tan((degrees % 180) * PI / 180)
    if (t == 0.0) return this
    val u = 0.5 * atan2(2 * t, if (horizontal) t * t else -t * t)
    val stretch = sqrt((t * t + 2 + abs(t) * sqrt(t * t + 4)) / 2)
    val v = if (horizontal) atan2(t * cos(u) + sin(u), cos(u))
            else atan2(sin(u), cos(u) + t * sin(u))
    return rotate(u * 180 / PI, origin)
        .scaleX(stretch * 100, origin)
        .scaleY(100 / stretch, origin)
        .rotate(-v * 180 / PI, origin)
}

/** Composes physical X, Y and Z rotations in CSS transform order, using degrees. */
fun Modifier.rotate3D(x: Number = 0, y: Number = 0, z: Number = 0, perspective: Number? = null,
                      origin: TransformOrigin = TransformOrigin.Center, backface: TW.Backface = TW.Backface.Visible): Modifier {
    val rotation = rotation3DZXZ(finiteNumber(x), finiteNumber(y), finiteNumber(z))
    // The inner Z rotation stays in the original plane; the outer one rotates
    // its projected image. This preserves the full 3D plane in native layers.
    return rotate(rotation.first, origin)
        .rotateX(rotation.second, perspective, origin, backface)
        .rotate(rotation.third, origin)
}

internal fun rotation3DZXZ(x: Double, y: Double, z: Double): Triple<Double, Double, Double> {
    val ax = (x % 360) * PI / 180; val ay = (y % 360) * PI / 180; val az = (z % 360) * PI / 180
    val cx = cos(ax); val sx = sin(ax); val cy = cos(ay); val sy = sin(ay); val cz = cos(az); val sz = sin(az)
    val normal = (cx * cy).coerceIn(-1.0, 1.0)
    val tilt = acos(normal)
    if (abs(sin(tilt)) < 1e-12) {
        return Triple(atan2(cx * sz + sx * sy * cz, cy * cz) * 180 / PI, tilt * 180 / PI, 0.0)
    }
    val outer = atan2(sy, sx * cy)
    val inner = atan2(sx * sz - cx * sy * cz, sx * cz + cx * sy * sz)
    return Triple(outer * 180 / PI, tilt * 180 / PI, inner * 180 / PI)
}

