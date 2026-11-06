package dev.tailwind.nativeui

import androidx.compose.foundation.border as nativeBorder
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.node.LayoutAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.TraversableNode.Companion.TraverseDescendantsAction
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.node.traverseAncestors
import androidx.compose.ui.node.traverseDescendants
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.unit.dp

private fun nativeElement(modifier: Modifier): ModifierNodeElement<*> =
    requireNotNull(modifier.foldIn<ModifierNodeElement<*>?>(null) { previous, item ->
        check(previous == null && item is ModifierNodeElement<*>)
        item
    })

/** Native renderer factories own their nodes; no content is replayed or intercepted. */
private class NativeDecoration(private val owner: DecorationNode, modifier: Modifier, private var kind: Boolean) {
    private var native = owner.addNative(nativeElement(modifier).create())
    @Suppress("UNCHECKED_CAST")
    fun update(modifier: Modifier, nextKind: Boolean) {
        val element = nativeElement(modifier)
        if (nextKind != kind) {
            owner.removeNative(native)
            native = owner.addNative(element.create())
            kind = nextKind
        } else (element as ModifierNodeElement<Modifier.Node>).update(native)
    }
}

private abstract class DecorationNode : DelegatingNode(), TraversableNode, LayoutAwareModifierNode {
    fun addNative(node: Modifier.Node): Modifier.Node = delegate(node)
    fun removeNative(node: Modifier.Node) = undelegate(node)
    protected fun owned(exclude: DecorationNode? = null): List<DecorationNode> {
        val parent = requireLayoutCoordinates().parentLayoutCoordinates
        val before = mutableListOf<DecorationNode>()
        val after = mutableListOf<DecorationNode>()
        traverseAncestors(traverseKey) { candidate ->
            if (!candidate.node.isAttached || candidate.requireLayoutCoordinates().parentLayoutCoordinates !== parent) false
            else { before.add(candidate as DecorationNode); true }
        }
        traverseDescendants(traverseKey) { candidate ->
            if (!candidate.node.isAttached || candidate.requireLayoutCoordinates().parentLayoutCoordinates !== parent)
                TraverseDescendantsAction.SkipSubtreeAndContinueTraversal
            else { after.add(candidate as DecorationNode); TraverseDescendantsAction.ContinueTraversal }
        }
        return (before.asReversed() + this + after).filter { it !== exclude }
    }
    protected abstract fun refresh(exclude: DecorationNode? = null)
    override fun onAttach() = refresh()
    override fun onPlaced(coordinates: LayoutCoordinates) = refresh()
    override fun onDetach() = refresh(this)
    fun changed() { if (isAttached) refresh() }
}

private data class CornerFields(val topLeft: TW.Radius, val topRight: TW.Radius,
    val bottomRight: TW.Radius, val bottomLeft: TW.Radius) {
    fun shape(): Shape = TW.roundedShape(topLeft, topRight, bottomRight, bottomLeft)
    constructor(radius: TW.Radius) : this(radius, radius, radius, radius)
}
private object RadiusDeclarationKey
private data class RadiusElement(val corners: CornerFields) : ModifierNodeElement<RadiusNode>() {
    override fun create() = RadiusNode(corners)
    override fun update(node: RadiusNode) { node.corners = corners; node.changed() }
    override fun InspectorInfo.inspectableProperties() { name = "roundedDeclaration"; properties["corners"] = corners }
}
private class RadiusNode(var corners: CornerFields) : DecorationNode() {
    override val traverseKey: Any get() = RadiusDeclarationKey
    private fun layer(active: Boolean, selected: CornerFields) = Modifier.graphicsLayer {
        clip = active
        shape = selected.shape()
    }
    private val native = NativeDecoration(this, layer(false, corners), false)
    override fun refresh(exclude: DecorationNode?) {
        val nodes = owned(exclude).map { it as RadiusNode }
        val selected = nodes.lastOrNull()?.corners ?: return
        nodes.forEachIndexed { index, node -> node.native.update(node.layer(index == 0, selected), false) }
    }
}
internal fun Modifier.roundedDeclaration(radius: TW.Radius): Modifier = then(RadiusElement(CornerFields(radius)))

private data class BorderFields(val color: Color, val width: Float, val style: TW.LineStyle, val corners: CornerFields)
private object BorderDeclarationKey
private data class BorderElement(val fields: BorderFields) : ModifierNodeElement<BorderNode>() {
    override fun create() = BorderNode(fields)
    override fun update(node: BorderNode) { node.fields = fields; node.changed() }
    override fun InspectorInfo.inspectableProperties() { name = "borderDeclaration"; properties["border"] = fields }
}
private class BorderNode(var fields: BorderFields) : DecorationNode() {
    override val traverseKey: Any get() = BorderDeclarationKey
    private fun renderer(active: Boolean, selected: BorderFields): Pair<Modifier, Boolean> {
        val visible = active && selected.width > 0f && selected.style != TW.LineStyle.None
        return if (!visible || selected.style == TW.LineStyle.Solid) {
            Modifier.nativeBorder(if (visible) selected.width.dp else 0.dp,
                if (visible) selected.color else Color.Transparent, selected.corners.shape()) to false
        } else {
            // Keep the existing native cached outline renderer for non-solid borders.
            Modifier.outline(selected.color, selected.width, offset = -selected.width,
                radius = selected.corners.topLeft, style = selected.style) to true
        }
    }
    private val native = renderer(false, fields).let { NativeDecoration(this, it.first, it.second) }
    override fun refresh(exclude: DecorationNode?) {
        val nodes = owned(exclude).map { it as BorderNode }
        val selected = nodes.lastOrNull()?.fields ?: return
        nodes.forEachIndexed { index, node ->
            val renderer = node.renderer(index == 0, selected)
            node.native.update(renderer.first, renderer.second)
        }
    }
}
internal fun Modifier.borderDeclaration(color: Color, width: Float, radius: TW.Radius, style: TW.LineStyle): Modifier =
    then(BorderElement(BorderFields(color, width, style, CornerFields(radius))))
