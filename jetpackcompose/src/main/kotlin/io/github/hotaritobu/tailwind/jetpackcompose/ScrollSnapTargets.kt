package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.gestures.ScrollScope
import androidx.compose.foundation.gestures.snapping.SnapPosition
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.lazy.layout.LazyLayoutPinnedItemList
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.LocalPinnableContainer
import androidx.compose.ui.layout.PinnableContainer
import androidx.compose.ui.modifier.ModifierLocalModifierNode
import androidx.compose.ui.modifier.modifierLocalOf
import androidx.compose.ui.modifier.modifierLocalProvider
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.LayoutAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.ObserverModifierNode
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.node.observeReads
import androidx.compose.ui.node.requireDensity
import androidx.compose.ui.node.requireLayoutDirection
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import kotlin.math.abs
import kotlinx.coroutines.Job
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.launch

internal data class TWSnapLayoutItem(val key: Any, val index: Int, val offset: Int, val size: Int)

internal data class TWSnapLayoutInfo(
    val identity: Any,
    val items: List<TWSnapLayoutItem>,
    val viewport: Int,
    val beforePadding: Int,
    val afterPadding: Int,
    val count: Int,
    val horizontal: Boolean,
    val scrolling: Boolean,
)

private data class TWSnapMargins(
    val left: Int = 0,
    val top: Int = 0,
    val right: Int = 0,
    val bottom: Int = 0,
)

internal class TWSnapMarginLookup {
    var read: (Int, Boolean, Boolean) -> Pair<Int, Int> = { _, _, _ -> 0 to 0 }
}

private class TWSnapTrackedItem {
    var margins by mutableStateOf(TWSnapMargins())
    var container: PinnableContainer? = null
        private set

    var registry: TWSnapRegistry? = null
        private set

    var size by mutableStateOf<IntSize?>(null)
    val native: LazyLayoutPinnedItemList.PinnedItem?
        get() = container as? LazyLayoutPinnedItemList.PinnedItem

    fun attach(value: TWSnapRegistry?) {
        if (registry === value) return
        registry?.remove(this)
        registry = value
        value?.add(this)
    }

    fun updateContainer(value: PinnableContainer?) {
        if (container === value) return
        registry?.remove(this)
        container = value
        registry?.add(this)
    }
}

private data class TWSnapSelection(val item: TWSnapTrackedItem, val size: Int)

private class TWSnapRegistry {
    private val items = mutableMapOf<Any, TWSnapTrackedItem>()
    private var pin: PinnableContainer.PinnedHandle? = null
    var selected by mutableStateOf<TWSnapSelection?>(null)
        private set

    var correcting = false
    var nativeScroll by mutableStateOf(false)
        private set

    var itemCount by mutableIntStateOf(0)
        private set

    fun margins(index: Int, horizontal: Boolean, rtl: Boolean): Pair<Int, Int> {
        val margins =
            items.values.firstOrNull { it.native?.index == index }?.margins ?: TWSnapMargins()
        return if (!horizontal) margins.top to margins.bottom
        else if (rtl) margins.right to margins.left else margins.left to margins.right
    }

    fun add(item: TWSnapTrackedItem) {
        item.native?.key?.let { items[it] = item }
        itemCount = items.size
    }

    fun remove(item: TWSnapTrackedItem) {
        item.native?.key?.let { if (items[it] === item) items.remove(it) }
        itemCount = items.size
        if (selected?.item === item) clear()
    }

    fun clear() {
        selected = null
        pin?.release()
        pin = null
        nativeScroll = false
    }

    fun observeNativeScroll() {
        nativeScroll = true
    }

    fun record(info: TWSnapLayoutInfo, position: SnapPosition) {
        val candidate =
            info.items
                .filter { items.containsKey(it.key) }
                .minByOrNull {
                    abs(
                        it.offset -
                            position.position(
                                info.viewport,
                                it.size,
                                info.beforePadding,
                                info.afterPadding,
                                it.index,
                                info.count,
                            ),
                    )
                } ?: return
        val desired =
            position.position(
                info.viewport,
                candidate.size,
                info.beforePadding,
                info.afterPadding,
                candidate.index,
                info.count,
            )
        if (abs(candidate.offset - desired) > 1) return
        val item = items[candidate.key] ?: return
        pin = item.container?.pin()
        selected = TWSnapSelection(item, candidate.size)
    }
}

private data class TWSnapTrackingContext(
    val delegate: FlingBehavior,
    val position: SnapPosition,
    val enabled: Boolean,
    val scrolling: () -> Boolean,
    val info: () -> TWSnapLayoutInfo,
    val scrollTo: suspend (Int, Int) -> Unit,
)

private class TWSnapTrackingBehavior(
    val registry: TWSnapRegistry,
    val context: () -> TWSnapTrackingContext,
) : FlingBehavior {
    override suspend fun ScrollScope.performFling(initialVelocity: Float): Float {
        registry.clear()
        val current = context()
        val remaining = with(current.delegate) { performFling(initialVelocity) }
        if (current.enabled && registry.itemCount > 0)
            registry.record(current.info(), current.position)
        return remaining
    }
}

private data class TWSnapTrackingSample(
    val info: TWSnapLayoutInfo,
    val targetIndex: Int?,
    val targetSize: IntSize?,
    val targetMargins: TWSnapMargins?,
    val nativeScroll: Boolean,
)

private data class TWSnapViewportElement(val behavior: TWSnapTrackingBehavior) :
    ModifierNodeElement<TWSnapViewportNode>() {
    override fun create() = TWSnapViewportNode(behavior)

    override fun update(node: TWSnapViewportNode) {
        node.behavior = behavior
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "snapTargetLayout"
    }
}

