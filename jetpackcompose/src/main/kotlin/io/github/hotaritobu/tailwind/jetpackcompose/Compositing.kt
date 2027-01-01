package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.graphicsLayer

internal fun Modifier.groupOpacity(alpha: () -> Float): Modifier = graphicsLayer {
    this.alpha = alpha().coerceIn(0f, 1f)
}

/** Blends this native layer with its backdrop, using Compose's blend modes. */
public fun Modifier.blendMode(mode: BlendMode): Modifier =
    elementDeclaration(TWResolvedElementRecord.Blend(mode))

/** Limits descendant blend modes to this group's own backdrop. */
public fun Modifier.isolate(): Modifier = elementDeclaration(TWResolvedElementRecord.Isolate)
