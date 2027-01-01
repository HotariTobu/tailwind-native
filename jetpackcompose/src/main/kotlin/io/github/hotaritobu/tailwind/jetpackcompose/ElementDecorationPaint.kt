package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection

/**
 * Draw callbacks deliberately cannot invoke drawContent: the common owner owns that single call.
 */
internal data class TWElementDecorationPaint(
    val before: DrawScope.() -> Unit,
    val foregroundClip: Path?,
    /** Known owned decoration extent; native foreground overflow is not inferred. */
    val paintBounds: Rect,
    val after: DrawScope.() -> Unit = {},
)

private fun Outline.elementPath(): Path =
    Path().also { path ->
        when (this) {
            is Outline.Rectangle -> path.addRect(rect)
            is Outline.Rounded -> path.addRoundRect(roundRect)
            is Outline.Generic -> path.addPath(this.path)
        }
    }

internal fun CacheDrawScope.elementDecorationPaint(
    operations: List<TWElementDecorationOperation>,
    geometry: TWElementGeometry,
    coordinates: LayoutCoordinates?,
    borderSides: Set<Int>? = null,
    viewport: TWViewportBounds? = null,
    windowSize: IntSize? = null,
): TWElementDecorationPaint {
    val state = operations.resolveElementDecorations(layoutDirection)
    val border = geometry.borderBox
    val padding = geometry.paddingBox
    val shape = state.shape()
    val outline = shape.createOutline(border.size, layoutDirection, this)
    fun insetContour(borderContour: Outline, target: Rect): Outline =
        when (borderContour) {
            is Outline.Rectangle -> Outline.Rectangle(Rect(Offset.Zero, target.size))
            is Outline.Rounded -> {
                val r = borderContour.roundRect
                val relative = target.translate(-border.left, -border.top)
                val left = relative.left
                val top = relative.top
                val right = border.width - relative.right
                val bottom = border.height - relative.bottom
                fun corner(value: CornerRadius, x: Float, y: Float) =
                    CornerRadius(
                        (value.x - x).coerceAtLeast(0f),
                        (value.y - y).coerceAtLeast(0f),
                    )
                Outline.Rounded(
                    RoundRect(
                        0f,
                        0f,
                        target.width,
                        target.height,
                        corner(r.topLeftCornerRadius, left, top),
                        corner(r.topRightCornerRadius, right, top),
                        corner(r.bottomRightCornerRadius, right, bottom),
                        corner(r.bottomLeftCornerRadius, left, bottom),
                    ),
                )
            }
            is Outline.Generic -> error("Owned corner geometry must remain native rounded geometry")
        }
    val paddingOutline = insetContour(outline, padding)
    val content = geometry.contentBox
    val contentOutline = insetContour(outline, content)
    val paddingShape =
        object : Shape {
            override fun createOutline(
                size: Size,
                layoutDirection: LayoutDirection,
                density: Density,
            ): Outline = paddingOutline
        }
    val localGeometry =
        TWElementGeometry(
            geometry.contentBox.translate(-border.left, -border.top),
            geometry.paddingBox.translate(-border.left, -border.top),
            Rect(Offset.Zero, border.size),
        )
    val background =
        elementBackgroundPainter(
            state.backgroundLayer,
            state.background,
            shape,
            localGeometry,
            coordinates,
            border.topLeft,
            viewport,
            windowSize,
        )
    val outer = elementBoxShadowPainter(state.outerShadow, shape, border.size, false)
    val inset = elementBoxShadowPainter(state.insetShadow, paddingShape, padding.size, true)
    val stroke = sideBorderPainter(state.border, shape, border.size, borderSides)
    fun uniformContour(radius: TW.Radius): Outline =
        TW.roundedShape(radius, radius, radius, radius)
            .createOutline(border.size, layoutDirection, this)
    val outlinePaint =
        state.outline?.let { elementOutline ->
            elementOutlinePainter(
                elementOutline,
                elementOutline.radius?.let(::uniformContour) ?: outline,
                border.size,
            )
        }
    val ringPaint =
        state.outerRing?.let { ring ->
            elementRingPainter(ring, ring.radius?.let(::uniformContour) ?: outline, border.size)
        }
    val insetRingPaint =
        state.insetRing?.let { ring ->
            val contour =
                ring.radius?.let { insetContour(uniformContour(it), padding) } ?: paddingOutline
            elementRingPainter(ring, contour, padding.size)
        }
    val foregroundClip =
        when {
            state.replacedContent && state.cornerRadii.any { it != TW.Radius.None } ->
                contentOutline.elementPath().apply { translate(content.topLeft) }
            state.overflowHidden ->
                paddingOutline.elementPath().apply { translate(padding.topLeft) }
            else -> null
        }
    val before: DrawScope.() -> Unit = {
        translate(border.left, border.top) {
            withElementPaintSize(border.size) {
                outer.paint(this)
                background()
            }
        }
        translate(padding.left, padding.top) {
            withElementPaintSize(padding.size) { inset.paint(this) }
        }
        translate(border.left, border.top) { withElementPaintSize(border.size) { stroke() } }
    }
    val bounds =
        listOfNotNull(outer.paintBounds, outlinePaint?.bounds, ringPaint?.bounds).fold(border) {
            total,
            local ->
            val translated = local.translate(border.left, border.top)
            Rect(
                minOf(total.left, translated.left),
                minOf(total.top, translated.top),
                maxOf(total.right, translated.right),
                maxOf(total.bottom, translated.bottom),
            )
        }
    return TWElementDecorationPaint(
        before,
        foregroundClip,
        bounds,
        after = {
            if (outlinePaint != null || ringPaint != null)
                translate(border.left, border.top) {
                    outlinePaint?.paint?.invoke(this)
                    ringPaint?.paint?.invoke(this)
                }
            if (insetRingPaint != null)
                translate(padding.left, padding.top) { insetRingPaint.paint(this) }
        },
    )
}

/** Native paint defaults refer to this paint box, never the original content's smaller box. */
private inline fun DrawScope.withElementPaintSize(size: Size, paint: DrawScope.() -> Unit) {
    val original = drawContext.size
    drawContext.size = size
    try {
        paint()
    } finally {
        drawContext.size = original
    }
}
