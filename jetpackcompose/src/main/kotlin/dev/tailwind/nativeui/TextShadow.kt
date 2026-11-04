package dev.tailwind.nativeui

import androidx.compose.runtime.Composable
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import kotlin.math.max

@Composable
private fun textShadowValue(color: Color, blur: Number, x: Number, y: Number): Shadow {
    val radius = nativeFloat(finiteNumber(blur))
    require(radius >= 0) { "Text shadow blur must be nonnegative" }
    val density = LocalDensity.current.density
    val sigma = radius * density / 2
    val nativeRadius = if (sigma == 0f) 0f else max(.001f, (sigma - .5f) / .57735f)
    val shadow = Shadow(color, Offset(nativeFloat(finiteNumber(x)) * density, nativeFloat(finiteNumber(y)) * density), nativeRadius)
    // Shadow.None is black at the origin with zero radius. An equivalent black
    // in linear sRGB keeps the color and zero radius without matching that sentinel.
    return if (shadow == Shadow.None) shadow.copy(color = color.convert(ColorSpaces.LinearSrgb)) else shadow
}

/** Text-only shadow; offsets and CSS blur radius use dp and do not change text layout. */
@Composable
fun TextStyle.textShadow(color: Color, blur: Number = 0, x: Number = 0, y: Number = 0): TextStyle =
    copy(shadow = textShadowValue(color, blur, x, y))

@Composable
fun SpanStyle.textShadow(color: Color, blur: Number = 0, x: Number = 0, y: Number = 0): SpanStyle =
    copy(shadow = textShadowValue(color, blur, x, y))

fun TextStyle.textShadowNone(): TextStyle = copy(shadow = Shadow.None)
// Native span shadows are applied directly to TextPaint; transparent clears
// inherited shadows without turning Shadow.None's black origin into a visible shadow.
fun SpanStyle.textShadowNone(): SpanStyle = copy(shadow = Shadow(Color.Transparent))
