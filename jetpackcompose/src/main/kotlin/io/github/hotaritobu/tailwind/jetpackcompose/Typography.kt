package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.BaselineShift
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextIndent
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp

public fun TextStyle.fontFamily(family: TW.FontFamily): TextStyle = copy(fontFamily = family.native)

public fun TextStyle.fontSans(): TextStyle = fontFamily(TW.FontFamily.Sans)

public fun TextStyle.fontSerif(): TextStyle = fontFamily(TW.FontFamily.Serif)

public fun TextStyle.fontMono(): TextStyle = fontFamily(TW.FontFamily.Mono)

public fun TextStyle.italicText(active: Boolean = true): TextStyle =
    copy(fontStyle = if (active) FontStyle.Italic else FontStyle.Normal)

public fun TextStyle.notItalic(): TextStyle = copy(fontStyle = FontStyle.Normal)

private fun textDecorationValue(underline: Boolean, lineThrough: Boolean): TextDecoration {
    val lines = buildList {
        if (underline) add(TextDecoration.Underline)
        if (lineThrough) add(TextDecoration.LineThrough)
    }
    return if (lines.isEmpty()) TextDecoration.None else TextDecoration.combine(lines)
}

public fun TextStyle.textDecoration(
    underline: Boolean = false,
    lineThrough: Boolean = false,
): TextStyle = copy(textDecoration = textDecorationValue(underline, lineThrough))

public fun SpanStyle.textDecoration(
    underline: Boolean = false,
    lineThrough: Boolean = false,
): SpanStyle = copy(textDecoration = textDecorationValue(underline, lineThrough))

public fun SpanStyle.underlineText(): SpanStyle = textDecoration(underline = true)

public fun SpanStyle.lineThrough(): SpanStyle = textDecoration(lineThrough = true)

public fun SpanStyle.noUnderline(): SpanStyle = textDecoration()

public fun TextStyle.underlineText(): TextStyle = textDecoration(underline = true)

public fun TextStyle.lineThrough(): TextStyle = textDecoration(lineThrough = true)

public fun TextStyle.noUnderline(): TextStyle = textDecoration()

public fun TextStyle.tracking(value: Float): TextStyle {
    require(value.isFinite()) { "Tracking must be finite" }
    return copy(letterSpacing = value.em)
}

private val defaultLineHeightStyle =
    LineHeightStyle(
        alignment = LineHeightStyle.Alignment.Center,
        trim = LineHeightStyle.Trim.None,
        mode = LineHeightStyle.Mode.Fixed,
    )

private val tightLineHeightStyle =
    LineHeightStyle(
        alignment = LineHeightStyle.Alignment.Center,
        trim = LineHeightStyle.Trim.Both,
        mode = LineHeightStyle.Mode.Tight,
    )

private fun TextStyle.withLineHeight(height: TextUnit): TextStyle {
    val isTight =
        (height.isEm && height.value <= 1.35f) ||
            (height.isSp &&
                fontSize.isSp &&
                fontSize.value > 0f &&
                height.value / fontSize.value <= 1.35f)
    val resolvedLineHeightStyle =
        if (
            lineHeightStyle == null ||
                lineHeightStyle == defaultLineHeightStyle ||
                lineHeightStyle == tightLineHeightStyle
        ) {
            if (isTight) tightLineHeightStyle else defaultLineHeightStyle
        } else {
            lineHeightStyle
        }
    return copy(
        lineHeight = height,
        lineHeightStyle = resolvedLineHeightStyle,
        platformStyle = platformStyle ?: PlatformTextStyle(includeFontPadding = false),
    )
}

public fun TextStyle.leading(value: Number): TextStyle = withLineHeight(TW.spacing(value).value.sp)

public fun TextStyle.leadingEm(value: Float): TextStyle {
    require(value.isFinite() && value >= 0) { "Line height must be nonnegative and finite" }
    return withLineHeight(value.em)
}

/** Indents the first line of each native paragraph using signed spacing units. */
public fun TextStyle.indent(value: Number): TextStyle =
    copy(textIndent = TextIndent(firstLine = TW.signedSpacing(value).value.sp))

