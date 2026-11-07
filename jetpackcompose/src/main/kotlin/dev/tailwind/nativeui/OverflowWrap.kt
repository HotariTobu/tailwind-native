package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.text.TextLayoutResult

/** Emergency wrapping and intrinsic sizing are separate parts of this policy. */
enum class TWOverflowWrap { Normal, BreakWord, Anywhere }

internal data class TWOverflowWrapDeclaration(val policy: TWOverflowWrap, val allowsWrapping: Boolean) {
    val permitsEmergencyBreaks: Boolean get() = allowsWrapping && policy != TWOverflowWrap.Normal
    val intrinsicWrapping: TWTextIntrinsicWrap get() = when {
        !allowsWrapping -> TWTextIntrinsicWrap.NoWrap
        policy == TWOverflowWrap.Anywhere -> TWTextIntrinsicWrap.Anywhere
        else -> TWTextIntrinsicWrap.Normal
    }
}

/** Intrinsic-sizing part of overflow-wrap; retains BasicText/BasicTextField and its original source/state.
 * Configure wrapping on that native component. This does not suppress its emergency breaks. */
fun Modifier.textIntrinsic(
    layout: TextLayoutResult?, overflowWrap: TWOverflowWrap,
    allowsWrapping: Boolean = layout?.layoutInput?.softWrap ?: true,
    hyphens: TWTextIntrinsicHyphens = TWTextIntrinsicHyphens.Manual, active: Boolean = true,
): Modifier = textIntrinsic(layout, TWOverflowWrapDeclaration(overflowWrap, allowsWrapping).intrinsicWrapping, hyphens, active)

/** Source-aware minimum-content sizing on the original native component. */
fun Modifier.wMin(
    layout: TextLayoutResult?, overflowWrap: TWOverflowWrap,
    allowsWrapping: Boolean = layout?.layoutInput?.softWrap ?: true,
    hyphens: TWTextIntrinsicHyphens = TWTextIntrinsicHyphens.Manual, active: Boolean = true,
): Modifier = wMin(layout, TWOverflowWrapDeclaration(overflowWrap, allowsWrapping).intrinsicWrapping, hyphens, active)
