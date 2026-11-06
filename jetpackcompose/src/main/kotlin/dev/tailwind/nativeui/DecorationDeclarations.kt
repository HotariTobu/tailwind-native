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
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.LayoutAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.TraversableNode.Companion.TraverseDescendantsAction
import androidx.compose.ui.node.traverseAncestors
import androidx.compose.ui.node.traverseDescendants
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp

// This reads an existing element; it is not a Modifier factory.
@Suppress("ModifierFactoryExtensionFunction", "ModifierFactoryReturnType")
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
    private var placedCoordinates: LayoutCoordinates? = null
    private var participating = false
    private fun coordinates(): LayoutCoordinates? = placedCoordinates?.takeIf { it.isAttached }
    fun addNative(node: Modifier.Node): Modifier.Node = delegate(node)
    fun removeNative(node: Modifier.Node) = undelegate(node)
    private fun owned(exclude: DecorationNode? = null): List<DecorationNode> {
        val own = coordinates() ?: return emptyList()
        val parent = own.parentLayoutCoordinates
        val before = mutableListOf<DecorationNode>()
        val after = mutableListOf<DecorationNode>()
        traverseAncestors(traverseKey) { candidate ->
            val decoration = candidate as DecorationNode
            val coordinates = decoration.coordinates()
            if (coordinates != null && coordinates.parentLayoutCoordinates !== parent) false
            else { if (decoration.participating && coordinates != null) before.add(decoration); true }
        }
        traverseDescendants(traverseKey) { candidate ->
            val decoration = candidate as DecorationNode
            val coordinates = decoration.coordinates()
            if (coordinates != null && coordinates.parentLayoutCoordinates !== parent)
                TraverseDescendantsAction.SkipSubtreeAndContinueTraversal
            else { if (decoration.participating && coordinates != null) after.add(decoration); TraverseDescendantsAction.ContinueTraversal }
        }
        return (before.asReversed() + this + after).filter { it !== exclude }
    }
    protected abstract fun resolve(nodes: List<DecorationNode>)
    private fun refresh(exclude: DecorationNode? = null) {
        val nodes = owned(exclude)
        nodes.forEach { it.resolve(nodes) }
    }
    override fun onAttach() { participating = true }
    override fun onPlaced(coordinates: LayoutCoordinates) { placedCoordinates = coordinates; refresh() }
    override fun onDetach() { participating = false; refresh(this); placedCoordinates = null }
    fun changed() { if (isAttached && participating) refresh() }
}

private data class CornerFields(val topLeft: TW.Radius, val topRight: TW.Radius,
    val bottomRight: TW.Radius, val bottomLeft: TW.Radius) {
    fun shape(): Shape = if (listOf(topLeft, topRight, bottomRight, bottomLeft).all { it == TW.Radius.None }) RectangleShape
        else TW.roundedShape(topLeft, topRight, bottomRight, bottomLeft)
    constructor(radius: TW.Radius) : this(radius, radius, radius, radius)
}
internal enum class TWCorner { TL, TR, BR, BL, SS, SE, EE, ES }
private val physicalCorners = setOf(TWCorner.TL, TWCorner.TR, TWCorner.BR, TWCorner.BL)
private data class CornerDeclaration(val targets: Set<TWCorner>, val radius: TW.Radius)
private data class CornerShape(val declarations: List<CornerDeclaration>) : Shape {
    fun fields(direction: LayoutDirection): CornerFields {
        val values = MutableList(4) { TW.Radius.None }
        for (declaration in declarations) for (target in declaration.targets) {
            val index = when (target) {
                TWCorner.TL -> 0; TWCorner.TR -> 1; TWCorner.BR -> 2; TWCorner.BL -> 3
                TWCorner.SS -> if (direction == LayoutDirection.Ltr) 0 else 1
                TWCorner.SE -> if (direction == LayoutDirection.Ltr) 1 else 0
                TWCorner.EE -> if (direction == LayoutDirection.Ltr) 2 else 3
                TWCorner.ES -> if (direction == LayoutDirection.Ltr) 3 else 2
            }
            values[index] = declaration.radius
        }
        return CornerFields(values[0], values[1], values[2], values[3])
    }
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline =
        fields(layoutDirection).shape().createOutline(size, layoutDirection, density)
}
private fun corners(nodes: List<DecorationNode>): CornerShape = CornerShape(nodes.mapNotNull { node ->
    when (node) {
        is RadiusNode -> node.declaration
        is BorderNode -> node.fields.corners?.let { CornerDeclaration(physicalCorners, it.topLeft) }
        else -> null
    }
})
private data class RadiusElement(val declaration: CornerDeclaration) : ModifierNodeElement<RadiusNode>() {
    override fun create() = RadiusNode(declaration)
    override fun update(node: RadiusNode) { node.declaration = declaration; node.changed() }
    override fun InspectorInfo.inspectableProperties() { name = "roundedDeclaration"; properties["corners"] = declaration }
}
private class RadiusNode(var declaration: CornerDeclaration) : DecorationNode() {
    override fun resolve(nodes: List<DecorationNode>) = Unit
}
internal fun Modifier.roundedDeclaration(radius: TW.Radius, targets: Set<TWCorner> = physicalCorners): Modifier =
    then(RadiusElement(CornerDeclaration(targets, radius))).then(OverflowBoundaryElement)

