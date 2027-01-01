package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.ProvidableCompositionLocal
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.text.TextStyle

public val LocalTWDarkTheme: ProvidableCompositionLocal<Boolean?> =
    staticCompositionLocalOf<Boolean?> { null }
private val preflightTextStyle = TextStyle.Default.text(TW.TextSize.Base)
public val LocalTWTextStyle: ProvidableCompositionLocal<TextStyle> = staticCompositionLocalOf {
    preflightTextStyle
}

/** Supplies inherited text defaults for TextStyle.preflight and environment variants. */
@Composable
public fun TWPreflight(
    dark: Boolean = LocalTWDarkTheme.current ?: isSystemInDarkTheme(),
    content: @Composable () -> Unit,
) {
    val inherited = preflightTextStyle.merge(LocalTWTextStyle.current)
    CompositionLocalProvider(
        LocalTWDarkTheme provides dark,
        LocalTWTextStyle provides inherited,
    ) {
        content()
    }
}

@Composable
public fun TextStyle.preflight(): TextStyle =
    preflightTextStyle.merge(LocalTWTextStyle.current).merge(this)
