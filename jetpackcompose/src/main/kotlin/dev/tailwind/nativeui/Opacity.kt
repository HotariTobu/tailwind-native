package dev.tailwind.nativeui

import androidx.compose.ui.Modifier

internal fun Modifier.opacityDeclaration(alpha: Float): Modifier =
    elementDeclaration(TWResolvedElementRecord.Opacity(alpha))
