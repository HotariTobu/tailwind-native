@file:OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)

package io.github.hotaritobu.tailwind.jetpackcompose

import android.view.inputmethod.EditorInfo
import android.view.inputmethod.ExtractedTextRequest
import android.view.inputmethod.InputConnection
import androidx.compose.foundation.text.input.OutputTransformation
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.foundation.text.selection.SelectionState
import androidx.compose.foundation.text.selection.TextSelectionColors
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Density

private const val backgroundTag =
    "io.github.hotaritobu.tailwind.jetpackcompose.text-shadow-background"
internal val nativeTextShadowOverride = SpanStyle(background = Color.Transparent)

/** Native BasicText parameters; pass all three properties to the original control. */
@Stable
public class TWTextShadow
internal constructor(
    public val text: AnnotatedString,
    public val style: TextStyle,
    public val modifier: Modifier,
    public val onTextLayout: (TextLayoutResult) -> Unit = {},
    private val colors: TextSelectionColors? = null,
) {
    /**
     * Enclose only this original BasicText, so unrelated selectable siblings keep native colors.
     */
    @Composable
    public fun Provide(content: @Composable () -> Unit) {
        CompositionLocalProvider(
            LocalTextSelectionColors provides (colors ?: LocalTextSelectionColors.current),
            content = content,
        )
    }
}

/** Multiple glyph shadows, with native inline backgrounds painted before the shadows. */
public fun TW.textShadow(
    text: AnnotatedString,
    modifier: Modifier,
    layout: () -> TextLayoutResult?,
    style: TextStyle,
    layers: List<TW.TextShadow>,
    origin: () -> Offset = { Offset.Zero },
    active: Boolean = true,
): TWTextShadow {
    if (!active || layers.isEmpty() || layers.all { it.color.alpha == 0f })
        return TWTextShadow(text, style, modifier)
    val annotations = mutableListOf<AnnotatedString.Range<out AnnotatedString.Annotation>>()
    text.mapAnnotations {
        annotations += it
        it
    }
    val prepared =
        AnnotatedString(
            text.text,
            annotations +
                AnnotatedString.Range(nativeTextShadowOverride, 0, text.length, backgroundTag),
        )
    val nativeStyle = style.copy(background = Color.Transparent, shadow = Shadow.None)
    return TWTextShadow(
        prepared,
        nativeStyle,
        modifier.textShadowMask(
            layout,
            nativeStyle,
            layers,
            origin,
            background = TWTextShadowBackground(style.background, backgroundTag),
        ),
    )
}

/**
 * SelectionContainer-aware parameters for its original BasicText. Pass the container's actual
 * SelectionState, and pass this configuration's text, style, modifier and onTextLayout to the text
 * inside its Provide. Source annotations identify UTF-16 positions without matching visible
 * strings.
 */
