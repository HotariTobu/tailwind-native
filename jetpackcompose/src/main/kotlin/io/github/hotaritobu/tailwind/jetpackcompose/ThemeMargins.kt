package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

@Composable
private fun themedMarginUnits(token: TW.ThemeLength, negative: Boolean) =
    TW.length(token) / TW.spacing(1).value * if (negative) -1 else 1

@Composable
fun Modifier.m(token: TW.ThemeLength, negative: Boolean = false) =
    m(themedMarginUnits(token, negative))

@Composable
fun Modifier.mx(token: TW.ThemeLength, negative: Boolean = false) =
    mx(themedMarginUnits(token, negative))

@Composable
fun Modifier.my(token: TW.ThemeLength, negative: Boolean = false) =
    my(themedMarginUnits(token, negative))

@Composable fun Modifier.mbs(token: TW.ThemeLength, negative: Boolean = false) = mt(token, negative)

@Composable fun Modifier.mbe(token: TW.ThemeLength, negative: Boolean = false) = mb(token, negative)

@Composable
fun Modifier.mt(token: TW.ThemeLength, negative: Boolean = false) =
    mt(themedMarginUnits(token, negative))

@Composable
fun Modifier.mb(token: TW.ThemeLength, negative: Boolean = false) =
    mb(themedMarginUnits(token, negative))

@Composable
fun Modifier.ms(token: TW.ThemeLength, negative: Boolean = false) =
    ms(themedMarginUnits(token, negative))

@Composable
fun Modifier.me(token: TW.ThemeLength, negative: Boolean = false) =
    me(themedMarginUnits(token, negative))

@Composable
fun Modifier.ml(token: TW.ThemeLength, negative: Boolean = false) =
    ml(themedMarginUnits(token, negative))

@Composable
fun Modifier.mr(token: TW.ThemeLength, negative: Boolean = false) =
    mr(themedMarginUnits(token, negative))

@Composable
fun Modifier.spaceX(
    token: TW.ThemeLength,
    index: Int,
    count: Int,
    reverse: Boolean = false,
    negative: Boolean = false,
): Modifier = spaceX(themedMarginUnits(token, negative), index, count, reverse)

@Composable
fun Modifier.spaceY(
    token: TW.ThemeLength,
    index: Int,
    count: Int,
    reverse: Boolean = false,
    negative: Boolean = false,
): Modifier = spaceY(themedMarginUnits(token, negative), index, count, reverse)
