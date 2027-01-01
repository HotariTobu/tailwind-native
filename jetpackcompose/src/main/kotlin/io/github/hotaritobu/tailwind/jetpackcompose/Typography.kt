package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextIndent
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp

fun TextStyle.fontFamily(family: TW.FontFamily) = copy(fontFamily = family.native)

fun TextStyle.fontSans() = fontFamily(TW.FontFamily.Sans)

fun TextStyle.fontSerif() = fontFamily(TW.FontFamily.Serif)

fun TextStyle.fontMono() = fontFamily(TW.FontFamily.Mono)

fun TextStyle.italicText(active: Boolean = true) =
    copy(fontStyle = if (active) FontStyle.Italic else FontStyle.Normal)

fun TextStyle.notItalic() = copy(fontStyle = FontStyle.Normal)

private fun textDecorationValue(underline: Boolean, lineThrough: Boolean): TextDecoration {
    val lines = buildList {
        if (underline) add(TextDecoration.Underline)
        if (lineThrough) add(TextDecoration.LineThrough)
    }
    return if (lines.isEmpty()) TextDecoration.None else TextDecoration.combine(lines)
}

fun TextStyle.textDecoration(underline: Boolean = false, lineThrough: Boolean = false): TextStyle =
    copy(textDecoration = textDecorationValue(underline, lineThrough))

fun SpanStyle.textDecoration(underline: Boolean = false, lineThrough: Boolean = false): SpanStyle =
    copy(textDecoration = textDecorationValue(underline, lineThrough))

fun SpanStyle.underlineText() = textDecoration(underline = true)

fun SpanStyle.lineThrough() = textDecoration(lineThrough = true)

fun SpanStyle.noUnderline() = textDecoration()

fun TextStyle.underlineText() = textDecoration(underline = true)

fun TextStyle.lineThrough() = textDecoration(lineThrough = true)

fun TextStyle.noUnderline() = textDecoration()