@Composable
public fun TW.textShadow(
    text: AnnotatedString,
    modifier: Modifier,
    style: TextStyle,
    layers: List<TW.TextShadow>,
    selection: SelectionState,
    origin: () -> Offset = { Offset.Zero },
    active: Boolean = true,
    onTextLayout: ((TextLayoutResult) -> Unit)? = null,
): TWTextShadow {
    val namespace = remember {
        "io.github.hotaritobu.tailwind.jetpackcompose.text-shadow-selection.${java.util.UUID.randomUUID()}."
    }
    val tag = remember(text) { namespace + java.util.UUID.randomUUID() }
    val marked =
        remember(text, tag) {
            AnnotatedString.Builder(text)
                .apply {
                    for (index in 0 until text.length) addStringAnnotation(
                        tag,
                        index.toString(),
                        index,
                        index + 1,
                    )
                }
                .toAnnotatedString()
        }
    var actual by remember { mutableStateOf<TextLayoutResult?>(null) }
    val caller by rememberUpdatedState(onTextLayout)
    val callback: (TextLayoutResult) -> Unit = remember {
        { result ->
            actual = result
            val current = Snapshot.withoutReadObservation { caller }
            current?.invoke(result)
        }
    }
    val nativeColors = LocalTextSelectionColors.current
    fun selectedRange(parts: List<AnnotatedString>): Pair<Boolean, TextRange?> {
        val indices =
            parts
                .flatMap { part ->
                    part.getStringAnnotations(tag, 0, part.length).map { range ->
                        val index = range.item.toIntOrNull()
                        if (
                            index == null ||
                                index !in text.indices ||
                                range.end != range.start + 1 ||
                                range.start !in part.indices ||
                                part[range.start] != text[index]
                        )
                            return false to null
                        index
                    }
                }
                .sorted()
        if (indices.isEmpty()) return true to null
        if (!indices.zipWithNext().all { (first, second) -> second == first + 1 })
            return false to null
        return true to TextRange(indices.first(), indices.last() + 1)
    }
    val selected = selection.selectedTexts
    // A source-generation change must not hide a still-native highlight from an old layout.
    val ready =
        actual?.layoutInput?.text?.let { current ->
            current.text == text.text &&
                current.getStringAnnotations(tag, 0, current.length).let { indices ->
                    indices.size == text.length &&
                        indices.withIndex().all { (index, range) ->
                            range.start == index &&
                                range.end == index + 1 &&
                                range.item == index.toString()
                        }
                }
        } == true &&
            selectedRange(selected).first &&
            selected.none { part ->
                part.getStringAnnotations(0, part.length).any {
                    it.tag.startsWith(namespace) && it.tag != tag
                }
            }
    val render = active && layers.any { it.color.alpha != 0f } && ready
    val range: () -> TextRange? = {
        selectedRange(selection.selectedTexts).second?.let { selectedRange ->
            actual?.let { result ->
                val lastLine =
                    if (!result.didOverflowHeight || result.multiParagraph.didExceedMaxLines) {
                        result.lineCount - 1
                    } else {
                        var line =
                            result
                                .getLineForVerticalPosition(result.size.height.toFloat())
                                .coerceAtMost(result.lineCount - 1)
                        while (line >= 0 && result.getLineTop(line) >= result.size.height) line--
                        line.coerceAtLeast(0)
                    }
                val end = result.getLineEnd(lastLine, visibleEnd = true)
                TextRange(selectedRange.min.coerceAtMost(end), selectedRange.max.coerceAtMost(end))
            }
        }
    }
    if (!render) return TWTextShadow(marked, style, modifier, callback)
    val prepared = textShadow(marked, modifier, { actual }, style, layers, origin)
    val shadowModifier =
        modifier.textShadowMask(
            { actual },
            prepared.style,
            layers,
            origin,
            background =
                TWTextShadowBackground(
                    style.background,
                    backgroundTag,
                    selection = range,
                    selectionColor = nativeColors.backgroundColor,
                    clipSelectionToLayout = true,
                ),
        )
    return TWTextShadow(
        prepared.text,
        prepared.style,
        shadowModifier,
        callback,
        TextSelectionColors(nativeColors.handleColor, Color.Transparent),
    )
}

/**
 * Parameters and provider for the original stateful BasicTextField. Provide must enclose only that
 * control; pass state, style, modifier, outputTransformation, onTextLayout, and readOnly to it
 * unchanged.
 */
@Stable
public class TWTextShadowInput
internal constructor(
    public val state: TextFieldState,
    public val style: TextStyle,
    public val modifier: Modifier,
    public val outputTransformation: OutputTransformation,
    public val readOnly: Boolean,
    public val onTextLayout: Density.(() -> TextLayoutResult?) -> Unit,
    private val session: TWTextShadowSession,
    private val colors: TextSelectionColors,
) {
    @Composable
    public fun Provide(content: @Composable () -> Unit) {
        CompositionLocalProvider(LocalTextSelectionColors provides colors) {
            InterceptPlatformTextInput(session.interceptor, content)
        }
    }
}

/**
 * Native input shadow parameters. Active editable input uses its real forwarded InputConnection.
 * For read-only input or an input session supplied elsewhere, selection must return the actual
 * visible native visual selection, or null when no highlight is visible; it must not return raw
 * indices from transformed text. The origin is the native paragraph origin in viewport pixels.
 */
