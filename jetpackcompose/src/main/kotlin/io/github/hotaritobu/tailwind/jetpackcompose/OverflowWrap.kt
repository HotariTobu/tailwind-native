package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.text.TextLayoutResult

internal data class TWOverflowWrapDeclaration(
    val policy: TW.OverflowWrap,
    val allowsWrapping: Boolean,
) {
    val permitsEmergencyBreaks: Boolean
        get() = allowsWrapping && policy != TW.OverflowWrap.Normal

    val intrinsicWrapping: TW.TextIntrinsicWrap
        get() =
            when {
                !allowsWrapping -> TW.TextIntrinsicWrap.NoWrap
                policy == TW.OverflowWrap.Anywhere -> TW.TextIntrinsicWrap.Anywhere
                else -> TW.TextIntrinsicWrap.Normal
            }
}

/**
 * Intrinsic-sizing part of overflow-wrap; retains BasicText/BasicTextField and its original
 * source/state. Configure wrapping on that native component. This does not suppress its emergency
 * breaks.
 */
public fun Modifier.textIntrinsic(
    layout: TextLayoutResult?,
    overflowWrap: TW.OverflowWrap,
    allowsWrapping: Boolean = layout?.layoutInput?.softWrap ?: true,
    hyphens: TW.TextIntrinsicHyphens = TW.TextIntrinsicHyphens.Manual,
    active: Boolean = true,
): Modifier =
    textIntrinsic(
        layout,
        TWOverflowWrapDeclaration(overflowWrap, allowsWrapping).intrinsicWrapping,
        hyphens,
        active,
    )

/** Source-aware minimum-content sizing on the original native component. */
public fun Modifier.wMin(
    layout: TextLayoutResult?,
    overflowWrap: TW.OverflowWrap,
    allowsWrapping: Boolean = layout?.layoutInput?.softWrap ?: true,
    hyphens: TW.TextIntrinsicHyphens = TW.TextIntrinsicHyphens.Manual,
    active: Boolean = true,
): Modifier =
    wMin(
        layout,
        TWOverflowWrapDeclaration(overflowWrap, allowsWrapping).intrinsicWrapping,
        hyphens,
        active,
    )