public fun TextStyle.indentEm(value: Float): TextStyle {
    require(value.isFinite()) { "Text indent must be finite" }
    return copy(textIndent = TextIndent(firstLine = value.em))
}

public fun TextStyle.textLeft(): TextStyle = copy(textAlign = TextAlign.Left)

public fun TextStyle.textRight(): TextStyle = copy(textAlign = TextAlign.Right)

public fun TextStyle.textCenter(): TextStyle = copy(textAlign = TextAlign.Center)

public fun TextStyle.textJustify(): TextStyle = copy(textAlign = TextAlign.Justify)

public fun TextStyle.textStart(): TextStyle = copy(textAlign = TextAlign.Start)

public fun TextStyle.textEnd(): TextStyle = copy(textAlign = TextAlign.End)

public fun TextStyle.hyphens(mode: TW.Hyphens): TextStyle = copy(hyphens = mode.native)

public fun TextStyle.hyphensAuto(): TextStyle = copy(hyphens = Hyphens.Auto)

public fun TextStyle.hyphensManual(): TextStyle = hyphens(TW.Hyphens.Manual)

public fun TextStyle.hyphensNone(): TextStyle = copy(hyphens = Hyphens.None)

public fun TextStyle.tracking(token: TW.Tracking): TextStyle = tracking(token.em)

public fun TextStyle.leading(token: TW.Leading): TextStyle = leadingEm(token.em)

public fun TextStyle.font(weight: TW.Weight): TextStyle = copy(fontWeight = weight.native)

public fun TextStyle.text(size: TW.TextSize): TextStyle =
    copy(fontSize = size.native).withLineHeight((size.lineHeight.toFloat() / size.points).em)

public fun TextStyle.text(color: Color): TextStyle = copy(color = color)

public fun SpanStyle.text(color: Color): SpanStyle = copy(color = color)

public fun TextStyle.font(weight: FontWeight): TextStyle = copy(fontWeight = weight)

