package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Paint
import android.graphics.Typeface
import android.icu.lang.UScript
import android.icu.text.BreakIterator
import android.os.Build
import android.os.LocaleList as AndroidLocaleList
import android.text.TextPaint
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
import androidx.compose.ui.node.invalidateMeasurement
import androidx.compose.ui.node.observeReads
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.TextLayoutInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontSynthesis
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.resolveDefaults
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.text.style.ResolvedTextDirection
import androidx.compose.ui.text.style.TextMotion
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.TextUnitType
import java.util.Locale
import kotlin.math.ceil

/**
 * Supplies source-aware minimum intrinsic width to native layout parents.
 *
 * Store BasicText/BasicTextField's public onTextLayout result in Compose snapshot state, for
 * example `val result = remember { mutableStateOf<TextLayoutResult?>(null) }`, pass `result.value`
 * here, and assign `result.value = it` in onTextLayout. A plain variable does not trigger
 * recomposition when the initially null source arrives. The node remains attached when [layout] is
 * null or [active] changes, preserving the native component's focus, selection and editing state.
 * No displayed text is replaced.
 *
 * Wrapping controls intrinsic metrics explicitly; choose NoWrap for native components that disallow
 * optional wrapping (for example single-line input). The captured native softWrap/maxLines are
 * preserved in the source, not silently treated as CSS policies. Normal uses Android ICU line
 * opportunities and explicit SHY opportunities, removing ordinary break spaces from the measured
 * line end. NoWrap preserves native source whitespace and mandatory lines. This is not a complete
 * CSS whitespace/word-break adapter. Manual soft hyphens use native end edits with the actual SHY
 * run's resolved typeface and calibrated metrics, or a confirmed native wrapped line. If neither
 * can prove the native edit, intrinsic sizing remains the fallback; no glyph or font is
 * substituted.
 */
public fun Modifier.textIntrinsic(
    layout: TextLayoutResult?,
    wrapping: TW.TextIntrinsicWrap = TW.TextIntrinsicWrap.Normal,
    hyphens: TW.TextIntrinsicHyphens = TW.TextIntrinsicHyphens.Manual,
    active: Boolean = true,
): Modifier = then(TextIntrinsicElement(layout, wrapping, hyphens, active))

/** Sets min-content width using the native text's actual measured source and font resolver. */
public fun Modifier.wMin(
    layout: TextLayoutResult?,
    wrapping: TW.TextIntrinsicWrap = TW.TextIntrinsicWrap.Normal,
    hyphens: TW.TextIntrinsicHyphens = TW.TextIntrinsicHyphens.Manual,
    active: Boolean = true,
): Modifier =
    sizing(TWSizing(widthIntrinsic = if (active) TWIntrinsic(IntrinsicSize.Min) else null))
        .textIntrinsic(layout, wrapping, hyphens, active)

private data class TextIntrinsicElement(
    val result: TextLayoutResult?,
    val wrapping: TW.TextIntrinsicWrap,
    val hyphens: TW.TextIntrinsicHyphens,
    val active: Boolean,
) : ModifierNodeElement<TextIntrinsicNode>() {
    // Capture resolved defaults now: system locale can change while raw style fields
    // remain unspecified, and is part of the native source metrics.
    val defaults = result?.layoutInput?.let { resolveDefaults(it.style, it.layoutDirection) }

    override fun create() = TextIntrinsicNode(this)

    override fun update(node: TextIntrinsicNode) {
        node.update(this)
    }

    override fun androidx.compose.ui.platform.InspectorInfo.inspectableProperties() {
        name = "textIntrinsic"
        properties["wrapping"] = wrapping
        properties["hyphens"] = hyphens
        properties["active"] = active
    }

    override fun equals(other: Any?): Boolean =
        other is TextIntrinsicElement &&
            sameTextIntrinsicSource(result, other.result) &&
            defaults == other.defaults &&
            wrapping == other.wrapping &&
            hyphens == other.hyphens &&
            active == other.active

    override fun hashCode(): Int {
        val input = result?.layoutInput
        var hash = input?.text.hashCode()
        hash = 31 * hash + input?.style.hashCode()
        hash = 31 * hash + input?.density.hashCode()
        hash = 31 * hash + input?.layoutDirection.hashCode()
        hash = 31 * hash + input?.placeholders.hashCode()
        hash = 31 * hash + System.identityHashCode(input?.fontFamilyResolver)
        hash = 31 * hash + defaults.hashCode()
        hash = 31 * hash + wrapping.hashCode()
        hash = 31 * hash + hyphens.hashCode()
        return 31 * hash + active.hashCode()
    }
}

