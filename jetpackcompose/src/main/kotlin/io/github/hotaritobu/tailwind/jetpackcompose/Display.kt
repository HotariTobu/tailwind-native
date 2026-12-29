package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusProperties
import androidx.compose.ui.focus.FocusPropertiesModifierNode
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.ParentDataModifierNode
import androidx.compose.ui.node.SemanticsModifierNode
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.semantics.SemanticsPropertyReceiver
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection

private val displayEmptyClip =
    object : Shape {
        override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density) =
            Outline.Rectangle(Rect.Zero)
    }

/**
 * Retains native children, excluding them from display-aware Layout measure policies. TW.flexLayout
 * and TW.grid honor this automatically; ordinary Row/Column do not remove their gaps.
 */
fun Modifier.displayNone(hidden: Boolean = true): Modifier =
    foldIn<Modifier>(Modifier) { result, element ->
            if (element is TWDisplayElement) result else result.then(element)
        }
        .then(TWDisplayElement(hidden))

private data class TWDisplayElement(val hidden: Boolean) : ModifierNodeElement<TWDisplayNode>() {
    override fun create() = TWDisplayNode(hidden)

    override fun update(node: TWDisplayNode) {
        node.hidden = hidden
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "displayNone"
        properties["hidden"] = hidden
    }
}

private class TWDisplayNode(var hidden: Boolean) :
    Modifier.Node(),
    ParentDataModifierNode,
    LayoutModifierNode,
    SemanticsModifierNode,
    FocusPropertiesModifierNode {
    override fun Density.modifyParentData(parentData: Any?): Any? {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        return (parentData ?: TWLayoutData()).copy(displayNone = hidden)
    }

    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): MeasureResult {
        val child = measurable.measure(constraints)
        return layout(child.width, child.height) {
            child.placeWithLayer(0, 0) {
                alpha = if (hidden) 0f else 1f
                clip = hidden
                shape = displayEmptyClip
            }
        }
    }

    override fun SemanticsPropertyReceiver.applySemantics() {
        if (hidden) hideFromAccessibility()
    }

    override fun applyFocusProperties(focusProperties: FocusProperties) {
        if (hidden) focusProperties.canFocus = false
    }
}

/**
 * Filters retained children before measurement, intrinsics, baseline alignment, gaps and
 * auto-placement.
 */
fun MeasurePolicy.displayAware(): MeasurePolicy {
    val base = this
    return object : MeasurePolicy {
        override fun MeasureScope.measure(
            measurables: List<Measurable>,
            constraints: Constraints,
        ): MeasureResult =
            with(base) {
                measure(
                    measurables.filter { (it.parentData as? TWLayoutData)?.displayNone != true },
                    constraints,
                )
            }

        override fun IntrinsicMeasureScope.minIntrinsicWidth(
            measurables: List<IntrinsicMeasurable>,
            height: Int,
        ): Int =
            with(base) {
                minIntrinsicWidth(
                    measurables.filter { (it.parentData as? TWLayoutData)?.displayNone != true },
                    height,
                )
            }

        override fun IntrinsicMeasureScope.maxIntrinsicWidth(
            measurables: List<IntrinsicMeasurable>,
            height: Int,
        ): Int =
            with(base) {
                maxIntrinsicWidth(
                    measurables.filter { (it.parentData as? TWLayoutData)?.displayNone != true },
                    height,
                )
            }

        override fun IntrinsicMeasureScope.minIntrinsicHeight(
            measurables: List<IntrinsicMeasurable>,
            width: Int,
        ): Int =
            with(base) {
                minIntrinsicHeight(
                    measurables.filter { (it.parentData as? TWLayoutData)?.displayNone != true },
                    width,
                )
            }

        override fun IntrinsicMeasureScope.maxIntrinsicHeight(
            measurables: List<IntrinsicMeasurable>,
            width: Int,
        ): Int =
            with(base) {
                maxIntrinsicHeight(
                    measurables.filter { (it.parentData as? TWLayoutData)?.displayNone != true },
                    width,
                )
            }
    }
}
