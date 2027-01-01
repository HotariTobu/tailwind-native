package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

@Composable
private fun themedMarginUnits(token: TW.ThemeLength, negative: Boolean) =
    TW.length(token) / TW.spacing(1).value * if (negative) -1 else 1

@Composable
public fun Modifier.m(token: TW.ThemeLength, negative: Boolean = false): Modifier =
    m(themedMarginUnits(token, negative))

@Composable
public fun Modifier.mx(token: TW.ThemeLength, negative: Boolean = false): Modifier =
    mx(themedMarginUnits(token, negative))

@Composable
public fun Modifier.my(token: TW.ThemeLength, negative: Boolean = false): Modifier =
    my(themedMarginUnits(token, negative))

@Composable
public fun Modifier.mbs(token: TW.ThemeLength, negative: Boolean = false): Modifier =
    mt(token, negative)

@Composable
public fun Modifier.mbe(token: TW.ThemeLength, negative: Boolean = false): Modifier =
    mb(token, negative)

@Composable
public fun Modifier.mt(token: TW.ThemeLength, negative: Boolean = false): Modifier =
    mt(themedMarginUnits(token, negative))

@Composable
public fun Modifier.mb(token: TW.ThemeLength, negative: Boolean = false): Modifier =
    mb(themedMarginUnits(token, negative))

@Composable
public fun Modifier.ms(token: TW.ThemeLength, negative: Boolean = false): Modifier =
    ms(themedMarginUnits(token, negative))

@Composable
public fun Modifier.me(token: TW.ThemeLength, negative: Boolean = false): Modifier =
    me(themedMarginUnits(token, negative))

@Composable
public fun Modifier.ml(token: TW.ThemeLength, negative: Boolean = false): Modifier =
    ml(themedMarginUnits(token, negative))

@Composable
public fun Modifier.mr(token: TW.ThemeLength, negative: Boolean = false): Modifier =
    mr(themedMarginUnits(token, negative))

@Composable
public fun Modifier.spaceX(
    token: TW.ThemeLength,
    index: Int,
    count: Int,
    reverse: Boolean = false,
    negative: Boolean = false,
): Modifier = spaceX(themedMarginUnits(token, negative), index, count, reverse)

@Composable
public fun Modifier.spaceY(
    token: TW.ThemeLength,
    index: Int,
    count: Int,
    reverse: Boolean = false,
    negative: Boolean = false,
): Modifier = spaceY(themedMarginUnits(token, negative), index, count, reverse)
