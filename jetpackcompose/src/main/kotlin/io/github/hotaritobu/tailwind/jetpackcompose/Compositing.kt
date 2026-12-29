package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import kotlin.math.roundToInt

internal fun Modifier.groupOpacity(alpha: () -> Float): Modifier = drawWithCache {
    val paint = android.graphics.Paint()
    onDrawWithContent {
        paint.alpha = (alpha() * 255).roundToInt().coerceIn(0, 255)
        if (paint.alpha == 255) drawContent()
        else
            drawIntoCanvas { canvas ->
                val checkpoint = canvas.nativeCanvas.saveLayer(null, paint)
                try {
                    drawContent()
                } finally {
                    canvas.nativeCanvas.restoreToCount(checkpoint)
                }
            }
    }
}

/** Blends this native layer with its backdrop, using Compose's blend modes. */
fun Modifier.blendMode(mode: BlendMode): Modifier =
    elementDeclaration(TWResolvedElementRecord.Blend(mode))

/** Limits descendant blend modes to this group's own backdrop. */
fun Modifier.isolate(): Modifier = elementDeclaration(TWResolvedElementRecord.Isolate)
