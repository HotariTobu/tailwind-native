package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp

/** Named lengths use native dp, independent of the numeric spacing multiplier. */
@Composable public fun TW.length(token: TW.ThemeLength): Float = LocalTWTheme.current.length(token)

@Composable
public fun Modifier.w(token: TW.ThemeLength): Modifier =
    sizing(TWSizing(width = TW.length(token).dp))

@Composable
public fun Modifier.h(token: TW.ThemeLength): Modifier =
    sizing(TWSizing(height = TW.length(token).dp))

@Composable
public fun Modifier.size(token: TW.ThemeLength): Modifier =
    sizing(TWSizing(width = TW.length(token).dp, height = TW.length(token).dp))

@Composable
public fun Modifier.minW(token: TW.ThemeLength): Modifier =
    sizing(TWSizing(minWidth = TW.length(token).dp))

@Composable
public fun Modifier.maxW(token: TW.ThemeLength): Modifier =
    sizing(TWSizing(maxWidth = TW.length(token).dp))

@Composable
public fun Modifier.minH(token: TW.ThemeLength): Modifier =
    sizing(TWSizing(minHeight = TW.length(token).dp))

@Composable
public fun Modifier.maxH(token: TW.ThemeLength): Modifier =
    sizing(TWSizing(maxHeight = TW.length(token).dp))

@Composable
public fun Modifier.p(token: TW.ThemeLength): Modifier =
    paddingDeclaration(
        start = TW.length(token).dp,
        top = TW.length(token).dp,
        end = TW.length(token).dp,
        bottom = TW.length(token).dp,
    )

@Composable
public fun Modifier.px(token: TW.ThemeLength): Modifier =
    paddingDeclaration(start = TW.length(token).dp, end = TW.length(token).dp)

@Composable
public fun Modifier.py(token: TW.ThemeLength): Modifier =
    paddingDeclaration(top = TW.length(token).dp, bottom = TW.length(token).dp)

@Composable public fun Modifier.pbs(token: TW.ThemeLength): Modifier = pt(token)

@Composable public fun Modifier.pbe(token: TW.ThemeLength): Modifier = pb(token)

@Composable
public fun Modifier.pt(token: TW.ThemeLength): Modifier =
    paddingDeclaration(top = TW.length(token).dp)

@Composable
public fun Modifier.pb(token: TW.ThemeLength): Modifier =
    paddingDeclaration(bottom = TW.length(token).dp)

@Composable
public fun Modifier.ps(token: TW.ThemeLength): Modifier =
    paddingDeclaration(start = TW.length(token).dp)

@Composable
public fun Modifier.pe(token: TW.ThemeLength): Modifier =
    paddingDeclaration(end = TW.length(token).dp)

@Composable
public fun Modifier.pl(token: TW.ThemeLength): Modifier =
    paddingDeclaration(left = TW.length(token).dp)

@Composable
public fun Modifier.pr(token: TW.ThemeLength): Modifier =
    paddingDeclaration(right = TW.length(token).dp)
