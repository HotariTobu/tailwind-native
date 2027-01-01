package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.ScrollScope
import androidx.compose.foundation.gestures.ScrollableDefaults
import androidx.compose.foundation.gestures.snapping.SnapLayoutInfoProvider
import androidx.compose.foundation.gestures.snapping.SnapPosition
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp

/** Signed snap-area outsets; these do not change the lazy item's layout bounds. */
public fun TW.scrollMargin(
    value: Number = 0,
    x: Number = value,
    y: Number = value,
    top: Number = y,
    end: Number = x,
    bottom: Number = y,
    start: Number = x,
): PaddingValues =
    TWScrollMarginValues(
        start = signedSpacing(start),
        top = signedSpacing(top),
        end = signedSpacing(end),
        bottom = signedSpacing(bottom),
    )

// PaddingValues' stock implementation rejects negative lengths, while scroll margins are signed.
private data class TWScrollMarginValues(val start: Dp, val top: Dp, val end: Dp, val bottom: Dp) :
    PaddingValues {
    override fun calculateLeftPadding(layoutDirection: LayoutDirection): Dp =
        if (layoutDirection == LayoutDirection.Ltr) start else end

    override fun calculateTopPadding(): Dp = top

    override fun calculateRightPadding(layoutDirection: LayoutDirection): Dp =
        if (layoutDirection == LayoutDirection.Ltr) end else start

    override fun calculateBottomPadding(): Dp = bottom
}

public fun TW.scrollPadding(
    value: Number = 0,
    x: Number = value,
    y: Number = value,
    top: Number = y,
    end: Number = x,
    bottom: Number = y,
    start: Number = x,
): PaddingValues =
    PaddingValues(
        start = spacing(start),
        top = spacing(top),
        end = spacing(end),
        bottom = spacing(bottom),
    )

private fun TW.SnapAlign.position(reverse: Boolean): SnapPosition =
    when (this) {
        TW.SnapAlign.Start -> if (reverse) SnapPosition.End else SnapPosition.Start
        TW.SnapAlign.Center -> SnapPosition.Center
        TW.SnapAlign.End -> if (reverse) SnapPosition.Start else SnapPosition.End
    }

/** Pass to the standard LazyColumn/LazyRow flingBehavior parameter. */
@Composable
public fun TW.snap(
    state: LazyListState,
    alignment: TW.SnapAlign = TW.SnapAlign.Start,
    enabled: Boolean = true,
    padding: PaddingValues = PaddingValues(0.dp),
    strictness: TW.SnapStrictness = TW.SnapStrictness.Mandatory,
): FlingBehavior {
    val layout =
        androidx.compose.runtime
            .remember(state) {
                androidx.compose.runtime.derivedStateOf {
                    state.layoutInfo.reverseLayout to state.layoutInfo.orientation
                }
            }
            .value
    val itemOffset =
        androidx.compose.runtime.remember(state) {
            { index: Int ->
                state.layoutInfo.visibleItemsInfo.firstOrNull { it.index == index }?.offset
            }
        }
    val bounds: () -> Pair<Int?, Int?> =
        androidx.compose.runtime.remember(state) {
            {
                val info = state.layoutInfo
                val minimum =
                    if (state.firstVisibleItemIndex == 0) -state.firstVisibleItemScrollOffset
                    else null
                val maximum =
                    info.visibleItemsInfo
                        .firstOrNull { it.index == info.totalItemsCount - 1 }
                        ?.let {
                            (it.offset + it.size + info.afterContentPadding -
                                    info.viewportEndOffset)
                                .coerceAtLeast(0)
                        }
                minimum to maximum
            }
        }
    val margins = androidx.compose.runtime.remember(state) { TWSnapMarginLookup() }
    val position =
        paddedPosition(
            alignment.position(layout.first),
            layout.second,
            padding,
            layout.first,
            itemOffset,
            bounds,
            margins,
        )
    val provider =
        androidx.compose.runtime.remember(state, position) {
            SnapLayoutInfoProvider(state, position)
        }
    val snapped = rememberSnapFlingBehavior(provider)
    val unsnapped = ScrollableDefaults.flingBehavior()
    val behavior =
        if (!enabled) unsnapped
        else if (strictness == TW.SnapStrictness.Mandatory) snapped
        else
            proximityFling(unsnapped, snapped, provider) {
                state.layoutInfo.let {
                    if (it.orientation == Orientation.Horizontal) it.viewportSize.width
                    else it.viewportSize.height
                }
            }
    return rememberTrackedSnap(
        state,
        behavior,
        position,
        enabled,
        margins,
        { state.isScrollInProgress },
        {
            val info = state.layoutInfo
            TWSnapLayoutInfo(
                info,
                info.visibleItemsInfo.map {
                    TWSnapLayoutItem(it.key, it.index, it.offset, it.size)
                },
                if (info.orientation == Orientation.Horizontal) info.viewportSize.width
                else info.viewportSize.height,
                info.beforeContentPadding,
                info.afterContentPadding,
                info.totalItemsCount,
                info.orientation == Orientation.Horizontal,
                state.isScrollInProgress,
            )
        },
    ) { index, offset ->
        state.scrollToItem(index, offset)
    }
}

