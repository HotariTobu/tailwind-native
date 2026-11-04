package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import kotlin.math.roundToInt

internal fun Modifier.groupOpacity(alpha: () -> Float): Modifier = drawWithCache {
    val paint = android.graphics.Paint()
    onDrawWithContent {
        paint.alpha = (alpha() * 255).roundToInt().coerceIn(0, 255)
        if (paint.alpha == 255) drawContent()
        else drawIntoCanvas { canvas ->
            val checkpoint = canvas.nativeCanvas.saveLayer(null, paint)
            try { drawContent() } finally { canvas.nativeCanvas.restoreToCount(checkpoint) }
        }
    }
}

/** Blends this native layer with its backdrop, using Compose's blend modes. */
fun Modifier.blendMode(mode: BlendMode): Modifier = compositeLayer(mode)

/** Limits descendant blend modes to this group's own backdrop. */
fun Modifier.isolate(): Modifier = compositeLayer(BlendMode.SrcOver)

private fun Modifier.compositeLayer(mode: BlendMode): Modifier = drawWithCache {
    val paint = Paint().apply { blendMode = mode }.asFrameworkPaint()
    onDrawWithContent {
        drawIntoCanvas { canvas ->
            // A null bound uses the existing canvas clip. A layer bounded by the
            // element's size would incorrectly clip overflowing descendants.
            val checkpoint = canvas.nativeCanvas.saveLayer(null, paint)
            try { drawContent() } finally { canvas.nativeCanvas.restoreToCount(checkpoint) }
        }
    }
}
