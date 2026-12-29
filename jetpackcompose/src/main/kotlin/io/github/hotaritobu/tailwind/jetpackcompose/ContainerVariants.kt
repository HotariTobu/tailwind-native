package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.modifier.modifierLocalConsumer
import androidx.compose.ui.modifier.modifierLocalOf
import androidx.compose.ui.modifier.modifierLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo

private data class ContainerEntry(
    val name: String?,
    val size: Size?,
    val supportsHeight: Boolean,
    val viewport: Boolean,
)

private val LocalTWContainers = modifierLocalOf<List<ContainerEntry>> { emptyList() }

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
        val result = onSizeChanged {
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
    // Resolve the modifier-local ancestry before falling back to the window.
    // An explicit viewport owns the query even before its first measurement.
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
            viewport && containers != null -> {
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
