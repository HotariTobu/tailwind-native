package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.ParentDataModifierNode
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import kotlin.math.roundToInt

internal enum class TWSizeProperty {
    Width,
    Height,
    MinWidth,
    MaxWidth,
    MinHeight,
    MaxHeight,
}

/** Size metadata stays on the native modifier chain and preserves other parent data. */
internal data class TWSizing(
    val width: Dp? = null,
    val height: Dp? = null,
    val minWidth: Dp? = null,
    val minHeight: Dp? = null,
    val maxWidth: Dp? = null,
    val maxHeight: Dp? = null,
    val widthFraction: TWFraction? = null,
    val heightFraction: TWFraction? = null,
    val widthIntrinsic: TWIntrinsic? = null,
    val heightIntrinsic: TWIntrinsic? = null,
    val widthAllocation: TWFractionContext? = null,
    val heightAllocation: TWFractionContext? = null,
    val declared: Set<TWSizeProperty> = buildSet {
        if (width != null || widthFraction != null || widthIntrinsic != null)
            add(TWSizeProperty.Width)
        if (height != null || heightFraction != null || heightIntrinsic != null)
            add(TWSizeProperty.Height)
        if (minWidth != null) add(TWSizeProperty.MinWidth)
        if (maxWidth != null) add(TWSizeProperty.MaxWidth)
        if (minHeight != null) add(TWSizeProperty.MinHeight)
        if (maxHeight != null) add(TWSizeProperty.MaxHeight)
    },
) {
    fun merged(other: TWSizing) =
        TWSizing(
            width = if (TWSizeProperty.Width in other.declared) other.width else width,
            height = if (TWSizeProperty.Height in other.declared) other.height else height,
            minWidth = if (TWSizeProperty.MinWidth in other.declared) other.minWidth else minWidth,
            maxWidth = if (TWSizeProperty.MaxWidth in other.declared) other.maxWidth else maxWidth,
            minHeight =
                if (TWSizeProperty.MinHeight in other.declared) other.minHeight else minHeight,
            maxHeight =
                if (TWSizeProperty.MaxHeight in other.declared) other.maxHeight else maxHeight,
            widthFraction =
                if (TWSizeProperty.Width in other.declared) other.widthFraction else widthFraction,
            heightFraction =
                if (TWSizeProperty.Height in other.declared) other.heightFraction
                else heightFraction,
            widthIntrinsic =
                if (TWSizeProperty.Width in other.declared) other.widthIntrinsic
                else widthIntrinsic,
            heightIntrinsic =
                if (TWSizeProperty.Height in other.declared) other.heightIntrinsic
                else heightIntrinsic,
            widthAllocation = widthAllocation ?: other.widthAllocation,
            heightAllocation = heightAllocation ?: other.heightAllocation,
            declared = declared + other.declared,
        )
}

private data class TWSizingElement(val sizing: TWSizing) : ModifierNodeElement<TWSizingNode>() {
    override fun create() = TWSizingNode(sizing)

    override fun update(node: TWSizingNode) {
        node.sizing = sizing
    }

    override fun androidx.compose.ui.platform.InspectorInfo.inspectableProperties() {
        name = "sizing"
        properties["sizing"] = sizing
    }
}