/** Pass to the standard LazyVerticalGrid/LazyHorizontalGrid flingBehavior parameter. */
@Composable
public fun TW.snap(
    state: LazyGridState,
    alignment: TW.SnapAlign = TW.SnapAlign.Start,
    enabled: Boolean = true,
    padding: PaddingValues = PaddingValues(0.dp),
    strictness: TW.SnapStrictness = TW.SnapStrictness.Mandatory,
): FlingBehavior {
    val layout =
        androidx.compose.runtime
            .remember(state) {
                androidx.compose.runtime.derivedStateOf {
                    state.layoutInfo.reverseLayout to state.layoutInfo.orientation
                }
            }
            .value
    val itemOffset =
        androidx.compose.runtime.remember(state) {
            { index: Int ->
                val info = state.layoutInfo
                info.visibleItemsInfo
                    .firstOrNull { it.index == index }
                    ?.offset
                    ?.let {
                        if (info.orientation == Orientation.Horizontal) it.x else it.y
                    }
            }
        }
    val bounds: () -> Pair<Int?, Int?> =
        androidx.compose.runtime.remember(state) {
            {
                val info = state.layoutInfo
                val minimum =
                    if (state.firstVisibleItemIndex == 0) -state.firstVisibleItemScrollOffset
                    else null
                val maximum =
                    if (info.visibleItemsInfo.any { it.index == info.totalItemsCount - 1 }) {
                        val last =
                            info.visibleItemsInfo.maxOf {
                                if (info.orientation == Orientation.Horizontal)
                                    it.offset.x + it.size.width
                                else it.offset.y + it.size.height
                            }
                        (last + info.afterContentPadding - info.viewportEndOffset).coerceAtLeast(0)
                    } else null
                minimum to maximum
            }
        }
    val margins = androidx.compose.runtime.remember(state) { TWSnapMarginLookup() }
    val position =
        paddedPosition(
            alignment.position(layout.first),
            layout.second,
            padding,
            layout.first,
            itemOffset,
            bounds,
            margins,
        )
    val provider =
        androidx.compose.runtime.remember(state, position) {
            SnapLayoutInfoProvider(state, position)
        }
    val snapped = rememberSnapFlingBehavior(provider)
    val unsnapped = ScrollableDefaults.flingBehavior()
    val behavior =
        if (!enabled) unsnapped
        else if (strictness == TW.SnapStrictness.Mandatory) snapped
        else
            proximityFling(unsnapped, snapped, provider) {
                state.layoutInfo.let {
                    if (it.orientation == Orientation.Horizontal) it.viewportSize.width
                    else it.viewportSize.height
                }
            }
    return rememberTrackedSnap(
        state,
        behavior,
        position,
        enabled,
        margins,
        { state.isScrollInProgress },
        {
            val info = state.layoutInfo
            val horizontal = info.orientation == Orientation.Horizontal
            TWSnapLayoutInfo(
                info,
                info.visibleItemsInfo.map {
                    TWSnapLayoutItem(
                        it.key,
                        it.index,
                        if (horizontal) it.offset.x else it.offset.y,
                        if (horizontal) it.size.width else it.size.height,
                    )
                },
                if (horizontal) info.viewportSize.width else info.viewportSize.height,
                info.beforeContentPadding,
                info.afterContentPadding,
                info.totalItemsCount,
                horizontal,
                state.isScrollInProgress,
            )
        },
    ) { index, offset ->
        state.scrollToItem(index, offset)
    }
}

