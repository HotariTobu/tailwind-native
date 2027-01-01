package io.github.hotaritobu.tailwind.jetpackcompose

import android.view.ViewConfiguration
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.LayoutDirection
import kotlin.math.roundToInt

/**
 * Paint an overlay scrollbar using the same state passed to the original scrollable. Apply on the
 * viewport side of verticalScroll or horizontalScroll, or to a lazy viewport's modifier. The
 * overlay reserves no gutter and receives no input. Lazy states can estimate content size and
 * offset.
 */
@Composable
public fun Modifier.scrollbar(
    state: ScrollableState,
    orientation: Orientation,
    width: TW.ScrollbarWidth = TW.ScrollbarWidth.Auto,
    thumb: Color? = null,
    track: Color? = null,
): Modifier {
    if (width == TW.ScrollbarWidth.None) return this
    val defaultWidth = ViewConfiguration.get(LocalContext.current).scaledScrollBarSize.toFloat()
    val thickness = if (width == TW.ScrollbarWidth.Thin) defaultWidth / 2f else defaultWidth
    val thumbColor =
        thumb
            ?: if (track != null) Color.Transparent
            else {
                (if (isSystemInDarkTheme()) Color.White else Color.Black).copy(alpha = 0.54f)
            }
    val trackColor = track ?: Color.Transparent
    return drawWithContent {
        drawContent()
        val indicator = state.scrollIndicatorState ?: return@drawWithContent
        val viewport = indicator.viewportSize
        val content = indicator.contentSize
        val offset = indicator.scrollOffset
        if (
            viewport <= 0 ||
                content <= viewport ||
                content == Int.MAX_VALUE ||
                offset == Int.MAX_VALUE
        ) {
            return@drawWithContent
        }
        val vertical = orientation == Orientation.Vertical
        val rtl = layoutDirection == LayoutDirection.Rtl
        val length = if (vertical) size.height else size.width
        val cross = if (vertical) size.width else size.height
        val bar = minOf(thickness, cross)
        if (length <= 0f || bar <= 0f) return@drawWithContent

        val proportionalLength = (length.toDouble() * viewport / content).roundToInt().toFloat()
        val thumbLength = proportionalLength.coerceIn(minOf(bar * 2f, length), length)
        val travel = length - thumbLength
        val range = content - viewport
        val start = (travel.toDouble() * offset.coerceIn(0, range) / range).roundToInt().toFloat()
        val thumbStart = if (!vertical && rtl) travel - start else start
        val edge = if (vertical && rtl) 0f else cross - bar
        val trackOrigin = if (vertical) Offset(edge, 0f) else Offset(0f, edge)
        val trackSize = if (vertical) Size(bar, length) else Size(length, bar)
        val thumbOrigin = if (vertical) Offset(edge, thumbStart) else Offset(thumbStart, edge)
        val thumbSize = if (vertical) Size(bar, thumbLength) else Size(thumbLength, bar)
        if (trackColor.alpha > 0f) drawRect(trackColor, trackOrigin, trackSize)
        if (thumbColor.alpha > 0f) {
            drawRoundRect(
                thumbColor,
                thumbOrigin,
                thumbSize,
                CornerRadius(minOf(bar, thumbLength) / 2f),
            )
        }
    }
}
