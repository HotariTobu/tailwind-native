package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.ProvidableCompositionLocal
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle

public val LocalTWTheme: ProvidableCompositionLocal<TW.Theme> = compositionLocalOf { TW.Theme() }

/** A native composition environment; adds no layout or control. */
@Composable
public fun TWTheme(
    colors: Map<String, Color> = emptyMap(),
    replace: Boolean = false,
    breakpoints: Map<String, Float> = emptyMap(),
    containers: Map<String, Float> = emptyMap(),
    lengths: Map<String, Float> = emptyMap(),
    content: @Composable () -> Unit,
) {
    val inherited = LocalTWTheme.current
    val theme =
        remember(inherited, replace, colors, breakpoints, containers, lengths) {
            TW.Theme(
                if (replace) colors else inherited.colors + colors,
                if (replace) breakpoints else inherited.breakpoints + breakpoints,
                if (replace) containers else inherited.containers + containers,
                if (replace) lengths else inherited.lengths + lengths,
            )
        }
    CompositionLocalProvider(LocalTWTheme provides theme, content = content)
}

@Composable public fun TW.color(token: TW.ThemeColor): Color = LocalTWTheme.current.color(token)

@Composable public fun Modifier.bg(token: TW.ThemeColor): Modifier = bg(TW.color(token))

@Composable public fun TextStyle.text(token: TW.ThemeColor): TextStyle = text(TW.color(token))

@Composable public fun SpanStyle.text(token: TW.ThemeColor): SpanStyle = text(TW.color(token))

@PublishedApi
internal fun TW.Breakpoint.themeReference(): TW.ThemeBreakpoint =
    TW.ThemeBreakpoint(if (this == TW.Breakpoint.Xxl) "2xl" else name.lowercase(), points.toFloat())

public fun Modifier.at(
    minimum: TW.ThemeBreakpoint,
    until: TW.ThemeBreakpoint? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier =
    boundsVariant(
        viewport = true,
        themeMinWidth = { it.breakpoint(minimum) },
        themeMaxWidth = until?.let { upper -> { it.breakpoint(upper) } },
        transform = transform,
    )

public fun Modifier.below(
    maximum: TW.ThemeBreakpoint,
    transform: @Composable Modifier.() -> Modifier,
): Modifier =
    boundsVariant(
        viewport = true,
        themeMaxWidth = { it.breakpoint(maximum) },
        transform = transform,
    )

@Composable
public fun Modifier.at(
    minimum: TW.ThemeBreakpoint,
    until: TW.ThemeBreakpoint? = null,
    width: Float,
    transform: @Composable Modifier.() -> Modifier,
): Modifier {
    val theme = LocalTWTheme.current
    return variant(
        TW.matchesWidth(
            width,
            min = theme.breakpoint(minimum),
            max = until?.let(theme::breakpoint),
        ),
    ) {
        transform()
    }
}

@Composable
public fun Modifier.below(
    maximum: TW.ThemeBreakpoint,
    width: Float,
    transform: @Composable Modifier.() -> Modifier,
): Modifier =
    variant(TW.matchesWidth(width, max = LocalTWTheme.current.breakpoint(maximum))) { transform() }

internal fun TW.Container.themeReference(): TW.ThemeContainer {
    val key =
        when (this) {
            TW.Container.Xxxs -> "3xs"
            TW.Container.Xxs -> "2xs"
            TW.Container.Xxl -> "2xl"
            TW.Container.Xxxl -> "3xl"
            TW.Container.X4l -> "4xl"
            TW.Container.X5l -> "5xl"
            TW.Container.X6l -> "6xl"
            TW.Container.X7l -> "7xl"
            else -> name.lowercase()
        }
    return TW.ThemeContainer(key, points.toFloat())
}

public fun Modifier.atContainer(
    minimum: TW.ThemeContainer,
    until: TW.ThemeContainer? = null,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier =
    boundsVariant(
        name = name,
        viewport = false,
        themeMinWidth = { it.container(minimum) },
        themeMaxWidth = until?.let { upper -> { it.container(upper) } },
        transform = transform,
    )

@Composable
public fun Modifier.border(
    token: TW.ThemeColor,
    width: Float = 1f,
    radius: TW.Radius? = null,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = border(TW.color(token), width, radius, style)

@Composable
public fun Modifier.borderEdges(
    edges: Set<TW.Edge>,
    token: TW.ThemeColor,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(edges, TW.color(token), width, style)

@Composable
public fun Modifier.borderBS(
    token: TW.ThemeColor,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderT(token, width, style)

@Composable
public fun Modifier.borderBE(
    token: TW.ThemeColor,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderB(token, width, style)

@Composable
public fun Modifier.borderT(
    token: TW.ThemeColor,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Top), token, width, style)

@Composable
public fun Modifier.borderB(
    token: TW.ThemeColor,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Bottom), token, width, style)

@Composable
public fun Modifier.borderL(
    token: TW.ThemeColor,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Left), token, width, style)

@Composable
public fun Modifier.borderR(
    token: TW.ThemeColor,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Right), token, width, style)

@Composable
public fun Modifier.borderS(
    token: TW.ThemeColor,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Start), token, width, style)

@Composable
public fun Modifier.borderE(
    token: TW.ThemeColor,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.End), token, width, style)