@Composable
public fun TW.textShadowInput(
    state: TextFieldState,
    modifier: Modifier,
    style: TextStyle,
    layers: List<TW.TextShadow>,
    outputTransformation: OutputTransformation? = null,
    readOnly: Boolean = false,
    selection: (() -> TextRange?)? = null,
    origin: () -> Offset = { Offset.Zero },
    active: Boolean = true,
    onTextLayout: (Density.(() -> TextLayoutResult?) -> Unit)? = null,
): TWTextShadowInput {
    val enabled = active && layers.any { it.color.alpha != 0f }
    require(!enabled || !readOnly || selection != null) {
        "Read-only text shadows require the visible native visual selection getter"
    }
    val session = remember { TWTextShadowSession() }
    // Publish the current caller before reading native derived layout/selection, since
    // those reads can invoke the stable forwarding transformation below.
    val caller by rememberUpdatedState(outputTransformation)
    val nativeLayout = remember { TWTextShadowInputLayout() }
    val callerLayout by rememberUpdatedState(onTextLayout)
    val callback: Density.(() -> TextLayoutResult?) -> Unit = remember {
        { getter ->
            nativeLayout.getter = getter
            // Reading a callback pointer is not a native measurement dependency. The caller
            // still runs outside this block, in the original native density/snapshot scope.
            val current = Snapshot.withoutReadObservation { callerLayout }
            current?.invoke(this, getter)
        }
    }
    val layout: () -> TextLayoutResult? = { nativeLayout.getter?.invoke() }
    val actual = layout()
    val supplied = selection?.invoke()
    val queried = actual?.let { session.selection(it.layoutInput.text.text) }
    val metadataReady =
        actual != null &&
            if (selection != null) {
                supplied == null ||
                    (supplied.min >= 0 && supplied.max <= actual.layoutInput.text.length)
            } else queried != null
    val focused = session.focused
    val render = enabled && actual != null && (!focused || metadataReady)
    val applyOverride by rememberUpdatedState(render)
    val transformed = remember {
        OutputTransformation {
            caller?.let { with(it) { transformOutput() } }
            if (applyOverride) addStyle(nativeTextShadowOverride, 0, length)
        }
    }
    val nativeColors = LocalTextSelectionColors.current
    val window = LocalWindowInfo.current
    val colors =
        if (render && metadataReady)
            TextSelectionColors(nativeColors.handleColor, Color.Transparent)
        else nativeColors
    // The same validity gate controls both the provider and the custom highlight pass.
    // Read live native selection again during drawing, including affinity-only changes.
    val visibleSelection: () -> TextRange? = {
        if (!render || !metadataReady) null
        else if (selection != null) selection.invoke()
        else if (!session.focused || !window.isWindowFocused) null
        else layout()?.let { session.selection(it.layoutInput.text.text) }
    }
    val nativeStyle =
        if (render) style.copy(background = Color.Transparent, shadow = Shadow.None) else style
    val complete =
        if (enabled) modifier.onFocusChanged { session.focused = it.isFocused } else modifier
    val shadows =
        if (!render) complete
        else
            complete.textShadowMask(
                layout,
                nativeStyle,
                layers,
                origin,
                clipToBounds = true,
                background =
                    TWTextShadowBackground(
                        style.background,
                        null,
                        selection = visibleSelection,
                        selectionColor = nativeColors.backgroundColor,
                    ),
            )
    return TWTextShadowInput(
        state,
        nativeStyle,
        shadows,
        transformed,
        readOnly,
        callback,
        session,
        colors,
    )
}

internal class TWTextShadowSession {
    var connection: InputConnection? by mutableStateOf(null)
        private set

    var focused by mutableStateOf(false)
    private var generation = 0
    private var activeGeneration: Int? = null

    @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
    val interceptor = PlatformTextInputInterceptor { request, next ->
        val own = ++generation
        activeGeneration = own
        connection = null
        val forwarded =
            object : PlatformTextInputMethodRequest {
                override fun createInputConnection(outAttributes: EditorInfo): InputConnection =
                    request.createInputConnection(outAttributes).also {
                        if (activeGeneration == own) connection = it
                    }
            }
        try {
            next.startInputMethod(forwarded)
        } finally {
            if (activeGeneration == own) {
                activeGeneration = null
                connection = null
            }
        }
    }

    fun selection(text: String): TextRange? {
        if (activeGeneration == null) return null
        val extracted = connection?.getExtractedText(ExtractedTextRequest(), 0) ?: return null
        if (
            extracted.text.toString() != text ||
                extracted.selectionStart !in 0..text.length ||
                extracted.selectionEnd !in 0..text.length
        )
            return null
        return TextRange(extracted.selectionStart, extracted.selectionEnd)
    }
}

internal data class TWTextShadowBackground(
    val color: Color,
    val tag: String?,
    val selection: (() -> TextRange?)? = null,
    val selectionColor: Color = Color.Transparent,
    val clipSelectionToLayout: Boolean = false,
)

private class TWTextShadowInputLayout {
    var getter: (() -> TextLayoutResult?)? by mutableStateOf(null)
}
