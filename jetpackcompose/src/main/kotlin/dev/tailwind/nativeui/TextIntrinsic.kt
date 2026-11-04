package dev.tailwind.nativeui

import android.icu.text.BreakIterator
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.ObserverModifierNode
import androidx.compose.ui.node.observeReads
import androidx.compose.ui.node.invalidateMeasurement
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.TextLayoutInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import java.util.Locale
import kotlin.math.ceil

/** Native Unicode line opportunities, or no optional line opportunities. */
enum class TWTextIntrinsicWrap { Normal, NoWrap }

/** Explicit discretionary hyphens only; dictionary hyphenation is not implemented. */
enum class TWTextIntrinsicHyphens { None, Manual }

/**
 * Supplies source-aware minimum intrinsic width to native layout parents.
 *
 * Store BasicText/BasicTextField's public onTextLayout result in Compose snapshot state,
 * for example `val result = remember { mutableStateOf<TextLayoutResult?>(null) }`,
 * pass `result.value` here, and assign `result.value = it` in onTextLayout. A plain
 * variable does not trigger recomposition when the initially null source arrives.
 * The node remains attached when [layout] is null or [active] changes, preserving the
 * native component's focus, selection and editing state. No displayed text is replaced.
 *
 * Normal uses Android ICU line opportunities, removing ordinary break spaces from
 * the measured line end. This is not a complete CSS whitespace/word-break adapter.
 * Manual soft hyphens are measured only when a native wrapped line confirms the exact
 * break and its rendered advance; otherwise native intrinsic sizing remains the fallback.
 */
fun Modifier.textIntrinsic(
    layout: TextLayoutResult?,
    wrapping: TWTextIntrinsicWrap = TWTextIntrinsicWrap.Normal,
    hyphens: TWTextIntrinsicHyphens = TWTextIntrinsicHyphens.Manual,
    active: Boolean = true,
): Modifier = then(TextIntrinsicElement(layout, wrapping, hyphens, active))

/** Sets min-content width using the native text's actual measured source and font resolver. */
fun Modifier.wMin(
    layout: TextLayoutResult?,
    wrapping: TWTextIntrinsicWrap = TWTextIntrinsicWrap.Normal,
    hyphens: TWTextIntrinsicHyphens = TWTextIntrinsicHyphens.Manual,
    active: Boolean = true,
): Modifier = sizing(TWSizing(widthIntrinsic = if (active) TWIntrinsic(IntrinsicSize.Min) else null))
    .textIntrinsic(layout, wrapping, hyphens, active)

private data class TextIntrinsicElement(
    val result: TextLayoutResult?, val wrapping: TWTextIntrinsicWrap,
    val hyphens: TWTextIntrinsicHyphens, val active: Boolean,
) : ModifierNodeElement<TextIntrinsicNode>() {
    override fun create() = TextIntrinsicNode(this)
    override fun update(node: TextIntrinsicNode) { node.update(this) }
}

private class TextIntrinsicNode(private var value: TextIntrinsicElement) : Modifier.Node(), LayoutModifierNode, ObserverModifierNode {
    private var minimum: Int? = null
    private var measured = false
    fun update(next: TextIntrinsicElement) {
        // Constraints change on every native callback; source inputs determine these metrics.
        val old = value.result?.layoutInput
        val new = next.result?.layoutInput
        if (old?.text != new?.text || old?.style != new?.style || old?.density != new?.density ||
            old?.layoutDirection != new?.layoutDirection || old?.fontFamilyResolver !== new?.fontFamilyResolver ||
            old?.placeholders != new?.placeholders || value.wrapping != next.wrapping || value.hyphens != next.hyphens ||
            value.active != next.active || value.result !== next.result) {
            measured = false
            if (isAttached) invalidateMeasurement()
        }
        value = next
    }
    override fun onObservedReadsChanged() {
        // A resolver can replace its fallback Typeface without changing its identity
        // or the captured TextLayoutInput. Observe the actual native resolver reads.
        measured = false
        invalidateMeasurement()
    }
    private fun minimum(): Int? {
        if (!value.active) return null
        if (!measured) {
            observeReads {
                minimum = value.result?.let { sourceMinimumWidth(it.layoutInput, value.wrapping, value.hyphens) }
                measured = true
            }
        }
        return minimum
    }
    override fun MeasureScope.measure(measurable: Measurable, constraints: Constraints): MeasureResult {
        val child = measurable.measure(constraints)
        return layout(child.width, child.height) { child.placeRelative(0, 0) }
    }
    override fun IntrinsicMeasureScope.minIntrinsicWidth(measurable: IntrinsicMeasurable, height: Int): Int =
        minimum() ?: measurable.minIntrinsicWidth(height)
    override fun IntrinsicMeasureScope.maxIntrinsicWidth(measurable: IntrinsicMeasurable, height: Int): Int = measurable.maxIntrinsicWidth(height)
    override fun IntrinsicMeasureScope.minIntrinsicHeight(measurable: IntrinsicMeasurable, width: Int): Int = measurable.minIntrinsicHeight(width)
    override fun IntrinsicMeasureScope.maxIntrinsicHeight(measurable: IntrinsicMeasurable, width: Int): Int = measurable.maxIntrinsicHeight(width)
}

