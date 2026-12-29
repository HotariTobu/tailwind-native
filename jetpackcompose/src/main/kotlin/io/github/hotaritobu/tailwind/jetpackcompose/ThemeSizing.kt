package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp

/** Named lengths use native dp, independent of the numeric spacing multiplier. */
@Composable fun TW.length(token: TW.ThemeLength): Float = LocalTWTheme.current.length(token)

@Composable fun Modifier.w(token: TW.ThemeLength) = sizing(TWSizing(width = TW.length(token).dp))

@Composable fun Modifier.h(token: TW.ThemeLength) = sizing(TWSizing(height = TW.length(token).dp))

@Composable
fun Modifier.size(token: TW.ThemeLength) =
    sizing(TWSizing(width = TW.length(token).dp, height = TW.length(token).dp))

@Composable
fun Modifier.minW(token: TW.ThemeLength) = sizing(TWSizing(minWidth = TW.length(token).dp))

@Composable
fun Modifier.maxW(token: TW.ThemeLength) = sizing(TWSizing(maxWidth = TW.length(token).dp))

@Composable
fun Modifier.minH(token: TW.ThemeLength) = sizing(TWSizing(minHeight = TW.length(token).dp))

@Composable
fun Modifier.maxH(token: TW.ThemeLength) = sizing(TWSizing(maxHeight = TW.length(token).dp))

@Composable
fun Modifier.p(token: TW.ThemeLength) =
    paddingDeclaration(
        start = TW.length(token).dp,
        top = TW.length(token).dp,
        end = TW.length(token).dp,
        bottom = TW.length(token).dp,
    )

@Composable
fun Modifier.px(token: TW.ThemeLength) =
    paddingDeclaration(start = TW.length(token).dp, end = TW.length(token).dp)

@Composable
fun Modifier.py(token: TW.ThemeLength) =
    paddingDeclaration(top = TW.length(token).dp, bottom = TW.length(token).dp)

@Composable fun Modifier.pbs(token: TW.ThemeLength) = pt(token)

@Composable fun Modifier.pbe(token: TW.ThemeLength) = pb(token)

@Composable fun Modifier.pt(token: TW.ThemeLength) = paddingDeclaration(top = TW.length(token).dp)

@Composable
fun Modifier.pb(token: TW.ThemeLength) = paddingDeclaration(bottom = TW.length(token).dp)

@Composable fun Modifier.ps(token: TW.ThemeLength) = paddingDeclaration(start = TW.length(token).dp)

@Composable fun Modifier.pe(token: TW.ThemeLength) = paddingDeclaration(end = TW.length(token).dp)

@Composable fun Modifier.pl(token: TW.ThemeLength) = paddingDeclaration(left = TW.length(token).dp)

@Composable fun Modifier.pr(token: TW.ThemeLength) = paddingDeclaration(right = TW.length(token).dp)
