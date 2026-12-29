package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.modifier.modifierLocalConsumer
import androidx.compose.ui.modifier.modifierLocalOf
import androidx.compose.ui.modifier.modifierLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import kotlin.math.roundToInt

private class PositionRegion {
    var coordinates by mutableStateOf<LayoutCoordinates?>(null)
}

private val LocalScrollViewport = modifierLocalOf<PositionRegion?> { null }
private val LocalPositionContainer = modifierLocalOf<PositionRegion?> { null }

/** Apply before the native scrolling modifier to mark its viewport bounds. */
fun Modifier.scrollViewport(): Modifier = composed {
    val region = remember { PositionRegion() }
    onGloballyPositioned { region.coordinates = it }
        .modifierLocalProvider(LocalScrollViewport) { region }
}

/** Marks the parent bounds that constrain sticky descendants. */
fun Modifier.positionContainer(): Modifier = composed {
    val region = remember { PositionRegion() }
    onGloballyPositioned { region.coordinates = it }
        .modifierLocalProvider(LocalPositionContainer) { region }
}

/** Insets use signed spacing units; an unspecified axis keeps its normal position. */
fun Modifier.sticky(
    top: Number? = null,
    right: Number? = null,
    bottom: Number? = null,
    left: Number? = null,
    start: Number? = null,
    end: Number? = null,
    enabled: Boolean = true,
): Modifier {
    val position =
        if (enabled)
            TWAbsolutePosition(
                top?.let(TW::signedSpacing),
                right?.let(TW::signedSpacing),
                bottom?.let(TW::signedSpacing),
                left?.let(TW::signedSpacing),
                start?.let(TW::signedSpacing),
                end?.let(TW::signedSpacing),
            )
        else null
    return composed {
        val density = LocalDensity.current
        val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
        var viewport by remember { mutableStateOf<PositionRegion?>(null) }
        var container by remember { mutableStateOf<PositionRegion?>(null) }
        var offset by remember { mutableStateOf(IntOffset.Zero) }
        modifierLocalConsumer {
            viewport = LocalScrollViewport.current
            container = LocalPositionContainer.current
        }
            .onGloballyPositioned { own ->
                val port = viewport?.coordinates?.takeIf { it.isAttached }
                val parent = container?.coordinates?.takeIf { it.isAttached }
                offset =
                    if (position == null || port == null) IntOffset.Zero
                    else
                        with(density) {
                            val viewStart = own.localPositionOf(port, Offset.Zero)
                            val parentStart = parent?.let { own.localPositionOf(it, Offset.Zero) }
                            val edges = position.horizontal(rtl)
                            IntOffset(
                                stickyAxis(
                                        own.size.width.toFloat(),
                                        viewStart.x,
                                        viewStart.x + port.size.width,
                                        parentStart?.x,
                                        parentStart?.x?.plus(parent.size.width),
                                        edges.first?.toPx(),
                                        edges.second?.toPx(),
                                        rtl,
                                    )
                                    .roundToInt(),
                                stickyAxis(
                                        own.size.height.toFloat(),
                                        viewStart.y,
                                        viewStart.y + port.size.height,
                                        parentStart?.y,
                                        parentStart?.y?.plus(parent.size.height),
                                        position.top?.toPx(),
                                        position.bottom?.toPx(),
                                    )
                                    .roundToInt(),
                            )
                        }
            }
            .layout { measurable, constraints ->
                val child = measurable.measure(constraints)
                layout(child.width, child.height) {
                    child.place(
                        if (position == null) 0 else offset.x,
                        if (position == null) 0 else offset.y,
                    )
                }
            }
    }
}

internal fun stickyAxis(
    size: Float,
    viewportStart: Float,
    viewportEnd: Float,
    containerStart: Float?,
    containerEnd: Float?,
    before: Float?,
    after: Float?,
    reversed: Boolean = false,
): Float {
    if (before == null && after == null) return 0f
    var low = viewportStart + (before ?: 0f)
    var high = viewportEnd - (after ?: 0f) - size
    if (high < low) {
        if (reversed) low = high else high = low
    }
    var offset = 0f
    if (before != null) offset = maxOf(offset, low)
    if (after != null) offset = minOf(offset, high)
    if (offset > 0 && containerEnd != null) offset = minOf(offset, maxOf(0f, containerEnd - size))
    if (offset < 0 && containerStart != null) offset = maxOf(offset, minOf(0f, containerStart))
    return offset
}