// A reusable Modifier describes sizes; each attached node owns its allocation state.
private class TWSizingNode(initial: TWSizing) :
    Modifier.Node(), ParentDataModifierNode, LayoutModifierNode, TWSizingMetadataNode {
    override val sizingDeclaration: TWSizingDeclaration
        get() = TWSizingDeclaration(sizing)

    private var widthContext: TWFractionContext? = null
    private var heightContext: TWFractionContext? = null
    var sizing: TWSizing = localSizing(initial)
        set(value) {
            field = localSizing(value)
        }

    private fun allocation(horizontal: Boolean): TWFractionContext {
        val existing = if (horizontal) widthContext else heightContext
        if (existing != null) return existing
        return TWFractionContext().also {
            if (horizontal) widthContext = it else heightContext = it
        }
    }

    private fun localSizing(value: TWSizing): TWSizing {
        if (
            value.widthFraction == null &&
                value.heightFraction == null &&
                value.widthIntrinsic == null &&
                value.heightIntrinsic == null
        )
            return value
        return value.copy(
            widthFraction = value.widthFraction?.copy(context = allocation(true)),
            heightFraction = value.heightFraction?.copy(context = allocation(false)),
            widthIntrinsic = value.widthIntrinsic?.copy(context = allocation(true)),
            heightIntrinsic = value.heightIntrinsic?.copy(context = allocation(false)),
        )
    }

    override fun onDetach() {
        widthContext?.clear()
        heightContext?.clear()
    }

    override fun Density.modifyParentData(parentData: Any?): Any? {
        // Leave native Row, FlexBox, and other parent-specific data intact.
        if (parentData != null && parentData !is TWLayoutData) return parentData
        val data = parentData ?: TWLayoutData()
        return data.copy(flex = (data.flex ?: TWFlexCell()).withSizing(sizing), sizing = sizing)
    }

    private fun Density.bounds(minimum: Dp?, maximum: Dp?): IntRange {
        val low = minimum?.roundToPx()?.coerceAtLeast(0) ?: 0
        return low..maxOf(low, maximum?.roundToPx()?.coerceAtLeast(0) ?: Constraints.Infinity)
    }

    private fun Density.axis(
        minimum: Int,
        maximum: Int,
        fixed: Dp?,
        fraction: TWFraction?,
        low: Dp?,
        high: Dp?,
        content: Int? = null,
    ): IntRange {
        val bounds = bounds(low, high)
        val resolution = fraction?.context?.resolution
        val useFraction =
            fraction != null &&
                resolution?.allocatedAxis != true &&
                (fraction.viewportReference != null ||
                    (!(resolution != null && resolution.reference == null) &&
                        (resolution?.reference != null || maximum != Constraints.Infinity)))
        val preferred =
            if (useFraction) {
                ((fraction.viewportReference ?: resolution?.reference ?: maximum) * fraction.value)
                    .roundToInt()
            } else content ?: fixed?.roundToPx()
        if (preferred != null) {
            var target = preferred.coerceIn(bounds)
            target =
                if (content != null) target
                else if (useFraction) target.coerceAtLeast(minimum)
                else target.coerceIn(minimum, maximum)
            return target..target
        }
        return bounds.first.coerceIn(minimum, maximum)..bounds.last.coerceIn(minimum, maximum)
    }

    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): MeasureResult {
        val intrinsicWidth =
            sizing.widthIntrinsic
                ?.takeUnless { it.context.resolution?.allocatedAxis == true }
                ?.let {
                    if (it.mode == IntrinsicSize.Max)
                        measurable.maxIntrinsicWidth(
                            crossProposal(constraints.maxHeight, false, measurable),
                        )
                    else
                        measurable.minIntrinsicWidth(
                            crossProposal(constraints.maxHeight, false, measurable),
                        )
                }
        val width =
            axis(
                constraints.minWidth,
                constraints.maxWidth,
                sizing.width,
                sizing.widthFraction,
                sizing.minWidth,
                sizing.maxWidth,
                intrinsicWidth,
            )
        val crossWidth = if (width.first == width.last) width.first else width.last
        val intrinsicHeight =
            sizing.heightIntrinsic
                ?.takeUnless { it.context.resolution?.allocatedAxis == true }
                ?.let {
                    if (it.mode == IntrinsicSize.Max) measurable.maxIntrinsicHeight(crossWidth)
                    else measurable.minIntrinsicHeight(crossWidth)
                }
        val height =
            axis(
                constraints.minHeight,
                constraints.maxHeight,
                sizing.height,
                sizing.heightFraction,
                sizing.minHeight,
                sizing.maxHeight,
                intrinsicHeight,
            )
        val child =
            measurable.measure(Constraints(width.first, width.last, height.first, height.last))
        val activeWidth =
            sizing.widthIntrinsic != null ||
                sizing.widthFraction?.let {
                    it.viewportReference != null || it.context.resolution != null
                } == true
        val activeHeight =
            sizing.heightIntrinsic != null ||
                sizing.heightFraction?.let {
                    it.viewportReference != null || it.context.resolution != null
                } == true
        return layout(
            if (activeWidth) child.measuredWidth else constraints.constrainWidth(child.width),
            if (activeHeight) child.measuredHeight else constraints.constrainHeight(child.height),
        ) {
            child.placeRelative(
                if (activeWidth) (child.measuredWidth - child.width) / 2 else 0,
                if (activeHeight) (child.measuredHeight - child.height) / 2 else 0,
            )
        }
    }

    private fun Density.crossProposal(
        available: Int,
        horizontal: Boolean,
        measurable: IntrinsicMeasurable? = null,
    ): Int {
        val fixed = if (horizontal) sizing.width else sizing.height
        val fraction = if (horizontal) sizing.widthFraction else sizing.heightFraction
        val range =
            bounds(
                if (horizontal) sizing.minWidth else sizing.minHeight,
                if (horizontal) sizing.maxWidth else sizing.maxHeight,
            )
        fixed?.let {
            return it.roundToPx().coerceIn(range)
        }
        val content = if (horizontal) sizing.widthIntrinsic else sizing.heightIntrinsic
        if (
            content != null &&
                measurable != null &&
                content.context.resolution?.allocatedAxis != true
        ) {
            val other = crossProposal(Constraints.Infinity, !horizontal)
            val value =
                if (horizontal) {
                    if (content.mode == IntrinsicSize.Max) measurable.maxIntrinsicWidth(other)
                    else measurable.minIntrinsicWidth(other)
                } else {
                    if (content.mode == IntrinsicSize.Max) measurable.maxIntrinsicHeight(other)
                    else measurable.minIntrinsicHeight(other)
                }
            return value.coerceIn(range)
        }
        val resolution = fraction?.context?.resolution
        if (
            fraction == null ||
                resolution?.allocatedAxis == true ||
                (resolution != null &&
                    resolution.reference == null &&
                    fraction.viewportReference == null)
        )
            return available.coerceIn(range)
        val reference = fraction.viewportReference ?: resolution?.reference ?: available
        return if (reference == Constraints.Infinity) reference.coerceIn(range)
        else (reference * fraction.value).roundToInt().coerceIn(range)
    }

    private fun Density.intrinsic(value: Int, horizontal: Boolean, minimum: Boolean = false): Int {
        val allocation = if (horizontal) widthContext else heightContext
        val ignoreFixed = minimum && allocation?.resolution?.ignoreFixedForMinIntrinsic == true
        val fixed = if (ignoreFixed) null else if (horizontal) sizing.width else sizing.height
        val fraction =
            if (ignoreFixed) null
            else if (horizontal) sizing.widthFraction else sizing.heightFraction
        val viewport = fraction?.viewportReference?.let { (it * fraction.value).roundToInt() }
        return (fixed?.roundToPx() ?: viewport ?: value).coerceIn(
            bounds(
                if (horizontal) sizing.minWidth else sizing.minHeight,
                if (horizontal) sizing.maxWidth else sizing.maxHeight,
            ),
        )
    }

    override fun IntrinsicMeasureScope.minIntrinsicWidth(
        measurable: IntrinsicMeasurable,
        height: Int,
    ): Int =
        intrinsic(
            if (sizing.widthIntrinsic?.mode == IntrinsicSize.Max)
                measurable.maxIntrinsicWidth(crossProposal(height, false, measurable))
            else measurable.minIntrinsicWidth(crossProposal(height, false, measurable)),
            true,
            minimum = true,
        )

    override fun IntrinsicMeasureScope.maxIntrinsicWidth(
        measurable: IntrinsicMeasurable,
        height: Int,
    ): Int = intrinsic(measurable.maxIntrinsicWidth(crossProposal(height, false, measurable)), true)

    override fun IntrinsicMeasureScope.minIntrinsicHeight(
        measurable: IntrinsicMeasurable,
        width: Int,
    ): Int =
        intrinsic(
            if (sizing.heightIntrinsic?.mode == IntrinsicSize.Max)
                measurable.maxIntrinsicHeight(crossProposal(width, true, measurable))
            else measurable.minIntrinsicHeight(crossProposal(width, true, measurable)),
            false,
            minimum = true,
        )

    override fun IntrinsicMeasureScope.maxIntrinsicHeight(
        measurable: IntrinsicMeasurable,
        width: Int,
    ): Int = intrinsic(measurable.maxIntrinsicHeight(crossProposal(width, true, measurable)), false)
}