private data class BorderFields(val color: Color, val width: Float, val style: TW.LineStyle, val corners: CornerFields?, val edges: Set<TW.Edge>? = null)
private data class BorderElement(val fields: BorderFields) : ModifierNodeElement<BorderNode>() {
    override fun create() = BorderNode(fields)
    override fun update(node: BorderNode) { node.fields = fields; node.changed() }
    override fun InspectorInfo.inspectableProperties() { name = "borderDeclaration"; properties["border"] = fields }
}
private class BorderNode(var fields: BorderFields) : DecorationNode() {
    private fun renderer(active: Boolean, declarations: List<BorderFields>, corners: CornerShape): Pair<Modifier, Boolean> {
        val uniform = declarations.lastOrNull()?.takeIf { it.edges == null }
        if (uniform != null || !active) {
            val selected = uniform ?: fields
            val visible = active && selected.width > 0f && selected.style != TW.LineStyle.None
            return if (!visible || selected.style == TW.LineStyle.Solid) {
                Modifier.nativeBorder(if (visible) selected.width.dp else 0.dp,
                    if (visible) selected.color else Color.Transparent, corners) to false
            } else Modifier.borderShapeStroke(selected.color, selected.width, corners, selected.style) to true
        }
        val records = declarations.map { TWBorderSideDeclaration(it.edges, TWBorderSide(it.color, it.width, it.style)) }
        return Modifier.borderSideStroke(records, corners) to true
    }
    private val native = renderer(false, listOf(fields), CornerShape(emptyList())).let { NativeDecoration(this, it.first, it.second) }
    private var lastFields: List<BorderFields>? = null
    private var lastCorners: CornerShape? = null
    private var lastActive: Boolean? = null
    override fun resolve(nodes: List<DecorationNode>) {
        val declarations = nodes.filterIsInstance<BorderNode>()
        val selected = declarations.map { it.fields }
        val active = declarations.first() === this
        val corners = corners(nodes)
        if (lastFields != selected || lastCorners != corners || lastActive != active) {
            val renderer = renderer(active, selected, corners)
            native.update(renderer.first, renderer.second)
            lastFields = selected; lastCorners = corners; lastActive = active
        }
    }
}
internal fun Modifier.borderDeclaration(color: Color, width: Float, radius: TW.Radius?, style: TW.LineStyle,
    edges: Set<TW.Edge>? = null): Modifier =
    then(BorderElement(BorderFields(color, width, style, radius?.let(::CornerFields), edges))).then(OverflowBoundaryElement)