@Composable
public fun Modifier.borderX(
    token: TW.ThemeColor,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Left, TW.Edge.Right), token, width, style)

@Composable
public fun Modifier.borderY(
    token: TW.ThemeColor,
    width: Float = 1f,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(setOf(TW.Edge.Top, TW.Edge.Bottom), token, width, style)

@Composable
public fun Modifier.outline(
    token: TW.ThemeColor,
    width: Float = 1f,
    offset: Float = 0f,
    radius: TW.Radius? = null,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = outline(TW.color(token), width, offset, radius, style)

@Composable
public fun Modifier.ring(
    token: TW.ThemeColor,
    width: Float = 1f,
    inset: Boolean = false,
    radius: TW.Radius? = null,
): Modifier = ring(TW.color(token), width, inset, radius)

@Composable
public fun TextStyle.at(
    minimum: TW.ThemeBreakpoint,
    until: TW.ThemeBreakpoint? = null,
    width: Float,
    transform: @Composable TextStyle.() -> TextStyle,
): TextStyle {
    val theme = LocalTWTheme.current
    return variant(
        TW.matchesWidth(
            width,
            min = theme.breakpoint(minimum),
            max = until?.let(theme::breakpoint),
        ),
    ) {
        transform()
    }
}

@Composable
public fun TextStyle.below(
    maximum: TW.ThemeBreakpoint,
    width: Float,
    transform: @Composable TextStyle.() -> TextStyle,
): TextStyle =
    variant(TW.matchesWidth(width, max = LocalTWTheme.current.breakpoint(maximum))) { transform() }

@Composable
public fun SpanStyle.at(
    minimum: TW.ThemeBreakpoint,
    until: TW.ThemeBreakpoint? = null,
    width: Float,
    transform: @Composable SpanStyle.() -> SpanStyle,
): SpanStyle {
    val theme = LocalTWTheme.current
    return variant(
        TW.matchesWidth(
            width,
            min = theme.breakpoint(minimum),
            max = until?.let(theme::breakpoint),
        ),
    ) {
        transform()
    }
}

@Composable
public fun SpanStyle.below(
    maximum: TW.ThemeBreakpoint,
    width: Float,
    transform: @Composable SpanStyle.() -> SpanStyle,
): SpanStyle =
    variant(TW.matchesWidth(width, max = LocalTWTheme.current.breakpoint(maximum))) { transform() }

@Composable
public fun ParagraphStyle.at(
    minimum: TW.ThemeBreakpoint,
    until: TW.ThemeBreakpoint? = null,
    width: Float,
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle {
    val theme = LocalTWTheme.current
    return variant(
        TW.matchesWidth(
            width,
            min = theme.breakpoint(minimum),
            max = until?.let(theme::breakpoint),
        ),
    ) {
        transform()
    }
}

@Composable
public fun ParagraphStyle.below(
    maximum: TW.ThemeBreakpoint,
    width: Float,
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle =
    variant(TW.matchesWidth(width, max = LocalTWTheme.current.breakpoint(maximum))) { transform() }

@Composable
public fun Modifier.divideX(
    token: TW.ThemeColor,
    index: Int,
    count: Int,
    width: Float = 1f,
    reverse: Boolean = false,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(dividerEdges(true, index, count, reverse), token, width, style)

@Composable
public fun Modifier.divideY(
    token: TW.ThemeColor,
    index: Int,
    count: Int,
    width: Float = 1f,
    reverse: Boolean = false,
    style: TW.LineStyle = TW.LineStyle.Solid,
): Modifier = borderEdges(dividerEdges(false, index, count, reverse), token, width, style)

@Composable
public fun Modifier.fill(
    token: TW.ThemeColor,
    shape: androidx.compose.ui.graphics.Shape = androidx.compose.ui.graphics.RectangleShape,
): Modifier = fill(TW.color(token), shape)

@Composable
public fun Modifier.fill(
    token: TW.ThemeColor,
    shape: androidx.compose.ui.graphics.Shape = androidx.compose.ui.graphics.RectangleShape,
    evenOdd: Boolean,
): Modifier = fill(TW.color(token), shape, evenOdd)

@Composable
public fun Modifier.stroke(
    token: TW.ThemeColor,
    width: Number = 1,
    shape: androidx.compose.ui.graphics.Shape = androidx.compose.ui.graphics.RectangleShape,
): Modifier = stroke(TW.color(token), width, shape)
