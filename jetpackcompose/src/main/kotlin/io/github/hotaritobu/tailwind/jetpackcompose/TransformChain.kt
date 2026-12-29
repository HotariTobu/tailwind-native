package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.layout
import kotlin.math.*

internal data class TWTransformOperation(
    val x: Double = 0.0,
    val y: Double = 0.0,
    val z: Double = 0.0,
    val depth: Double = 0.0,
    val distance: Double? = null,
    val origin: TransformOrigin = TransformOrigin.Center,
    val backface: TW.Backface? = null,
) {
    init {
        require(listOf(x, y, z, depth).all { it.isFinite() }) { "Transform values must be finite" }
        require(distance == null || distance.isFinite() && distance > 0) {
            "Perspective distance must be finite and positive"
        }
        require(origin.pivotFractionX.isFinite() && origin.pivotFractionY.isFinite()) {
            "Transform origin must be finite"
        }
    }

    fun matrix(width: Double, height: Double, density: Double): TWTransformMatrix {
        val ax = (x % 360) * PI / 180
        val ay = (y % 360) * PI / 180
        val az = (z % 360) * PI / 180
        val cx = cos(ax)
        val sx = sin(ax)
        val cy = cos(ay)
        val sy = sin(ay)
        val cz = cos(az)
        val sz = sin(az)
        val rotation =
            TWTransformMatrix(
                doubleArrayOf(
                    cy * cz,
                    -cy * sz,
                    sy,
                    0.0,
                    cx * sz + sx * sy * cz,
                    cx * cz - sx * sy * sz,
                    -sx * cy,
                    0.0,
                    sx * sz - cx * sy * cz,
                    sx * cz + cx * sy * sz,
                    cx * cy,
                    0.0,
                    0.0,
                    0.0,
                    0.0,
                    1.0,
                ),
            )
        val camera =
            TWTransformMatrix.identity().also {
                it.values[14] = distance?.let { d -> -1 / (d * density) } ?: 0.0
            }
        val ox = width * origin.pivotFractionX
        val oy = height * origin.pivotFractionY
        return TWTransformMatrix.translation(ox, oy, 0.0) *
            camera *
            rotation *
            TWTransformMatrix.translation(0.0, 0.0, depth * density) *
            TWTransformMatrix.translation(-ox, -oy, 0.0)
    }
}

internal class TWTransformMatrix(val values: DoubleArray) {
    companion object {
        fun identity() =
            TWTransformMatrix(
                doubleArrayOf(
                    1.0,
                    0.0,
                    0.0,
                    0.0,
                    0.0,
                    1.0,
                    0.0,
                    0.0,
                    0.0,
                    0.0,
                    1.0,
                    0.0,
                    0.0,
                    0.0,
                    0.0,
                    1.0,
                ),
            )

        fun translation(x: Double, y: Double, z: Double) =
            identity().also {
                it.values[3] = x
                it.values[7] = y
                it.values[11] = z
            }
    }

    operator fun times(other: TWTransformMatrix) =
        TWTransformMatrix(
            DoubleArray(16) { index ->
                (0..3).sumOf { values[index / 4 * 4 + it] * other.values[it * 4 + index % 4] }
            },
        )
}

internal fun Modifier.appendTransform(operation: TWTransformOperation): Modifier =
    if (this is TWTransformChain) TWTransformChain(base, operations + operation)
    else TWTransformChain(this, listOf(operation))

// The wrapper preserves adjacent authored operations, while exposing only ordinary
// native graphics layers to Compose. An intervening native modifier is a boundary.
private class TWTransformChain(val base: Modifier, val operations: List<TWTransformOperation>) :
    Modifier {
    private fun factors(width: Float, height: Float, density: Float) =
        transformFactors(operations, width.toDouble(), height.toDouble(), density.toDouble())

    private val native =
        base
            .layout { measurable, constraints ->
                val child = measurable.measure(constraints)
                val visible =
                    !factors(child.width.toFloat(), child.height.toFloat(), density).hidden
                layout(child.width, child.height) { if (visible) child.place(0, 0) }
            }
            .graphicsLayer {
                val f = factors(size.width, size.height, density)
                transformOrigin = TransformOrigin(0f, 0f)
                rotationZ = f.outer.toFloat()
                translationX = f.tx.toFloat()
                translationY = f.ty.toFloat()
            }
            .graphicsLayer {
                val f = factors(size.width, size.height, density)
                transformOrigin = TransformOrigin(0f, 0f)
                scaleX = f.sx.toFloat()
                scaleY = f.sy.toFloat()
            }
            .graphicsLayer {
                transformOrigin = TransformOrigin(0f, 0f)
                rotationZ = factors(size.width, size.height, density).inner.toFloat()
            }
            .graphicsLayer {
                val f = factors(size.width, size.height, density)
                transformOrigin = TransformOrigin(0f, 0f)
                rotationX = f.tilt.toFloat()
                // Android Camera's native distance is expressed in units of72 pixels.
                cameraDistance = (f.camera / 72).toFloat()
            }
            .graphicsLayer {
                transformOrigin = TransformOrigin(0f, 0f)
                rotationZ = factors(size.width, size.height, density).axis.toFloat()
            }
            .graphicsLayer {
                val f = factors(size.width, size.height, density)
                transformOrigin = TransformOrigin(0f, 0f)
                translationX = -f.anchorX.toFloat()
                translationY = -f.anchorY.toFloat()
            }

    override fun <R> foldIn(initial: R, operation: (R, Modifier.Element) -> R): R =
        native.foldIn(initial, operation)

    override fun <R> foldOut(initial: R, operation: (Modifier.Element, R) -> R): R =
        native.foldOut(initial, operation)

    override fun any(predicate: (Modifier.Element) -> Boolean): Boolean = native.any(predicate)

    override fun all(predicate: (Modifier.Element) -> Boolean): Boolean = native.all(predicate)
}

