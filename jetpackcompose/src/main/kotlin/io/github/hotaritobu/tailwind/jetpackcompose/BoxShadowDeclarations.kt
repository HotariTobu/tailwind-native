package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.graphics.Color

/** Parameters retained by the independent native renderer reference factories. */
internal data class TWBoxShadowParameters(
    val layers: List<TW.ShadowLayer>,
    val color: Color,
    val radius: TW.Radius,
)
