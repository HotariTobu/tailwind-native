package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.TraversableNode.Companion.TraverseDescendantsAction
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.node.traverseAncestors
import androidx.compose.ui.node.traverseDescendants
import androidx.compose.ui.unit.Dp

internal enum class TWSizeKind {
    Unspecified,
    Fixed,
    Fraction,
    MinContent,
    MaxContent,
}

/** Authored sizes only. Allocation and intrinsic-query contexts never cross this boundary. */
internal data class TWSizingDeclaration(
    val width: Dp? = null,
    val height: Dp? = null,
    val minWidth: Dp? = null,
    val minHeight: Dp? = null,
    val maxWidth: Dp? = null,
    val maxHeight: Dp? = null,
    val widthKind: TWSizeKind = TWSizeKind.Unspecified,
    val heightKind: TWSizeKind = TWSizeKind.Unspecified,
    val declared: Set<TWSizeProperty> = buildSet {
        if (width != null || widthKind != TWSizeKind.Unspecified) add(TWSizeProperty.Width)
        if (height != null || heightKind != TWSizeKind.Unspecified) add(TWSizeProperty.Height)
        if (minWidth != null) add(TWSizeProperty.MinWidth)
        if (maxWidth != null) add(TWSizeProperty.MaxWidth)
        if (minHeight != null) add(TWSizeProperty.MinHeight)
        if (maxHeight != null) add(TWSizeProperty.MaxHeight)
    },
) {
    constructor(
        sizing: TWSizing,
    ) : this(
        sizing.width,
        sizing.height,
        sizing.minWidth,
        sizing.minHeight,
        sizing.maxWidth,
        sizing.maxHeight,
        when {
            sizing.width != null -> TWSizeKind.Fixed
            sizing.widthFraction != null -> TWSizeKind.Fraction
            sizing.widthIntrinsic?.mode == IntrinsicSize.Min -> TWSizeKind.MinContent
            sizing.widthIntrinsic?.mode == IntrinsicSize.Max -> TWSizeKind.MaxContent
            else -> TWSizeKind.Unspecified
        },
        when {
            sizing.height != null -> TWSizeKind.Fixed
            sizing.heightFraction != null -> TWSizeKind.Fraction
            sizing.heightIntrinsic?.mode == IntrinsicSize.Min -> TWSizeKind.MinContent
            sizing.heightIntrinsic?.mode == IntrinsicSize.Max -> TWSizeKind.MaxContent
            else -> TWSizeKind.Unspecified
        },
        sizing.declared,
    )
}

private object TWSizingTraversalKey

internal interface TWSizingMetadataNode : TraversableNode {
    override val traverseKey: Any
        get() = TWSizingTraversalKey

    val sizingDeclaration: TWSizingDeclaration
}

/** Both lists follow modifier order, outside to inside, and exclude the reader itself. */
internal data class TWOwnedSizingDeclarations(
    val before: List<TWSizingDeclaration> = emptyList(),
    val after: List<TWSizingDeclaration> = emptyList(),
)

/**
 * Reads owned size declarations on this native layout, regardless of foreign parent data.
 * Parent/child layouts are rejected before their declarations are read. Public coordinate owner
 * identity is available while attached, including before the first child measure.
 */
internal fun DelegatableNode.ownedSizingDeclarations(): TWOwnedSizingDeclarations {
    if (!node.isAttached) return TWOwnedSizingDeclarations()
    val parent = requireLayoutCoordinates().parentLayoutCoordinates
    val before = mutableListOf<TWSizingDeclaration>()
    val after = mutableListOf<TWSizingDeclaration>()
    traverseAncestors(TWSizingTraversalKey) { candidate ->
        if (
            !candidate.node.isAttached ||
                candidate.requireLayoutCoordinates().parentLayoutCoordinates !== parent
        )
            false
        else {
            before.add((candidate as TWSizingMetadataNode).sizingDeclaration)
            true
        }
    }
    traverseDescendants(TWSizingTraversalKey) { candidate ->
        if (
            !candidate.node.isAttached ||
                candidate.requireLayoutCoordinates().parentLayoutCoordinates !== parent
        )
            TraverseDescendantsAction.SkipSubtreeAndContinueTraversal
        else {
            after.add((candidate as TWSizingMetadataNode).sizingDeclaration)
            TraverseDescendantsAction.ContinueTraversal
        }
    }
    return TWOwnedSizingDeclarations(before.asReversed().toList(), after.toList())
}

/** A distinct traversal node; delegation under another TraversableNode hides this channel. */
internal data class TWElementSizingMetadataElement(val sizing: TWSizing) :
    androidx.compose.ui.node.ModifierNodeElement<TWElementSizingMetadataNode>() {
    override fun create() = TWElementSizingMetadataNode(sizing)

    override fun update(node: TWElementSizingMetadataNode) {
        node.sizing = sizing
    }

    override fun androidx.compose.ui.platform.InspectorInfo.inspectableProperties() {
        name = "elementSizingMetadata"
    }
}

internal class TWElementSizingMetadataNode(var sizing: TWSizing) :
    androidx.compose.ui.Modifier.Node(), TWSizingMetadataNode {
    override val sizingDeclaration: TWSizingDeclaration
        get() = TWSizingDeclaration(elementBorderSizing(sizing))
}
