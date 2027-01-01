package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusProperties
import androidx.compose.ui.focus.FocusPropertiesModifierNode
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
import androidx.compose.ui.node.invalidateMeasurement
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.semantics.SemanticsPropertyReceiver
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth

/**
 * Retains native children, excluding them from display-aware Layout measure policies.
 * TW.flexLayout, TW.grid, and TW.columns honor this automatically; in standard containers
 * (Row/Column/Box) hidden items measure 0×0 without allocating a graphics layer when visible.
 */
public fun Modifier.displayNone(hidden: Boolean = true): Modifier =
    foldIn<Modifier>(Modifier) { result, element ->
            if (element is TWDisplayElement) result else result.then(element)
        }
        .then(TWDisplayElement(hidden))

private data class TWDisplayElement(val hidden: Boolean) : ModifierNodeElement<TWDisplayNode>() {
    override fun create() = TWDisplayNode(hidden)

    override fun update(node: TWDisplayNode) {
        if (node.hidden != hidden) {
            node.hidden = hidden
            node.invalidateMeasurement()
        }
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
        if (hidden) {
            return layout(constraints.constrainWidth(0), constraints.constrainHeight(0)) {}
        }
        val child = measurable.measure(constraints)
        return layout(child.width, child.height) { child.place(0, 0) }
    }

    override fun IntrinsicMeasureScope.minIntrinsicWidth(
        measurable: IntrinsicMeasurable,
        height: Int,
    ): Int = if (hidden) 0 else measurable.minIntrinsicWidth(height)

    override fun IntrinsicMeasureScope.maxIntrinsicWidth(
        measurable: IntrinsicMeasurable,
        height: Int,
    ): Int = if (hidden) 0 else measurable.maxIntrinsicWidth(height)

    override fun IntrinsicMeasureScope.minIntrinsicHeight(
        measurable: IntrinsicMeasurable,
        width: Int,
    ): Int = if (hidden) 0 else measurable.minIntrinsicHeight(width)

    override fun IntrinsicMeasureScope.maxIntrinsicHeight(
        measurable: IntrinsicMeasurable,
        width: Int,
    ): Int = if (hidden) 0 else measurable.maxIntrinsicHeight(width)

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
public fun MeasurePolicy.displayAware(): MeasurePolicy = DisplayAwareMeasurePolicy(this)

private data class DisplayAwareMeasurePolicy(private val base: MeasurePolicy) : MeasurePolicy {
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
