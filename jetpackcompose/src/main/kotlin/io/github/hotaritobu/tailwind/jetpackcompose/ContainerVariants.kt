package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.modifier.modifierLocalConsumer
import androidx.compose.ui.modifier.modifierLocalOf
import androidx.compose.ui.modifier.modifierLocalProvider
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.invalidateMeasurement
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.unit.Constraints

private data class ContainerEntry(
    val name: String?,
    val size: Size?,
    val supportsHeight: Boolean,
    val viewport: Boolean,
)

private val LocalTWContainers = modifierLocalOf<List<ContainerEntry>> { emptyList() }

private data class QueryContainerContainmentElement(val containBlockSize: Boolean) :
    ModifierNodeElement<QueryContainerContainmentNode>() {
    override fun create() = QueryContainerContainmentNode(containBlockSize)

    override fun update(node: QueryContainerContainmentNode) {
        if (node.containBlockSize != containBlockSize) {
            node.containBlockSize = containBlockSize
            node.invalidateMeasurement()
        }
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "queryContainerContainment"
        properties["containBlockSize"] = containBlockSize
    }
}

private class QueryContainerContainmentNode(var containBlockSize: Boolean) :
    Modifier.Node(), LayoutModifierNode {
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

/** Measures this native layout and makes its width available to descendants. */
fun Modifier.queryContainer(name: String? = null, size: Boolean = false): Modifier =
    queryBounds(name, size, false)

/** Mark the native root whose measured bounds define responsive viewport queries. */
fun Modifier.queryViewport(): Modifier = queryBounds(null, true, true)

private fun Modifier.queryBounds(name: String?, size: Boolean, viewport: Boolean): Modifier =
    composed {
        val density = LocalDensity.current
        var measured by remember { mutableStateOf<Size?>(null) }
        var inherited by remember { mutableStateOf<List<ContainerEntry>>(emptyList()) }
        val viewportBounds = remember { TWViewportBounds() }
        val containers = inherited + ContainerEntry(name, measured, size, viewport)
        val base = if (viewport) Modifier else QueryContainerContainmentElement(size)
        val result =
            base
                .onSizeChanged {
                    measured = Size(it.width / density.density, it.height / density.density)
                }
                .modifierLocalConsumer { inherited = LocalTWContainers.current }
                .modifierLocalProvider(LocalTWContainers) { containers }
        if (viewport)
            result
                .onGloballyPositioned { viewportBounds.coordinates = it }
                .modifierLocalProvider(LocalTWViewportBounds) { viewportBounds }
        else result
    }

fun Modifier.atContainer(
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

fun Modifier.atContainer(
    minWidth: Float? = null,
    maxWidth: Float? = null,
    minHeight: Float? = null,
    maxHeight: Float? = null,
    orientation: TW.Orientation? = null,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier =
    boundsVariant(minWidth, maxWidth, minHeight, maxHeight, orientation, name, false, transform)

private fun Modifier.boundsVariant(
    minWidth: Float?,
    maxWidth: Float?,
    minHeight: Float?,
    maxHeight: Float?,
    orientation: TW.Orientation?,
    name: String?,
    viewport: Boolean,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = composed {
    // Read LocalWindowInfo synchronously during composition for viewport queries so there is
    // no 1-frame flash before modifierLocalConsumer runs. An explicit queryViewport() ancestor
    // overrides once its modifier-local entry is attached.
    var containers by remember { mutableStateOf<List<ContainerEntry>?>(null) }
    val needsHeight = minHeight != null || maxHeight != null || orientation != null
    val scoped = containers?.lastOrNull {
        it.viewport == viewport &&
            (name == null || it.name == name) &&
            (!needsHeight || it.supportsHeight)
    }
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
            TW.matchesWidth(it.width, minWidth, maxWidth) &&
                (!needsHeight || TW.matchesWidth(it.height, minHeight, maxHeight)) &&
                (orientation?.matches(it.width, it.height) ?: true)
        } ?: false
    modifierLocalConsumer { containers = LocalTWContainers.current }
        .variant(matches) { transform() }
}

fun Modifier.at(
    minimum: TW.Breakpoint,
    until: TW.Breakpoint? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = at(minimum.themeReference(), until?.themeReference(), transform)

fun Modifier.below(
    maximum: TW.Breakpoint,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = below(maximum.themeReference(), transform)

fun Modifier.at(
    minWidth: Float? = null,
    maxWidth: Float? = null,
    minHeight: Float? = null,
    maxHeight: Float? = null,
    orientation: TW.Orientation? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier =
    boundsVariant(minWidth, maxWidth, minHeight, maxHeight, orientation, null, true, transform)

fun Modifier.portrait(transform: @Composable Modifier.() -> Modifier): Modifier =
    at(orientation = TW.Orientation.Portrait, transform = transform)

fun Modifier.landscape(transform: @Composable Modifier.() -> Modifier): Modifier =
    at(orientation = TW.Orientation.Landscape, transform = transform)