// Native callbacks can publish a new result for the same source merely because its
// proposal changed. Feeding that identity back into layout must not restart sizing.
private fun sameTextIntrinsicSource(first: TextLayoutResult?, second: TextLayoutResult?): Boolean {
    if (first === second) return true
    val a = first?.layoutInput ?: return false
    val b = second?.layoutInput ?: return false
    return a.text == b.text &&
        a.style == b.style &&
        a.density == b.density &&
        a.layoutDirection == b.layoutDirection &&
        a.placeholders == b.placeholders &&
        a.fontFamilyResolver === b.fontFamilyResolver
}

private class TextIntrinsicNode(private var value: TextIntrinsicElement) :
    Modifier.Node(), LayoutModifierNode, ObserverModifierNode {
    private var minimum: Int? = null
    private var measured = false

    fun update(next: TextIntrinsicElement) {
        if (
            !sameTextIntrinsicSource(value.result, next.result) ||
                value.defaults != next.defaults ||
                value.wrapping != next.wrapping ||
                value.hyphens != next.hyphens ||
                value.active != next.active
        ) {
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
                minimum =
                    value.result?.let {
                        sourceMinimumWidth(it.layoutInput, value.wrapping, value.hyphens)
                    }
                measured = true
            }
        }
        return minimum
    }

    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): MeasureResult {
        val child = measurable.measure(constraints)
        return layout(child.width, child.height) { child.placeRelative(0, 0) }
    }

    override fun IntrinsicMeasureScope.minIntrinsicWidth(
        measurable: IntrinsicMeasurable,
        height: Int,
    ): Int = minimum() ?: measurable.minIntrinsicWidth(height)

    override fun IntrinsicMeasureScope.maxIntrinsicWidth(
        measurable: IntrinsicMeasurable,
        height: Int,
    ): Int = maxOf(measurable.maxIntrinsicWidth(height), minimum() ?: 0)

    override fun IntrinsicMeasureScope.minIntrinsicHeight(
        measurable: IntrinsicMeasurable,
        width: Int,
    ): Int = measurable.minIntrinsicHeight(width)

    override fun IntrinsicMeasureScope.maxIntrinsicHeight(
        measurable: IntrinsicMeasurable,
        width: Int,
    ): Int = measurable.maxIntrinsicHeight(width)
}