internal fun Modifier.sizing(): TWSizing =
    foldIn(TWSizing()) { value, element ->
        when (element) {
            is TWSizingElement -> value.merged(element.sizing)
            is TWResizeDeclaration -> value.merged(element.source.sizing())
            is TWElementRecordElement ->
                (element.record as? TWResolvedElementRecord.Sizing)?.let { value.merged(it.value) }
                    ?: value
            else -> value
        }
    }

internal fun TWFlexCell.withSizing(sizing: TWSizing): TWFlexCell =
    copy(
        width = if (TWSizeProperty.Width in sizing.declared) sizing.width else width,
        height = if (TWSizeProperty.Height in sizing.declared) sizing.height else height,
        widthFraction =
            if (TWSizeProperty.Width in sizing.declared) sizing.widthFraction else widthFraction,
        heightFraction =
            if (TWSizeProperty.Height in sizing.declared) sizing.heightFraction else heightFraction,
        widthIntrinsic =
            if (TWSizeProperty.Width in sizing.declared) sizing.widthIntrinsic else widthIntrinsic,
        heightIntrinsic =
            if (TWSizeProperty.Height in sizing.declared) sizing.heightIntrinsic
            else heightIntrinsic,
        minWidth =
            if (TWSizeProperty.MinWidth in sizing.declared)
                sizing.minWidth ?: androidx.compose.ui.unit.Dp(0f)
            else minWidth,
        minWidthExplicit =
            if (TWSizeProperty.MinWidth in sizing.declared) true else minWidthExplicit,
        maxWidth =
            if (TWSizeProperty.MaxWidth in sizing.declared) sizing.maxWidth ?: Dp.Infinity
            else maxWidth,
        minHeight =
            if (TWSizeProperty.MinHeight in sizing.declared)
                sizing.minHeight ?: androidx.compose.ui.unit.Dp(0f)
            else minHeight,
        minHeightExplicit =
            if (TWSizeProperty.MinHeight in sizing.declared) true else minHeightExplicit,
        maxHeight =
            if (TWSizeProperty.MaxHeight in sizing.declared) sizing.maxHeight ?: Dp.Infinity
            else maxHeight,
        widthAllocation = sizing.widthAllocation ?: widthAllocation,
        heightAllocation = sizing.heightAllocation ?: heightAllocation,
    )

