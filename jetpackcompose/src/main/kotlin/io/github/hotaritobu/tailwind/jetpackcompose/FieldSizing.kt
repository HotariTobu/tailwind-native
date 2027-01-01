package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.ObserverModifierNode
import androidx.compose.ui.node.invalidateMeasurement
import androidx.compose.ui.node.observeReads
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.resolveDefaults
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.constrainWidth
import kotlin.math.ceil

/**
 * Changes the intrinsic preference of an original native text editor.
 *
 * Publish the editor's public onTextLayout result in snapshot state. For a decorated
 * BasicTextField, apply this to a standard Box containing the original innerTextField inside
 * decorationBox/decorator. The outer native decoration then measures its own placeholder, padding
 * and icons; no decoration dimensions or text are inferred. Explicit width utilities take
 * precedence over this preference. Fixed, inactive and initially null sources retain native
 * measurement and the attached editor's state.
 */
public fun Modifier.fieldSizing(
    mode: TW.FieldSizing,
    layout: TextLayoutResult? = null,
    active: Boolean = true,
): Modifier {
    if (!active && foldIn(false) { found, element -> found || element is FieldSizingElement })
        return this
    val next = FieldSizingElement(mode, layout, active)
    var inserted = false
    val chain =
        foldIn<Modifier>(Modifier) { result, element ->
            if (element is FieldSizingElement) {
                if (inserted) result
                else {
                    inserted = true
                    result.then(next)
                }
            } else result.then(element)
        }
    return if (inserted) chain else chain.then(next)
}

public fun Modifier.fieldSizingContent(
    layout: TextLayoutResult?,
    active: Boolean = true,
): Modifier = fieldSizing(TW.FieldSizing.Content, layout, active)

public fun Modifier.fieldSizingFixed(active: Boolean = true): Modifier =
    fieldSizing(TW.FieldSizing.Fixed, active = active)

private data class FieldSizingDeclaration(
    val hasWidth: Boolean = false,
    val minWidth: Dp? = null,
    val maxWidth: Dp? = null,
)

private class FieldSizingElement(
    val mode: TW.FieldSizing,
    val source: TextLayoutResult?,
    val active: Boolean,
) : ModifierNodeElement<FieldSizingNode>() {
    val defaults = source?.layoutInput?.let { resolveDefaults(it.style, it.layoutDirection) }

    override fun create() = FieldSizingNode(this)

    override fun update(node: FieldSizingNode) {
        node.update(this)
    }

    override fun androidx.compose.ui.platform.InspectorInfo.inspectableProperties() {
        name = "fieldSizing"
        properties["mode"] = mode
        properties["active"] = active
    }

    override fun equals(other: Any?): Boolean {
        if (
            other !is FieldSizingElement ||
                mode != other.mode ||
                active != other.active ||
                defaults != other.defaults
        )
            return false
        if (source === other.source) return true
        val a = source?.layoutInput ?: return false
        val b = other.source?.layoutInput ?: return false
        return a.text == b.text &&
            a.style == b.style &&
            a.density == b.density &&
            a.layoutDirection == b.layoutDirection &&
            a.softWrap == b.softWrap &&
            a.placeholders == b.placeholders &&
            a.fontFamilyResolver === b.fontFamilyResolver
    }

    override fun hashCode(): Int {
        val input = source?.layoutInput
        var hash = mode.hashCode()
        for (part in
            listOf(
                active,
                defaults,
                input?.text,
                input?.style,
                input?.density,
                input?.layoutDirection,
                input?.softWrap,
                input?.placeholders,
                System.identityHashCode(input?.fontFamilyResolver),
            )) hash = hash * 31 + part.hashCode()
        return hash
    }
}

