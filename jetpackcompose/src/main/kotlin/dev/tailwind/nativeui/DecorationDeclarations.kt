package dev.tailwind.nativeui

import androidx.compose.foundation.background as nativeBackground
import androidx.compose.foundation.border as nativeBorder
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.LayoutAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.TraversableNode.Companion.TraverseDescendantsAction
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.node.traverseAncestors
import androidx.compose.ui.node.traverseDescendants
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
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
private object DecorationKey
private abstract class DecorationNode : DelegatingNode(), TraversableNode, LayoutAwareModifierNode {
    override val traverseKey: Any get() = DecorationKey
    fun addNative(node: Modifier.Node): Modifier.Node = delegate(node)
    fun removeNative(node: Modifier.Node) = undelegate(node)
    private fun owned(exclude: DecorationNode? = null): List<DecorationNode> {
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
    protected abstract fun resolve(nodes: List<DecorationNode>)
    private fun refresh(exclude: DecorationNode? = null) {
        val nodes = owned(exclude)
        nodes.forEach { it.resolve(nodes) }
    }
    override fun onAttach() = refresh()
    override fun onPlaced(coordinates: LayoutCoordinates) = refresh()
    override fun onDetach() = refresh(this)
    fun changed() { if (isAttached) refresh() }
}

private data class CornerFields(val topLeft: TW.Radius, val topRight: TW.Radius,
    val bottomRight: TW.Radius, val bottomLeft: TW.Radius) {
    fun shape(): Shape = if (listOf(topLeft, topRight, bottomRight, bottomLeft).all { it == TW.Radius.None }) RectangleShape
        else TW.roundedShape(topLeft, topRight, bottomRight, bottomLeft)
    constructor(radius: TW.Radius) : this(radius, radius, radius, radius)
}
private fun corners(nodes: List<DecorationNode>): CornerFields = nodes.fold(CornerFields(TW.Radius.None)) { value, node ->
    when (node) {
        is RadiusNode -> node.corners
        is BorderNode -> node.fields.corners ?: value
        else -> value
    }
}
private data class RadiusElement(val corners: CornerFields) : ModifierNodeElement<RadiusNode>() {
    override fun create() = RadiusNode(corners)
    override fun update(node: RadiusNode) { node.corners = corners; node.changed() }
    override fun InspectorInfo.inspectableProperties() { name = "roundedDeclaration"; properties["corners"] = corners }
}
private class RadiusNode(var corners: CornerFields) : DecorationNode() {
    override fun resolve(nodes: List<DecorationNode>) = Unit
}
internal fun Modifier.roundedDeclaration(radius: TW.Radius): Modifier =
    then(RadiusElement(CornerFields(radius))).then(OverflowBoundaryElement)

private data class BorderFields(val color: Color, val width: Float, val style: TW.LineStyle, val corners: CornerFields?)
private data class BorderElement(val fields: BorderFields) : ModifierNodeElement<BorderNode>() {
    override fun create() = BorderNode(fields)
    override fun update(node: BorderNode) { node.fields = fields; node.changed() }
    override fun InspectorInfo.inspectableProperties() { name = "borderDeclaration"; properties["border"] = fields }
}
private class BorderNode(var fields: BorderFields) : DecorationNode() {
    private fun renderer(active: Boolean, selected: BorderFields, corners: CornerFields): Pair<Modifier, Boolean> {
        val visible = active && selected.width > 0f && selected.style != TW.LineStyle.None
        return if (!visible || selected.style == TW.LineStyle.Solid) {
            Modifier.nativeBorder(if (visible) selected.width.dp else 0.dp,
                if (visible) selected.color else Color.Transparent, corners.shape()) to false
        } else Modifier.outline(selected.color, selected.width, offset = -selected.width,
            radius = corners.topLeft, style = selected.style) to true
    }
    private val native = renderer(false, fields, CornerFields(TW.Radius.None)).let { NativeDecoration(this, it.first, it.second) }
    override fun resolve(nodes: List<DecorationNode>) {
        val declarations = nodes.filterIsInstance<BorderNode>()
        val selected = declarations.last().fields
        val renderer = renderer(declarations.first() === this, selected, corners(nodes))
        native.update(renderer.first, renderer.second)
    }
}
internal fun Modifier.borderDeclaration(color: Color, width: Float, radius: TW.Radius?, style: TW.LineStyle): Modifier =
    then(BorderElement(BorderFields(color, width, style, radius?.let(::CornerFields)))).then(OverflowBoundaryElement)

private data class BackgroundElement(val cached: Boolean, val factory: (Shape) -> Modifier) : ModifierNodeElement<BackgroundNode>() {
    override fun create() = BackgroundNode(cached, factory)
    override fun update(node: BackgroundNode) { node.cached = cached; node.factory = factory; node.changed() }
    override fun InspectorInfo.inspectableProperties() { name = "backgroundDecoration" }
}
private class BackgroundNode(var cached: Boolean, var factory: (Shape) -> Modifier) : DecorationNode() {
    private val native = NativeDecoration(this, factory(RectangleShape), cached)
    override fun resolve(nodes: List<DecorationNode>) { native.update(factory(corners(nodes).shape()), cached) }
}
internal fun Modifier.radiusAwareBackground(cached: Boolean = true, factory: (Shape) -> Modifier): Modifier =
    then(BackgroundElement(cached, factory)).then(OverflowBoundaryElement)
internal fun Modifier.backgroundDeclaration(color: Color): Modifier = radiusAwareBackground(false) { Modifier.nativeBackground(color, it) }

private data class OverflowElement(val hidden: Boolean) : ModifierNodeElement<OverflowNode>() {
    override fun create() = OverflowNode(hidden)
    override fun update(node: OverflowNode) { node.hidden = hidden; node.changed() }
    override fun InspectorInfo.inspectableProperties() { name = "overflowDecoration"; properties["hidden"] = hidden }
}
private class OverflowNode(var hidden: Boolean) : DecorationNode() {
    override fun resolve(nodes: List<DecorationNode>) = Unit
}
internal fun Modifier.overflowDeclaration(hidden: Boolean = true): Modifier = then(OverflowElement(hidden)).then(OverflowBoundaryElement)

/** The final owned boundary clips original content, leaving owned decoration outside it. */
private data object OverflowBoundaryElement : ModifierNodeElement<OverflowBoundaryNode>() {
    override fun create() = OverflowBoundaryNode()
    override fun update(node: OverflowBoundaryNode) { node.changed() }
    override fun InspectorInfo.inspectableProperties() { name = "decorationContentBoundary" }
}
private class OverflowBoundaryNode : DecorationNode() {
    private fun layer(active: Boolean, shape: Shape) = Modifier.graphicsLayer { clip = active; this.shape = shape }
    private val native = NativeDecoration(this, layer(false, RectangleShape), false)
    override fun resolve(nodes: List<DecorationNode>) {
        val active = nodes.filterIsInstance<OverflowBoundaryNode>().lastOrNull() === this && nodes.filterIsInstance<OverflowNode>().lastOrNull()?.hidden == true
        val border = nodes.filterIsInstance<BorderNode>().lastOrNull()?.fields
        val width = border?.takeUnless { it.style == TW.LineStyle.None }?.width ?: 0f
        val shape = corners(nodes).shape()
        native.update(layer(active, if (width > 0) PaddingCurve(shape, width) else shape), false)
    }
}
private data class PaddingCurve(val outer: Shape, val border: Float) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
        val inset = border * density.density
        val rect = Rect(minOf(inset, size.width), minOf(inset, size.height), maxOf(minOf(inset, size.width), size.width - inset), maxOf(minOf(inset, size.height), size.height - inset))
        return when (val outline = outer.createOutline(size, layoutDirection, density)) {
            is Outline.Rectangle -> Outline.Rectangle(rect)
            is Outline.Rounded -> {
                val r = outline.roundRect
                fun corner(value: CornerRadius) = CornerRadius((value.x - inset).coerceAtLeast(0f), (value.y - inset).coerceAtLeast(0f))
                Outline.Rounded(RoundRect(rect.left, rect.top, rect.right, rect.bottom, corner(r.topLeftCornerRadius), corner(r.topRightCornerRadius), corner(r.bottomRightCornerRadius), corner(r.bottomLeftCornerRadius)))
            }
            is Outline.Generic -> error("Owned corner geometry must remain a native rounded rectangle")
        }
    }
}