internal fun Modifier.sizing(value: TWSizing): Modifier {
    val resize =
        foldIn<TWResizeDeclaration?>(null) { found, element ->
            (element as? TWResizeDeclaration) ?: found
        }
    if (resize != null) return withoutResizeDeclaration().sizing(value).replayResize(resize)
    val combined = sizing().merged(value)
    var metadataInserted = false
    val chain =
        foldIn<Modifier>(Modifier) { chain, element ->
                when (element) {
                    is TWFlexCell -> chain.then(element.withSizing(combined))
                    is TWElementSizingMetadataElement ->
                        if (metadataInserted) chain
                        else {
                            metadataInserted = true
                            chain.then(TWElementSizingMetadataElement(combined))
                        }
                    else -> chain.then(element)
                }
            }
            .elementDeclaration(TWResolvedElementRecord.Sizing(value))
    return if (metadataInserted) chain else chain.then(TWElementSizingMetadataElement(combined))
}

internal fun Modifier.insertSizingBoxMarker(marker: Modifier): Modifier {
    var inserted = false
    val result =
        foldIn<Modifier>(Modifier) { chain, element ->
            if ((element is TWSizingElement || element is TWElementRecordElement) && !inserted) {
                inserted = true
                chain.then(marker).then(element)
            } else chain.then(element)
        }
    return if (inserted) result else result.then(marker)
}

