package io.github.hotaritobu.tailwind.jetpackcompose

/** Every percentage padding edge uses the containing block's inline size. */
internal sealed interface TWBoxPaddingLength {
    data class Points(val value: Double) : TWBoxPaddingLength

    data class Fraction(val value: Double) : TWBoxPaddingLength

    fun resolve(inlineReference: Double?, nativeScale: Double = 1.0): Double {
        require(nativeScale.isFinite() && nativeScale > 0.0)
        return when (this) {
            is Points -> {
                require(value.isFinite() && value >= 0.0)
                value * nativeScale
            }
            is Fraction -> {
                require(value.isFinite() && value >= 0.0)
                if (inlineReference == null) 0.0
                else {
                    require(inlineReference.isFinite() && inlineReference >= 0.0)
                    inlineReference * value
                }
            }
        }
    }
}

/** CSS geometry independent of native modifier positions. Margins are excluded. */
internal data class TWBoxAxis(val content: Double, val paddingBox: Double, val borderBox: Double) {
    companion object {
        fun resolve(
            declared: Double?,
            minimum: Double? = null,
            maximum: Double? = null,
            intrinsicContent: Double,
            padding: Double,
            border: Double,
            sizing: TW.BoxSizing = TW.BoxSizing.Border,
            intrinsicKeyword: Boolean = false,
        ): TWBoxAxis {
            require(listOf(intrinsicContent, padding, border).all { it.isFinite() && it >= 0.0 })
            require(listOfNotNull(declared, minimum, maximum).all { it.isFinite() && it >= 0.0 })
            val insets = padding + border
            fun borderLength(length: Double) =
                if (sizing == TW.BoxSizing.Content) length + insets else maxOf(insets, length)
            // Intrinsic keywords describe content; definite min/max still use the selected box.
            val preferred =
                if (intrinsicKeyword || declared == null) intrinsicContent + insets
                else borderLength(declared)
            val low = minimum?.let(::borderLength) ?: insets
            val high = maxOf(low, maximum?.let(::borderLength) ?: Double.POSITIVE_INFINITY)
            val outer = preferred.coerceIn(low, high)
            return TWBoxAxis(maxOf(0.0, outer - insets), maxOf(0.0, outer - border), outer)
        }
    }
}
