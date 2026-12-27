package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusPropertiesModifierNode
import androidx.compose.ui.focus.invalidateFocusProperties
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.SemanticsModifierNode
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.TraversableNode.Companion.TraverseDescendantsAction
import androidx.compose.ui.node.invalidateSemantics
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.node.traverseAncestors
import androidx.compose.ui.node.traverseDescendants
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection

private val emptyClip = object : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density) = Outline.Rectangle(Rect.Zero)
}

/** Visibility declarations share their first position on the same native layout. */
fun Modifier.invisible(hidden: Boolean = true): Modifier = then(TWVisibilityElement(hidden))

private fun Modifier.visibilityModifiers(hidden: () -> Boolean): Modifier = graphicsLayer {
    val value = hidden()
    alpha = if (value) 0f else 1f
    clip = value
    shape = emptyClip
}.focusProperties { if (hidden()) canFocus = false }
    .semantics { if (hidden()) hideFromAccessibility() }

private data class TWVisibilityElement(val hidden: Boolean) : ModifierNodeElement<TWVisibilityNode>() {
    override fun create() = TWVisibilityNode(hidden)
    override fun update(node: TWVisibilityNode) { node.update(hidden) }
    override fun InspectorInfo.inspectableProperties() { name = "invisible"; properties["hidden"] = hidden }
}
private object TWVisibilityKey
private class TWVisibilityNode(var hidden: Boolean) : DelegatingNode(), TraversableNode {
    override val traverseKey: Any get() = TWVisibilityKey
    private var participating = false
    private val native = mutableListOf<Modifier.Node>()
    init {
        Modifier.visibilityModifiers(::effective).foldIn(Unit) { _, element ->
            check(element is ModifierNodeElement<*>)
            native.add(delegate(element.create()))
        }
    }
    private fun effective(): Boolean {
        val layout = requireLayoutCoordinates().parentLayoutCoordinates
        var first = true
        traverseAncestors(TWVisibilityKey) { candidate ->
            if ((candidate as TWVisibilityNode).participating && candidate.requireLayoutCoordinates().parentLayoutCoordinates === layout) first = false
            true
        }
        if (!first || !participating) return false
        var value = hidden
        traverseDescendants(TWVisibilityKey) { candidate ->
            if (candidate.requireLayoutCoordinates().parentLayoutCoordinates !== layout) TraverseDescendantsAction.SkipSubtreeAndContinueTraversal
            else {
                if ((candidate as TWVisibilityNode).participating) value = candidate.hidden
                TraverseDescendantsAction.ContinueTraversal
            }
        }
        return value
    }
    @Suppress("UNCHECKED_CAST")
    private fun refreshNative() {
        var index = 0
        Modifier.visibilityModifiers(::effective).foldIn(Unit) { _, element ->
            check(element is ModifierNodeElement<*>)
            val node = native[index++]
            (element as ModifierNodeElement<Modifier.Node>).update(node)
            (node as? FocusPropertiesModifierNode)?.invalidateFocusProperties()
            (node as? SemanticsModifierNode)?.invalidateSemantics()
        }
    }
    private fun refreshLayoutDeclarations() {
        val layout = requireLayoutCoordinates().parentLayoutCoordinates
        refreshNative()
        traverseAncestors(TWVisibilityKey) { candidate ->
            if (candidate.requireLayoutCoordinates().parentLayoutCoordinates === layout) (candidate as TWVisibilityNode).refreshNative()
            true
        }
        traverseDescendants(TWVisibilityKey) { candidate ->
            if (candidate.requireLayoutCoordinates().parentLayoutCoordinates !== layout) TraverseDescendantsAction.SkipSubtreeAndContinueTraversal
            else { (candidate as TWVisibilityNode).refreshNative(); TraverseDescendantsAction.ContinueTraversal }
        }
    }
    fun update(hidden: Boolean) {
        this.hidden = hidden
        if (isAttached) refreshLayoutDeclarations()
    }
    override fun onAttach() { participating = true; refreshLayoutDeclarations() }
    override fun onDetach() { participating = false; refreshLayoutDeclarations() }
}