private data class BackgroundElement(val cached: Boolean, val factory: (Shape) -> Modifier) : ModifierNodeElement<BackgroundNode>() {
    override fun create() = BackgroundNode(cached, factory)
    override fun update(node: BackgroundNode) { node.cached = cached; node.factory = factory; node.changed() }
    override fun InspectorInfo.inspectableProperties() { name = "backgroundDecoration" }
}
private class BackgroundNode(var cached: Boolean, var factory: (Shape) -> Modifier) : DecorationNode() {
    private val native = NativeDecoration(this, factory(RectangleShape), cached)
    private var lastFactory: ((Shape) -> Modifier)? = null
    private var lastCorners: CornerShape? = null
    private var lastCached: Boolean? = null
    override fun resolve(nodes: List<DecorationNode>) {
        val corners = corners(nodes)
        if (lastFactory !== factory || lastCorners != corners || lastCached != cached) {
            native.update(factory(corners), cached)
            lastFactory = factory; lastCorners = corners; lastCached = cached
        }
    }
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
    private fun Modifier.overflowLayer(active: Boolean, shape: Shape): Modifier = graphicsLayer { clip = active; this.shape = shape }
    private val native = NativeDecoration(this, Modifier.overflowLayer(false, RectangleShape), false)
    override fun resolve(nodes: List<DecorationNode>) {
        val active = nodes.filterIsInstance<OverflowBoundaryNode>().lastOrNull() === this && nodes.filterIsInstance<OverflowNode>().lastOrNull()?.hidden == true
        val declarations = nodes.filterIsInstance<BorderNode>().map { it.fields }.map {
            TWBorderSideDeclaration(it.edges, TWBorderSide(it.color, it.width, it.style))
        }
        val shape = corners(nodes)
        native.update(Modifier.overflowLayer(active, TWBorderPaddingShape(shape, declarations)), false)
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

/** Non-solid borders use native outline strokes, clipped only in their own paint pass. */
private fun Modifier.borderShapeStroke(color: Color, width: Float, shape: Shape, style: TW.LineStyle): Modifier = drawWithCache {
    val pixels=TWBorderSide(color,width,style).pixels(density)
    val halfMinimum=size.minDimension.toDouble()/2
    val collapsed=if(style==TW.LineStyle.Double) pixels*5/6>=halfMinimum else pixels/2>=halfMinimum
    if(collapsed) return@drawWithCache sideBorderDrawResult(
        listOf(TWBorderSideDeclaration(null,TWBorderSide(color,width,style))),shape)
    val outer = shape.createOutline(size, layoutDirection, this)
    val clip = Path().apply {
        when (outer) {
            is Outline.Rectangle -> addRect(outer.rect)
            is Outline.Rounded -> addRoundRect(outer.roundRect)
            is Outline.Generic -> addPath(outer.path)
        }
    }
    val stroke = width * density
    val effect = when (style) {
        TW.LineStyle.Dashed -> PathEffect.dashPathEffect(floatArrayOf(stroke * 3, stroke * 3))
        TW.LineStyle.Dotted -> PathEffect.dashPathEffect(floatArrayOf(0f, stroke * 2))
        else -> null
    }
    val cap = if (style == TW.LineStyle.Dotted) StrokeCap.Round else StrokeCap.Butt
    val bands = if (style == TW.LineStyle.Double) listOf(width / 6 to stroke / 3, width * 5 / 6 to stroke / 3)
        else listOf(width / 2 to stroke)
    val outlines = bands.mapNotNull { (inset, thickness) ->
        if (size.width <= inset * density * 2 || size.height <= inset * density * 2) null
        else PaddingCurve(shape, inset).createOutline(size, layoutDirection, this) to thickness
    }
    onDrawWithContent {
        drawContent()
        clipPath(clip) { for ((outline, thickness) in outlines) drawOutline(outline, color, style = Stroke(thickness, cap = cap, pathEffect = effect)) }
    }
}
