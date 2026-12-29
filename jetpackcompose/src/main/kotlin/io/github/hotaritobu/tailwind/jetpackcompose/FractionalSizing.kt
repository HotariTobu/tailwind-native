package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier

internal fun Modifier.fractionalSize(fraction: Float, horizontal: Boolean): Modifier {
    require(fraction.isFinite() && fraction >= 0f) { "Fraction must be finite and nonnegative" }
    val value = TWFraction(fraction, TWFractionContext())
    return sizing(
        if (horizontal) TWSizing(widthFraction = value) else TWSizing(heightFraction = value),
    )
}
