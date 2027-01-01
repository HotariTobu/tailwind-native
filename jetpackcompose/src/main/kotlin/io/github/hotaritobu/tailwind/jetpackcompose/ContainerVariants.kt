package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.modifier.ModifierLocalMap
import androidx.compose.ui.modifier.ModifierLocalModifierNode
import androidx.compose.ui.modifier.modifierLocalConsumer
import androidx.compose.ui.modifier.modifierLocalMapOf
import androidx.compose.ui.modifier.modifierLocalOf
import androidx.compose.ui.node.GlobalPositionAwareModifierNode
import androidx.compose.ui.node.LayoutAwareModifierNode
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.invalidateMeasurement
import androidx.compose.ui.node.requireDensity
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntSize

private data class ContainerEntry(
    val name: String?,
    val size: Size?,
    val supportsHeight: Boolean,
    val viewport: Boolean,
)

private class ContainerScopeNode(
    val entry: MutableState<ContainerEntry>,
    val parent: () -> ContainerScopeNode?,
) {
    fun lastMatching(viewport: Boolean, name: String?, needsHeight: Boolean): ContainerEntry? {
        var current: ContainerScopeNode? = this
        while (current != null) {
            val value = current.entry.value
            if (
                value.viewport == viewport &&
                    (name == null || value.name == name) &&
                    (!needsHeight || value.supportsHeight)
            ) {
                return value
            }
            current = current.parent()
        }
        return null
    }
}

private val LocalTWContainerScope = modifierLocalOf<ContainerScopeNode?> { null }

private data class QueryContainerElement(val name: String?, val containBlockSize: Boolean) :
    ModifierNodeElement<QueryContainerNode>() {
    override fun create() = QueryContainerNode(name, containBlockSize)

    override fun update(node: QueryContainerNode) {
        val containmentChanged = node.containBlockSize != containBlockSize
        node.containBlockSize = containBlockSize
        val current = node.entryState.value
        if (current.name != name || current.supportsHeight != containBlockSize) {
            node.entryState.value = current.copy(name = name, supportsHeight = containBlockSize)
        }
        if (containmentChanged) {
            node.invalidateMeasurement()
        }
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "queryContainer"
        properties["name"] = this@QueryContainerElement.name
        properties["containBlockSize"] = containBlockSize
    }
}

private class QueryContainerNode(name: String?, var containBlockSize: Boolean) :
    Modifier.Node(), LayoutModifierNode, LayoutAwareModifierNode, ModifierLocalModifierNode {
    val entryState = mutableStateOf(ContainerEntry(name, null, containBlockSize, false))
    private val scope =
        ContainerScopeNode(entryState) { if (isAttached) LocalTWContainerScope.current else null }

    override val providedValues: ModifierLocalMap =
        modifierLocalMapOf(LocalTWContainerScope to scope)

    override fun onRemeasured(size: IntSize) {
        val density = requireDensity().density
        val measured = Size(size.width / density, size.height / density)
        val current = entryState.value
        if (current.size != measured) {
            entryState.value = current.copy(size = measured)
        }
    }

    private fun hasExplicitAfter(property: TWSizeProperty): Boolean =
        ownedSizingDeclarations().after.any { property in it.declared }

    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): MeasureResult {
        val containWidth = !constraints.hasFixedWidth && !hasExplicitAfter(TWSizeProperty.Width)
        val containHeight =
            containBlockSize &&
                !constraints.hasFixedHeight &&
                !hasExplicitAfter(TWSizeProperty.Height)
        if (!containWidth && !containHeight) {
            val child = measurable.measure(constraints)
            return layout(child.width, child.height) { child.place(0, 0) }
        }
        val targetWidth =
            if (containWidth) {
                if (constraints.hasBoundedWidth) constraints.maxWidth else constraints.minWidth
            } else {
                null
            }
        val targetHeight = if (containHeight) constraints.minHeight else null
        val childConstraints =
            constraints.copy(
                minWidth = targetWidth ?: constraints.minWidth,
                maxWidth = targetWidth ?: constraints.maxWidth,
                minHeight = targetHeight ?: constraints.minHeight,
                maxHeight = targetHeight ?: constraints.maxHeight,
            )
        val child = measurable.measure(childConstraints)
        return layout(targetWidth ?: child.width, targetHeight ?: child.height) {
            child.place(0, 0)
        }
    }

    override fun IntrinsicMeasureScope.minIntrinsicWidth(
        measurable: IntrinsicMeasurable,
        height: Int,
    ): Int = if (hasExplicitAfter(TWSizeProperty.Width)) measurable.minIntrinsicWidth(height) else 0

    override fun IntrinsicMeasureScope.maxIntrinsicWidth(
        measurable: IntrinsicMeasurable,
        height: Int,
    ): Int = if (hasExplicitAfter(TWSizeProperty.Width)) measurable.maxIntrinsicWidth(height) else 0

    override fun IntrinsicMeasureScope.minIntrinsicHeight(
        measurable: IntrinsicMeasurable,
        width: Int,
    ): Int =
        if (containBlockSize && !hasExplicitAfter(TWSizeProperty.Height)) 0
        else measurable.minIntrinsicHeight(width)

    override fun IntrinsicMeasureScope.maxIntrinsicHeight(
        measurable: IntrinsicMeasurable,
        width: Int,
    ): Int =
        if (containBlockSize && !hasExplicitAfter(TWSizeProperty.Height)) 0
        else measurable.maxIntrinsicHeight(width)
}