private fun fontFeatureSettings(existing: String?, settings: Map<String, Int>): String {
    val extra =
        settings.toSortedMap().map { (tag, value) ->
            require(
                tag.length == 4 && tag.all { it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' },
            ) {
                "OpenType tags must contain four ASCII letters or digits"
            }
            require(value >= 0) { "OpenType feature values must be nonnegative" }
            "'$tag' $value"
        }
    return (listOfNotNull(existing?.takeIf { it.isNotBlank() }) + extra).joinToString(", ")
}

public fun TextStyle.fontFeatures(settings: Map<String, Int>): TextStyle =
    copy(fontFeatureSettings = fontFeatureSettings(fontFeatureSettings, settings))

public fun SpanStyle.fontFeatures(settings: Map<String, Int>): SpanStyle =
    copy(fontFeatureSettings = fontFeatureSettings(fontFeatureSettings, settings))

public fun SpanStyle.normalNums(): SpanStyle =
    fontFeatures(
        mapOf(
            "ordn" to 0,
            "zero" to 0,
            "lnum" to 0,
            "onum" to 0,
            "pnum" to 0,
            "tnum" to 0,
            "frac" to 0,
            "afrc" to 0,
        ),
    )

public fun SpanStyle.ordinal(): SpanStyle = fontFeatures(mapOf("ordn" to 1))

public fun SpanStyle.slashedZero(): SpanStyle = fontFeatures(mapOf("zero" to 1))

public fun SpanStyle.liningNums(): SpanStyle = fontFeatures(mapOf("lnum" to 1, "onum" to 0))

public fun SpanStyle.oldstyleNums(): SpanStyle = fontFeatures(mapOf("onum" to 1, "lnum" to 0))

public fun SpanStyle.proportionalNums(): SpanStyle = fontFeatures(mapOf("pnum" to 1, "tnum" to 0))

public fun SpanStyle.tabularNums(): SpanStyle = fontFeatures(mapOf("tnum" to 1, "pnum" to 0))

public fun SpanStyle.diagonalFractions(): SpanStyle = fontFeatures(mapOf("frac" to 1, "afrc" to 0))

public fun SpanStyle.stackedFractions(): SpanStyle = fontFeatures(mapOf("afrc" to 1, "frac" to 0))

public fun TextStyle.normalNums(): TextStyle =
    fontFeatures(
        mapOf(
            "ordn" to 0,
            "zero" to 0,
            "lnum" to 0,
            "onum" to 0,
            "pnum" to 0,
            "tnum" to 0,
            "frac" to 0,
            "afrc" to 0,
        ),
    )

public fun TextStyle.ordinal(): TextStyle = fontFeatures(mapOf("ordn" to 1))

public fun TextStyle.slashedZero(): TextStyle = fontFeatures(mapOf("zero" to 1))

public fun TextStyle.liningNums(): TextStyle = fontFeatures(mapOf("lnum" to 1, "onum" to 0))

public fun TextStyle.oldstyleNums(): TextStyle = fontFeatures(mapOf("onum" to 1, "lnum" to 0))

public fun TextStyle.proportionalNums(): TextStyle = fontFeatures(mapOf("pnum" to 1, "tnum" to 0))

public fun TextStyle.tabularNums(): TextStyle = fontFeatures(mapOf("tnum" to 1, "pnum" to 0))

public fun TextStyle.diagonalFractions(): TextStyle = fontFeatures(mapOf("frac" to 1, "afrc" to 0))

public fun TextStyle.stackedFractions(): TextStyle = fontFeatures(mapOf("afrc" to 1, "frac" to 0))

/** Balance native line lengths without changing text, hyphenation, or word-break rules. */
public fun TextStyle.textBalance(): TextStyle =
    copy(
        lineBreak =
            (if (lineBreak == LineBreak.Unspecified) LineBreak.Simple else lineBreak).copy(
                strategy = LineBreak.Strategy.Balanced,
            ),
    )

/** Use the native paragraph-wide quality strategy while preserving other break rules. */
public fun TextStyle.textPretty(): TextStyle =
    copy(
        lineBreak =
            (if (lineBreak == LineBreak.Unspecified) LineBreak.Simple else lineBreak).copy(
                strategy = LineBreak.Strategy.HighQuality,
            ),
    )

/** Paragraph-scoped utilities for the standard AnnotatedString paragraph ranges. */
public fun ParagraphStyle.indent(value: Number): ParagraphStyle =
    copy(textIndent = TextIndent(firstLine = TW.signedSpacing(value).value.sp))

public fun ParagraphStyle.indentEm(value: Float): ParagraphStyle {
    require(value.isFinite()) { "Text indent must be finite" }
    return copy(textIndent = TextIndent(firstLine = value.em))
}

public fun ParagraphStyle.textLeft(): ParagraphStyle = copy(textAlign = TextAlign.Left)

public fun ParagraphStyle.textRight(): ParagraphStyle = copy(textAlign = TextAlign.Right)

public fun ParagraphStyle.textCenter(): ParagraphStyle = copy(textAlign = TextAlign.Center)

public fun ParagraphStyle.textJustify(): ParagraphStyle = copy(textAlign = TextAlign.Justify)

public fun ParagraphStyle.textStart(): ParagraphStyle = copy(textAlign = TextAlign.Start)

public fun ParagraphStyle.textEnd(): ParagraphStyle = copy(textAlign = TextAlign.End)

public fun ParagraphStyle.hyphens(mode: TW.Hyphens): ParagraphStyle = copy(hyphens = mode.native)

public fun ParagraphStyle.hyphensAuto(): ParagraphStyle = copy(hyphens = Hyphens.Auto)

public fun ParagraphStyle.hyphensManual(): ParagraphStyle = hyphens(TW.Hyphens.Manual)

public fun ParagraphStyle.hyphensNone(): ParagraphStyle = copy(hyphens = Hyphens.None)

/** Raises positive shifts and lowers negative shifts relative to the native baseline. */
public fun SpanStyle.verticalAlign(shift: Float, active: Boolean = true): SpanStyle {
    if (!active) return this
    require(shift.isFinite()) { "Baseline shift must be finite" }
    return copy(baselineShift = BaselineShift(shift))
}

/**
 * Shifts the baseline by a percentage of the line height relative to [fontSize]. For example, 25
 * shifts the baseline by one quarter of the line height.
 */
public fun SpanStyle.verticalAlign(
    percent: Float,
    lineHeight: Float,
    fontSize: Float = this.fontSize.let { if (it.isSp) it.value else 16f },
    active: Boolean = true,
): SpanStyle {
    if (!active) return this
    require(percent.isFinite()) { "Baseline percentage must be finite" }
    require(lineHeight.isFinite() && lineHeight >= 0f) {
        "Line height must be finite and nonnegative"
    }
    require(fontSize.isFinite() && fontSize > 0f) { "Font size must be finite and positive" }
    return verticalAlign(((percent / 100f) * lineHeight) / fontSize)
}

public fun SpanStyle.alignBaseline(active: Boolean = true): SpanStyle =
    verticalAlign(0f, active = active)

/** Uses the CSS default of lowering by one fifth of the parent's font size. */
public fun SpanStyle.alignSub(active: Boolean = true): SpanStyle =
    verticalAlign(-1f / 5f, active = active)

/** Uses the CSS default of raising by one third of the parent's font size. */
public fun SpanStyle.alignSuper(active: Boolean = true): SpanStyle =
    verticalAlign(1f / 3f, active = active)

private fun AnnotatedString.withSpanStyle(style: SpanStyle): AnnotatedString =
    if (isEmpty()) this
    else AnnotatedString.Builder(this).apply { addStyle(style, 0, length) }.toAnnotatedString()

/** Raises positive shifts and lowers negative shifts relative to the native baseline. */
public fun AnnotatedString.verticalAlign(shift: Float, active: Boolean = true): AnnotatedString =
    if (active) withSpanStyle(SpanStyle().verticalAlign(shift)) else this

/**
 * Shifts the baseline by a percentage of the line height relative to [fontSize]. For example, 25
 * shifts the baseline by one quarter of the line height.
 */
public fun AnnotatedString.verticalAlign(
    percent: Float,
    lineHeight: Float,
    fontSize: Float = 16f,
    active: Boolean = true,
): AnnotatedString =
    if (active) {
        withSpanStyle(
            SpanStyle()
                .verticalAlign(percent = percent, lineHeight = lineHeight, fontSize = fontSize),
        )
    } else {
        this
    }

public fun AnnotatedString.alignBaseline(active: Boolean = true): AnnotatedString =
    verticalAlign(0f, active = active)

/** Uses the CSS default of lowering by one fifth of the parent's font size. */
public fun AnnotatedString.alignSub(active: Boolean = true): AnnotatedString =
    verticalAlign(-1f / 5f, active = active)

/** Uses the CSS default of raising by one third of the parent's font size. */
public fun AnnotatedString.alignSuper(active: Boolean = true): AnnotatedString =
    verticalAlign(1f / 3f, active = active)

/**
 * Native BasicText parameters for Tailwind `truncate` (`maxLines = 1`, `overflow = Ellipsis`,
 * `softWrap = false`).
 */
public fun TW.truncate(): TW.TextClamp =
    TW.TextClamp(maxLines = 1, overflow = TextOverflow.Ellipsis, softWrap = false)

/**
 * Native BasicText parameters for Tailwind `line-clamp-*` (`maxLines = lines`, `overflow =
 * Ellipsis`, `softWrap = true`).
 */
public fun TW.lineClamp(lines: Int): TW.TextClamp {
    require(lines > 0) { "Line clamp must be positive" }
    return TW.TextClamp(maxLines = lines, overflow = TextOverflow.Ellipsis, softWrap = true)
}

/**
 * Native BasicText parameters for Tailwind `line-clamp-none` (`maxLines = Int.MAX_VALUE`, `overflow
 * = Clip`, `softWrap = true`).
 */
public fun TW.lineClampNone(): TW.TextClamp = TW.TextClamp()
