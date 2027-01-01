package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.takeOrElse
import androidx.compose.ui.text.TextStyle

/** Pass to the standard BasicTextField cursorBrush; selection colors remain native. */
public fun TW.caret(color: Color): Brush = SolidColor(color)

@Composable public fun TW.caret(token: TW.ThemeColor): Brush = caret(color(token))

/** Follow the supplied native text style; unspecified text uses BasicTextField's black default. */
public fun TW.caretAuto(style: TextStyle = TextStyle.Default): Brush =
    caret(style.color.takeOrElse { Color.Black })
