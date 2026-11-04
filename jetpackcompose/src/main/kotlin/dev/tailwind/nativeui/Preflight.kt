package dev.tailwind.nativeui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle

val LocalTWDarkTheme = staticCompositionLocalOf<Boolean?> { null }
val LocalTWTextStyle = staticCompositionLocalOf { TextStyle(color = Color.Black).text(TW.TextSize.Base) }

/** An explicit base text environment, independent of Material typography and colors. */
@Composable
fun TWPreflight(dark: Boolean = isSystemInDarkTheme(), content: @Composable () -> Unit) {
    val foreground = if (dark) Color.White else Color.Black
    CompositionLocalProvider(
        LocalTWDarkTheme provides dark,
        LocalTWTextStyle provides TextStyle(color = foreground).text(TW.TextSize.Base)
    ) {
        content()
    }
}

@Composable
fun TextStyle.preflight(): TextStyle = LocalTWTextStyle.current.merge(this)
