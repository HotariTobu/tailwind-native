@file:OptIn(
    androidx.compose.foundation.layout.ExperimentalFlexBoxApi::class,
    androidx.compose.foundation.layout.ExperimentalGridApi::class,
)

package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlexBoxConfig
import androidx.compose.foundation.layout.GridConfigurationScope
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp

@Composable
public fun TW.gap(token: TW.ThemeLength): Arrangement.HorizontalOrVertical =
    Arrangement.spacedBy(TW.length(token).dp)

@Composable
public fun FlexBoxConfig.gap(token: TW.ThemeLength): FlexBoxConfig {
    val value = TW.length(token).dp
    return then {
        columnGap(value)
        rowGap(value)
    }
}

@Composable
public fun FlexBoxConfig.gapX(token: TW.ThemeLength): FlexBoxConfig {
    val value = TW.length(token).dp
    return then { columnGap(value) }
}

@Composable
public fun FlexBoxConfig.gapY(token: TW.ThemeLength): FlexBoxConfig {
    val value = TW.length(token).dp
    return then { rowGap(value) }
}

@Composable
public fun (GridConfigurationScope.() -> Unit).gap(
    token: TW.ThemeLength,
): GridConfigurationScope.() -> Unit {
    val value = TW.length(token).dp
    return {
        this@gap()
        gap(value)
    }
}

@Composable
public fun (GridConfigurationScope.() -> Unit).gapX(
    token: TW.ThemeLength,
): GridConfigurationScope.() -> Unit {
    val value = TW.length(token).dp
    return {
        this@gapX()
        columnGap(value)
    }
}

@Composable
public fun (GridConfigurationScope.() -> Unit).gapY(
    token: TW.ThemeLength,
): GridConfigurationScope.() -> Unit {
    val value = TW.length(token).dp
    return {
        this@gapY()
        rowGap(value)
    }
}