@Composable
private fun proximityFling(
    natural: FlingBehavior,
    snapped: FlingBehavior,
    provider: SnapLayoutInfoProvider,
    viewport: () -> Int,
): FlingBehavior =
    androidx.compose.runtime.remember(natural, snapped, provider, viewport) {
        object : FlingBehavior {
            override suspend fun ScrollScope.performFling(initialVelocity: Float): Float {
                val remaining = with(natural) { performFling(initialVelocity) }
                // Proximity distance is implementation-defined; use a third of the viewport.
                val distance = provider.calculateSnapOffset(0f)
                if (kotlin.math.abs(distance) <= viewport() / 3f) {
                    with(snapped) { performFling(0f) }
                }
                return remaining
            }
        }
    }

@Composable
private fun paddedPosition(
    base: SnapPosition,
    orientation: Orientation,
    padding: PaddingValues,
    reverse: Boolean,
    itemOffset: (Int) -> Int?,
    bounds: () -> Pair<Int?, Int?>,
    margins: TWSnapMarginLookup,
): SnapPosition {
    val direction = LocalLayoutDirection.current
    val before =
        if (orientation == Orientation.Vertical) padding.calculateTopPadding()
        else padding.calculateStartPadding(direction)
    val after =
        if (orientation == Orientation.Vertical) padding.calculateBottomPadding()
        else padding.calculateEndPadding(direction)
    require(
        before.value.isFinite() && before.value >= 0 && after.value.isFinite() && after.value >= 0,
    ) {
        "Snap padding must be finite and nonnegative"
    }
    val density = LocalDensity.current
    val beforePixels = with(density) { before.roundToPx() }
    val afterPixels = with(density) { after.roundToPx() }
    val start = if (reverse) afterPixels else beforePixels
    val end = if (reverse) beforePixels else afterPixels
    return androidx.compose.runtime.remember(
        base,
        start,
        end,
        itemOffset,
        bounds,
        margins,
        reverse,
        orientation,
        direction,
    ) {
        object : SnapPosition {
            override fun position(
                layoutSize: Int,
                itemSize: Int,
                beforeContentPadding: Int,
                afterContentPadding: Int,
                itemIndex: Int,
                itemCount: Int,
            ): Int {
                val available = (layoutSize - start - end).coerceAtLeast(0)
                val current = itemOffset(itemIndex)
                val margin =
                    margins.read(
                        itemIndex,
                        orientation == Orientation.Horizontal,
                        direction == LayoutDirection.Rtl,
                    )
                val marginBefore = if (reverse) margin.second else margin.first
                val marginAfter = if (reverse) margin.first else margin.second
                val areaSize = (itemSize + marginBefore + marginAfter).coerceAtLeast(0)
                val currentArea = current?.minus(marginBefore)
                val desiredArea =
                    if (available > 0 && areaSize > available && currentArea != null) {
                        // Any interior position covering the snapport remains readable.
                        currentArea.coerceIn(
                            layoutSize - end - areaSize - beforeContentPadding,
                            start - beforeContentPadding,
                        )
                    } else {
                        // Lazy item offsets exclude content padding; snap anchors use the full
                        // viewport.
                        start - beforeContentPadding +
                            base.position(available, areaSize, 0, 0, itemIndex, itemCount)
                    }
                val desired = desiredArea + marginBefore
                if (current == null) return desired
                val (minimum, maximum) = bounds()
                val distance =
                    (current - desired).coerceIn(minimum ?: Int.MIN_VALUE, maximum ?: Int.MAX_VALUE)
                return current - distance
            }
        }
    }
}
