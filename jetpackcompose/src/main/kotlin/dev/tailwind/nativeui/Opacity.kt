package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.TraversableNode.Companion.TraverseDescendantsAction
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.node.traverseAncestors
import androidx.compose.ui.node.traverseDescendants
import androidx.compose.ui.platform.InspectorInfo

internal fun Modifier.opacityDeclaration(alpha: Float): Modifier = then(TWOpacityElement(alpha))

private data class TWOpacityElement(val alpha: Float) : ModifierNodeElement<TWOpacityNode>() {
    override fun create() = TWOpacityNode(alpha)
    override fun update(node: TWOpacityNode) { node.update(alpha) }
    override fun InspectorInfo.inspectableProperties() { name = "opacityPercent"; properties["alpha"] = alpha }
}
private object TWOpacityKey
private class TWOpacityNode(var alpha: Float) : DelegatingNode(), TraversableNode {
    override val traverseKey: Any get() = TWOpacityKey
    private var participating = false
    private val native = mutableListOf<Modifier.Node>()
    init {
        Modifier.groupOpacity(::effective).foldIn(Unit) { _, element ->
            check(element is ModifierNodeElement<*>)
            native.add(delegate(element.create()))
        }
    }
    private fun effective(): Float {
        val layout = requireLayoutCoordinates().parentLayoutCoordinates
        var first = true
        traverseAncestors(TWOpacityKey) { candidate ->
            if ((candidate as TWOpacityNode).participating && candidate.requireLayoutCoordinates().parentLayoutCoordinates === layout) first = false
            true
        }
        if (!first || !participating) return 1f
        var value = alpha
        traverseDescendants(TWOpacityKey) { candidate ->
            if (candidate.requireLayoutCoordinates().parentLayoutCoordinates !== layout) TraverseDescendantsAction.SkipSubtreeAndContinueTraversal
            else {
                if ((candidate as TWOpacityNode).participating) value = candidate.alpha
                TraverseDescendantsAction.ContinueTraversal
            }
        }
        return value
    }
    @Suppress("UNCHECKED_CAST")
    private fun refreshNative() {
        var index = 0
        Modifier.groupOpacity(::effective).foldIn(Unit) { _, element ->
            check(element is ModifierNodeElement<*>)
            (element as ModifierNodeElement<Modifier.Node>).update(native[index++])
        }
    }
    private fun refreshLayoutDeclarations() {
        val layout = requireLayoutCoordinates().parentLayoutCoordinates
        refreshNative()
        traverseAncestors(TWOpacityKey) { candidate ->
            if (candidate.requireLayoutCoordinates().parentLayoutCoordinates === layout) (candidate as TWOpacityNode).refreshNative()
            true
        }
        traverseDescendants(TWOpacityKey) { candidate ->
            if (candidate.requireLayoutCoordinates().parentLayoutCoordinates !== layout) TraverseDescendantsAction.SkipSubtreeAndContinueTraversal
            else { (candidate as TWOpacityNode).refreshNative(); TraverseDescendantsAction.ContinueTraversal }
        }
    }
    fun update(alpha: Float) {
        this.alpha = alpha
        if (isAttached) refreshLayoutDeclarations()
    }
    override fun onAttach() { participating = true; refreshLayoutDeclarations() }
    override fun onDetach() { participating = false; refreshLayoutDeclarations() }
}