/** Null means the native line engine could not confirm an exact discretionary-hyphen break. */
internal fun sourceMinimumWidth(
    input: TextLayoutInput, wrapping: TWTextIntrinsicWrap, hyphens: TWTextIntrinsicHyphens,
): Int? {
    val source = input.text
    if (source.isEmpty()) return 0
    val measurer = TextMeasurer(input.fontFamilyResolver, input.density, input.layoutDirection, cacheSize = 0)
    fun placeholders(start: Int, end: Int): List<AnnotatedString.Range<Placeholder>> =
        input.placeholders.filter { it.start >= start && it.end <= end }.map {
            AnnotatedString.Range(it.item, it.start - start, it.end - start, it.tag)
        }
    fun measure(start: Int, end: Int, width: Int = Constraints.Infinity, wrap: Boolean = false): TextLayoutResult =
        measurer.measure(source.subSequence(start, end), input.style.copy(hyphens = if (wrap) Hyphens.Auto else Hyphens.None),
            overflow = TextOverflow.Clip, softWrap = wrap, maxLines = Int.MAX_VALUE,
            placeholders = placeholders(start, end), constraints = Constraints(maxWidth = width))
    fun advance(result: TextLayoutResult): Float = (0 until result.lineCount).maxOfOrNull {
        result.getLineRight(it) - result.getLineLeft(it)
    } ?: 0f
    if (wrapping == TWTextIntrinsicWrap.NoWrap) return ceil(advance(measure(0, source.length))).toInt()

    // Android ICU follows Unicode UAX #14 and locale tailoring. Iterate every opportunity;
    // selecting a small heap of longest UTF-16 strings loses shorter, larger styled runs.
    val locale = input.style.localeList?.let { if (it.isEmpty()) null else Locale.forLanguageTag(it[0].toLanguageTag()) }
        ?: Locale.getDefault()
    val iterator = BreakIterator.getLineInstance(locale)
    iterator.setText(source.text)
    val ends = mutableListOf<Int>()
    var boundary = iterator.first()
    while (boundary != BreakIterator.DONE) {
        if (boundary > 0 && input.placeholders.none { boundary > it.start && boundary < it.end } &&
            !(hyphens == TWTextIntrinsicHyphens.None && source[boundary - 1] == '\u00ad')) ends.add(boundary)
        boundary = iterator.next()
    }
    if (ends.lastOrNull() != source.length) ends.add(source.length)
    var start = 0
    var widest = 0f
    for ((index, end) in ends.withIndex()) {
        var visibleEnd = end
        // CSS Text 3 §4.1.2 removes line-end spaces/tabs after finding line breaks.
        // NBSP and other Unicode spacing characters must retain their native advance.
        while (visibleEnd > start && (source[visibleEnd - 1] == ' ' || source[visibleEnd - 1] == '\t' ||
                    source[visibleEnd - 1] == '\n' || source[visibleEnd - 1] == '\r') &&
            input.placeholders.none { visibleEnd > it.start && visibleEnd <= it.end }) visibleEnd--
        val discretionary = end < source.length && source[end - 1] == '\u00ad'
        val width = if (discretionary) {
            // Ask the native paragraph engine to render the actual conditional hyphen.
            // Binary search for the widest line retaining this exact source break, then
            // verify its line end. The narrowest such line can be an emergency
            // break without a hyphen, so it cannot serve as the glyph oracle. No substitute glyph, font, or advance is invented.
            val probeEnd = ends.getOrNull(index + 1) ?: source.length
            var low = 0
            var high = ceil(advance(measure(start, probeEnd))).toInt().coerceAtLeast(1)
            while (low < high) {
                val middle = low + (high - low) / 2
                val probe = measure(start, probeEnd, middle, true)
                if (probe.getLineEnd(0) > end - start) high = middle else low = middle + 1
            }
            val probe = measure(start, probeEnd, (low - 1).coerceAtLeast(0), true)
            if (probe.getLineEnd(0) != end - start || probe.lineCount < 2) return null
            probe.getLineRight(0) - probe.getLineLeft(0)
        } else if (visibleEnd == start) 0f else advance(measure(start, visibleEnd))
        widest = maxOf(widest, width)
        start = end
    }
    return ceil(widest).toInt()
}
