package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp

/** Authored records belong to the common element owner, never to a child layout. */
internal sealed interface TWElementDecorationOperation {
    data class Background(val color: Color) : TWElementDecorationOperation

    data class BackgroundColor(val paint: TWElementBackgroundColor) : TWElementDecorationOperation

    data class BackgroundLayer(val paint: TWElementBackgroundLayer) : TWElementDecorationOperation

    data class Corners(val targets: Set<TWCorner>, val radius: TW.Radius) :
        TWElementDecorationOperation

    data class Border(
        val edges: Set<TW.Edge>?,
        val side: TWBorderSide,
        val radius: TW.Radius? = null,
    ) : TWElementDecorationOperation

    data class Outline(
        val color: Color,
        val width: Float,
        val offset: Float,
        val radius: TW.Radius?,
        val style: TW.LineStyle,
    ) : TWElementDecorationOperation

    data class Ring(
        val color: Color,
        val width: Float,
        val inset: Boolean,
        val radius: TW.Radius?,
    ) : TWElementDecorationOperation

    data class OuterShadow(val parameters: TWElementBoxShadowParameters) :
        TWElementDecorationOperation

    data class InsetShadow(val parameters: TWElementBoxShadowParameters) :
        TWElementDecorationOperation

    data class Overflow(val hidden: Boolean) : TWElementDecorationOperation

    data object ReplacedContent : TWElementDecorationOperation
}

/** Empty layers clear the channel; null means there was no declaration. */
internal data class TWElementBoxShadowParameters(
    val layers: List<TW.ShadowLayer>,
    val color: Color,
    val radiusOverride: TW.Radius? = null,
)

internal data class TWElementDecorationState(
    val background: TWElementBackgroundColor?,
    val backgroundLayer: TWElementBackgroundLayer?,
    val cornerRadii: List<TW.Radius>,
    val border: List<TWBorderSideDeclaration>,
    val outline: TWElementDecorationOperation.Outline?,
    val outerRing: TWElementDecorationOperation.Ring?,
    val insetRing: TWElementDecorationOperation.Ring?,
    val outerShadow: TWElementBoxShadowParameters?,
    val insetShadow: TWElementBoxShadowParameters?,
    val overflowHidden: Boolean,
    val replacedContent: Boolean = false,
) {
    fun shape(): Shape =
        if (cornerRadii.all { it == TW.Radius.None }) RectangleShape
        else TW.roundedShape(cornerRadii[0], cornerRadii[1], cornerRadii[2], cornerRadii[3])

    /** None removes layout width as well as paint; undeclared border remains distinct. */
    fun borderInsets(direction: LayoutDirection): TWBoxInsets? {
        if (border.isEmpty()) return null
        val values =
            border.resolveElementSides(direction).map {
                if (it.style == TW.LineStyle.None) 0.dp else it.width.dp
            }
        return TWBoxInsets(values[0], values[1], values[2], values[3])
    }
}

internal fun List<TWElementDecorationOperation>.resolveElementDecorations(
    direction: LayoutDirection,
): TWElementDecorationState {
    var background: TWElementBackgroundColor? = null
    var backgroundLayer: TWElementBackgroundLayer? = null
    val corners = MutableList(4) { TW.Radius.None }
    val border = mutableListOf<TWBorderSideDeclaration>()
    var outline: TWElementDecorationOperation.Outline? = null
    var outerRing: TWElementDecorationOperation.Ring? = null
    var insetRing: TWElementDecorationOperation.Ring? = null
    var outer: TWElementBoxShadowParameters? = null
    var inset: TWElementBoxShadowParameters? = null
    var overflow = false
    var replaced = false
    fun setCorner(target: TWCorner, radius: TW.Radius) {
        val index =
            when (target) {
                TWCorner.TL -> 0
                TWCorner.TR -> 1
                TWCorner.BR -> 2
                TWCorner.BL -> 3
                TWCorner.SS -> if (direction == LayoutDirection.Ltr) 0 else 1
                TWCorner.SE -> if (direction == LayoutDirection.Ltr) 1 else 0
                TWCorner.EE -> if (direction == LayoutDirection.Ltr) 2 else 3
                TWCorner.ES -> if (direction == LayoutDirection.Ltr) 3 else 2
            }
        corners[index] = radius
    }
    for (operation in this) when (operation) {
        is TWElementDecorationOperation.Background ->
            background = TWElementBackgroundColor(operation.color, TWElementBackgroundBoxes())
        is TWElementDecorationOperation.BackgroundColor -> background = operation.paint
        is TWElementDecorationOperation.BackgroundLayer -> backgroundLayer = operation.paint
        is TWElementDecorationOperation.Corners ->
            operation.targets.forEach { setCorner(it, operation.radius) }
        is TWElementDecorationOperation.Border -> {
            border.add(TWBorderSideDeclaration(operation.edges, operation.side))
            operation.radius?.let { radius ->
                for (index in corners.indices) corners[index] = radius
            }
        }
        is TWElementDecorationOperation.OuterShadow -> outer = operation.parameters
        is TWElementDecorationOperation.Outline -> outline = operation
        is TWElementDecorationOperation.Ring ->
            if (operation.inset) insetRing = operation else outerRing = operation
        is TWElementDecorationOperation.InsetShadow -> inset = operation.parameters
        is TWElementDecorationOperation.Overflow -> overflow = operation.hidden
        TWElementDecorationOperation.ReplacedContent -> replaced = true
    }
    return TWElementDecorationState(
        background,
        backgroundLayer,
        corners.toList(),
        border.toList(),
        outline,
        outerRing,
        insetRing,
        outer,
        inset,
        overflow,
        replaced,
    )
}

/** Same source-order physical/logical field reduction as the native border painter. */
internal fun List<TWBorderSideDeclaration>.resolveElementSides(
    direction: LayoutDirection,
): List<TWBorderSide> {
    val result = MutableList(4) { TWBorderSide(Color.Transparent, 0f, TW.LineStyle.None) }
    for (record in this) {
        if (record.edges == null) for (index in result.indices) result[index] = record.side
        else
            for (edge in record.edges) {
                val index =
                    when (edge) {
                        TW.Edge.Top -> 0
                        TW.Edge.Right -> 1
                        TW.Edge.Bottom -> 2
                        TW.Edge.Left -> 3
                        TW.Edge.Start -> if (direction == LayoutDirection.Ltr) 3 else 1
                        TW.Edge.End -> if (direction == LayoutDirection.Ltr) 1 else 3
                    }
                result[index] = record.side
            }
    }
    return result
}