private class TWSnapViewportNode(var behavior: TWSnapTrackingBehavior) :
    Modifier.Node(), LayoutAwareModifierNode {
    override fun onRemeasured(size: IntSize) {
        val registry = behavior.registry
        if (registry.selected != null && !registry.correcting && behavior.context().scrolling()) {
            registry.observeNativeScroll()
        }
    }
}

/** Mark the native lazy layout using the behavior returned by TW.snap. */
public fun Modifier.snapTargetLayout(behavior: FlingBehavior): Modifier {
    require(behavior is TWSnapTrackingBehavior) {
        "snapTargetLayout requires the behavior returned by TW.snap"
    }
    return modifierLocalProvider(LocalTWSnapRegistry) { behavior.registry }
        .then(TWSnapViewportElement(behavior))
}

private val LocalTWSnapRegistry = modifierLocalOf<TWSnapRegistry?> { null }

/** Track this native lazy item without replacing its component or input state. */
public fun Modifier.snapTarget(margin: PaddingValues = PaddingValues(0.dp)): Modifier =
    then(TWSnapTargetElement(margin))

private data class TWSnapTargetElement(val margin: PaddingValues) :
    ModifierNodeElement<TWSnapTargetNode>() {
    override fun create() = TWSnapTargetNode(margin)

    override fun update(node: TWSnapTargetNode) {
        node.update(margin)
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "snapTarget"
        properties["margin"] = margin
    }
}

private class TWSnapTargetNode(private var margin: PaddingValues) :
    Modifier.Node(),
    CompositionLocalConsumerModifierNode,
    ModifierLocalModifierNode,
    LayoutAwareModifierNode,
    ObserverModifierNode {
    private val item = TWSnapTrackedItem()

    private fun syncPinnableContainer() {
        var container: PinnableContainer? = null
        observeReads { container = currentValueOf(LocalPinnableContainer) }
        item.updateContainer(container)
    }

    private fun syncMargins() {
        if (!isAttached) return
        val direction = requireLayoutDirection()
        val density = requireDensity()
        item.margins =
            with(density) {
                TWSnapMargins(
                    margin.calculateLeftPadding(direction).roundToPx(),
                    margin.calculateTopPadding().roundToPx(),
                    margin.calculateRightPadding(direction).roundToPx(),
                    margin.calculateBottomPadding().roundToPx(),
                )
            }
    }

    fun update(margin: PaddingValues) {
        this.margin = margin
        syncMargins()
    }

    override fun onAttach() {
        syncMargins()
        syncPinnableContainer()
        item.attach(LocalTWSnapRegistry.current)
    }

    override fun onDetach() {
        item.updateContainer(null)
        item.attach(null)
    }

    override fun onObservedReadsChanged() {
        syncPinnableContainer()
    }

    override fun onRemeasured(size: IntSize) {
        item.size = size
        syncMargins()
        item.attach(LocalTWSnapRegistry.current)
    }
}

@Composable
internal fun rememberTrackedSnap(
    state: Any,
    delegate: FlingBehavior,
    position: SnapPosition,
    enabled: Boolean,
    margins: TWSnapMarginLookup,
    scrolling: () -> Boolean,
    info: () -> TWSnapLayoutInfo,
    scrollTo: suspend (Int, Int) -> Unit,
): FlingBehavior {
    val registry = remember(state) { TWSnapRegistry() }
    margins.read = registry::margins
    val latest =
        rememberUpdatedState(
            TWSnapTrackingContext(delegate, position, enabled, scrolling, info, scrollTo),
        )
    val behavior = remember(registry) { TWSnapTrackingBehavior(registry) { latest.value } }
    DisposableEffect(registry) { onDispose { registry.clear() } }
    LaunchedEffect(registry, position, enabled) {
        if (!enabled) {
            registry.clear()
            return@LaunchedEffect
        }
        coroutineScope {
            var correction: Job? = null
            snapshotFlow {
                if (registry.itemCount == 0) null
                else {
                    val selected = registry.selected
                    TWSnapTrackingSample(
                        latest.value.info(),
                        selected?.item?.native?.index,
                        selected?.item?.size,
                        selected?.item?.margins,
                        registry.nativeScroll,
                    )
                }
            }
                .collect { sample ->
                    if (sample == null) return@collect
                    if ((sample.info.scrolling || sample.nativeScroll) && !registry.correcting) {
                        correction?.cancel()
                        registry.clear()
                    } else if (!sample.info.scrolling && correction?.isActive != true) {
                        val selection =
                            registry.selected
                                ?: run {
                                    registry.record(sample.info, latest.value.position)
                                    return@collect
                                }
                        val native = selection.item.native ?: return@collect
                        val index = native.index
                        if (index !in 0..<sample.info.count) return@collect
                        val visible = sample.info.items.firstOrNull { it.key == native.key }
                        val size =
                            visible?.size
                                ?: sample.targetSize?.let {
                                    if (sample.info.horizontal) it.width else it.height
                                }
                                ?: selection.size
                        val context = latest.value
                        val desired =
                            context.position.position(
                                sample.info.viewport,
                                size,
                                sample.info.beforePadding,
                                sample.info.afterPadding,
                                index,
                                sample.info.count,
                            )
                        if (visible == null || abs(visible.offset - desired) > 1) {
                            correction = launch {
                                registry.correcting = true
                                try {
                                    context.scrollTo(index, -desired)
                                } finally {
                                    registry.correcting = false
                                }
                            }
                        }
                    }
                }
        }
    }
    return behavior
}
