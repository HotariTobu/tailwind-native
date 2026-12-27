package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier

internal fun Modifier.opacityDeclaration(alpha: Float): Modifier =
    elementDeclaration(TWResolvedElementRecord.Opacity(alpha))
