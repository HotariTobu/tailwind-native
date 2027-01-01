package io.github.hotaritobu.tailwind.jetpackcompose

import android.app.UiModeManager
import android.os.Build
import android.view.accessibility.AccessibilityManager
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.InternalComposeApi
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.currentComposer
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.LayoutDirection

private val LocalTWPrintMode = staticCompositionLocalOf { false }

/** Marks the content rendered by the app's print host. */
@Composable
public fun TWPrintMode(enabled: Boolean = true, content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalTWPrintMode provides enabled, content = content)
}

@Composable
public fun Modifier.print(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(LocalTWPrintMode.current) { transform() }

@Composable
public fun TextStyle.print(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(LocalTWPrintMode.current) { transform() }

@Composable
public fun SpanStyle.print(transform: @Composable SpanStyle.() -> SpanStyle): SpanStyle =
    variant(LocalTWPrintMode.current) { transform() }

@Composable
public fun ParagraphStyle.print(
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(LocalTWPrintMode.current) { transform() }

private val LocalTWReduceTransparency = compositionLocalOf { false }

/**
 * Supplies the app's reduced-transparency preference for [content]. It defaults to no preference
 * outside the scope. Android window blur availability is separate from this app preference.
 */
@Composable
public fun TWTransparencyMode(reduced: Boolean = true, content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalTWReduceTransparency provides reduced, content = content)
}

@Composable
public fun Modifier.transparencyReduce(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(LocalTWReduceTransparency.current) { transform() }

@Composable
public fun Modifier.transparencySafe(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(!LocalTWReduceTransparency.current) { transform() }

@Composable
public fun TextStyle.transparencyReduce(
    transform: @Composable TextStyle.() -> TextStyle,
): TextStyle = variant(LocalTWReduceTransparency.current) { transform() }

@Composable
public fun TextStyle.transparencySafe(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(!LocalTWReduceTransparency.current) { transform() }

@Composable
public fun SpanStyle.transparencyReduce(
    transform: @Composable SpanStyle.() -> SpanStyle,
): SpanStyle = variant(LocalTWReduceTransparency.current) { transform() }

@Composable
public fun SpanStyle.transparencySafe(transform: @Composable SpanStyle.() -> SpanStyle): SpanStyle =
    variant(!LocalTWReduceTransparency.current) { transform() }

@Composable
public fun ParagraphStyle.transparencyReduce(
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(LocalTWReduceTransparency.current) { transform() }

@Composable
public fun ParagraphStyle.transparencySafe(
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(!LocalTWReduceTransparency.current) { transform() }

/** Supply the same enabled state as the native control; this variant does not disable it. */
@Composable
public fun Modifier.enabled(
    enabled: Boolean,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = variant(enabled) { transform() }

/** Supply the same enabled state as the native control; this variant does not disable it. */
@Composable
public fun Modifier.disabled(
    enabled: Boolean,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = variant(!enabled) { transform() }

@Composable
public fun TextStyle.enabled(
    enabled: Boolean,
    transform: @Composable TextStyle.() -> TextStyle,
): TextStyle = variant(enabled) { transform() }

@Composable
public fun TextStyle.disabled(
    enabled: Boolean,
    transform: @Composable TextStyle.() -> TextStyle,
): TextStyle = variant(!enabled) { transform() }

@Composable
public fun SpanStyle.enabled(
    enabled: Boolean,
    transform: @Composable SpanStyle.() -> SpanStyle,
): SpanStyle = variant(enabled) { transform() }

@Composable
public fun SpanStyle.disabled(
    enabled: Boolean,
    transform: @Composable SpanStyle.() -> SpanStyle,
): SpanStyle = variant(!enabled) { transform() }

@Composable
public fun ParagraphStyle.enabled(
    enabled: Boolean,
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(enabled) { transform() }

@Composable
public fun ParagraphStyle.disabled(
    enabled: Boolean,
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(!enabled) { transform() }

private val LocalTWReducedContrast = compositionLocalOf { false }

/**
 * Supplies the app's reduced-contrast preference for [content]. It defaults to no preference
 * outside the scope and matches `contrastLess` unless the system requests increased contrast.
 */
@Composable
public fun TWReducedContrastMode(enabled: Boolean = true, content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalTWReducedContrast provides enabled, content = content)
}

@Composable
private fun isContrastLess(): Boolean {
    val contrast = systemContrast()
    return contrast < 0f || (LocalTWReducedContrast.current && contrast <= 0f)
}

@Composable
public fun Modifier.contrastMore(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(systemContrast() > 0f) { transform() }

@Composable
private fun systemContrast(): Float {
    val contrast = if (Build.VERSION.SDK_INT >= 34) observedSystemContrast() else 0f
    val textContrast = Build.VERSION.SDK_INT >= 36 && observedHighContrastText()
    return if (textContrast) 1f else contrast
}

@androidx.annotation.RequiresApi(36)
@Composable
private fun observedHighContrastText(): Boolean {
    val context = LocalContext.current
    val manager =
        remember(context) { context.getSystemService(AccessibilityManager::class.java) }
            ?: return false
    val increased by
        produceState(manager.isHighContrastTextEnabled, manager) {
            val listener = AccessibilityManager.HighContrastTextStateChangeListener { value = it }
            manager.addHighContrastTextStateChangeListener(context.mainExecutor, listener)
            value = manager.isHighContrastTextEnabled
            awaitDispose { manager.removeHighContrastTextStateChangeListener(listener) }
        }
    return increased
}

@androidx.annotation.RequiresApi(34)
@Composable
private fun observedSystemContrast(): Float {
    val context = LocalContext.current
    val manager =
        remember(context) { context.getSystemService(UiModeManager::class.java) } ?: return 0f
    val contrast by
        produceState(manager.contrast, manager) {
            val listener = UiModeManager.ContrastChangeListener { value = it }
            manager.addContrastChangeListener(context.mainExecutor, listener)
            value = manager.contrast
            awaitDispose { manager.removeContrastChangeListener(listener) }
        }
    return contrast
}

@Composable
public fun Modifier.rtl(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(LocalLayoutDirection.current == LayoutDirection.Rtl) { transform() }

@Composable
public fun Modifier.ltr(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(LocalLayoutDirection.current == LayoutDirection.Ltr) { transform() }

@OptIn(InternalComposeApi::class)
@Composable
internal fun motionDurationScale(): Float =
    currentComposer.applyCoroutineContext[MotionDurationScale]?.scaleFactor ?: 1f

@Composable
public fun Modifier.motionReduce(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(motionDurationScale() == 0f) { transform() }

@Composable
public fun Modifier.motionSafe(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(motionDurationScale() != 0f) { transform() }

@Composable
public inline fun Modifier.at(
    breakpoint: TW.Breakpoint,
    width: Float,
    transform: Modifier.() -> Modifier,
): Modifier =
    variant(
        TW.matchesWidth(width, min = LocalTWTheme.current.breakpoint(breakpoint.themeReference())),
    ) {
        transform()
    }

@Composable
public fun Modifier.dark(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(LocalTWDarkTheme.current ?: isSystemInDarkTheme()) { transform() }

/** Use the same interaction source on the native control and the variant. */
@Composable
public fun Modifier.pressed(
    source: androidx.compose.foundation.interaction.InteractionSource,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = variant(source.collectIsPressedAsState().value) { transform() }

@Composable
public fun Modifier.focus(
    source: androidx.compose.foundation.interaction.InteractionSource,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = variant(source.collectIsFocusedAsState().value) { transform() }

@Composable
public fun Modifier.hover(
    source: androidx.compose.foundation.interaction.InteractionSource,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = variant(source.collectIsHoveredAsState().value) { transform() }

/** Tailwind max variants exclude the breakpoint itself. */
@Composable
public inline fun Modifier.below(
    breakpoint: TW.Breakpoint,
    width: Float,
    transform: Modifier.() -> Modifier,
): Modifier =
    variant(
        TW.matchesWidth(width, max = LocalTWTheme.current.breakpoint(breakpoint.themeReference())),
    ) {
        transform()
    }

/** Includes the lower breakpoint and excludes the upper breakpoint. */
@Composable
public inline fun Modifier.at(
    breakpoint: TW.Breakpoint,
    until: TW.Breakpoint,
    width: Float,
    transform: Modifier.() -> Modifier,
): Modifier =
    variant(
        TW.matchesWidth(
            width,
            min = LocalTWTheme.current.breakpoint(breakpoint.themeReference()),
            max = LocalTWTheme.current.breakpoint(until.themeReference()),
        ),
    ) {
        transform()
    }

/** Arbitrary point values support custom viewport or container breakpoints. */
public inline fun Modifier.at(
    minWidth: Float? = null,
    maxWidth: Float? = null,
    width: Float,
    transform: Modifier.() -> Modifier,
): Modifier = variant(TW.matchesWidth(width, min = minWidth, max = maxWidth)) { transform() }

public fun TW.matchesWidth(width: Float, min: Float? = null, max: Float? = null): Boolean {
    require(width.isFinite() && width >= 0) { "Width must be finite and nonnegative" }
    require(min == null || (min.isFinite() && min >= 0)) {
        "Minimum width must be finite and nonnegative"
    }
    require(max == null || (max.isFinite() && max >= 0)) {
        "Maximum width must be finite and nonnegative"
    }
    return (min == null || width >= min) && (max == null || width < max)
}

public inline fun Modifier.portrait(
    width: Float,
    height: Float,
    transform: Modifier.() -> Modifier,
): Modifier = variant(TW.Orientation.Portrait.matches(width, height)) { transform() }

public inline fun Modifier.landscape(
    width: Float,
    height: Float,
    transform: Modifier.() -> Modifier,
): Modifier = variant(TW.Orientation.Landscape.matches(width, height)) { transform() }

public inline fun TextStyle.variant(
    condition: Boolean,
    transform: TextStyle.() -> TextStyle,
): TextStyle = if (condition) transform() else this

@Composable
public fun TextStyle.contrastMore(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(systemContrast() > 0f) { transform() }

@Composable
public fun TextStyle.rtl(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(LocalLayoutDirection.current == LayoutDirection.Rtl) { transform() }

@Composable
public fun TextStyle.ltr(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(LocalLayoutDirection.current == LayoutDirection.Ltr) { transform() }

@Composable
public fun TextStyle.motionReduce(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(motionDurationScale() == 0f) { transform() }

@Composable
public fun TextStyle.motionSafe(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(motionDurationScale() != 0f) { transform() }

@Composable
public inline fun TextStyle.at(
    breakpoint: TW.Breakpoint,
    width: Float,
    transform: TextStyle.() -> TextStyle,
): TextStyle =
    variant(
        TW.matchesWidth(width, min = LocalTWTheme.current.breakpoint(breakpoint.themeReference())),
    ) {
        transform()
    }

@Composable
public fun TextStyle.dark(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(LocalTWDarkTheme.current ?: isSystemInDarkTheme()) { transform() }

@Composable
public fun TextStyle.pressed(
    source: androidx.compose.foundation.interaction.InteractionSource,
    transform: @Composable TextStyle.() -> TextStyle,
): TextStyle = variant(source.collectIsPressedAsState().value) { transform() }

@Composable
public fun TextStyle.focus(
    source: androidx.compose.foundation.interaction.InteractionSource,
    transform: @Composable TextStyle.() -> TextStyle,
): TextStyle = variant(source.collectIsFocusedAsState().value) { transform() }

@Composable
public fun TextStyle.hover(
    source: androidx.compose.foundation.interaction.InteractionSource,
    transform: @Composable TextStyle.() -> TextStyle,
): TextStyle = variant(source.collectIsHoveredAsState().value) { transform() }

@Composable
public inline fun TextStyle.below(
    breakpoint: TW.Breakpoint,
    width: Float,
    transform: TextStyle.() -> TextStyle,
): TextStyle =
    variant(
        TW.matchesWidth(width, max = LocalTWTheme.current.breakpoint(breakpoint.themeReference())),
    ) {
        transform()
    }

@Composable
public inline fun TextStyle.at(
    breakpoint: TW.Breakpoint,
    until: TW.Breakpoint,
    width: Float,
    transform: TextStyle.() -> TextStyle,
): TextStyle =
    variant(
        TW.matchesWidth(
            width,
            min = LocalTWTheme.current.breakpoint(breakpoint.themeReference()),
            max = LocalTWTheme.current.breakpoint(until.themeReference()),
        ),
    ) {
        transform()
    }

public inline fun TextStyle.at(
    minWidth: Float? = null,
    maxWidth: Float? = null,
    width: Float,
    transform: TextStyle.() -> TextStyle,
): TextStyle = variant(TW.matchesWidth(width, min = minWidth, max = maxWidth)) { transform() }

public inline fun TextStyle.portrait(
    width: Float,
    height: Float,
    transform: TextStyle.() -> TextStyle,
): TextStyle = variant(TW.Orientation.Portrait.matches(width, height)) { transform() }

public inline fun TextStyle.landscape(
    width: Float,
    height: Float,
    transform: TextStyle.() -> TextStyle,
): TextStyle = variant(TW.Orientation.Landscape.matches(width, height)) { transform() }

public inline fun SpanStyle.at(
    minWidth: Float? = null,
    maxWidth: Float? = null,
    width: Float,
    transform: SpanStyle.() -> SpanStyle,
): SpanStyle = variant(TW.matchesWidth(width, min = minWidth, max = maxWidth)) { transform() }

public inline fun SpanStyle.portrait(
    width: Float,
    height: Float,
    transform: SpanStyle.() -> SpanStyle,
): SpanStyle = variant(TW.Orientation.Portrait.matches(width, height)) { transform() }

public inline fun SpanStyle.landscape(
    width: Float,
    height: Float,
    transform: SpanStyle.() -> SpanStyle,
): SpanStyle = variant(TW.Orientation.Landscape.matches(width, height)) { transform() }

public inline fun ParagraphStyle.at(
    minWidth: Float? = null,
    maxWidth: Float? = null,
    width: Float,
    transform: ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(TW.matchesWidth(width, min = minWidth, max = maxWidth)) { transform() }

public inline fun ParagraphStyle.portrait(
    width: Float,
    height: Float,
    transform: ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(TW.Orientation.Portrait.matches(width, height)) { transform() }

public inline fun ParagraphStyle.landscape(
    width: Float,
    height: Float,
    transform: ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(TW.Orientation.Landscape.matches(width, height)) { transform() }

public inline fun androidx.compose.ui.text.SpanStyle.variant(
    condition: Boolean,
    transform: androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle = if (condition) transform() else this

public inline fun androidx.compose.ui.text.ParagraphStyle.variant(
    condition: Boolean,
    transform:
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle = if (condition) transform() else this

@Composable
public fun Modifier.contrastLess(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(isContrastLess()) { transform() }

@Composable
public fun TextStyle.contrastLess(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(isContrastLess()) { transform() }

@Composable
public fun androidx.compose.ui.text.SpanStyle.contrastMore(
    transform:
        @Composable
        androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle = variant(systemContrast() > 0f) { transform() }

@Composable
public fun androidx.compose.ui.text.SpanStyle.contrastLess(
    transform:
        @Composable
        androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle = variant(isContrastLess()) { transform() }

@Composable
public fun androidx.compose.ui.text.ParagraphStyle.contrastMore(
    transform:
        @Composable
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle = variant(systemContrast() > 0f) { transform() }

@Composable
public fun androidx.compose.ui.text.ParagraphStyle.contrastLess(
    transform:
        @Composable
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle = variant(isContrastLess()) { transform() }

@Composable
public fun androidx.compose.ui.text.SpanStyle.dark(
    transform:
        @Composable
        androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle =
    variant(LocalTWDarkTheme.current ?: isSystemInDarkTheme()) { transform() }

@Composable
public fun androidx.compose.ui.text.SpanStyle.rtl(
    transform:
        @Composable
        androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle =
    variant(LocalLayoutDirection.current == LayoutDirection.Rtl) { transform() }

@Composable
public fun androidx.compose.ui.text.SpanStyle.ltr(
    transform:
        @Composable
        androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle =
    variant(LocalLayoutDirection.current == LayoutDirection.Ltr) { transform() }

@Composable
public fun androidx.compose.ui.text.SpanStyle.focus(
    source: androidx.compose.foundation.interaction.InteractionSource,
    transform:
        @Composable
        androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle =
    variant(source.collectIsFocusedAsState().value) { transform() }

@Composable
public inline fun androidx.compose.ui.text.SpanStyle.at(
    breakpoint: TW.Breakpoint,
    width: Float,
    transform: androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle =
    variant(
        TW.matchesWidth(width, min = LocalTWTheme.current.breakpoint(breakpoint.themeReference())),
    ) {
        transform()
    }

@Composable
public inline fun androidx.compose.ui.text.SpanStyle.at(
    breakpoint: TW.Breakpoint,
    until: TW.Breakpoint,
    width: Float,
    transform: androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle =
    variant(
        TW.matchesWidth(
            width,
            min = LocalTWTheme.current.breakpoint(breakpoint.themeReference()),
            max = LocalTWTheme.current.breakpoint(until.themeReference()),
        ),
    ) {
        transform()
    }

@Composable
public inline fun androidx.compose.ui.text.SpanStyle.below(
    breakpoint: TW.Breakpoint,
    width: Float,
    transform: androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle =
    variant(
        TW.matchesWidth(width, max = LocalTWTheme.current.breakpoint(breakpoint.themeReference())),
    ) {
        transform()
    }

@Composable
public fun androidx.compose.ui.text.ParagraphStyle.dark(
    transform:
        @Composable
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle =
    variant(LocalTWDarkTheme.current ?: isSystemInDarkTheme()) { transform() }

@Composable
public fun androidx.compose.ui.text.ParagraphStyle.rtl(
    transform:
        @Composable
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle =
    variant(LocalLayoutDirection.current == LayoutDirection.Rtl) { transform() }

@Composable
public fun androidx.compose.ui.text.ParagraphStyle.ltr(
    transform:
        @Composable
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle =
    variant(LocalLayoutDirection.current == LayoutDirection.Ltr) { transform() }

@Composable
public fun androidx.compose.ui.text.ParagraphStyle.focus(
    source: androidx.compose.foundation.interaction.InteractionSource,
    transform:
        @Composable
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle =
    variant(source.collectIsFocusedAsState().value) { transform() }

@Composable
public inline fun androidx.compose.ui.text.ParagraphStyle.at(
    breakpoint: TW.Breakpoint,
    width: Float,
    transform:
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle =
    variant(
        TW.matchesWidth(width, min = LocalTWTheme.current.breakpoint(breakpoint.themeReference())),
    ) {
        transform()
    }

@Composable
public inline fun androidx.compose.ui.text.ParagraphStyle.at(
    breakpoint: TW.Breakpoint,
    until: TW.Breakpoint,
    width: Float,
    transform:
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle =
    variant(
        TW.matchesWidth(
            width,
            min = LocalTWTheme.current.breakpoint(breakpoint.themeReference()),
            max = LocalTWTheme.current.breakpoint(until.themeReference()),
        ),
    ) {
        transform()
    }

@Composable
public inline fun androidx.compose.ui.text.ParagraphStyle.below(
    breakpoint: TW.Breakpoint,
    width: Float,
    transform:
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle =
    variant(
        TW.matchesWidth(width, max = LocalTWTheme.current.breakpoint(breakpoint.themeReference())),
    ) {
        transform()
    }

@Composable
public fun androidx.compose.ui.text.SpanStyle.pressed(
    source: androidx.compose.foundation.interaction.InteractionSource,
    transform:
        @Composable
        androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle =
    variant(source.collectIsPressedAsState().value) { transform() }

@Composable
public fun androidx.compose.ui.text.SpanStyle.hover(
    source: androidx.compose.foundation.interaction.InteractionSource,
    transform:
        @Composable
        androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle =
    variant(source.collectIsHoveredAsState().value) { transform() }

@Composable
public fun androidx.compose.ui.text.SpanStyle.motionReduce(
    transform:
        @Composable
        androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle = variant(motionDurationScale() == 0f) { transform() }

@Composable
public fun androidx.compose.ui.text.SpanStyle.motionSafe(
    transform:
        @Composable
        androidx.compose.ui.text.SpanStyle.() -> androidx.compose.ui.text.SpanStyle,
): androidx.compose.ui.text.SpanStyle = variant(motionDurationScale() != 0f) { transform() }

@Composable
public fun androidx.compose.ui.text.ParagraphStyle.pressed(
    source: androidx.compose.foundation.interaction.InteractionSource,
    transform:
        @Composable
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle =
    variant(source.collectIsPressedAsState().value) { transform() }

@Composable
public fun androidx.compose.ui.text.ParagraphStyle.hover(
    source: androidx.compose.foundation.interaction.InteractionSource,
    transform:
        @Composable
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle =
    variant(source.collectIsHoveredAsState().value) { transform() }

@Composable
public fun androidx.compose.ui.text.ParagraphStyle.motionReduce(
    transform:
        @Composable
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle = variant(motionDurationScale() == 0f) { transform() }

@Composable
public fun androidx.compose.ui.text.ParagraphStyle.motionSafe(
    transform:
        @Composable
        androidx.compose.ui.text.ParagraphStyle.() -> androidx.compose.ui.text.ParagraphStyle,
): androidx.compose.ui.text.ParagraphStyle = variant(motionDurationScale() != 0f) { transform() }
