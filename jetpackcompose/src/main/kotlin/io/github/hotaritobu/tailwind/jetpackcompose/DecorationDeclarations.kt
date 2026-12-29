package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color

internal enum class TWCorner {
    TL,
    TR,
    BR,
    BL,
    SS,
    SE,
    EE,
    ES,
}

private val physicalCorners = setOf(TWCorner.TL, TWCorner.TR, TWCorner.BR, TWCorner.BL)

internal fun Modifier.roundedDeclaration(
    radius: TW.Radius,
    targets: Set<TWCorner> = physicalCorners,
): Modifier =
    elementDeclaration(
        TWResolvedElementRecord.Decoration(TWElementDecorationOperation.Corners(targets, radius)),
    )

internal fun Modifier.borderDeclaration(
    color: Color,
    width: Float,
    radius: TW.Radius?,
    style: TW.LineStyle,
    edges: Set<TW.Edge>? = null,
): Modifier =
    elementDeclaration(
        TWResolvedElementRecord.Decoration(
            TWElementDecorationOperation.Border(
                edges,
                TWBorderSide(color, width, style),
                radius,
            ),
        ),
    )

internal fun Modifier.backgroundDeclaration(color: Color): Modifier =
    elementDeclaration(
        TWResolvedElementRecord.Decoration(TWElementDecorationOperation.Background(color)),
    )

internal fun Modifier.overflowDeclaration(hidden: Boolean = true): Modifier =
    elementDeclaration(
        TWResolvedElementRecord.Decoration(TWElementDecorationOperation.Overflow(hidden)),
    )

internal fun Modifier.replacedContentDeclaration(): Modifier =
    elementDeclaration(
        TWResolvedElementRecord.Decoration(TWElementDecorationOperation.ReplacedContent),
    )