fun TextStyle.tracking(value: Float): TextStyle {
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

fun TextStyle.leading(value: Number): TextStyle = withLineHeight(TW.spacing(value).value.sp)

fun TextStyle.leadingEm(value: Float): TextStyle {
    require(value.isFinite() && value >= 0) { "Line height must be nonnegative and finite" }
    return withLineHeight(value.em)
}

/** Indents the first line of each native paragraph using signed spacing units. */
fun TextStyle.indent(value: Number) =
    copy(textIndent = TextIndent(firstLine = TW.signedSpacing(value).value.sp))

fun TextStyle.indentEm(value: Float): TextStyle {
    require(value.isFinite()) { "Text indent must be finite" }
    return copy(textIndent = TextIndent(firstLine = value.em))
}

fun TextStyle.textLeft() = copy(textAlign = TextAlign.Left)

fun TextStyle.textRight() = copy(textAlign = TextAlign.Right)

fun TextStyle.textCenter() = copy(textAlign = TextAlign.Center)

fun TextStyle.textJustify() = copy(textAlign = TextAlign.Justify)

fun TextStyle.textStart() = copy(textAlign = TextAlign.Start)

fun TextStyle.textEnd() = copy(textAlign = TextAlign.End)

fun TextStyle.hyphensAuto() = copy(hyphens = Hyphens.Auto)

fun TextStyle.hyphensNone() = copy(hyphens = Hyphens.None)

fun TextStyle.tracking(token: TW.Tracking) = tracking(token.em)

fun TextStyle.leading(token: TW.Leading) = leadingEm(token.em)

fun TextStyle.font(weight: TW.Weight) = copy(fontWeight = weight.native)

fun TextStyle.text(size: TW.TextSize) =
    copy(fontSize = size.native).withLineHeight((size.lineHeight.toFloat() / size.points).em)

fun TextStyle.text(color: Color) = copy(color = color)

fun SpanStyle.text(color: Color) = copy(color = color)

fun TextStyle.font(weight: FontWeight) = copy(fontWeight = weight)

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

fun TextStyle.fontFeatures(settings: Map<String, Int>): TextStyle =
    copy(fontFeatureSettings = fontFeatureSettings(fontFeatureSettings, settings))

fun SpanStyle.fontFeatures(settings: Map<String, Int>): SpanStyle =
    copy(fontFeatureSettings = fontFeatureSettings(fontFeatureSettings, settings))

fun SpanStyle.normalNums() =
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

fun SpanStyle.ordinal() = fontFeatures(mapOf("ordn" to 1))

fun SpanStyle.slashedZero() = fontFeatures(mapOf("zero" to 1))

fun SpanStyle.liningNums() = fontFeatures(mapOf("lnum" to 1, "onum" to 0))

fun SpanStyle.oldstyleNums() = fontFeatures(mapOf("onum" to 1, "lnum" to 0))

fun SpanStyle.proportionalNums() = fontFeatures(mapOf("pnum" to 1, "tnum" to 0))

fun SpanStyle.tabularNums() = fontFeatures(mapOf("tnum" to 1, "pnum" to 0))

fun SpanStyle.diagonalFractions() = fontFeatures(mapOf("frac" to 1, "afrc" to 0))

fun SpanStyle.stackedFractions() = fontFeatures(mapOf("afrc" to 1, "frac" to 0))

fun TextStyle.normalNums() =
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

fun TextStyle.ordinal() = fontFeatures(mapOf("ordn" to 1))

fun TextStyle.slashedZero() = fontFeatures(mapOf("zero" to 1))

fun TextStyle.liningNums() = fontFeatures(mapOf("lnum" to 1, "onum" to 0))

fun TextStyle.oldstyleNums() = fontFeatures(mapOf("onum" to 1, "lnum" to 0))

fun TextStyle.proportionalNums() = fontFeatures(mapOf("pnum" to 1, "tnum" to 0))

fun TextStyle.tabularNums() = fontFeatures(mapOf("tnum" to 1, "pnum" to 0))

fun TextStyle.diagonalFractions() = fontFeatures(mapOf("frac" to 1, "afrc" to 0))

fun TextStyle.stackedFractions() = fontFeatures(mapOf("afrc" to 1, "frac" to 0))

/** Balance native line lengths without changing text, hyphenation, or word-break rules. */
fun TextStyle.textBalance(): TextStyle =
    copy(
        lineBreak =
            (if (lineBreak == LineBreak.Unspecified) LineBreak.Simple else lineBreak).copy(
                strategy = LineBreak.Strategy.Balanced,
            ),
    )

/** Use the native paragraph-wide quality strategy while preserving other break rules. */
fun TextStyle.textPretty(): TextStyle =
    copy(
        lineBreak =
            (if (lineBreak == LineBreak.Unspecified) LineBreak.Simple else lineBreak).copy(
                strategy = LineBreak.Strategy.HighQuality,
            ),
    )

/** Paragraph-scoped utilities for the standard AnnotatedString paragraph ranges. */
fun ParagraphStyle.indent(value: Number) =
    copy(textIndent = TextIndent(firstLine = TW.signedSpacing(value).value.sp))

fun ParagraphStyle.indentEm(value: Float): ParagraphStyle {
    require(value.isFinite()) { "Text indent must be finite" }
    return copy(textIndent = TextIndent(firstLine = value.em))
}

fun ParagraphStyle.textLeft() = copy(textAlign = TextAlign.Left)

fun ParagraphStyle.textRight() = copy(textAlign = TextAlign.Right)

fun ParagraphStyle.textCenter() = copy(textAlign = TextAlign.Center)

fun ParagraphStyle.textJustify() = copy(textAlign = TextAlign.Justify)

fun ParagraphStyle.textStart() = copy(textAlign = TextAlign.Start)

fun ParagraphStyle.textEnd() = copy(textAlign = TextAlign.End)

fun ParagraphStyle.hyphensAuto() = copy(hyphens = Hyphens.Auto)

fun ParagraphStyle.hyphensNone() = copy(hyphens = Hyphens.None)