internal data class TWIntrinsic(
    val mode: IntrinsicSize,
    val context: TWFractionContext = TWFractionContext(),
) {
    // Allocation belongs to the attached node, not to the reusable declaration.
    override fun equals(other: Any?): Boolean = other is TWIntrinsic && mode == other.mode

    override fun hashCode(): Int = mode.hashCode()
}

internal data class TWFraction(
    val value: Float,
    val context: TWFractionContext,
    val viewportReference: Int? = null,
)

internal data class TWFractionResolution(
    val allocatedAxis: Boolean,
    val reference: Int?,
    val ignoreFixedForMinIntrinsic: Boolean = false,
)

internal class TWFractionContext {
    private var published by mutableStateOf<TWFractionResolution?>(null)

    private class Query(var resolution: TWFractionResolution?)

    private var query: Query? = null
    val resolution: TWFractionResolution?
        get() = if (query != null) query!!.resolution else published

    fun clear() {
        val current = query
        if (current != null) current.resolution = null else published = null
    }

    fun resolve(
        allocatedAxis: Boolean,
        reference: Int?,
        ignoreFixedForMinIntrinsic: Boolean = false,
    ) {
        val next = TWFractionResolution(allocatedAxis, reference, ignoreFixedForMinIntrinsic)
        val current = query
        if (current != null) current.resolution = next else if (published != next) published = next
    }

    /** Intrinsic measurements may resolve a provisional axis without publishing layout state. */
    fun beginQuery(): AutoCloseable {
        val previous = query
        query = Query(resolution)
        return AutoCloseable { query = previous }
    }
}

// Native horizontal text flow uses width for the inline axis and height for the block axis.
public fun Modifier.inlineSize(value: Number): Modifier = w(value)

public fun Modifier.blockSize(value: Number): Modifier = h(value)

public fun Modifier.minInlineSize(value: Number): Modifier = minW(value)

public fun Modifier.maxInlineSize(value: Number): Modifier = maxW(value)

public fun Modifier.minBlockSize(value: Number): Modifier = minH(value)

public fun Modifier.maxBlockSize(value: Number): Modifier = maxH(value)

public fun Modifier.inlineFraction(fraction: Float): Modifier = wFraction(fraction)

public fun Modifier.blockFraction(fraction: Float): Modifier = hFraction(fraction)

public fun Modifier.inlineFull(): Modifier = wFull()

public fun Modifier.blockFull(): Modifier = hFull()

@androidx.compose.runtime.Composable
public fun Modifier.inlineSize(token: TW.ThemeLength): Modifier = w(token)

@androidx.compose.runtime.Composable
public fun Modifier.blockSize(token: TW.ThemeLength): Modifier = h(token)

@androidx.compose.runtime.Composable
public fun Modifier.minInlineSize(token: TW.ThemeLength): Modifier = minW(token)

@androidx.compose.runtime.Composable
public fun Modifier.maxInlineSize(token: TW.ThemeLength): Modifier = maxW(token)

@androidx.compose.runtime.Composable
public fun Modifier.minBlockSize(token: TW.ThemeLength): Modifier = minH(token)

@androidx.compose.runtime.Composable
public fun Modifier.maxBlockSize(token: TW.ThemeLength): Modifier = maxH(token)

public fun Modifier.wAuto(): Modifier = sizing(TWSizing(declared = setOf(TWSizeProperty.Width)))

public fun Modifier.hAuto(): Modifier = sizing(TWSizing(declared = setOf(TWSizeProperty.Height)))

public fun Modifier.maxWNone(): Modifier =
    sizing(TWSizing(declared = setOf(TWSizeProperty.MaxWidth)))

public fun Modifier.maxHNone(): Modifier =
    sizing(TWSizing(declared = setOf(TWSizeProperty.MaxHeight)))