/** Null means the native line engine could not confirm an exact discretionary-hyphen break. */
internal fun sourceMinimumWidth(
    input: TextLayoutInput,
    wrapping: TW.TextIntrinsicWrap,
    hyphens: TW.TextIntrinsicHyphens,
): Int? {
    val source = input.text
    if (source.isEmpty()) return 0
    if (wrapping == TW.TextIntrinsicWrap.Anywhere) return sourceAnywhereMinimumWidth(input)
    val measurer =
        TextMeasurer(input.fontFamilyResolver, input.density, input.layoutDirection, cacheSize = 0)
    fun placeholders(start: Int, end: Int): List<AnnotatedString.Range<Placeholder>> =
        input.placeholders
            .filter { it.start >= start && it.end <= end }
            .map {
                AnnotatedString.Range(it.item, it.start - start, it.end - start, it.tag)
            }
    fun measure(
        start: Int,
        end: Int,
        width: Int = Constraints.Infinity,
        wrap: Boolean = false,
    ): TextLayoutResult =
        measurer.measure(
            source.subSequence(start, end),
            input.style.copy(hyphens = if (wrap) Hyphens.Auto else Hyphens.None),
            overflow = TextOverflow.Clip,
            softWrap = wrap,
            maxLines = Int.MAX_VALUE,
            placeholders = placeholders(start, end),
            constraints = Constraints(maxWidth = width),
        )
    fun advance(result: TextLayoutResult): Float =
        (0 until result.lineCount).maxOfOrNull {
            nativeLineAdvance(result, it)
        } ?: 0f
    if (wrapping == TW.TextIntrinsicWrap.NoWrap)
        return ceil(advance(measure(0, source.length))).toInt()

    // Android ICU follows Unicode UAX #14 and locale tailoring. Iterate every opportunity;
    // selecting a small heap of longest UTF-16 strings loses shorter, larger styled runs.
    val locale =
        input.style.localeList?.let {
            if (it.isEmpty()) null else Locale.forLanguageTag(it[0].toLanguageTag())
        } ?: Locale.getDefault()
    val iterator = BreakIterator.getLineInstance(locale)
    iterator.setText(source.text)
    val ends = mutableListOf<Int>()
    var boundary = iterator.first()
    while (boundary != BreakIterator.DONE) {
        if (
            boundary > 0 &&
                input.placeholders.none { boundary > it.start && boundary < it.end } &&
                !(hyphens == TW.TextIntrinsicHyphens.None && source[boundary - 1] == '\u00ad')
        )
            ends.add(boundary)
        boundary = iterator.next()
    }
    if (hyphens == TW.TextIntrinsicHyphens.Manual) {
        // ICU can combine SHY with following spaces into one line-break unit. CSS
        // intrinsic sizing still considers that discretionary opportunity separately.
        for (index in source.text.indices) {
            if (
                source[index] == '\u00ad' &&
                    index > 0 &&
                    index + 1 < source.length &&
                    !forcedBreak(source[index + 1]) &&
                    !forcedBreak(source[index - 1]) &&
                    input.placeholders.none { index + 1 > it.start && index + 1 < it.end }
            )
                ends.add(index + 1)
        }
    }
    if (ends.lastOrNull() != source.length) ends.add(source.length)
    val orderedEnds = ends.distinct().sorted()
    var start = 0
    var widest = 0f
    for ((index, end) in orderedEnds.withIndex()) {
        var visibleEnd = end
        // CSS Text 3 §4.1.2 removes line-end spaces/tabs after finding line breaks.
        // NBSP and other Unicode spacing characters must retain their native advance.
        while (
            visibleEnd > start &&
                (source[visibleEnd - 1] == ' ' ||
                    source[visibleEnd - 1] == '\t' ||
                    source[visibleEnd - 1] == '\n' ||
                    source[visibleEnd - 1] == '\r') &&
                input.placeholders.none { visibleEnd > it.start && visibleEnd <= it.end }
        ) visibleEnd--
        val discretionary =
            end - start > 1 &&
                end < source.length &&
                source[end - 1] == '\u00ad' &&
                !forcedBreak(source[end]) &&
                input.placeholders.none { end - 1 >= it.start && end - 1 < it.end }
        val width =
            if (discretionary) {
                val prefix = measure(start, end)
                val delta = nativeHyphenDelta(input, start, end) { from, to -> measure(from, to) }
                if (delta != null) advance(prefix) + delta
                else {
                    // A native wrapped line remains an oracle for cases whose complete
                    // platform metrics cannot be reconstructed through public APIs.
                    val probeEnd = orderedEnds.getOrNull(index + 1) ?: source.length
                    var low = 0
                    var high = ceil(advance(measure(start, probeEnd))).toInt().coerceAtLeast(1)
                    while (low < high) {
                        val middle = low + (high - low) / 2
                        val probe = measure(start, probeEnd, middle, true)
                        if (probe.getLineEnd(0) > end - start) high = middle else low = middle + 1
                    }
                    val probe = measure(start, probeEnd, (low - 1).coerceAtLeast(0), true)
                    val width = probe.getLineRight(0) - probe.getLineLeft(0)
                    // A matching source offset alone can be an emergency character break.
                    // It does not prove that the conditional hyphen was actually rendered.
                    if (
                        probe.getLineEnd(0) != end - start ||
                            probe.lineCount < 2 ||
                            width <= advance(prefix)
                    )
                        return null
                    width
                }
            } else if (visibleEnd == start) 0f else advance(measure(start, visibleEnd))
        widest = maxOf(widest, width)
        start = end
    }
    return ceil(widest).toInt()
}

// CSS Text 3 §5.5 and Unicode UAX #14 BK/NL mandatory break characters.
private fun forcedBreak(char: Char): Boolean =
    char == '\n' || char == '\r' || char == '\u0085' || char == '\u2028' || char == '\u2029'