private class FieldSizingNode(private var value: FieldSizingElement) :
    Modifier.Node(), LayoutModifierNode, ObserverModifierNode {
    private var preferred: Int? = null
    private var minimum: Int? = null
    private var measured = false

    fun update(next: FieldSizingElement) {
        if (value != next) {
            measured = false
            if (isAttached) invalidateMeasurement()
        }
        value = next
    }

    override fun onObservedReadsChanged() {
        measured = false
        invalidateMeasurement()
    }

    private fun declaration(): FieldSizingDeclaration {
        val owned = ownedSizingDeclarations()
        var result = FieldSizingDeclaration()
        for (item in owned.before + owned.after) result =
            FieldSizingDeclaration(
                result.hasWidth || item.widthKind != TWSizeKind.Unspecified,
                item.minWidth ?: result.minWidth,
                item.maxWidth ?: result.maxWidth,
            )
        return result
    }

    private fun preference(): Int? {
        if (!value.active || value.mode != TW.FieldSizing.Content) return null
        if (!measured)
            observeReads {
                preferred =
                    value.source?.layoutInput?.let { input ->
                        val native =
                            TextMeasurer(
                                    input.fontFamilyResolver,
                                    input.density,
                                    input.layoutDirection,
                                    cacheSize = 0,
                                )
                                .measure(
                                    input.text,
                                    input.style,
                                    overflow = TextOverflow.Clip,
                                    softWrap = false,
                                    maxLines = Int.MAX_VALUE,
                                    placeholders = input.placeholders,
                                    constraints = Constraints(),
                                )
                        val maximum =
                            ceil(native.multiParagraph.maxIntrinsicWidth).toInt().coerceAtLeast(1)
                        minimum =
                            sourceMinimumWidth(
                                    input,
                                    if (input.softWrap) TW.TextIntrinsicWrap.Normal
                                    else TW.TextIntrinsicWrap.NoWrap,
                                    TW.TextIntrinsicHyphens.Manual,
                                )
                                ?.coerceAtLeast(1)
                        maxOf(maximum, minimum ?: 1)
                    }
                measured = true
            }
        return preferred
    }

    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): MeasureResult {
        val sizing = declaration()
        val preferred = if (sizing.hasWidth) null else preference()
        val childConstraints =
            if (preferred == null) constraints
            else {
                val minimum = sizing.minWidth?.roundToPx()?.coerceAtLeast(0) ?: 0
                val maximum =
                    maxOf(
                        minimum,
                        sizing.maxWidth?.roundToPx()?.coerceAtLeast(0) ?: Constraints.Infinity,
                    )
                val natural =
                    if (value.source?.layoutInput?.softWrap == true)
                        maxOf(
                            this@FieldSizingNode.minimum ?: preferred,
                            minOf(preferred, constraints.maxWidth),
                        )
                    else preferred
                val width =
                    if (constraints.hasFixedWidth) constraints.maxWidth
                    else natural.coerceIn(minimum, maximum).coerceAtLeast(constraints.minWidth)
                constraints.copy(minWidth = width, maxWidth = width)
            }
        val child = measurable.measure(childConstraints)
        val leading = (child.measuredWidth - constraints.constrainWidth(child.measuredWidth)) / 2
        return layout(child.measuredWidth, child.height) { child.placeRelative(leading, 0) }
    }

    private fun IntrinsicMeasureScope.width(
        measurable: IntrinsicMeasurable,
        minimumWidth: Boolean,
        height: Int,
    ): Int {
        val sizing = declaration()
        if (sizing.hasWidth)
            return if (minimumWidth) measurable.minIntrinsicWidth(height)
            else measurable.maxIntrinsicWidth(height)
        val maximum = preference()
        val preferred = if (minimumWidth && maximum != null) minimum else maximum
        if (preferred == null)
            return if (minimumWidth) measurable.minIntrinsicWidth(height)
            else measurable.maxIntrinsicWidth(height)
        val low = sizing.minWidth?.roundToPx()?.coerceAtLeast(0) ?: 0
        val high =
            maxOf(low, sizing.maxWidth?.roundToPx()?.coerceAtLeast(0) ?: Constraints.Infinity)
        return preferred.coerceIn(low, high)
    }

    override fun IntrinsicMeasureScope.minIntrinsicWidth(
        measurable: IntrinsicMeasurable,
        height: Int,
    ): Int = width(measurable, true, height)

    override fun IntrinsicMeasureScope.maxIntrinsicWidth(
        measurable: IntrinsicMeasurable,
        height: Int,
    ): Int = width(measurable, false, height)

    override fun IntrinsicMeasureScope.minIntrinsicHeight(
        measurable: IntrinsicMeasurable,
        width: Int,
    ): Int = measurable.minIntrinsicHeight(width)

    override fun IntrinsicMeasureScope.maxIntrinsicHeight(
        measurable: IntrinsicMeasurable,
        width: Int,
    ): Int = measurable.maxIntrinsicHeight(width)
}
