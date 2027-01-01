package io.github.hotaritobu.tailwind.jetpackcompose

import android.icu.text.CaseMap
import android.icu.text.Edits
import androidx.compose.foundation.text.input.OutputTransformation
import androidx.compose.foundation.text.input.TextFieldBuffer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.platform.LocalLocale
import java.util.Locale

@Composable
public fun TW.uppercase(text: String, active: Boolean = true): String =
    if (active) text.uppercase(LocalLocale.current.platformLocale) else text

@Composable
public fun TW.lowercase(text: String, active: Boolean = true): String =
    if (active) text.lowercase(LocalLocale.current.platformLocale) else text

@Composable
public fun TW.capitalize(text: String, active: Boolean = true): String =
    if (active)
        CaseMap.toTitle().noLowercase().apply(LocalLocale.current.platformLocale, null, text)
    else text

/** Leaves text casing unchanged, matching CSS `text-transform: none` (`normal-case`). */
public fun TW.normalCase(text: String, active: Boolean = true): String = if (active) text else text

/** Display-only case conversion for the standard BasicTextField outputTransformation. */
@Composable
public fun TW.uppercase(active: Boolean = true): OutputTransformation =
    caseOutput(TextCase.Upper, active)

@Composable
public fun TW.lowercase(active: Boolean = true): OutputTransformation =
    caseOutput(TextCase.Lower, active)

@Composable
public fun TW.capitalize(active: Boolean = true): OutputTransformation =
    caseOutput(TextCase.Title, active)

/** Display-only identity case transform for the standard BasicTextField outputTransformation. */
@Composable
public fun TW.normalCase(active: Boolean = true): OutputTransformation {
    val activeState = rememberUpdatedState(active)
    return remember { OutputTransformation { if (activeState.value) return@OutputTransformation } }
}

private enum class TextCase {
    Upper,
    Lower,
    Title,
}

@Composable
private fun caseOutput(mode: TextCase, active: Boolean): OutputTransformation {
    val modeState = rememberUpdatedState(mode)
    val activeState = rememberUpdatedState(active)
    val localeState = rememberUpdatedState(LocalLocale.current.platformLocale)
    return remember {
        OutputTransformation {
            if (activeState.value) transformCase(modeState.value, localeState.value)
        }
    }
}

private fun TextFieldBuffer.transformCase(mode: TextCase, locale: Locale) {
    val source = asCharSequence().toString()
    val result = StringBuilder()
    val edits = Edits()
    when (mode) {
        TextCase.Upper -> CaseMap.toUpper().apply(locale, source, result, edits)
        TextCase.Lower -> CaseMap.toLower().apply(locale, source, result, edits)
        TextCase.Title -> CaseMap.toTitle().noLowercase().apply(locale, null, source, result, edits)
    }
    // Fine edits retain each unchanged caret boundary and each native expansion.
    // Replacing the whole string would turn it into a single selection wedge.
    val iterator = edits.fineChangesIterator
    val changes = mutableListOf<Triple<Int, Int, String>>()
    while (iterator.next()) {
        val from = iterator.sourceIndex()
        val output = iterator.destinationIndex()
        changes +=
            Triple(
                from,
                from + iterator.oldLength(),
                result.substring(output, output + iterator.newLength()),
            )
    }
    for ((start, end, replacement) in changes.asReversed()) replace(start, end, replacement)
}