/** Measures a native end edit on the actual SHY run, retaining all other native runs. */
private fun nativeHyphenDelta(
    input: TextLayoutInput,
    start: Int,
    end: Int,
    measure: (Int, Int) -> TextLayoutResult,
): Float? {
    val source = input.text
    val offset = end - 1
    // AOSP Minikin Hyphenator::hyphenationTypeBasedOnScript uses the following
    // character's script for explicit SHY. Hebrew intentionally uses ordinary hyphen;
    // Arabic joining edits require additional context and remain the native-line path.
    val edit =
        when (UScript.getScript(Character.codePointAt(source.text, end))) {
            UScript.KANNADA,
            UScript.MALAYALAM,
            UScript.TAMIL,
            UScript.TELUGU -> return 0f
            UScript.ARMENIAN -> Paint.END_HYPHEN_EDIT_INSERT_ARMENIAN_HYPHEN
            UScript.CANADIAN_ABORIGINAL -> Paint.END_HYPHEN_EDIT_INSERT_UCAS_HYPHEN
            UScript.ARABIC -> return null
            else -> Paint.END_HYPHEN_EDIT_INSERT_HYPHEN
        }
    var style = resolveDefaults(input.style, input.layoutDirection).toSpanStyle()
    var runStart = start
    var contextEnd = source.length
    for (range in source.spanStyles) {
        if (range.start <= offset && range.end > offset) {
            val run =
                if (range.item.fontSize.type == TextUnitType.Em)
                    range.item.copy(fontSize = style.fontSize * range.item.fontSize.value)
                else range.item
            style = style.merge(run)
        }
        for (boundary in listOf(range.start, range.end)) {
            if (boundary <= offset) runStart = maxOf(runStart, boundary)
            if (boundary >= end) contextEnd = minOf(contextEnd, boundary)
        }
    }
    for (placeholder in input.placeholders) {
        if (offset >= placeholder.start && offset < placeholder.end) return null
        if (placeholder.end <= offset) runStart = maxOf(runStart, placeholder.end)
        if (placeholder.start >= end) contextEnd = minOf(contextEnd, placeholder.start)
    }
    for (index in end until contextEnd) if (forcedBreak(source[index])) {
        contextEnd = index
        break
    }
    // Defaults come from Compose's public resolver; no font size or family is invented.
    if (style.fontSize.type != TextUnitType.Sp) return null
    val paint =
        TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            hinting = Paint.HINTING_ON
            when (input.style.textMotion) {
                null,
                TextMotion.Static -> Unit
                TextMotion.Animated -> {
                    flags = flags or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG
                    hinting = Paint.HINTING_OFF
                }
                else -> return null
            }
            // The calibration reference is a standalone native run. Android 35+
            // trims half letter spacing at both physical paragraph edges. Applying
            // the same flags to raw and edited runs preserves the native edit delta.
            if (Build.VERSION.SDK_INT >= 35)
                flags = flags or Paint.TEXT_RUN_FLAG_LEFT_EDGE or Paint.TEXT_RUN_FLAG_RIGHT_EDGE
            typeface =
                input.fontFamilyResolver
                    .resolve(
                        style.fontFamily,
                        style.fontWeight ?: FontWeight.Normal,
                        style.fontStyle ?: FontStyle.Normal,
                        style.fontSynthesis ?: FontSynthesis.All,
                    )
                    .value as? Typeface ?: return null
            textSize = with(input.density) { style.fontSize.toPx() }
            style.textGeometricTransform?.let {
                textScaleX = it.scaleX
                textSkewX = it.skewX
            }
            fontFeatureSettings = style.fontFeatureSettings
            style.localeList?.let { locales ->
                if (!locales.isEmpty())
                    textLocales =
                        AndroidLocaleList(
                            *locales
                                .map { Locale.forLanguageTag(it.toLanguageTag()) }
                                .toTypedArray(),
                        )
            }
            letterSpacing =
                when (style.letterSpacing.type) {
                    TextUnitType.Em -> style.letterSpacing.value
                    TextUnitType.Sp ->
                        if (textSize * textScaleX == 0f) 0f
                        else
                            with(input.density) { style.letterSpacing.toPx() } /
                                (textSize * textScaleX)
                    else -> 0f
                }
        }
    val native = measure(runStart, end)
    if (native.lineCount != 1) return null
    val expected = nativeLineAdvance(native, 0)
    val chars = source.text.toCharArray()
    val rtl = native.getBidiRunDirection(end - runStart - 1) == ResolvedTextDirection.Rtl
    val raw =
        paint.getTextRunAdvances(
            chars,
            runStart,
            end - runStart,
            runStart,
            contextEnd - runStart,
            rtl,
            null,
            0,
        )
    // Calibration catches metrics that public TextPaint cannot reproduce (including
    // unsupported style combinations), rather than silently substituting a font.
    if (kotlin.math.abs(raw - expected) > 0.01f) return null
    paint.endHyphenEdit = edit
    val edited =
        paint.getTextRunAdvances(
            chars,
            runStart,
            end - runStart,
            runStart,
            contextEnd - runStart,
            rtl,
            null,
            0,
        )
    return edited - raw
}

/** Keep native fractional advances until final intrinsic pixel rounding. */
private fun nativeLineAdvance(result: TextLayoutResult, line: Int): Float {
    val start = result.getLineStart(line)
    var end = result.getLineEnd(line)
    val text = result.layoutInput.text
    while (end > start && forcedBreak(text[end - 1])) end--
    if (start == end) return 0f
    val direction = result.getBidiRunDirection(start)
    // Logical endpoints delimit the physical advance only for a uniform bidi run.
    // Keep the native physical line bounds for mixed-direction lines.
    if ((start until end).any { result.getBidiRunDirection(it) != direction })
        return result.getLineRight(line) - result.getLineLeft(line)
    return kotlin.math.abs(
        result.getHorizontalPosition(end, true) - result.getHorizontalPosition(start, true),
    )
}
