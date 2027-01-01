package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.Bullet
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import kotlin.math.roundToInt

private data class TWListMarkerShape(private val native: Shape) : Shape {
    override fun createOutline(
        size: Size,
        layoutDirection: LayoutDirection,
        density: Density,
    ): Outline {
        val outline = native.createOutline(size, layoutDirection, density)
        if (layoutDirection == LayoutDirection.Ltr) return outline
        // Compose 1.12's RTL Bullet subtracts width + padding from the leading edge.
        // A generic path avoids the additional negative-width draw and restores the
        // marker to the margin. These factories keep native width == padding.
        val path =
            Path().apply {
                when (outline) {
                    is Outline.Rectangle -> addRect(outline.rect)
                    is Outline.Rounded -> addRoundRect(outline.roundRect)
                    is Outline.Generic -> addPath(outline.path)
                }
                val nativeInset = (size.width * 2).roundToInt()
                translate(Offset(nativeInset * 2 - size.width, 0f))
            }
        return Outline.Generic(path)
    }
}

/** Pass to standard AnnotatedString.Builder.withBulletList; retains native marker metrics. */
public fun TW.listDisc(): Bullet =
    Bullet.Default.copy(shape = TWListMarkerShape(Bullet.Default.shape))

public fun TW.listCircle(): Bullet = TW.listDisc().copy(drawStyle = Stroke(1f))

public fun TW.listSquare(): Bullet = Bullet.Default.copy(shape = TWListMarkerShape(RectangleShape))

/** Hide the marker while retaining the native paragraph's indentation and text. */
public fun TW.listNone(): Bullet = Bullet.Default.copy(alpha = 0f)

/** Insert a marker into the first line of the native annotated paragraph. */
public fun AnnotatedString.listInside(marker: AnnotatedString?): AnnotatedString {
    if (marker == null || marker.isEmpty()) return this
    val bodyStart = marker.length + 2
    return buildAnnotatedString {
        append('\u2068')
        append(marker)
        append('\u2069')
        append(this@listInside)
    }
        .flatMapAnnotations { range ->
            when {
                range.item !is ParagraphStyle -> listOf(range)
                range.end < bodyStart -> emptyList()
                // Extending the first paragraph keeps the marker on its first line.
                range.start == bodyStart && range.end > bodyStart -> listOf(range.copy(start = 0))
                else -> listOf(range)
            }
        }
}