internal data class TWTransformFactors(
    val anchorX: Double = 0.0,
    val anchorY: Double = 0.0,
    val outer: Double = 0.0,
    val inner: Double = 0.0,
    val sx: Double = 1.0,
    val sy: Double = 1.0,
    val tx: Double = 0.0,
    val ty: Double = 0.0,
    val tilt: Double = 0.0,
    val axis: Double = 0.0,
    val camera: Double = 72.0,
    val hidden: Boolean = false,
)

internal fun transformFactors(
    operations: List<TWTransformOperation>,
    width: Double,
    height: Double,
    density: Double,
): TWTransformFactors {
    val matrix =
        operations.fold(TWTransformMatrix.identity()) { value, operation ->
            operation.matrix(width, height, density) * value
        }
    val m = matrix.values
    var anchor =
        listOf(0.0 to 0.0, width to 0.0, 0.0 to height, width to height, width / 2 to height / 2)
            .maxBy { (x, y) -> m[12] * x + m[13] * y + m[15] }
    var w = m[12] * anchor.first + m[13] * anchor.second + m[15]
    val wholePlaneBehind = m[12] == 0.0 && m[13] == 0.0 && m[15] <= 0.0
    // Layout corners do not bound native drawing overflow. When the layout
    // box is behind a tilted camera plane, factor around a positive-W point
    // on the infinite source plane instead of hiding the original source.
    if (w <= 0.0 && !wholePlaneBehind) {
        val gradient = hypot(m[12], m[13])
        val distance = (1.0 - w) / gradient
        anchor =
            (anchor.first + distance * (m[12] / gradient)) to
                (anchor.second + distance * (m[13] / gradient))
        w = m[12] * anchor.first + m[13] * anchor.second + m[15]
    }
    val face =
        m[0] * (m[5] * m[15] - m[7] * m[13]) - m[1] * (m[4] * m[15] - m[7] * m[12]) +
            m[3] * (m[4] * m[13] - m[5] * m[12])
    val hidden =
        wholePlaneBehind ||
            operations.lastOrNull { it.backface != null }?.backface == TW.Backface.Hidden &&
                face < 0
    if (hidden) return TWTransformFactors(hidden = true)
    val tx = (m[0] * anchor.first + m[1] * anchor.second + m[3]) / w
    val ty = (m[4] * anchor.first + m[5] * anchor.second + m[7]) / w
    val p = m[12] / w
    val q = m[13] / w
    val radius = hypot(p, q)
    val tilt = if (radius == 0.0) 0.0 else PI / 6
    val axis = if (radius == 0.0) 0.0 else atan2(-p, -q)
    // Native N has the desired denominator [p,q,1]. Remaining H*N^-1 is affine.
    val a = cos(axis)
    val b = -sin(axis)
    val c = cos(tilt) * sin(axis)
    val d = cos(tilt) * cos(axis)
    val determinant = a * d - b * c
    val h00 = m[0] / w - tx * p
    val h01 = m[1] / w - tx * q
    val h10 = m[4] / w - ty * p
    val h11 = m[5] / w - ty * q
    val f00 = (h00 * d - h01 * c) / determinant
    val f01 = (-h00 * b + h01 * a) / determinant
    val f10 = (h10 * d - h11 * c) / determinant
    val f11 = (-h10 * b + h11 * a) / determinant
    val outer =
        0.5 * atan2(2 * (f00 * f10 + f01 * f11), f00 * f00 + f01 * f01 - f10 * f10 - f11 * f11)
    val firstX = cos(outer) * f00 + sin(outer) * f10
    val firstY = cos(outer) * f01 + sin(outer) * f11
    val sx = hypot(firstX, firstY)
    val sy = if (sx == 0.0) 0.0 else (f00 * f11 - f01 * f10) / sx
    val inner = if (sx == 0.0) 0.0 else -atan2(firstY, firstX)
    return TWTransformFactors(
        anchor.first,
        anchor.second,
        outer * 180 / PI,
        inner * 180 / PI,
        sx,
        sy,
        tx,
        ty,
        tilt * 180 / PI,
        axis * 180 / PI,
        if (radius == 0.0) 72.0 else sin(tilt) / radius,
    )
}