private data object QueryViewportElement : ModifierNodeElement<QueryViewportNode>() {
    override fun create() = QueryViewportNode()

    override fun update(node: QueryViewportNode) = Unit

    override fun InspectorInfo.inspectableProperties() {
        name = "queryViewport"
    }
}

private class QueryViewportNode :
    Modifier.Node(),
    LayoutAwareModifierNode,
    GlobalPositionAwareModifierNode,
    ModifierLocalModifierNode {
    private val entryState = mutableStateOf(ContainerEntry(null, null, true, true))
    private val viewportBounds = TWViewportBounds()
    private val scope =
        ContainerScopeNode(entryState) { if (isAttached) LocalTWContainerScope.current else null }

    override val providedValues: ModifierLocalMap =
        modifierLocalMapOf(
            LocalTWContainerScope to scope,
            LocalTWViewportBounds to viewportBounds,
        )

    override fun onRemeasured(size: IntSize) {
        val density = requireDensity().density
        val measured = Size(size.width / density, size.height / density)
        val current = entryState.value
        if (current.size != measured) {
            entryState.value = current.copy(size = measured)
        }
    }

    override fun onGloballyPositioned(coordinates: LayoutCoordinates) {
        viewportBounds.coordinates = coordinates
    }
}

/** Measures this native layout and makes its width available to descendants. */
public fun Modifier.queryContainer(name: String? = null, size: Boolean = false): Modifier =
    then(QueryContainerElement(name, size))

/** Mark the native root whose measured bounds define responsive viewport queries. */
public fun Modifier.queryViewport(): Modifier = then(QueryViewportElement)

public fun Modifier.atContainer(
    minimum: TW.Container,
    until: TW.Container? = null,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier =
    atContainer(
        minimum.themeReference(),
        until?.themeReference(),
        name = name,
        transform = transform,
    )

public fun Modifier.atContainer(
    minWidth: Float? = null,
    maxWidth: Float? = null,
    minHeight: Float? = null,
    maxHeight: Float? = null,
    orientation: TW.Orientation? = null,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier =
    boundsVariant(
        minWidth = minWidth,
        maxWidth = maxWidth,
        minHeight = minHeight,
        maxHeight = maxHeight,
        orientation = orientation,
        name = name,
        viewport = false,
        transform = transform,
    )

// Stays composed: evaluates a user-supplied @Composable transform lambda from a non-@Composable
// Modifier extension.
internal fun Modifier.boundsVariant(
    minWidth: Float? = null,
    maxWidth: Float? = null,
    minHeight: Float? = null,
    maxHeight: Float? = null,
    orientation: TW.Orientation? = null,
    name: String? = null,
    viewport: Boolean,
    themeMinWidth: ((TW.Theme) -> Float)? = null,
    themeMaxWidth: ((TW.Theme) -> Float)? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = composed {
    val resolvedMinWidth =
        if (themeMinWidth != null) themeMinWidth(LocalTWTheme.current) else minWidth
    val resolvedMaxWidth =
        if (themeMaxWidth != null) themeMaxWidth(LocalTWTheme.current) else maxWidth
    // Read LocalWindowInfo synchronously during composition for viewport queries so there is
    // no 1-frame flash before modifierLocalConsumer runs. An explicit queryViewport() ancestor
    // overrides once its modifier-local entry is attached.
    var scope by remember { mutableStateOf<ContainerScopeNode?>(null) }
    val needsHeight = minHeight != null || maxHeight != null || orientation != null
    val scoped = scope?.lastMatching(viewport, name, needsHeight)
    val selected =
        when {
            scoped != null -> scoped.size
            viewport -> {
                val pixels = LocalWindowInfo.current.containerSize
                val density = LocalDensity.current.density
                if (pixels.width > 0 && (!needsHeight || pixels.height > 0)) {
                    Size(pixels.width / density, pixels.height / density)
                } else null
            }
            else -> null
        }
    val matches =
        selected?.let {
            TW.matchesWidth(it.width, resolvedMinWidth, resolvedMaxWidth) &&
                (!needsHeight || TW.matchesWidth(it.height, minHeight, maxHeight)) &&
                (orientation?.matches(it.width, it.height) ?: true)
        } ?: false
    modifierLocalConsumer { scope = LocalTWContainerScope.current }.variant(matches) { transform() }
}

public fun Modifier.at(
    minimum: TW.Breakpoint,
    until: TW.Breakpoint? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = at(minimum.themeReference(), until?.themeReference(), transform)

public fun Modifier.below(
    maximum: TW.Breakpoint,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = below(maximum.themeReference(), transform)

public fun Modifier.at(
    minWidth: Float? = null,
    maxWidth: Float? = null,
    minHeight: Float? = null,
    maxHeight: Float? = null,
    orientation: TW.Orientation? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier =
    boundsVariant(
        minWidth = minWidth,
        maxWidth = maxWidth,
        minHeight = minHeight,
        maxHeight = maxHeight,
        orientation = orientation,
        name = null,
        viewport = true,
        transform = transform,
    )

public fun Modifier.portrait(transform: @Composable Modifier.() -> Modifier): Modifier =
    at(orientation = TW.Orientation.Portrait, transform = transform)

public fun Modifier.landscape(transform: @Composable Modifier.() -> Modifier): Modifier =
    at(orientation = TW.Orientation.Landscape, transform = transform)
